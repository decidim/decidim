# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Ephemeral session recovery" do
  let(:handler_name) { "ephemeral_dummy_authorization_handler" }
  let(:organization) { create(:organization, available_authorizations: [handler_name]) }
  let(:participatory_space) { create(:participatory_process, :published, organization:) }
  let(:permissions) do
    {
      create: {
        authorization_handlers: {
          handler_name => {}
        }
      }
    }
  end
  let(:component) { create(:component, :published, manifest_name: "dummy", participatory_space:, permissions:) }
  let(:redirect_path) { Decidim::EngineRouter.main_proxy(component).root_path }
  let(:onboarding_data) do
    {
      "action" => "create",
      "permissions_holder" => component.to_gid.to_s,
      "redirect_path" => redirect_path
    }
  end
  let(:document_number) { "12345678X" }
  let(:previous_sign_in_at) { (Decidim.config.expire_session_after + 10.minutes).ago }
  let!(:returning_user) do
    create(
      :user,
      :ephemeral,
      organization:,
      current_sign_in_at: previous_sign_in_at,
      last_sign_in_at: previous_sign_in_at,
      deleted_at: 5.minutes.ago,
      extended_data: { "ephemeral" => true }
    )
  end
  let!(:existing_authorization) do
    create(
      :authorization,
      :granted,
      user: returning_user,
      name: handler_name,
      unique_id: document_number
    )
  end
  let(:current_ephemeral_user) do
    create(
      :user,
      :ephemeral,
      organization:,
      extended_data: {
        "ephemeral" => true,
        Decidim::OnboardingManager::DATA_KEY => onboarding_data
      }
    )
  end

  before do
    host! organization.host
  end

  describe "re-verifying after the previous ephemeral session expired" do
    before do
      login_as current_ephemeral_user, scope: :user
    end

    it "keeps the recovered guest session active on the subsequent onboarding_pending request" do
      post(
        decidim_verifications.authorizations_path(locale: organization.default_locale),
        params: {
          handler: handler_name,
          authorization_handler: {
            document_number:,
            tos_agreement: "1"
          }
        }
      )

      expect(response).to redirect_to(decidim_verifications.onboarding_pending_authorizations_path(locale: organization.default_locale))

      get decidim_verifications.onboarding_pending_authorizations_path(locale: organization.default_locale)

      expect(response).to redirect_to(redirect_path)
      expect(flash[:notice]).to eq(I18n.t("ephemeral_authorized_message", scope: "decidim.onboarding_action_message"))
      expect(returning_user.reload).not_to be_deleted
    end
  end

  describe "staying signed in past the expiration limit without re-verifying" do
    let!(:active_ephemeral_user) do
      create(
        :user,
        :ephemeral,
        organization:,
        extended_data: {
          "ephemeral" => true,
          Decidim::OnboardingManager::DATA_KEY => onboarding_data
        }
      )
    end

    before do
      login_as active_ephemeral_user, scope: :user
      # Perform an initial request so Warden signs the user in and Devise Trackable sets current_sign_in_at
      get decidim_verifications.onboarding_pending_authorizations_path(locale: organization.default_locale)
      active_ephemeral_user.update!(
        current_sign_in_at: previous_sign_in_at,
        last_sign_in_at: previous_sign_in_at
      )
    end

    it "expires the session and redirects to the root path" do
      get decidim_verifications.onboarding_pending_authorizations_path(locale: organization.default_locale)

      expect(response).to redirect_to(Decidim::Core::Engine.routes.url_helpers.root_path(locale: organization.default_locale))
      expect(flash[:notice]).to eq(I18n.t("ephemeral_session_closed", scope: "decidim.devise.sessions.user"))
      expect(active_ephemeral_user.reload).to be_deleted
    end
  end
end

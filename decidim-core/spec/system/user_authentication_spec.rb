# frozen_string_literal: true

require "spec_helper"

describe "OAuth account-linking security" do
  let(:organization) { create(:organization) }
  let(:email) { "user@example.com" }
  let(:password) { "Att4cker-Chosen-Passw0rd!x" }

  let(:omniauth_hash) do
    OmniAuth::AuthHash.new(
      provider: "developer",
      uid: "12345",
      info: {
        email:,
        name: "OAuth User",
        nickname: "oauth_user"
      }
    )
  end

  before do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:developer] = omniauth_hash
    OmniAuth.config.request_validation_phase = ->(env) {} if OmniAuth.config.respond_to?(:request_validation_phase)

    switch_to_host(organization.host)
    visit decidim.root_path
  end

  after do
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:developer] = nil
  end

  def sign_in_with_developer
    visit decidim.new_user_session_path
    find(".login__omniauth-button--developer").click
  end

  context "when an unconfirmed account already exists" do
    let!(:user) do
      create(:user, email:, organization:, confirmed_at: nil, password:)
    end

    it "confirms the account and invalidates the original credentials" do
      previous_session_token = user.session_token

      expect(user.valid_password?(password)).to be(true)

      sign_in_with_developer

      expect(page).to have_text("Successfully")
      expect(user.reload).to be_confirmed
      expect(user.identities.pluck(:provider)).to include("developer")
      expect(user.valid_password?(password)).to be(false)
      expect(user.session_token).not_to eq(previous_session_token)
    end
  end

  context "when the OAuth response does not include an email" do
    let!(:user) { create(:user, email:, organization:, confirmed_at: nil) }

    let(:omniauth_hash) do
      OmniAuth::AuthHash.new(
        provider: "developer",
        uid: "12345",
        info: {
          name: "OAuth User",
          nickname: "oauth_user"
        }
      )
    end

    it "does not automatically link or confirm the existing account" do
      sign_in_with_developer

      expect(user.reload).not_to be_confirmed
      expect(user.identities).to be_empty
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Proposal mentions in a private space" do
  let(:organization) { create(:organization) }
  let(:participatory_space) { create(:participatory_process, :published, :private, organization:) }
  let(:component) { create(:proposal_component, :published, participatory_space:) }
  let(:mentioned_proposal) { create(:proposal, :published, component:) }
  let(:proposal) do
    create(:proposal, :published, component:, body: { en: "Look at #{mentioned_proposal.to_global_id}" })
  end
  let(:user) { create(:user, :confirmed, organization:) }

  def visit_proposal
    get(Decidim::EngineRouter.main_proxy(component).proposal_path(proposal), headers: { "HOST" => organization.host })

    expect(response).to have_http_status(:ok)
  end

  context "when the user is a member of the space" do
    before do
      create(:participatory_space_private_user, privatable_to: participatory_space, user:)
      login_as user, scope: :user
    end

    it "renders the mention" do
      visit_proposal

      expect(response.parsed_body.css("a[href='#{Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path}']")).not_to be_empty
    end
  end

  context "when the space is a private transparent assembly" do
    let(:participatory_space) { create(:assembly, :published, :private, :transparent, organization:) }

    it "renders the mention for anonymous visitors" do
      visit_proposal

      expect(response.parsed_body.css("a[href='#{Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path}']")).not_to be_empty
    end

    context "when the user is not a member of the space" do
      before { login_as user, scope: :user }

      it "renders the mention" do
        visit_proposal

        expect(response.parsed_body.css("a[href='#{Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path}']")).not_to be_empty
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Proposal mentions in a restricted space" do
  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, :published, :restricted, organization:) }
  let(:component) { create(:proposal_component, :published, participatory_space: participatory_process) }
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
      create(:member, participatory_space: participatory_process, user:)
      login_as user, scope: :user
    end

    it "renders the mention" do
      visit_proposal

      expect(response.parsed_body.css("a[href='#{Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path}']")).not_to be_empty
    end
  end

  context "when requested through the API with an API user token" do
    let(:api_key) { "api-key-123456789" }
    let(:api_secret) { "decidim123456789" }
    let!(:api_user) { create(:api_user, organization:, api_key:, api_secret:) }
    let(:public_process) { create(:participatory_process, :published, organization:) }
    let(:public_component) { create(:proposal_component, :published, participatory_space: public_process) }
    let(:commentable) { create(:proposal, :published, component: public_component) }
    let(:authorization) do
      post "/api/sign_in", params: { api_user: { key: api_key, secret: api_secret } }
      response.headers["Authorization"]
    end

    before do
      host! organization.host
      create(:comment, commentable:, body: { en: "Look at #{mentioned_proposal.to_global_id}" })
      authorization
    end

    def api_formatted_body
      query = <<~GRAPHQL
        {
          commentable(
            id: "#{commentable.id}",
            type: "Decidim::Proposals::Proposal",
            locale: "en",
            toggleTranslations: false
          ) {
            comments {
              formattedBody
            }
          }
        }
      GRAPHQL

      post "/api", params: { query: }, headers: { "HTTP_AUTHORIZATION" => authorization }

      response.parsed_body.dig("data", "commentable", "comments", 0, "formattedBody").to_s
    end

    it "does not render the mention for an API user that cannot access the space" do
      api_user.update!(admin: false)
      formatted_body = api_formatted_body

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["errors"]).to be_blank
      expect(formatted_body).to include("Look at")
      expect(formatted_body).not_to include(Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path)
    end

    it "renders the mention for an API user that can access the space" do
      expect(api_formatted_body).to include(Decidim::ResourceLocatorPresenter.new(mentioned_proposal).path)
    end
  end
end

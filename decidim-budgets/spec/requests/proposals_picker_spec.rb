# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Budget project proposal picker" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization) }
  let(:headers) { { "HOST" => organization.host } }
  let(:component) { create(:budgets_component, organization:) }
  let(:routes) { Decidim::EngineRouter.admin_proxy(component) }
  let(:picker_path) { routes.proposals_picker_projects_path }

  it "loads matching proposals from the admin form" do
    sign_in create(:user, :admin, :confirmed, organization:)
    proposals = create(:proposal_component, participatory_space: component.participatory_space)
    proposal = create(:proposal, component: proposals)

    get(routes.new_budget_project_path(create(:budget, component:)), headers:)
    expect(response.parsed_body.at_css("#proposals_list")["data-tm-url"]).to eq(picker_path)

    get(picker_path, params: { q: "##{proposal.id}" }, headers:)
    expect(response.parsed_body.pluck("value")).to eq([proposal.id])
  end

  it "rejects a non-admin lookup" do
    sign_in create(:user, :confirmed, organization:)
    get(picker_path, params: { q: "Garden" }, headers:)
    expect(response).to have_http_status(:not_found)
  end
end

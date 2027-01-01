# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Meeting proposal picker" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization) }
  let(:headers) { { "HOST" => organization.host } }
  let(:component) { create(:meeting_component, organization:) }
  let(:meeting) { create(:meeting, component:) }
  let(:proposal_component) { create(:proposal_component, participatory_space: component.participatory_space) }
  let(:routes) { Decidim::EngineRouter.admin_proxy(component) }
  let(:picker_path) { routes.proposals_picker_meeting_meeting_closes_path(meeting) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }

  before { sign_in user }

  it "finds a proposal beyond the first thousand and keeps it selected after closing the meeting" do
    rows = Array.new(1000) do |index|
      { decidim_component_id: proposal_component.id, title: { en: "Garden #{index}" }, body: { en: "Description" }, published_at: Time.current }
    end
    # Avoid running the proposal factory and its callbacks a thousand times.
    Decidim::Proposals::Proposal.insert_all!(rows) # rubocop:disable Rails/SkipsModelValidations
    proposal = create(:proposal, component: proposal_component, title: "Community seed library")
    edit_path = routes.edit_meeting_meeting_close_path(meeting, meeting)

    get(edit_path, headers:)
    picker = response.parsed_body.at_css("#proposals_list")
    expect(picker.css("option").size).to eq(Decidim::Proposals::ProposalPicker::LIMIT)
    expect(picker["data-tm-url"]).to eq(picker_path)

    get(picker_path, params: { q: "Garden" }, headers:)
    expect(response.parsed_body.size).to eq(Decidim::Proposals::ProposalPicker::LIMIT)

    get(picker_path, params: { q: "Seed library" }, headers:)
    expect(response.parsed_body.pluck("value")).to eq([proposal.id])

    patch(routes.meeting_meeting_close_path(meeting, meeting),
          params: { close_meeting: { closing_report_en: "Agreed to open a seed library", attendees_count: 9, proposal_ids: [proposal.id] } }, headers:)
    expect(meeting.reload.linked_resources(:proposals, "proposals_from_meeting")).to include(proposal)

    get(edit_path, headers:)
    picker = response.parsed_body.at_css("#proposals_list")
    expect(JSON.parse(picker["data-tm-items"])).to include(proposal.id)
    expect(picker.at_css("option[value='#{proposal.id}']").text).to include("Community seed library")
  end

  context "when the user is not an admin" do
    let(:user) { create(:user, :confirmed, organization:) }

    it "rejects the admin lookup" do
      get(picker_path, params: { q: "Garden" }, headers:)
      expect(response).to have_http_status(:not_found)
    end

    context "with a participant meeting" do
      let(:routes) { Decidim::EngineRouter.main_proxy(component) }
      let(:meeting) { create(:meeting, :past, component:, author: user) }

      it "allows the author to search" do
        proposal = create(:proposal, component: proposal_component)
        get(routes.edit_meeting_meeting_close_path(meeting, meeting), headers:)
        expect(response.parsed_body.at_css("#proposals_list")["data-tm-url"]).to eq(picker_path)

        get(picker_path, params: { q: "##{proposal.id}" }, headers:)
        expect(response.parsed_body.pluck("value")).to eq([proposal.id])
      end

      it "rejects a participant who cannot close the meeting" do
        sign_in create(:user, :confirmed, organization:)
        get(picker_path, params: { q: "Garden" }, headers:)
        expect(response).to have_http_status(:found)
      end
    end
  end
end

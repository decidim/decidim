# frozen_string_literal: true

require "spec_helper"

describe Decidim::Proposals::ProposalMetadataCell, type: :cell do
  controller Decidim::Proposals::ProposalsController

  subject { my_cell.send(:items_for_map) }

  let(:my_cell) { cell("decidim/proposals/proposal_metadata", proposal) }
  let(:proposal_component) { create(:component, manifest_name: :proposals) }
  let(:meetings_component) { create(:component, manifest_name: :meetings, participatory_space: proposal_component.participatory_space) }

  context "when the proposal has a visible meeting as author" do
    let(:meeting) { create(:meeting, component: meetings_component) }
    let(:proposal) { create(:proposal, component: proposal_component, users: [meeting]) }

    it "renders the meeting title as the author" do
      expect(subject.first[:text]).to eq(translated_attribute(meeting.title))
    end
  end

  context "when the proposal has a private meeting as author" do
    let(:meeting) { create(:meeting, component: meetings_component, private_meeting: true, transparent: false) }
    let(:proposal) { create(:proposal, component: proposal_component, users: [meeting]) }

    it "does not render the private meeting title" do
      expect(subject.first[:text]).to be_blank
    end
  end
end

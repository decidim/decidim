# frozen_string_literal: true

require "spec_helper"

describe Decidim::Proposals::ProposalMetadataCell, type: :cell do
  controller Decidim::Proposals::ProposalsController

  subject { my_cell.send(:items_for_map) }

  let(:my_cell) { cell("decidim/proposals/proposal_metadata", proposal) }
  let(:organization) { create(:organization, skip_injection: true) }
  let(:participatory_space) { create(:participatory_process, organization:, skip_injection: true) }
  let(:proposal_component) { create(:component, manifest_name: :proposals, participatory_space:, skip_injection: true) }
  let(:meetings_component) { create(:component, manifest_name: :meetings, participatory_space:, skip_injection: true) }
  let(:meeting) { create(:meeting, :published, component: meetings_component, skip_injection: true) }
  let(:proposal) { create(:proposal, component: proposal_component, users: [meeting], skip_injection: true) }

  context "when the proposal has a visible meeting as author" do
    it "renders the meeting title as the author" do
      expect(subject.first[:text]).to eq(translated_attribute(meeting.title))
    end
  end

  context "when the proposal has a confidential meeting as author" do
    let(:meeting) { create(:meeting, component: meetings_component, private_meeting: true, transparent: false, skip_injection: true) }

    it "does not render the private meeting title" do
      expect(subject.first[:text]).to be_blank
    end
  end

  context "when the meeting is in a private participatory space" do
    let(:participatory_space) { create(:assembly, :restricted, organization:, skip_injection: true) }

    it "renders the meeting title, as only the users able to access the space see the proposal" do
      expect(subject.first[:text]).to eq(translated_attribute(meeting.title))
    end
  end

  context "when the meeting is in an unpublished component" do
    let(:meetings_component) { create(:component, manifest_name: :meetings, participatory_space:, skip_injection: true, published_at: nil) }

    it "does not render the meeting title, as the component is not published" do
      expect(subject.first[:text]).to be_blank
    end
  end

  context "when the meeting has never been published" do
    let(:meeting) { create(:meeting, component: meetings_component, skip_injection: true) }

    it "does not render the meeting title, as the meeting itself is not published" do
      expect(subject.first[:text]).to be_blank
    end
  end

  describe "the rendered metadata" do
    subject { my_cell.call }

    context "when the meeting is in a private participatory space" do
      let(:participatory_space) { create(:assembly, :restricted, organization:, skip_injection: true) }

      it "renders the author for the users able to access the space" do
        expect(subject).to have_css("[data-author]")
        expect(subject).to have_text(translated_attribute(meeting.title))
      end
    end

    context "when the meeting is confidential" do
      let(:meeting) { create(:meeting, component: meetings_component, private_meeting: true, transparent: false, skip_injection: true) }

      it "does not render the meeting title" do
        expect(subject).to have_no_text(translated_attribute(meeting.title))
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim::Proposals
  describe ProposalMetadataCell, type: :cell do
    controller Decidim::Proposals::ProposalsController

    let(:component) { create(:proposal_component, :with_geocoding_enabled) }
    let(:proposal) { create(:proposal, :accepted, :official_meeting, :published, component:, latitude: 41.387, longitude: 2.168) }

    describe "items for the map" do
      subject { items.pluck("text") }

      let(:items) { JSON.parse(marker[:items]) }
      let(:marker) { cell("decidim/map", [proposal], metadata_card: "decidim/proposals/proposal_metadata").geocoded_data.first }
      let(:meeting_title) { translated(proposal.authors.first.title) }

      it "includes the title of the meeting that authors the proposal" do
        expect(subject).to include(meeting_title)
      end

      context "when the author is a participant" do
        let(:author) { create(:user, :confirmed, organization: component.organization) }
        let(:proposal) { create(:proposal, :published, component:, users: [author], latitude: 41.387, longitude: 2.168) }

        context "and the name contains special characters" do
          before { author.update_column(:name, "Tom & Jerry") } # rubocop:disable Rails/SkipsModelValidations

          it "includes the name as plain text" do
            expect(subject).to include("Tom & Jerry")
          end
        end

        context "and the name contains a malicious script" do
          let(:author) { create(:user, :malicious, :confirmed, organization: component.organization) }

          it "strips the script tag" do
            expect(subject).to include("user_#{author.id}\nalert('name')")
            expect(subject.join).not_to include("<script>")
          end
        end
      end

      it "includes the status as a label" do
        expect(items).to include(
          "text" => "Accepted",
          "icon" => nil,
          "label" => { "class" => "label", "style" => proposal.proposal_status.css_style }
        )
      end

      it "includes the comments and the likes counters" do
        expect(subject).to include(0).twice
      end
    end
  end
end

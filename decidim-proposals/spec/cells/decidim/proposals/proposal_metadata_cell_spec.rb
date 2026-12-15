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
        let(:proposal) { create(:proposal, :published, component:, latitude: 41.387, longitude: 2.168) }

        let(:name) { "Tom & Jerry" }

        before { proposal.identities.first.update_column(:name, name) } # rubocop:disable Rails/SkipsModelValidations

        it "includes the name as plain text" do
          expect(subject).to include("Tom & Jerry")
        end

        context "and the name contains an HTML injection" do
          let(:name) { "Jane <script>alert('XSS')</script><img src=x onerror=alert('XSS')>" }

          it "removes the code from the name" do
            expect(subject).to include(a_string_starting_with("Jane"))
            expect(subject.join).not_to include("<script")
            expect(subject.join).not_to include("onerror")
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

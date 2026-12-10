# frozen_string_literal: true

require "spec_helper"

module Decidim::Proposals
  describe ProposalMetadataCell, type: :cell do
    controller Decidim::Proposals::ProposalsController

    let(:component) { create(:proposal_component, :with_geocoding_enabled) }
    let(:proposal) { create(:proposal, :accepted, :official_meeting, :published, component:, latitude: 41.387, longitude: 2.168) }

    describe "items for the map" do
      subject { JSON.parse(marker[:items]).pluck("text") }

      let(:marker) { cell("decidim/map", [proposal], metadata_card: "decidim/proposals/proposal_metadata").geocoded_data.first }
      let(:meeting_title) { translated(proposal.authors.first.title) }

      it "strips the tags from the title of the meeting that authors the proposal" do
        expect(meeting_title).to include("<script>")
        expect(subject).to include(decidim_sanitize(meeting_title, strip_tags: true))
        expect(subject.join).not_to include("script")
      end

      context "when the author is a participant" do
        let(:proposal) { create(:proposal, :published, component:, latitude: 41.387, longitude: 2.168) }

        before { proposal.identities.first.update_column(:name, "Tom & Jerry") } # rubocop:disable Rails/SkipsModelValidations

        it "does not escape the name twice" do
          expect(subject).to include("Tom &amp; Jerry")
        end
      end

      it "keeps the status as a label" do
        expect(subject).to include(a_string_matching(%r{\A<span class="label".*>Accepted</span>\z}))
      end

      it "includes the comments and the likes counters" do
        expect(subject).to include("0").twice
      end
    end
  end
end

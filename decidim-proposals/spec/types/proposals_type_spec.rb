# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Proposals
    describe ProposalsType, type: :graphql do
      include_context "with a graphql class type"

      let(:model) { create(:proposal_component) }

      before do
        # The permission check reads the polymorphic moderation of every proposal in the collection,
        # and the field resolution reads its taxonomies; neither can be eager loaded for the whole set.
        ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :moderation
        ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :taxonomies
      end

      it_behaves_like "a component query type"

      describe "proposals" do
        let!(:draft_proposals) { create_list(:proposal, 2, :draft, component: model) }
        let!(:published_proposals) { create_list(:proposal, 2, component: model) }
        let!(:other_proposals) { create_list(:proposal, 2) }

        let(:query) { "{ proposals { edges { node { id } } } }" }

        it "returns the published proposals" do
          ids = response["proposals"]["edges"].map { |edge| edge["node"]["id"] }
          # We expect the default order to be ascending by ID, so the array
          # needs to match exactly the ordered IDs array.
          expect(ids).to eq(published_proposals.map(&:id).sort.map(&:to_s))
          expect(ids).not_to include(*draft_proposals.map(&:id).map(&:to_s))
          expect(ids).not_to include(*other_proposals.map(&:id).map(&:to_s))
        end

        context "when querying proposals with taxonomies" do
          let(:root_taxonomy) { create(:taxonomy, organization: model.organization) }
          let(:taxonomy) { create(:taxonomy, parent: root_taxonomy, organization: model.organization) }
          let!(:proposal_with_taxonomy) { create(:proposal, component: model, taxonomies: [taxonomy]) }
          let(:all_proposals) { published_proposals + [proposal_with_taxonomy] }

          let(:query) { "{ proposals { edges { node { id, taxonomies { id } } } } }" }

          it "return proposals with and without taxonomies" do
            ids = response["proposals"]["edges"].map { |edge| edge["node"]["id"] }
            expect(ids.count).to eq(3)
            expect(ids).to eq(all_proposals.map(&:id).sort.map(&:to_s))
          end
        end
      end

      describe "proposal" do
        let(:query) { "query Proposal($id: ID!){ proposal(id: $id) { id } }" }
        let(:variables) { { id: proposal.id.to_s } }

        context "when the proposal belongs to the component" do
          let!(:proposal) { create(:proposal, component: model) }

          it "finds the proposal" do
            expect(response["proposal"]["id"]).to eq(proposal.id.to_s)
          end
        end

        context "when the proposal does not belong to the component" do
          let!(:proposal) { create(:proposal, component: create(:proposal_component)) }

          it "raises error" do
            expect { response }.to raise_error(Decidim::Api::Errors::NotFoundError, "Proposal not found")
          end
        end

        context "when the proposal is not published" do
          let!(:proposal) { create(:proposal, :draft, component: model) }

          it "raises error" do
            expect { response }.to raise_error(Decidim::Api::Errors::NotFoundError, "Proposal not found")
          end
        end
      end
    end
  end
end

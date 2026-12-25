# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Meetings
    describe MeetingsType, type: :graphql do
      include_context "with a graphql class type"

      let(:model) { create(:meeting_component) }

      it_behaves_like "a component query type"

      describe "meetings" do
        before do
          # The permission check reads the polymorphic moderation of every meeting in the collection,
          # and the field resolution reads its taxonomies; neither can be eager loaded for the whole
          # set.
          ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Meetings::Meeting", :association => :moderation
          ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Meetings::Meeting", :association => :taxonomies
        end

        let!(:meetings) { create_list(:meeting, 2, :published, component: model) }
        let!(:other_meetings) { create_list(:meeting, 2, :published) }
        let!(:unpublshed_meetings) { create_list(:meeting, 2) }

        let(:query) { "{ meetings { edges { node { id } } } }" }

        it "returns the published meetings" do
          ids = response["meetings"]["edges"].map { |edge| edge["node"]["id"] }
          expect(ids).to include(*meetings.map(&:id).map(&:to_s))
          expect(ids).not_to include(*other_meetings.map(&:id).map(&:to_s))
          expect(ids).not_to include(*unpublshed_meetings.map(&:id).map(&:to_s))
        end

        context "when private" do
          before do
            meetings.first.update(private_meeting: true, transparent: false)
          end

          it "returns the public meetings" do
            ids = response["meetings"]["edges"].map { |edge| edge["node"]["id"] }
            expect(ids).not_to include(meetings.first.id.to_s)
            expect(ids).to include(meetings.second.id.to_s)
          end
        end

        context "when querying meetings with taxonomies" do
          let(:root_taxonomy) { create(:taxonomy, organization: model.organization) }
          let(:taxonomy) { create(:taxonomy, parent: root_taxonomy, organization: model.organization) }
          let!(:meetings_with_taxonomy) { create(:meeting, :published, component: model, taxonomies: [taxonomy]) }
          let(:all_meetings) { meetings + [meetings_with_taxonomy] }

          let(:query) { "{ meetings { edges { node { id, taxonomies { id } } } } }" }

          it "return meetings with and without taxonomies" do
            ids = response["meetings"]["edges"].map { |edge| edge["node"]["id"] }
            expect(ids.count).to eq(3)
            expect(ids).to eq(all_meetings.map(&:id).sort.map(&:to_s))
          end
        end
      end

      describe "meeting" do
        let(:query) { "query Meeting($id: ID!){ meeting(id: $id) { id } }" }
        let(:variables) { { id: meeting.id.to_s } }

        context "when the meeting belongs to the component" do
          let!(:meeting) { create(:meeting, :published, component: model) }

          it "finds the meeting" do
            expect(response["meeting"]["id"]).to eq(meeting.id.to_s)
          end
        end

        context "when the meeting does not belong to the component" do
          let!(:meeting) { create(:meeting, :published, component: create(:meeting_component)) }

          it "raises error" do
            expect { response }.to raise_error(Decidim::Api::Errors::NotFoundError, "Meeting not found")
          end
        end

        context "when private" do
          let!(:meeting) { create(:meeting, :published, component: model, private_meeting: true, transparent: false) }

          it "raises error" do
            expect { response }.to raise_error(Decidim::Api::Errors::NotFoundError, "Meeting not found")
          end
        end
      end
    end
  end
end

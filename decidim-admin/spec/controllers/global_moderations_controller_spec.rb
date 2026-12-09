# frozen_string_literal: true

require "spec_helper"
require "decidim/meetings/test/factories"

module Decidim
  module Admin
    describe GlobalModerationsController do
      routes { Decidim::Admin::Engine.routes }

      let(:reportable) { create(:dummy_resource) }
      let(:moderation) { create(:moderation, reportable:, report_count: 1, hidden_at: Time.current) }
      let!(:report) { create(:report, moderation:) }
      let(:current_user) { create(:user, :admin, :confirmed, organization: reportable.participatory_space.organization) }

      before do
        request.env["decidim.current_organization"] = reportable.participatory_space.organization
      end

      describe "index" do
        before do
          sign_in current_user, scope: :user
        end

        it "preloads the reportable and the reports used by the list" do
          get :index, params: { hidden: true }

          loaded_moderations = controller.helpers.moderations.to_a
          expect(loaded_moderations).to include(moderation)
          loaded_moderations.each do |loaded_moderation|
            expect(loaded_moderation.association(:reportable)).to be_loaded
            expect(loaded_moderation.association(:reports)).to be_loaded
            expect(loaded_moderation.reportable.association(:moderation)).to be_loaded
          end
        end

        context "when the reportable is a comment" do
          let!(:comment) { create(:comment, commentable: reportable, author: current_user) }
          let!(:comment_moderation) { create(:moderation, reportable: comment, report_count: 1, hidden_at: Time.current) }

          it "preloads the root_commentable and the moderations used to link to the reported comment" do
            get :index, params: { hidden: true }

            loaded_comment = controller.helpers.moderations.map(&:reportable).find do |reportable|
              reportable.is_a?(Decidim::Comments::Comment)
            end

            expect(loaded_comment).to eq(comment)
            expect(loaded_comment.association(:moderation)).to be_loaded
            expect(loaded_comment.association(:commentable)).to be_loaded
            expect(loaded_comment.association(:root_commentable)).to be_loaded
            expect(loaded_comment.root_commentable.association(:moderation)).to be_loaded
          end

          context "when the comment is not hidden" do
            let!(:comment_moderation) { create(:moderation, reportable: comment, report_count: 1) }

            it "does not preload the parent comment, which the view only renders for hidden moderations" do
              get :index

              loaded_comment = controller.helpers.moderations.map(&:reportable).find do |reportable|
                reportable.is_a?(Decidim::Comments::Comment)
              end

              expect(loaded_comment).to eq(comment)
              expect(loaded_comment.association(:commentable)).not_to be_loaded
            end
          end
        end

        context "when the reportable is a trashed meeting" do
          let(:component) { create(:meeting_component, participatory_space: reportable.participatory_space) }
          let!(:meeting) { create(:meeting, component:) }
          let!(:meeting_moderation) { create(:moderation, reportable: meeting, report_count: 1, hidden_at: Time.current) }

          before do
            create(:report, moderation: meeting_moderation)
            meeting.destroy
          end

          it "preloads the reports only for the rows the view renders, not for the discarded trashed rows" do
            get :index, params: { hidden: true }

            loaded_moderations = controller.helpers.moderations.to_a
            loaded_meeting_moderation = loaded_moderations.find { |loaded_moderation| loaded_moderation.id == meeting_moderation.id }

            expect(loaded_meeting_moderation).to eq(meeting_moderation)
            expect(loaded_meeting_moderation.association(:reportable)).to be_loaded
            expect(loaded_meeting_moderation.reportable).to be_nil
            expect(loaded_meeting_moderation.association(:reports)).not_to be_loaded
            expect(loaded_moderations.find { |loaded_moderation| loaded_moderation.id == moderation.id }.association(:reports)).to be_loaded
          end
        end
      end

      describe "unhide" do
        context "when the user is signed im" do
          before do
            sign_in current_user, scope: :user
          end

          context "when the request is ok" do
            it "redirects hidden moderations path with notice" do
              put :unhide, xhr: true, params: { id: moderation.id }
              expect(flash[:notice]).to be_present
              expect(response).to redirect_to(moderations_path(hidden: true))
            end
          end

          context "when the request is invalid" do
            let(:moderation) { create(:moderation, reportable:, report_count: 1, hidden_at: nil) }

            it "redirects hidden moderations path with alert" do
              put :unhide, xhr: true, params: { id: moderation.id }
              expect(flash[:alert]).to be_present
              expect(response).to redirect_to(moderations_path(hidden: true))
            end
          end

          context "when the resource parent is hidden" do
            let(:comment) { create(:comment, commentable: reportable, author: current_user) }
            let(:comment_moderation) { create(:moderation, reportable: comment, report_count: 1, hidden_at: Time.current) }

            it "redirects hidden moderations path with alert" do
              put :unhide, xhr: true, params: { id: comment_moderation.id }
              expect(flash[:alert]).to be_present
              expect(response).to redirect_to(moderations_path(hidden: true))
            end
          end
        end
      end
    end
  end
end

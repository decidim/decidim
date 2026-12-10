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

      render_views

      before do
        request.env["decidim.current_organization"] = reportable.participatory_space.organization
      end

      describe "index" do
        before do
          sign_in current_user, scope: :user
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

        context "when the reportable is a meeting" do
          let(:component) { create(:meeting_component, participatory_space: reportable.participatory_space) }
          let!(:meeting) { create(:meeting, component:) }
          let!(:meeting_moderation) { create(:moderation, reportable: meeting, report_count: 1, hidden_at: Time.current) }

          before do
            create(:report, moderation: meeting_moderation)
          end

          it "preloads the reports only for the rows the view renders, not for the discarded trashed rows" do
            get :index, params: { hidden: true }

            loaded_moderations = controller.helpers.moderations.to_a
            loaded_meeting_moderation = loaded_moderations.find { |loaded_moderation| loaded_moderation.id == meeting_moderation.id }

            expect(loaded_meeting_moderation).to eq(meeting_moderation)
            expect(loaded_meeting_moderation.association(:reportable)).to be_loaded
            expect(loaded_meeting_moderation.association(:reports)).to be_loaded
            expect(loaded_moderations.find { |loaded_moderation| loaded_moderation.id == moderation.id }.association(:reports)).to be_loaded
          end
        end
      end
    end
  end
end

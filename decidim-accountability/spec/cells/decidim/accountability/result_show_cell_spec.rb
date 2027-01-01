# frozen_string_literal: true

require "spec_helper"

module Decidim::Accountability
  describe ResultShowCell, type: :cell do
    controller Decidim::Accountability::ResultsController

    let!(:result) { create(:result) }
    let(:user) { create(:user, organization: result.participatory_space.organization) }
    let(:meeting_component) do
      create(:component, manifest_name: :meetings, participatory_space: result.component.participatory_space)
    end
    let(:meeting) { create(:meeting, component: meeting_component, published_at:) }
    let(:published_at) { nil }

    before do
      allow(controller).to receive(:current_user).and_return(user)
      meeting.link_resources([result], "meetings_through_proposals")
    end

    describe "#tab_panel_items" do
      let(:result_show_cell) { cell("decidim/accountability/result_show", result, context: { view_context: controller.view_context }) }
      let(:history_tab) { result_show_cell.tab_panel_items.find { |item| item[:id] == "included_history" } }

      it "disables the history tab when the only linked meeting is unpublished" do
        expect(history_tab[:enabled]).to be(false)
      end

      context "when the user is an admin" do
        let(:user) { create(:user, :admin, organization: result.participatory_space.organization) }

        it "disables the history tab" do
          expect(history_tab[:enabled]).to be(false)
        end
      end

      context "when the linked meeting is published" do
        let(:published_at) { 1.day.ago }

        it "enables the history tab" do
          expect(history_tab[:enabled]).to be(true)
        end

        context "when the user is an admin" do
          let(:user) { create(:user, :admin, organization: result.participatory_space.organization) }

          it "enables the history tab" do
            expect(history_tab[:enabled]).to be(true)
          end
        end
      end

      context "when the only linked meeting is private and published" do
        let(:meeting) { create(:meeting, component: meeting_component, private_meeting: true, transparent: false, published_at: 1.day.ago) }

        it "disables the history tab" do
          expect(history_tab[:enabled]).to be(false)
        end

        context "when the user is not logged in" do
          let(:user) { nil }

          it "disables the history tab" do
            expect(history_tab[:enabled]).to be(false)
          end
        end

        context "when the user is an admin" do
          let(:user) { create(:user, :admin, organization: result.participatory_space.organization) }

          it "enables the history tab" do
            expect(history_tab[:enabled]).to be(true)
          end
        end
      end
    end
  end
end

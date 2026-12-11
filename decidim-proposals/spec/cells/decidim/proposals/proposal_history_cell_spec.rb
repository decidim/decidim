# frozen_string_literal: true

require "spec_helper"

module Decidim::Proposals
  describe ProposalHistoryCell, type: :cell do
    controller Decidim::Proposals::ProposalsController
    let!(:proposal) { create(:proposal) }
    let(:participatory_space) { proposal.participatory_space }
    let(:component) { create(:proposal_component) }
    let(:organization) { proposal.organization }
    let(:user) { create(:user, organization: proposal.participatory_space.organization) }

    before do
      allow(controller).to receive(:current_user).and_return(user)
    end

    context "when the proposal has linked resources" do
      context "when proposal has been linked in a budget" do
        let(:budget_component) do
          create(:component, manifest_name: :budgets, participatory_space: proposal.component.participatory_space)
        end
        let(:project) { create(:project, component: budget_component) }

        before do
          project.link_resources([proposal], "included_proposals")
        end

        it "shows related projects" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          expect(html).to have_text("It was added to this budget:")
        end
      end

      context "when a proposal has been linked in a result" do
        let(:accountability_component) do
          create(:component, manifest_name: :accountability, participatory_space: proposal.component.participatory_space)
        end
        let(:result) { create(:result, component: accountability_component) }

        before do
          result.link_resources([proposal], "included_proposals")
        end

        it "shows related resources" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          expect(html).to have_text("It was added to this result:")
        end
      end

      context "when a proposal has been linked in a meeting" do
        let(:meeting_component) do
          create(:component, manifest_name: :meetings, participatory_space: proposal.component.participatory_space)
        end
        let(:meeting) do
          create(:meeting, component: meeting_component, created_at: 2.days.ago.beginning_of_minute, published_at: 1.day.ago.beginning_of_minute)
        end

        before do
          meeting.link_resources([proposal], "proposals_from_meeting")
        end

        it "shows related meetings" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          expect(html).to have_text("It was discussed in this meeting:")
        end

        it "shows the meeting date in the meeting item, as the proposal creation item can have a similar date" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          meeting_item = html.all("li.resource_history__item").detect { |item| item.text.include?("It was discussed in this meeting") }

          expect(meeting_item).to have_css("span.resource_history__item_date", text: meeting.published_at.strftime("%d/%m/%Y %H:%M"))
        end
      end

      context "when a proposal has been linked in an unpublished meeting" do
        let(:meeting_component) do
          create(:component, manifest_name: :meetings, participatory_space: proposal.component.participatory_space)
        end
        let(:meeting) { create(:meeting, component: meeting_component) }

        before do
          meeting.link_resources([proposal], "proposals_from_meeting")
        end

        it "does not show the meeting, as the viewer cannot read an unpublished record" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          expect(html).to have_no_text("It was discussed in this meeting:")
        end
      end

      context "when a proposal has been linked in a confidential meeting" do
        let(:meeting_component) do
          create(:component, manifest_name: :meetings, participatory_space: proposal.component.participatory_space)
        end
        let(:meeting) { create(:meeting, :published, component: meeting_component, private_meeting: true, transparent: false) }

        before do
          meeting.link_resources([proposal], "proposals_from_meeting")
        end

        it "does not show the meeting, as the viewer cannot read a confidential record" do
          html = cell("decidim/proposals/proposal_history", proposal).call
          expect(html).to have_no_text("It was discussed in this meeting:")
        end
      end
    end
  end
end

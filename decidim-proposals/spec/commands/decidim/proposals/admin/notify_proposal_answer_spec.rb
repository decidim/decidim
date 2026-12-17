# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Proposals
    module Admin
      describe NotifyProposalAnswer do
        subject { command.call }

        let(:command) { described_class.new(proposal, initial_status) }
        let!(:proposal) { create(:proposal, :accepted) }
        let(:initial_status) { "not_answered" }
        let(:current_user) { create(:user, :admin) }
        let(:follow) { create(:follow, followable: proposal, user: follower) }
        let(:follower) { create(:user, organization: proposal.organization) }

        before do
          follow

          # give proposal author initial points to avoid unwanted events during tests
          Decidim::Gamification.increment_score(proposal.creator_author, :accepted_proposals)

          allow(Decidim::EventsManager).to receive(:publish)
        end

        it "broadcasts ok" do
          expect { subject }.to broadcast(:ok)
        end

        it "notifies the proposal followers" do
          expect(Decidim::EventsManager)
            .to receive(:publish)
            .with(
              event: "decidim.events.proposals.proposal_status_changed",
              event_class: Decidim::Proposals::ProposalStatusChangedEvent,
              resource: proposal,
              followers: contain_exactly(follower)
            )

          subject
        end

        it "sends a notification to the proposal authors" do
          expect(Decidim::EventsManager)
            .to receive(:publish)
            .with(
              hash_including(
                event: "decidim.events.proposals.proposal_status_changed_for_authors",
                event_class: Decidim::Proposals::ProposalStatusChangedEvent,
                resource: proposal,
                affected_users: proposal.authors,
                extra: { force_email: true }
              )
            )

          subject
        end

        it "increments the accepted proposals counter" do
          expect { subject }.to change { Gamification.status_for(proposal.creator_author, :accepted_proposals).score }.by(1)
        end

        context "when the proposal is rejected after being accepted" do
          let(:proposal) { create(:proposal, :rejected) }
          let(:initial_status) { "accepted" }

          it "broadcasts ok" do
            expect { subject }.to broadcast(:ok)
          end

          it "notifies the proposal followers" do
            expect(Decidim::EventsManager)
              .to receive(:publish)
              .with(
                event: "decidim.events.proposals.proposal_status_changed",
                event_class: Decidim::Proposals::ProposalStatusChangedEvent,
                resource: proposal,
                followers: contain_exactly(follower)
              )

            subject
          end

          context "when the creator_author needs to be notified" do
            it "notifies the proposal creator_author" do
              expect(Decidim::EventsManager)
                .to receive(:publish)
                .with(
                  hash_including(
                    event: "decidim.events.proposals.proposal_status_changed_for_authors",
                    event_class: Decidim::Proposals::ProposalStatusChangedEvent,
                    resource: proposal,
                    affected_users: match_array(proposal.authors),
                    extra: { force_email: true }
                  )
                )

              subject
            end
          end

          it "decrements the accepted proposals counter" do
            expect { subject }.to change { Gamification.status_for(proposal.coauthorships.first.author, :accepted_proposals).score }.by(-1)
          end
        end

        context "when the proposal is not answered after being accepted" do
          let(:proposal) { create(:proposal, answered_at: Time.current, status_published_at: Time.current) }
          let(:initial_status) { "accepted" }

          it "broadcasts ok" do
            expect { subject }.to broadcast(:ok)
          end

          it "does not notify the proposal followers" do
            expect(Decidim::EventsManager)
              .not_to receive(:publish)

            subject
          end

          it "decrements the accepted proposals counter" do
            expect { subject }.to change { Gamification.status_for(proposal.coauthorships.first.author, :accepted_proposals).score }.by(-1)
          end
        end

        context "when the proposal published status has not changed" do
          let(:initial_status) { "accepted" }

          it "broadcasts ok" do
            expect { command.call }.to broadcast(:ok)
          end

          it "does not notify the proposal followers" do
            expect(Decidim::EventsManager)
              .not_to receive(:publish)

            subject
          end

          it "does not modify the accepted proposals counter" do
            expect { subject }.not_to(change { Gamification.status_for(current_user, :accepted_proposals).score })
          end
        end

        context "when the proposal is nil" do
          let(:command) { described_class.new(nil, initial_status) }

          it "broadcasts invalid" do
            expect { subject }.to broadcast(:invalid)
          end
        end

        context "when followers notifications are explicitly disabled" do
          let(:command) { described_class.new(proposal, initial_state, notify_followers: false) }

          it "does not notify followers but still notifies authors" do
            expect(Decidim::EventsManager)
              .not_to receive(:publish)
              .with(
                hash_including(
                  event: "decidim.events.proposals.proposal_state_changed"
                )
              )

            expect(Decidim::EventsManager)
              .to receive(:publish)
              .with(
                hash_including(
                  event: "decidim.events.proposals.proposal_state_changed_for_authors",
                  affected_users: proposal.authors,
                  extra: { force_email: true }
                )
              )

            subject
          end
        end
      end
    end
  end
end

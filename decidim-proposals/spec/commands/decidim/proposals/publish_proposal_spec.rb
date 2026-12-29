# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Proposals
    describe PublishProposal do
      describe "call" do
        let(:component) { create(:proposal_component) }
        let(:organization) { component.organization }
        let!(:current_user) { create(:user, :confirmed, organization:) }
        let(:follower) { create(:user, :confirmed, organization:) }
        let(:proposal_draft) { create(:proposal, :draft, component:, users: [current_user]) }
        let!(:follow) { create(:follow, followable: current_user, user: follower) }

        it "broadcasts ok" do
          expect { described_class.call(proposal_draft, current_user) }.to broadcast(:ok)
        end

        it "scores on the proposals badge" do
          expect { described_class.call(proposal_draft, current_user) }.to change {
            Decidim::Gamification.status_for(current_user, :proposals).score
          }.by(1)
        end

        context "when the author is a machine account" do
          # Through the API the author of a record can be a `Decidim::Api::ApiUser`, which is a
          # `Decidim::UserBaseEntity` but not a `Decidim::User` and therefore not badge-eligible. The command
          # must keep the proposal: the previous behaviour raised inside the transaction, the proposal was
          # rolled back, and the file sent in the same request stayed in storage as an orphan blob.
          let(:machine_account) { create(:api_user, organization:) }
          let(:proposal_draft) { create(:proposal, :draft, component:, users: [machine_account]) }

          it "keeps the proposal and does not score the machine account" do
            expect { described_class.call(proposal_draft, machine_account) }.to broadcast(:ok)
            expect(proposal_draft.reload.published_at).not_to be_nil
            expect(Decidim::Gamification.status_for(machine_account, :proposals).score).to eq(0)
            expect(Decidim::Gamification::BadgeScore.find_by(user_id: machine_account.id, badge_name: "proposals")).to be_nil
          end
        end

        it "broadcasts invalid when the proposal is from another author" do
          expect { described_class.call(proposal_draft, follower) }.to broadcast(:invalid)
        end

        describe "events" do
          subject do
            described_class.new(proposal_draft, current_user)
          end

          it "notifies the proposal is published" do
            other_follower = create(:user, :confirmed, organization:)
            create(:follow, followable: component.participatory_space, user: follower)
            create(:follow, followable: component.participatory_space, user: other_follower)

            allow(Decidim::EventsManager).to receive(:publish)
              .with(hash_including(event: "decidim.events.gamification.badge_earned"))

            expect(Decidim::EventsManager)
              .to receive(:publish)
              .with(
                event: "decidim.events.proposals.proposal_published",
                event_class: Decidim::Proposals::PublishProposalEvent,
                resource: kind_of(Decidim::Proposals::Proposal),
                followers: [follower]
              )

            expect(Decidim::EventsManager)
              .to receive(:publish)
              .with(
                event: "decidim.events.proposals.proposal_published",
                event_class: Decidim::Proposals::PublishProposalEvent,
                resource: kind_of(Decidim::Proposals::Proposal),
                followers: [other_follower],
                extra: {
                  participatory_space: true
                }
              )

            subject.call
          end
        end
      end
    end
  end
end

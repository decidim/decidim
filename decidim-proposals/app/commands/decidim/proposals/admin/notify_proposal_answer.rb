# frozen_string_literal: true

module Decidim
  module Proposals
    module Admin
      # A command to notify about the change of the published status for a proposal.
      class NotifyProposalAnswer < Decidim::Command
        # Public: Initializes the command.
        #
        # proposal - The proposal to write the answer for.
        # initial_state - The proposal state before the current process.
        # notify_followers - Whether the followers notification should be published.
        def initialize(proposal, initial_state, notify_followers: true)
          @proposal = proposal
          @initial_state = initial_state
          @notify_followers_enabled = notify_followers
        end

        # Executes the command. Broadcasts these events:
        #
        # - :noop when the answer is not published or the status did not changed.
        # - :ok when everything is valid.
        #
        # Returns nothing.
        def call
          return broadcast(:invalid) if proposal.blank?

          if proposal.published_status? && status_changed?
            transaction do
              increment_score
              notify_followers if notify_followers?
              notify_authors
            end
          end

          broadcast(:ok)
        end

        private

        attr_reader :proposal, :initial_state, :notify_followers_enabled

        def notify_followers?
          notify_followers_enabled
        end

        def status_changed?
          initial_status != proposal.status.to_s
        end

        def notify_followers
          return if proposal.status == "not_answered"

          Decidim::EventsManager.publish(
            event: "decidim.events.proposals.proposal_status_changed",
            event_class: Decidim::Proposals::ProposalStatusChangedEvent,
            resource: proposal,
            followers: proposal.followers - proposal.notifiable_identities
          )
        end

        def notify_authors
          return if proposal.status == "not_answered"

          Decidim::EventsManager.publish(
            event: "decidim.events.proposals.proposal_status_changed_for_authors",
            event_class: Decidim::Proposals::ProposalStatusChangedEvent,
            resource: proposal,
            affected_users: proposal.authors,
            extra: { force_email: true }
          )
        end

        def increment_score
          if proposal.accepted?
            proposal.coauthorships.find_each do |coauthorship|
              Decidim::Gamification.increment_score(coauthorship.author, :accepted_proposals)
            end
          elsif initial_status == "accepted"
            proposal.coauthorships.find_each do |coauthorship|
              Decidim::Gamification.decrement_score(coauthorship.author, :accepted_proposals)
            end
          end
        end
      end
    end
  end
end

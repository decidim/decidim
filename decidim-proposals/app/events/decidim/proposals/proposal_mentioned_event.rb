# frozen_string_literal: true

module Decidim
  module Proposals
    class ProposalMentionedEvent < Decidim::Events::SimpleEvent
      include Decidim::ApplicationHelper

      i18n_attributes :mentioned_proposal_title

      def safe_resource_translated_text
        resource_text
      end

      def email_subject
        I18n.t("email_subject", **i18n_options, mentioned_proposal_title: mentioned_proposal_title(html_escape: false)).html_safe
      end

      def perform_translation?
        false
      end

      private

      def mentioned_proposal_title(html_escape: true)
        present(mentioned_proposal).title(html_escape:)
      end

      def mentioned_proposal
        @mentioned_proposal ||= Decidim::Proposals::Proposal.find(extra[:mentioned_proposal_id])
      end
    end
  end
end

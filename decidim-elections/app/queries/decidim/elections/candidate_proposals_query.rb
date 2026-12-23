# frozen_string_literal: true

module Decidim
  module Elections
    class CandidateProposalsQuery < Decidim::Query
      attr_reader :organization

      def initialize(organization)
        @organization = organization
      end

      def call
        proposal_class = "Decidim::Proposals::Proposal".safe_constantize
        return [] unless organization && proposal_class

        proposal_class.all.select do |proposal|
          component = proposal.component
          participatory_space = component&.participatory_space

          proposal.published_at.present? &&
            !proposal.withdrawn_at.present? &&
            candidate_proposal_label(proposal).present? &&
            component&.manifest_name == "proposals" &&
            participatory_space&.organization == organization
        end.sort_by { |proposal| proposal.created_at || Time.at(0) }.reverse
      end

      def candidate_proposal_label(proposal)
        title = proposal&.title
        return "" unless title

        case title
        when String
          title.strip
        when Hash
          title[I18n.locale.to_s].presence ||
            title.values.find { |value| value.present? }.to_s.strip
        else
          ""
        end
      end
    end
  end
end

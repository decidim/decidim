# frozen_string_literal: true

module Decidim
  module Elections
    module Admin
      class ResponseOptionForm < Decidim::Form
        include TranslatableAttributes

        attribute :deleted, Boolean, default: false
        attribute :proposal_id, Integer

        translatable_attribute :body, String

        validates :body, translatable_presence: true, unless: :deleted
        validate :proposal_belongs_to_current_organization

        def map_model(model)
          super
          self.proposal_id = model.candidate_proposal&.id
        end

        def proposal
          return if proposal_id.blank?

          proposal_class = "Decidim::Proposals::Proposal".safe_constantize
          proposal_class&.find_by(id: proposal_id)
        end

        def candidate_proposals
          organization = context.respond_to?(:[]) ? context[:current_organization] : nil
          CandidateProposalsQuery.new(organization).call
        end

        def candidate_proposal_label(proposal)
          organization = context.respond_to?(:[]) ? context[:current_organization] : nil
          CandidateProposalsQuery
            .new(organization)
            .candidate_proposal_label(proposal)
        end

        def proposal_belongs_to_current_organization
          return if proposal_id.blank?

          if proposal.blank?
            errors.add(:proposal_id, :invalid)
          elsif proposal.component&.organization != context[:current_organization]
            errors.add(:proposal_id, :invalid)
          end
        end

        def to_param
          return id if id.present?

          "questionnaire-question-response-option-id"
        end
      end
    end
  end
end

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
          proposal_class = "Decidim::Proposals::Proposal".safe_constantize
          return [] unless proposal_class

          components = Decidim::Component
                       .where(manifest_name: "proposals")
                       .select { |component| component.organization == context[:current_organization] }

          proposal_class
            .where(component: components)
            .published
            .not_withdrawn
            .order(created_at: :desc)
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

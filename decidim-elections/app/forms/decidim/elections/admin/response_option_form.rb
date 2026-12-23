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

          organization = context[:current_organization]
          return [] unless organization

          proposal_class.all.select do |proposal|
            component = proposal.component
            participatory_space = component&.participatory_space
            proposal.published_at.present? &&
              !proposal.withdrawn_at.present? &&
              candidate_proposal_label(proposal).present? &&
              component&.manifest_name == "proposals" &&
              participatory_space&.organization == organization
          end.sort_by { |proposal| proposal.created_at }.reverse
        end

        def candidate_proposal_label(proposal)
          title = proposal&.title
          return "" unless title.respond_to?(:values)

          title[I18n.locale.to_s].presence ||
            title.values.find(&:present?).presence ||
            ""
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

# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class RolloutForm < Decidim::Form
      attribute :body, Decidim::Attributes::RichText
      attribute :draft, Boolean, default: true
      attribute :accepted, Array[Integer], default: []
      attribute :pending, Array[Integer], default: []

      validates :body, presence: true
      validate :accepted_suggestions_are_applicable

      def document
        @document ||= context[:document]
      end

      def accepted_suggestions
        @accepted_suggestions ||= document.suggestions.where(id: accepted).includes(:document_version)
      end

      def pending_suggestions
        @pending_suggestions ||= document.suggestions.where(id: pending)
      end

      private

      def accepted_suggestions_are_applicable
        return if accepted_suggestions.all? { |suggestion| suggestion.presenter.safe_json[:applicable] }

        errors.add(:base, I18n.t("non_applicable", scope: "decidim.collaborative_texts.document.rollout"))
      end
    end
  end
end

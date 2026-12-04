# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class SuggestionForm < Decidim::Form
      include JsonbAttributes

      mimic :document

      jsonb_attribute :changeset, [
        [:original, Array[String]],
        [:replace, Array[String]],
        [:firstNode, Integer],
        [:lastNode, Integer],
        [:comment_only, Boolean]
      ]
      attribute :status, String, default: "pending"
      attribute :document_id, Integer

      validate :changes_exists
      validate :single_suggestion_per_section

      alias author current_user

      def document
        @document ||= ::Decidim::CollaborativeTexts::Document.find(document_id)
      end

      def document_version
        @document_version ||= document.current_version
      end

      private

      def changes_exists
        errors.add(:base, I18n.t("errors.blank_changeset", scope: "decidim.collaborative_texts.suggestions")) if changeset.blank?
        if changeset["firstNode"].to_i.zero? || changeset["lastNode"].to_i.zero?
          errors.add(:base,
                     I18n.t("errors.invalid_nodes", scope: "decidim.collaborative_texts.suggestions"))
        end
      end

      def single_suggestion_per_section
        return if comment_only

        exists = document_version.suggestions
                                 .suggestions_only
                                 .exists?(["changeset->>'firstNode' = ?", firstNode.to_s])
        errors.add(:base, I18n.t("errors.suggestion_exists", scope: "decidim.collaborative_texts.suggestions")) if exists
      end
    end
  end
end

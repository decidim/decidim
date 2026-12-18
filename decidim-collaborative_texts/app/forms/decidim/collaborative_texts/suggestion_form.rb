# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class SuggestionForm < Decidim::Form
      include JsonbAttributes

      mimic :document

      # Keep the node identifiers as strings because the client sends them as
      # top-level attributes. Casting them to integers would silently accept
      # values such as "1abc" as node 1 before validation.
      jsonb_attribute :changeset, [
        [:original, Array[String]],
        [:replace, Array[String]],
        [:firstNode, String],
        [:lastNode, String],
        [:comment_only, Boolean]
      ]
      attribute :status, String, default: "pending"
      attribute :document_id, Integer
      attribute :render_format, Integer

      validate :changes_exists
      validate :changeset_within_limits
      validate :render_format_current
      validate :single_suggestion_per_section

      alias author current_user

      def document
        @document ||= ::Decidim::CollaborativeTexts::Document.find(document_id)
      end

      def document_version
        @document_version ||= document.current_version
      end

      def duplicate_section_suggestion?
        return false unless changeset.is_a?(Hash)
        return false if comment_only

        document_version.suggestions
                        .suggestions_only
                        .exists?(["changeset->>'firstNode' = ?", firstNode.to_s])
      end

      private

      def changes_exists
        if changeset.blank?
          errors.add(:base, I18n.t("errors.blank_changeset", scope: "decidim.collaborative_texts.suggestions"))
          return
        end

        unless changeset.is_a?(Hash)
          errors.add(:base, I18n.t("errors.invalid_changeset", scope: "decidim.collaborative_texts.suggestions"))
          return
        end

        normalized_changeset = changeset.stringify_keys

        unless valid_changeset_shape?(normalized_changeset)
          errors.add(:base, I18n.t("errors.invalid_changeset", scope: "decidim.collaborative_texts.suggestions"))
          return
        end

        return if valid_node_ids?(normalized_changeset)

        errors.add(:base,
                   I18n.t("errors.invalid_nodes", scope: "decidim.collaborative_texts.suggestions"))
      end

      def valid_changeset_shape?(changeset)
        (changeset.keys - Suggestion::CHANGESET_KEYS).empty? &&
          %w(original replace).all? do |key|
            !changeset.has_key?(key) || string_array?(changeset[key])
          end
      end

      def string_array?(nodes)
        nodes.is_a?(Array) && nodes.all?(String)
      end

      def valid_node_ids?(changeset)
        %w(firstNode lastNode).all? { |key| valid_node_id?(changeset[key]) }
      end

      def valid_node_id?(value)
        case value
        when Integer
          value.between?(1, Suggestion::MAX_NODE_ID)
        when String
          value.length <= Suggestion::MAX_NODE_ID.to_s.length &&
            value.match?(/\A\d+\z/) &&
            value.to_i.between?(1, Suggestion::MAX_NODE_ID)
        else
          false
        end
      end

      def changeset_within_limits
        return unless changeset.is_a?(Hash) && changeset.present?

        normalized_changeset = changeset.stringify_keys

        normalized_changeset.slice("original", "replace").each_value do |nodes|
          nodes = Array(nodes)

          if nodes.size > Suggestion::MAX_CHANGESET_NODES
            errors.add(:base,
                       I18n.t("errors.too_many_nodes", scope: "decidim.collaborative_texts.suggestions"))
          end

          next if nodes.sum { |node| node.to_s.bytesize } <= Suggestion::MAX_CHANGESET_BYTES

          errors.add(:base,
                     I18n.t("errors.changeset_too_large", scope: "decidim.collaborative_texts.suggestions"))
        end
      end

      # The client assigns node identifiers based on the render pipeline of the
      # page it loaded. A page rendered before a format change numbers the
      # nodes differently, so its submissions may point to other paragraphs
      # even when the text still matches. Reject them instead of storing a
      # suggestion that cannot be applied reliably.
      def render_format_current
        return if render_format == RenderedBody::FORMAT

        errors.add(:base, I18n.t("errors.outdated_page", scope: "decidim.collaborative_texts.suggestions"))
      end

      def single_suggestion_per_section
        return unless duplicate_section_suggestion?

        errors.add(:base, I18n.t("errors.suggestion_exists", scope: "decidim.collaborative_texts.suggestions"))
      end
    end
  end
end

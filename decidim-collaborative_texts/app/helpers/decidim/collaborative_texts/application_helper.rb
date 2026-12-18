# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # Custom helpers, scoped to the collaborative texts engine.
    module ApplicationHelper
      include Decidim::CheckBoxesTreeHelper
      include Decidim::SanitizeHelper

      # The first level nodes of the version body covered by the suggestions
      def collaborative_texts_snippet(version, suggestions)
        return "".html_safe if suggestions.empty?

        first = suggestions.map { |suggestion| suggestion.changeset["firstNode"].to_i }.min
        last = suggestions.map { |suggestion| suggestion.changeset["lastNode"].to_i }.max
        html = snippet_nodes(version, first, last).map(&:to_html).join
        return "".html_safe if html.blank?

        html.html_safe
      end

      def snippet_nodes(version, first, last)
        elements = version.rendered_body.first_level_elements
        first_index = elements.index { |element| element[:id] == first }
        last_index = elements.index { |element| element[:id] == last }
        return [] if first_index.nil? || last_index.nil? || first_index > last_index

        elements[first_index..last_index].map { |element| element[:node] }
      end

      def collaborative_texts_suggestion_change(suggestion)
        html = suggestion.changeset["replace"]&.join
        return "".html_safe if html.blank?

        decidim_sanitize(decidim_rich_text(html))
      end

      def component_name
        (defined?(current_component) && translated_attribute(current_component&.name).presence) || t("decidim.components.collaborative_texts.name")
      end

      def document_i18n
        {
          selectionActive: t("decidim.collaborative_texts.document.status.selection_active"),
          rolloutConfirm: t("decidim.collaborative_texts.document.rollout.confirm"),
          consolidateConfirm: t("decidim.collaborative_texts.document.consolidate.confirm"),
          commentsPage: t("decidim.collaborative_texts.suggestions.show.link")
        }
      end

      def filter_sections
        @filter_sections ||= [{
          method: :with_any_state,
          name: "[with_any_state]",
          collection: filter_document_state_values,
          label: t("decidim.collaborative_texts.documents.filters.state"),
          id: "state"
        }]
      end

      def filter_document_state_values
        [
          ["all", t("all", scope: "decidim.collaborative_texts.documents.filters")],
          ["accepting_suggestions", t("accepting_suggestions", scope: "decidim.collaborative_texts.documents.filters.state_values")],
          ["not_accepting_suggestions", t("not_accepting_suggestions", scope: "decidim.collaborative_texts.documents.filters.state_values")]
        ]
      end
    end
  end
end

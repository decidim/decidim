# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    #
    # Decorator for collaborative texts suggestions.
    #
    class SuggestionPresenter < Decidim::ResourcePresenter
      include Decidim::ApplicationHelper

      CHANGESET_KEYS = %w(original replace firstNode lastNode).freeze

      delegate :changeset, :status, :created_at, :author, to: :suggestion
      # A summary to print in the UI
      def summary
        txt = type == :remove ? original : text
        @summary ||= I18n.t("decidim.collaborative_texts.suggestion.#{type}_html", text: txt.truncate(150))
      end

      # A text representation of the changeset. Without HTML.
      def text
        @text ||= ActionView::Base.full_sanitizer.sanitize(sanitized_changeset["replace"]&.join(" ")&.strip).to_s
      end

      def original
        @original ||= ActionView::Base.full_sanitizer.sanitize(sanitized_changeset["original"]&.join(" ")&.strip).to_s
      end

      def suggestion
        __getobj__
      end

      # Render the suggestion title
      #
      # Returns a String.
      def title(html_escape: false, all_locales: false)
        super(suggestion.document.title, html_escape, all_locales)
      end

      def type
        return :remove if text.blank?
        return :add if text.include?(original.to_s)

        :replace
      end

      def safe_json
        {
          id:,
          changeset: sanitized_changeset,
          summary:,
          status:,
          type:,
          applicable: applicable?,
          error:,
          createdAt: created_at
        }
      end

      private

      # Legacy records may exceed the current submission limits. Their
      # changeset is truncated for rendering, so it cannot be applied without
      # losing content. They must be flagged as not applicable instead.
      #
      # A replacement can also be reduced to nothing by the scrubber when it
      # only contains unsupported elements such as media or embedded content.
      # Applying it would delete the selected nodes without inserting any
      # visible content, so it must not be applicable either.
      def applicable?
        return @applicable if defined?(@applicable)

        @applicable = within_limits? && !unsupported_replacement?
      end

      def unsupported_replacement?
        return @unsupported_replacement if defined?(@unsupported_replacement)
        return @unsupported_replacement = false unless within_limits?
        return @unsupported_replacement = false if text.present?

        @unsupported_replacement = replacement_elements.any? { |name| scrubber.tags.exclude?(name) }
      end

      def within_limits?
        return @within_limits if defined?(@within_limits)

        @within_limits = normalized_changeset.slice("original", "replace").all? do |_key, nodes|
          nodes = Array(nodes)

          nodes.length <= Suggestion::MAX_CHANGESET_NODES &&
            nodes.sum { |node| node.to_s.bytesize } <= Suggestion::MAX_CHANGESET_BYTES
        end
      end

      def replacement_elements
        Array(normalized_changeset["replace"]).flat_map do |node|
          Nokogiri::HTML5.fragment(node.to_s).css("*").map(&:name)
        end
      end

      def error
        return if applicable?
        return I18n.t("decidim.collaborative_texts.suggestion.not_applicable") unless unsupported_replacement?

        I18n.t("decidim.collaborative_texts.suggestion.unsupported_content")
      end

      # The changeset contains the HTML nodes as participants submitted them.
      # They are parsed and rendered into the document by the browser, so they
      # need to be sanitized before leaving the server. Legacy records may
      # exceed the submission limits, so the work is capped here as well.
      def sanitized_changeset
        @sanitized_changeset ||= normalized_changeset.slice(*CHANGESET_KEYS).tap do |changeset|
          %w(original replace).each do |key|
            changeset[key] = sanitize_nodes(changeset[key]) if changeset.has_key?(key)
          end
        end
      end

      # Legacy records may contain unknown keys or invalid node identifiers.
      # Only expose the known keys and normalize the node identifiers so they
      # cannot be used to bloat the response.
      def normalized_changeset
        @normalized_changeset ||= if changeset.is_a?(Hash)
                                    changeset.stringify_keys.slice(*CHANGESET_KEYS).tap do |normalized|
                                      %w(firstNode lastNode).each do |key|
                                        normalized[key] = normalize_node_id(normalized[key]) if normalized.has_key?(key)
                                      end
                                    end
                                  else
                                    {}
                                  end
      end

      def normalize_node_id(value)
        node_id =
          case value
          when Integer
            value
          when String
            value.to_i if value.length <= Suggestion::MAX_NODE_ID.to_s.length && value.match?(/\A\d+\z/)
          end

        node_id if node_id&.between?(1, Suggestion::MAX_NODE_ID)
      end

      def sanitize_nodes(nodes)
        remaining_bytes = Suggestion::MAX_CHANGESET_BYTES

        Array(nodes).first(Suggestion::MAX_CHANGESET_NODES).each_with_object([]) do |node, sanitized|
          break sanitized if remaining_bytes <= 0

          text = node.to_s.truncate_bytes(remaining_bytes, omission: "")
          remaining_bytes -= text.bytesize
          sanitized << decidim_sanitize(text, scrubber:)
        end
      end

      def scrubber
        @scrubber ||= Decidim::UserInputScrubber.new
      end
    end
  end
end

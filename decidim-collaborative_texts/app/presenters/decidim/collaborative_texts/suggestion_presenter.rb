# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    #
    # Decorator for collaborative texts suggestions.
    #
    class SuggestionPresenter < Decidim::ResourcePresenter
      include Decidim::ApplicationHelper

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

      def safe_json(current_user = nil, vote_counts: nil, user_vote_weight: nil)
        {
          id:,
          changeset: sanitized_changeset,
          summary:,
          status:,
          type:,
          applicable: applicable?,
          error:,
          createdAt: created_at,
          commentsCount: suggestion.comments_count,
          **vote_data(current_user, vote_counts:, user_vote_weight:)
        }
      end

      def diff_changeset
        sanitized_changeset.slice("original", "replace")
      end

      def vote_data(user = nil, vote_counts: nil, user_vote_weight: nil)
        vote_counts ||= suggestion.votes.group(:weight).count
        user_vote_weight = vote_weight(user) if user_vote_weight.nil?

        {
          upVotesCount: vote_counts[1] || 0,
          downVotesCount: vote_counts[-1] || 0,
          voteWeight: user_vote_weight
        }
      end

      # Whether the suggestion can be applied to the current rendered version.
      # It only depends on the changeset, so callers that do not need the
      # serialized votes (like the rollout form) can check it directly.
      # Legacy records may exceed the current limits or contain only unsupported
      # content, so a truncated or empty replacement must not be applicable.
      def applicable?
        return @applicable if defined?(@applicable)

        sanitized_changeset
        @applicable = within_limits? &&
                      !sanitized_output_truncated? &&
                      !unsupported_replacement? &&
                      render_format_matches? &&
                      anchors_match_document?
      end

      private

      # The stored node identifiers are positions assigned by the render
      # pipeline that existed when the suggestion was created. A suggestion
      # created before the render format was recorded cannot be verified when
      # the current pipeline removes first-level elements that the previous
      # one kept, because its identifiers may now point to different nodes
      # even when their text is identical.
      def render_format_matches?
        return @render_format_matches if defined?(@render_format_matches)

        @render_format_matches =
          if suggestion.render_format.present?
            suggestion.render_format == RenderedBody::FORMAT
          else
            suggestion.document_version.present? &&
              !suggestion.document_version.rendered_body.first_level_structure_changed?
          end
      end

      # A suggestion is bound to the nodes of the rendered version by their
      # identifiers. If the rendered content changed (for example, because
      # media elements are removed by the scrubber and the remaining nodes are
      # renumbered), the stored identifiers may still exist but point to
      # different content. Applying the suggestion would then replace text it
      # did not target.
      def anchors_match_document?
        return @anchors_match_document if defined?(@anchors_match_document)

        first_node = normalized_changeset["firstNode"]
        last_node = normalized_changeset["lastNode"]

        @anchors_match_document =
          if first_node.nil? || last_node.nil? || suggestion.document_version.nil?
            false
          else
            anchor_texts_match?(first_node, last_node)
          end
      end

      def anchor_texts_match?(first_node, last_node)
        nodes = suggestion.document_version.rendered_first_level_nodes
        first_index = nodes.index { |node| node[:id] == first_node }
        last_index = nodes.index { |node| node[:id] == last_node }
        return false if first_index.nil? || last_index.nil? || first_index > last_index

        selected_texts = nodes[first_index..last_index].map { |node| node[:text] }
        expected_texts = Array(sanitized_changeset["original"]).map { |node| node_text(node) }

        selected_texts == expected_texts
      end

      def node_text(html)
        Nokogiri::HTML5.fragment(html.to_s).text.gsub(/\s+/, " ").strip
      end

      def unsupported_replacement?
        return @unsupported_replacement if defined?(@unsupported_replacement)
        return @unsupported_replacement = false if sanitized_output_truncated?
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
        return I18n.t("decidim.collaborative_texts.suggestion.not_applicable") unless within_limits? && !sanitized_output_truncated?
        return I18n.t("decidim.collaborative_texts.suggestion.unsupported_content") if unsupported_replacement?

        I18n.t("decidim.collaborative_texts.suggestion.document_changed")
      end

      # The changeset contains the HTML nodes as participants submitted them.
      # They are parsed and rendered into the document by the browser, so they
      # need to be sanitized before leaving the server. Legacy records may
      # exceed the submission limits, so the work is capped here as well.
      def sanitized_changeset
        @sanitized_changeset ||= normalized_changeset.slice(*Suggestion::CHANGESET_KEYS).tap do |changeset|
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
                                    changeset.stringify_keys.slice(*Suggestion::CHANGESET_KEYS).tap do |normalized|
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

      # Legacy records may exceed the submission limits, so the work is capped
      # here as well. The sanitizer can expand entities (`&` becomes `&amp;`),
      # so the sanitized output is capped independently from the raw input.
      def sanitize_nodes(nodes)
        nodes = Array(nodes).first(Suggestion::MAX_CHANGESET_NODES)
        remaining_input = Suggestion::MAX_CHANGESET_BYTES
        remaining_output = Suggestion::MAX_CHANGESET_BYTES

        sanitized_nodes = nodes.each_with_object([]) do |node, sanitized|
          break sanitized if remaining_input <= 0 || remaining_output <= 0

          text = node.to_s.truncate_bytes(remaining_input, omission: "")
          remaining_input -= text.bytesize

          text = sanitize_node(text, remaining_output)
          remaining_output -= text.bytesize
          sanitized << text
        end

        @sanitized_output_truncated = true if sanitized_nodes.length < nodes.length && remaining_output <= 0
        sanitized_nodes
      end

      def sanitize_node(text, remaining_output)
        sanitized = decidim_sanitize(text, scrubber:)
        return sanitized if sanitized.bytesize <= remaining_output

        @sanitized_output_truncated = true
        sanitized.truncate_bytes(remaining_output, omission: "")
      end

      def sanitized_output_truncated?
        @sanitized_output_truncated.present?
      end

      def scrubber
        @scrubber ||= Decidim::UserInputScrubber.new
      end

      def vote_weight(user)
        return 0 unless user

        suggestion.votes.find_by(
          decidim_author_id: user.id,
          decidim_author_type: user.class.base_class.name
        )&.weight || 0
      end
    end
  end
end

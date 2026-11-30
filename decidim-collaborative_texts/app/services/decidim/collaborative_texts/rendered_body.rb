# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # Renders a version body exactly like the public document view does and
    # extracts its first-level element nodes with the identifiers the client
    # assigns to them. Suggestions reference those identifiers, so they can be
    # used to check whether a suggestion still points to the content it was
    # created for.
    class RenderedBody
      include Decidim::SanitizeHelper

      NODE_ID_PATTERN = /\Act-node-(\d+)\z/

      def initialize(version)
        @version = version
      end

      def first_level_nodes
        @first_level_nodes ||= Nokogiri::HTML5.fragment(rendered_body).element_children.each_with_index.map do |node, index|
          {
            id: node_id(node, index + 1),
            text: normalize_text(node.text)
          }
        end
      end

      private

      attr_reader :version

      def rendered_body
        @rendered_body ||= decidim_sanitize(
          decidim_rich_text(version.body.to_s),
          scrubber: Decidim::UserInputScrubber.new
        )
      end

      # The client preserves the identifiers that were saved by a previous
      # rollout and assigns the position to the rest of the nodes.
      def node_id(node, position)
        match = node["id"].to_s.match(NODE_ID_PATTERN)
        match ? match[1].to_i : position
      end

      def normalize_text(text)
        text.gsub(/\s+/, " ").strip
      end
    end
  end
end

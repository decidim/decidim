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

      # The format of the current render pipeline. Suggestions created against
      # the current public document view store this value.
      FORMAT = 1
      # A legacy suggestion whose anchors were frozen as unverifiable when it
      # was moved to a new version.
      UNVERIFIABLE_FORMAT = 0

      def initialize(version)
        @version = version
      end

      def first_level_nodes
        @first_level_nodes ||= first_level_elements.map do |element|
          {
            id: element[:id],
            text: normalize_text(element[:node].text)
          }
        end
      end

      def first_level_elements
        @first_level_elements ||= Nokogiri::HTML5.fragment(rendered_body).element_children.each_with_index.map do |node, index|
          {
            id: node_id(node, index + 1),
            node:
          }
        end
      end

      # The public document view used to render media elements. When the
      # current scrubber removes a media element from the first level, the
      # position-based identifiers of the following nodes change, so legacy
      # suggestions created against the old rendering cannot be trusted.
      def first_level_structure_changed?
        return @first_level_structure_changed if defined?(@first_level_structure_changed)

        @first_level_structure_changed =
          first_level_element_names(Decidim::AdminInputScrubber.new) !=
          first_level_element_names(Decidim::UserInputScrubber.new)
      end

      private

      attr_reader :version

      def first_level_element_names(scrubber)
        Nokogiri::HTML5.fragment(render(scrubber)).element_children.map(&:name)
      end

      def rendered_body
        @rendered_body ||= render(Decidim::UserInputScrubber.new)
      end

      def render(scrubber)
        decidim_sanitize(
          decidim_rich_text(version.body.to_s),
          scrubber:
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

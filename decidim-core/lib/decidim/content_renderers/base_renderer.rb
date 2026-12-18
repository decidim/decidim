# frozen_string_literal: true

module Decidim
  module ContentRenderers
    # Abstract base class for content renderers, so they have the same contract
    #
    # @example How to use a content renderer class
    #   renderer = Decidim::ContentRenderers::CustomRenderer.new(content)
    #   parser.render # returns the content formatted
    #
    # @abstract Subclass and override {#render} to implement a content renderer
    class BaseRenderer
      include Decidim::ContentProcessor::Common

      ReplacementContext = Struct.new(:placement, :node_name, :attribute_name, :ancestor_names, keyword_init: true) do
        def text?
          placement == :text
        end

        def attribute?
          placement == :attribute
        end
      end

      # @return [String] the content to be formatted
      attr_reader :content

      # @return [Decidim::User, nil] the user the content is rendered for
      attr_reader :viewer

      # Gets initialized with the `content` to format
      #
      # @param content [String] content to be formatted
      def initialize(content)
        @content = content || ""
      end

      # Format the content and return it ready to display
      #
      # @example Implementation to display prohibited words
      #   def render
      #     content.gsub(/\~\~(.*?)\~\~/, '<del>\1</del>')
      #   end
      #
      # @abstract Subclass is expected to implement it
      # @return [String] the content processed and ready to display
      def render(_options = nil)
        content
      end

      protected

      def replace_pattern_by_context(text, pattern, skip_ancestor_tags: %w(code pre script style), on_missing: "")
        return text unless text.respond_to?(:gsub)

        skip_ancestor_tags = Array(skip_ancestor_tags).map(&:to_s)

        has_match = pattern.is_a?(String) ? text.include?(pattern) : pattern.match?(text)
        return text unless has_match

        fragment = html_fragment(text)
        attr_modified = replace_pattern_in_attributes(fragment, pattern, skip_ancestor_tags:, on_missing:) do |match, context|
          yield(match, context)
        end
        text_modified = replace_pattern_in_text_nodes(fragment, pattern, skip_ancestor_tags:, on_missing:) do |match, context|
          yield(match, context)
        end

        return text unless attr_modified || text_modified

        fragment.to_s
      end

      # Whether the record behind a content reference can be rendered for the
      # current viewer.
      #
      # The references are written by participants, so a reference to a record
      # that is not published (drafts, unpublished components or spaces), that
      # is hidden by moderation, or that belongs to another organization must
      # not be rendered. A record that is not publicly accessible is rendered
      # only when the viewer can access it according to the record's own
      # participation and visibility rules, for example the members of a
      # restricted space.
      #
      # @param record [ActiveRecord::Base, nil] the record referenced in the content
      # @return [Boolean]
      #
      # The visibility check is memoized per record because the same record can
      # be referenced several times in the content and each check loads its
      # component and participatory space. The organization and the viewer are
      # part of the key because the same renderer instance can be used to render
      # the content for different viewers.
      def visible_to_viewer?(record)
        record = record.attached_to if record.is_a?(Decidim::Attachment)
        return false if record.blank?
        return visible_to_viewer_uncached?(record) if record.id.nil?

        @visible_to_viewer_cache ||= {}
        cache_key = [@organization&.id, viewer&.id, record.class.name, record.id]
        return @visible_to_viewer_cache[cache_key] if @visible_to_viewer_cache.has_key?(cache_key)

        @visible_to_viewer_cache[cache_key] = visible_to_viewer_uncached?(record)
      end

      # Performs the visibility check, using the record's own participation and
      # visibility rules when they are available.
      def visible_to_viewer_uncached?(record)
        published_and_not_hidden?(record) &&
          can_participate_in_space?(record) &&
          visible_for_viewer?(record)
      end

      # Whether the viewer can participate in the space of the record. Records
      # with a component, such as proposals, delegate this check to the component
      # through `can_participate_in_space?`, unless their space is publicly
      # readable (for example a private transparent assembly), where membership
      # is not required to read its records. Spaces rely on their own
      # `can_participate?` rules.
      def can_participate_in_space?(record)
        return true if space_publicly_readable?(record)

        space = record.try(:component)&.participatory_space || record.try(:participatory_space)
        return true if space_publicly_readable?(space)
        return record.can_participate_in_space?(viewer) if record.respond_to?(:can_participate_in_space?)
        return record.can_participate?(viewer) if record.respond_to?(:can_participate?)

        space_accessible_to_viewer?(space)
      end

      # Whether the space is readable by everyone, such as an open space or a
      # private transparent assembly. Resources also respond to `visible?` with
      # their own rules, so only actual participatory spaces are checked here.
      def space_publicly_readable?(space)
        return false if space.blank?
        return false unless space.class.respond_to?(:participatory_space?) && space.respond_to?(:visible?)

        space.visible?
      end

      def space_accessible_to_viewer?(space)
        return true if space.blank?
        return true if space_publicly_readable?(space)
        return true unless space.respond_to?(:can_participate?)

        space.can_participate?(viewer)
      end

      # Records can define their own viewer-dependent visibility rules through
      # the generic `visible_for?` hook.
      def visible_for_viewer?(record)
        !record.respond_to?(:visible_for?) || record.visible_for?(viewer)
      end

      # Whether the record behind a content reference is published and not
      # hidden, and its component and participatory space are published too.
      #
      # Unlike `visible_to_viewer?`, this check does not depend on the viewer
      # or on the space being publicly accessible. It is used for attachments
      # served through the private download endpoint: the endpoint authorizes
      # every request (space membership, ownership of a verification document,
      # ...), so a published attachment in a restricted space can be
      # referenced from content rendered outside a request (exports, emails)
      # while unpublished or hidden records must never be referenced.
      #
      # @param record [ActiveRecord::Base, Decidim::Attachment, nil] the
      #   record referenced in the content
      # @return [Boolean]
      #
      # The result is memoized per record because the same record can be
      # referenced several times in the content and each check loads its
      # component and participatory space. The result does not depend on the
      # organization or the viewer, so those are not part of the key.
      def published_and_not_hidden?(record)
        record = record.attached_to if record.is_a?(Decidim::Attachment)
        return false if record.blank?
        return published_and_not_hidden_uncached?(record) if record.id.nil?

        @published_and_not_hidden_cache ||= {}
        cache_key = [record.class.name, record.id]
        return @published_and_not_hidden_cache[cache_key] if @published_and_not_hidden_cache.has_key?(cache_key)

        @published_and_not_hidden_cache[cache_key] = published_and_not_hidden_uncached?(record)
      end

      # Performs the published and not hidden check, loading the component and
      # participatory space of the record.
      def published_and_not_hidden_uncached?(record)
        component = record.try(:component)
        space = component&.participatory_space || record.try(:participatory_space)

        published_or_not_applicable?(component) &&
          published_or_not_applicable?(record) &&
          !record_hidden?(record) &&
          published_or_not_applicable?(space)
      end

      def published_or_not_applicable?(record)
        record.blank? || !record.respond_to?(:published?) || record.published?
      end

      def record_hidden?(record)
        return true if record.respond_to?(:hidden?) && record.hidden?
        return true if record.respond_to?(:blocked?) && record.blocked?

        record.respond_to?(:deleted?) && record.deleted?
      end

      # Extracts the organization from the rendering options. Falls back to the
      # organization of the current request, if there is one.
      #
      # @param options [Hash, nil] the rendering options
      # @return [Decidim::Organization, nil]
      def render_organization(options)
        organization = options[:organization] || options["organization"] if options.is_a?(Hash)
        organization || (RequestStore.store[:current_organization] if defined?(RequestStore))
      end

      # Extracts the viewer (the user the content is rendered for) from the
      # rendering options. Falls back to the user of the current request, if
      # there is one.
      #
      # @param options [Hash, nil] the rendering options
      # @return [Decidim::User, nil]
      def render_viewer(options)
        viewer = options[:viewer] || options["viewer"] if options.is_a?(Hash)
        viewer || request_viewer
      end

      # The user of the current request, stored by the controllers so it is
      # available to the presenters and cells that render the content.
      #
      # @return [Decidim::User, nil]
      def request_viewer
        RequestStore.store[:current_user] if defined?(RequestStore)
      end

      # Resolves a Global ID found in participant writable content, but only
      # when the organization is known, the referenced record is visible to the
      # viewer and it belongs to the current organization.
      #
      # @param resource_gid [String] the Global ID found in the content
      # @return [ActiveRecord::Base, nil]
      def renderable_resource(resource_gid)
        return if @organization.blank?

        resource = GlobalID::Locator.locate(resource_gid)
        return unless resource
        return unless visible_to_viewer?(resource)
        return if resource_organization(resource) != @organization

        resource
      end

      def resource_organization(resource)
        return resource if resource.is_a?(Decidim::Organization)

        resource.respond_to?(:organization) ? resource.organization : nil
      end

      private

      def replace_pattern_in_attributes(fragment, pattern, skip_ancestor_tags:, on_missing:)
        modified = false
        fragment.xpath(".//*").each do |node|
          next if skip_replacement_for_node?(node, skip_ancestor_tags)

          node.attribute_nodes.each do |attribute|
            replaced_value = attribute.value.gsub(pattern) do |match|
              replace_match(match, replacement_context(node, placement: :attribute, attribute_name: attribute.name), on_missing:) do |resolved_match, context|
                yield(resolved_match, context)
              end
            end
            unless replaced_value == attribute.value
              attribute.value = replaced_value
              modified = true
            end
          end
        end
        modified
      end

      def replace_pattern_in_text_nodes(fragment, pattern, skip_ancestor_tags:, on_missing:)
        modified = false
        fragment.xpath(".//text()").each do |node|
          parent = node.parent
          next if skip_replacement_for_node?(parent, skip_ancestor_tags)

          original_text = node.text
          has_node_match = pattern.is_a?(String) ? original_text.include?(pattern) : pattern.match?(original_text)
          next unless has_node_match

          doc = node.document
          context = replacement_context(parent, placement: :text)
          last_pos = 0

          original_text.scan(pattern) do
            m = Regexp.last_match
            node.add_previous_sibling(Nokogiri::XML::Text.new(original_text[last_pos...m.begin(0)], doc)) if m.begin(0) > last_pos

            replacement = replace_match(m[0], context, on_missing:) do |resolved_match, ctx|
              yield(resolved_match, ctx)
            end

            Loofah.fragment(replacement.to_s).children.to_a.each do |child|
              node.add_previous_sibling(child)
            end

            last_pos = m.end(0)
          end

          node.add_previous_sibling(Nokogiri::XML::Text.new(original_text[last_pos..], doc)) if last_pos < original_text.length
          node.remove
          modified = true
        end
        modified
      end

      def replace_match(match, context, on_missing:)
        yield(match, context)
      rescue ActiveRecord::RecordNotFound
        on_missing.respond_to?(:call) ? on_missing.call(match, context) : on_missing
      end

      def replacement_context(node, placement:, attribute_name: nil)
        ReplacementContext.new(
          placement:,
          node_name: node&.name,
          attribute_name:,
          ancestor_names: node ? node.ancestors.map(&:name) : []
        )
      end

      def skip_replacement_for_node?(node, skip_ancestor_tags)
        return false unless node

        ([node.name] + node.ancestors.map(&:name)).any? { |name| skip_ancestor_tags.include?(name) }
      end
    end
  end
end

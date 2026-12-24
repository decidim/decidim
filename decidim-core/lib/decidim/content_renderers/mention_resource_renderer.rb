# frozen_string_literal: true

module Decidim
  module ContentRenderers
    # A renderer that searches Global IDs representing resources in content
    # and replaces it with a link to the resource.
    #
    # e.g. gid://<APP_NAME>/Decidim::Proposals::Proposal/1
    #
    # @see BaseRenderer Examples of how to use a content renderer
    class MentionResourceRenderer < BaseRenderer
      include Rails.application.routes.mounted_helpers
      include ActionView::Helpers::UrlHelper
      include Decidim::SanitizeHelper

      # Matches a global id representing a Decidim::Proposals::Proposal
      GLOBAL_ID_REGEX = %r{gid://[\w-]+/Decidim::Proposals::Proposal/\d+}

      # Replaces found Global IDs matching an existing proposal with
      # a link to the resource.
      #
      # @param editor [Boolean] render the mention in editor mode
      # @param plain [Boolean] render the mention as plain text
      # @param html_escape [Boolean] escape the resource title when rendering plain text
      # @param options [Hash] additional rendering options
      # @option options [Decidim::Organization] :organization the organization to scope the mention to
      # @option options [Decidim::User] :viewer the viewer to render the mention for
      # @return [String] the content ready to display (contains HTML)
      def render(editor: false, plain: false, html_escape: true, **options)
        @organization = options[:organization] || (RequestStore.store[:current_organization] if defined?(RequestStore))
        @viewer = options[:viewer] || request_viewer

        if plain
          replace_plain_text(content, html_escape:)
        else
          replace_pattern(content, GLOBAL_ID_REGEX, editor:)
        end
      end

      protected

      def replace_pattern(text, pattern, editor:)
        replace_pattern_by_context(text, pattern) do |resource_gid, context|
          resource = renderable_resource(resource_gid)

          if resource.present?
            next render_resource_url(resource, editor:) if context.attribute?

            editor ? render_editor(resource_gid, resource) : render_resource_link(resource)
          elsif editor && !context.attribute? && editor_mention_resource?(resource_gid)
            render_editor(resource_gid, nil)
          else
            ""
          end
        end
      end

      def replace_plain_text(text, html_escape: true)
        text.gsub(GLOBAL_ID_REGEX) do
          resource = renderable_resource(Regexp.last_match[0])
          next "" unless resource

          title = presenter_for(resource).title.to_s
          html_escape ? CGI.escapeHTML(title) : title
        rescue ActiveRecord::RecordNotFound
          ""
        end
      end

      # Renders the mention the way the editor expects it.
      #
      # When there is no resource (the referenced record exists in the current
      # organization but is not publicly visible right now, such as a proposal
      # in an unpublished component), the reference is kept without the title so
      # that editing the content does not drop it and no non-public information
      # is exposed.
      def render_editor(resource_gid, resource)
        title = resource ? presenter_for(resource).title.to_s : ""
        escaped_gid = CGI.escapeHTML(resource_gid.to_s)
        escaped_title = CGI.escapeHTML(title)

        %(<span data-type="mentionResource" data-id="#{escaped_gid}" data-label="#{escaped_title}">#{escaped_title}</span>)
      end

      # Whether the record referenced by the Global ID exists and belongs to the
      # current organization, regardless of its public visibility.
      #
      # @param resource_gid [String] the Global ID found in the content
      # @return [Boolean]
      def editor_mention_resource?(resource_gid)
        resource = GlobalID::Locator.locate(resource_gid)
        return false unless resource
        return false if @organization.present? && resource_organization(resource) != @organization

        true
      end

      def render_resource_link(resource)
        link_to mention_title(resource), resource_path(resource)
      end

      def render_resource_url(resource, editor:)
        return resource_path(resource) if editor

        Decidim::ResourceLocatorPresenter.new(resource).url
      end

      def mention_title(resource)
        title = CGI.escapeHTML(presenter_for(resource).title.to_s)

        "<span class='editor-mention'>
          #{mention_avatar(resource)}
          <span>#{title}</span>
        </span>".html_safe
      end

      def mention_avatar(resource)
        author = resource.authors.first

        "<img src='#{author.presenter.avatar_url(:thumb)}' class='not-prose' />"
      end

      def resource_path(resource)
        Decidim::ResourceLocatorPresenter.new(resource).path
      end

      def presenter_for(resource)
        Decidim::Proposals::ProposalPresenter.new(resource)
      end
    end
  end
end

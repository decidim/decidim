# frozen_string_literal: true

module Decidim
  module ContentRenderers
    # A renderer that searches Global IDs representing users in content
    # and replaces it with a link to their profile with the nickname.
    #
    # e.g. gid://<APP_NAME>/Decidim::User/1
    #
    # @see BaseRenderer Examples of how to use a content renderer
    class UserRenderer < BaseRenderer
      # Matches a global id representing a Decidim::User
      GLOBAL_ID_REGEX = %r{gid://[\w-]+/Decidim::User/\d+}

      # Replaces found Global IDs matching an existing user with
      # a link to their profile. The Global IDs representing an
      # invalid Decidim::User are replaced with an empty string.
      #
      # @return [String] the content ready to display (contains HTML)
      def render(editor: false, plain: false, organization: nil, viewer: nil, **_)
        @organization = organization || (RequestStore.store[:current_organization] if defined?(RequestStore))
        @viewer = viewer || request_viewer

        if plain
          replace_plain_text(content)
        else
          replace_pattern(content, GLOBAL_ID_REGEX, editor:)
        end
      end

      protected

      def replace_pattern(text, pattern, editor:)
        replace_pattern_by_context(text, pattern) do |user_gid, context|
          user = renderable_user(user_gid)

          if user.present?
            next render_profile_path(user) if context.attribute?

            editor ? render_editor(user, user_gid) : render_text(user)
          elsif editor && !context.attribute? && editor_mention_user?(user_gid)
            render_editor(nil, user_gid)
          else
            ""
          end
        end
      end

      def replace_plain_text(text)
        text.gsub(GLOBAL_ID_REGEX) do
          user = renderable_user(Regexp.last_match[0])
          user ? presenter_for(user).nickname : ""
        rescue ActiveRecord::RecordNotFound
          ""
        end
      end

      # Renders the mention the way the editor expects it.
      #
      # When there is no user to render (the referenced user exists in the
      # current organization but is not publicly visible right now, such as a
      # blocked user), the reference is kept without the nickname so that
      # editing the content does not drop it and no non-public information is
      # exposed.
      def render_editor(mentionable, user_gid = nil)
        if mentionable
          mention = render_text(mentionable, editor: true)
          label = CGI.escapeHTML("#{mention} (#{mentionable.name})")
          %(<span data-type="mention" data-id="#{mention}" data-label="#{label}">#{label}</span>)
        else
          escaped_id = CGI.escapeHTML(user_gid.to_s)
          %(<span data-type="mention" data-id="#{escaped_id}" data-label=""></span>)
        end
      end

      # Resolves the user referenced by the Global ID, but only when it can be
      # rendered for the current organization and viewer.
      #
      # @param user_gid [String] the Global ID found in the content
      # @return [Decidim::User, nil]
      def renderable_user(user_gid)
        user = renderable_resource(user_gid)
        return unless user

        user unless user.blocked? || user.deleted?
      end

      # Whether the user referenced by the Global ID exists and belongs to the
      # current organization, regardless of its public visibility.
      #
      # @param user_gid [String] the Global ID found in the content
      # @return [Boolean]
      def editor_mention_user?(user_gid)
        user = GlobalID::Locator.locate(user_gid)
        return false unless user
        return false if @organization.present? && resource_organization(user) != @organization

        true
      end

      def presenter_for(mentionable)
        Decidim::UserPresenter.new(mentionable)
      end

      def render_text(user, editor: false)
        if editor
          presenter_for(user).nickname
        else
          presenter_for(user).display_mention
        end
      end

      def render_profile_path(user)
        presenter_for(user).profile_path
      end
    end
  end
end

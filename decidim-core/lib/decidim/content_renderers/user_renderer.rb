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
      # @param editor [Boolean] render the mention the way the editor expects it,
      #   keeping the reference when the user cannot be rendered
      # @param plain [Boolean] render the mention as plain text instead of HTML
      # @param preserve [Boolean] in plain text mode, keep the original
      #   reference when the user exists in the current organization but is
      #   not publicly visible to the viewer. This is meant for the plain text
      #   fields of the forms, so that editing and saving the content does not
      #   drop the reference.
      # @param organization [Decidim::Organization, nil] the organization the
      #   content is rendered for
      # @param viewer [Decidim::User, nil] the user the content is rendered for
      # @param _ [Hash] additional rendering options, ignored by this renderer
      # @return [String] the content ready to display (contains HTML)
      # rubocop:disable-next Metrics/ParameterLists
      def render(editor: false, plain: false, preserve: false, organization: nil, viewer: nil, **_)
        @organization = organization || (RequestStore.store[:current_organization] if defined?(RequestStore))
        @viewer = viewer || request_viewer

        if plain
          replace_plain_text(content, preserve:)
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

      # Renders the mention as plain text. With `preserve`, a reference to a
      # user that exists in the current organization but is not publicly
      # visible (blocked or deleted) is kept as its Global ID instead of being
      # removed, so that saving a plain text form does not lose the reference.
      # References to users of another organization are always removed.
      def replace_plain_text(text, preserve: false)
        text.gsub(GLOBAL_ID_REGEX) do
          user_gid = Regexp.last_match[0]
          user = renderable_user(user_gid)

          if user
            presenter_for(user).nickname
          elsif preserve && editor_mention_user?(user_gid)
            user_gid
          else
            ""
          end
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
        label = mentionable ? render_text(mentionable, editor: true).to_s : ""
        escaped_label = CGI.escapeHTML(label)
        escaped_id = CGI.escapeHTML(mentionable ? label : user_gid.to_s)

        %(<span data-type="mention" data-id="#{escaped_id}" data-label="#{escaped_label}">#{escaped_label}</span>)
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
      # current organization, regardless of its public visibility. Used to keep
      # the reference when rendering for an editor or a plain text form.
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

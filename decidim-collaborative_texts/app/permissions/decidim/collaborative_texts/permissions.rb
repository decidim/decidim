# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class Permissions < Decidim::DefaultPermissions
      def permissions
        # Delegate the admin permission checks to the admin permissions class
        return Decidim::CollaborativeTexts::Admin::Permissions.new(user, permission_action, context).permissions if permission_action.scope == :admin
        return permission_action if permission_action.scope != :public

        return permission_action if permission_action.subject != :collaborative_text

        case permission_action.action
        when :read
          allow! if space_can_be_viewed?
        when :suggest, :vote
          allow! if user && document&.suggestions_enabled?
        when :rollout
          allow! if user && (user.admin? || space_allows_admin_access?)
        end

        permission_action
      end

      private

      def document
        @document ||= context.fetch(:document, nil) || context.fetch(:resource, nil)
      end

      def space_allows_admin_access?
        return false unless document.participatory_space.respond_to?(:admins)

        document.participatory_space.admins.exists?(id: user.id)
      end

      def space_can_be_viewed?
        space = document&.participatory_space || context.fetch(:current_component, nil)&.participatory_space
        return true unless space.respond_to?(:restricted?) && space.restricted?
        return false unless user

        return true if user.admin? || space.users.include?(user)

        assembly_space?(space) ? assembly_user_role?(user, space, broad_check: true) : user_has_any_role?(user, space, broad_check: true)
      end
    end
  end
end

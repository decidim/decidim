# frozen_string_literal: true

module Decidim
  module Core
    # A resolver for the GraphQL users/groups endpoints
    # Used in the keyword "users", ie:
    #
    # users(filter: {nickname: "foo"}) {
    #   name
    # }
    #
    class UserEntityList
      include NeedsApiFilterAndOrder
      include NeedsApiDefaultOrder

      def initialize
        @model_class = Decidim::UserBaseEntity
      end

      def call(_obj, args, ctx, lookahead: nil)
        @query = Decidim::UserBaseEntity
                 .where(organization: ctx[:current_organization])
                 .visible

        associations = eager_loaded_associations(lookahead)
        @query = @query.includes(*associations) if associations.any?

        add_filter_keys(args[:filter])
        add_order_keys(args[:order].to_h)
        add_default_order
        @query
      end

      private

      # Only the associations needed by the fields in the selection are eager loaded. The `avatarUrl`
      # field walks the avatar attachment, its blob and the blob's attachments (the asset host is
      # taken from the attachment record), so the whole chain is loaded at once instead of once per
      # user, which Bullet reports as an N+1 query. Loading associations that no requested field uses
      # is what Bullet reports as an unused eager loading instead.
      def eager_loaded_associations(lookahead)
        return [] unless lookahead

        associations = []
        associations << :organization if organization_selected?(lookahead)
        associations << { avatar_attachment: { blob: { attachments: :record } } } if lookahead.selects?(:avatar_url)
        associations
      end

      # Some fields read the user's organization without requesting `organizationName`: `profilePath`
      # builds its router with the organization host, `badges` checks whether badges are enabled and
      # the avatar url falls back to `organization.host` for the default avatar url and the storage
      # url host. Without eager loading, each of those fields performs one organization query per
      # user, which Bullet reports as an N+1 query.
      #
      # The `avatarUrl` fallback only reads the organization when no asset host is configured: when
      # `action_controller.asset_host` is set, the url is built from it instead, so `avatarUrl` alone
      # must not add the organization to the eager loads as nothing reads it and Bullet reports the
      # load as an unused eager loading instead.
      def organization_selected?(lookahead)
        return true if [:organization_name, :profile_path, :badges].any? { |field| lookahead.selects?(field) }

        lookahead.selects?(:avatar_url) && Rails.configuration.action_controller.asset_host.blank?
      end
    end
  end
end

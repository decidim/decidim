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

      # Some fields read the user's organization without requesting `organizationName`: the default
      # avatar url and the storage url host use `organization.host`, `profilePath` builds its router
      # with the organization host and `badges` checks whether badges are enabled. Without eager
      # loading, each of those fields performs one organization query per user, which Bullet reports
      # as an N+1 query.
      def organization_selected?(lookahead)
        [:organization_name, :avatar_url, :profile_path, :badges].any? { |field| lookahead.selects?(field) }
      end
    end
  end
end

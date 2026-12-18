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

      # Eager load only what the selected fields read, avoiding both N+1 queries and unused eager loads.
      def eager_loaded_associations(lookahead)
        return [] unless lookahead

        associations = []
        associations << :organization if organization_needed?(lookahead)
        associations << { avatar_attachment: { blob: { attachments: { record: :organization } } } } if lookahead.selects?(:avatar_url)
        associations
      end

      # `profilePath`, `badges` and `avatarUrl` read the organization without selecting `organizationName`;
      # `avatarUrl` only does so when no asset host is configured, otherwise loading it would be unused.
      def organization_needed?(lookahead)
        [:organization_name, :profile_path, :badges].any? { |field| lookahead.selects?(field) } ||
          (Rails.configuration.action_controller.asset_host.blank? && lookahead.selects?(:avatar_url))
      end
    end
  end
end

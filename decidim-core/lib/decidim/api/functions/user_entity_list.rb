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

      def call(_obj, args, ctx)
        # Fields such as `avatarUrl` walk the avatar attachment, its blob and the blob's
        # attachments (the asset host is taken from the attachment record) to build the URL,
        # so the whole chain is eager loaded instead of resolved once per user.
        @query = Decidim::UserBaseEntity
                 .where(organization: ctx[:current_organization])
                 .visible
                 .includes(:organization, avatar_attachment: { blob: { attachments: :record } })

        add_filter_keys(args[:filter])
        add_order_keys(args[:order].to_h)
        add_default_order
        @query
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  class Coauthorship < ApplicationRecord
    include Decidim::Authorable

    belongs_to :coauthorable, polymorphic: true, counter_cache: true

    after_commit :author_is_follower, on: [:create]

    def identity
      author
    end

    # Reports the mapped resource type for authorization transfers.
    #
    # @return [String] The resource type as string (i.e. its class name).
    def mapped_resource_type
      coauthorable_type
    end

    private

    # As it is used to validate by comparing to author.organization
    # @returns The Organization for the Coauthorable
    def organization
      coauthorable&.organization
    end

    def author_is_follower
      return unless decidim_author_type == Decidim::UserBaseEntity.name
      return unless coauthorable.is_a?(Decidim::Followable)

      # The author method can return a dummy user record if the author is not
      # visible, so the follow is created from the mapped record instead.
      mapped_author = Decidim::UserBaseEntity.find(decidim_author_id)
      return unless mapped_author.is_a?(Decidim::User)

      Decidim::Follow.find_or_create_by!(followable: coauthorable, user: mapped_author)
    end
  end
end

# frozen_string_literal: true

module Decidim
  # This concern contains the logic related to single authorship.
  #
  # Sometimes authorship may belong to a single user or be shared among coauthors, in
  # this latest case the Coauthorable concern should be used instead of Authorable.
  module Authorable
    extend ActiveSupport::Concern
    include Decidim::TranslatableAttributes

    # Checks whether an author that is a resource can be shown without being
    # anonymised.
    #
    # `visible?` cannot be used for this, as it also depends on the access mode of the
    # participatory space, which is viewer dependent: a private space is only seen by
    # the users able to access its records. Without a viewer, what can be decided is the
    # confidentiality of the resource itself, its publication, and the publishing of its
    # hierarchy.
    def self.resource_author_visible?(author)
      return false unless author.try(:resource_visible?)

      # `resource_visible?` only checks the confidentiality on some resources, such as
      # `Decidim::Meetings::Meeting`, so the publication is verified separately: an
      # unpublished record must not be disclosed through the author of another record.
      return false if author.respond_to?(:published?) && !author.published?

      return true unless author.respond_to?(:component)

      component = author.component
      return false unless component

      component.published? && component.participatory_space&.published?
    end

    included do
      belongs_to :author, polymorphic: true, foreign_key: "decidim_author_id", foreign_type: "decidim_author_type"

      scope :with_official_origin, lambda {
        where(decidim_author_type: "Decidim::Organization")
      }

      scope :with_participants_origin, lambda {
        where(decidim_author_type: "Decidim::UserBaseEntity")
      }

      scope :with_any_origin, lambda { |*origin_keys|
        search_values = origin_keys.compact.compact_blank

        conditions = [:official, :participants].map do |key|
          search_values.member?(key.to_s) ? try("with_#{key}_origin") : nil
        end.compact
        return self unless conditions.any?

        scoped_query = where(id: conditions.shift)
        conditions.each do |condition|
          scoped_query = scoped_query.or(where(id: condition))
        end

        scoped_query
      }

      validate :author_belongs_to_organization

      # Overridden to return a dummy author if the mapped author record is not
      # visible or if the associated record has been destroyed completely.
      def author
        mapped_author = super
        return unless mapped_author
        return mapped_author if mapped_author.is_a?(Decidim::Organization)
        return mapped_author if mapped_author.try(:group?)

        # Authors that are resources (such as a meeting) cannot be replaced with a
        # dummy user. Only the confidentiality of the resource itself can be decided
        # without a viewer, so the access mode of the participatory space is not
        # checked: a private space is only seen by the users that can access its records.
        if resource_author?(mapped_author)
          return mapped_author if Authorable.resource_author_visible?(mapped_author)
        elsif mapped_author.try(:visible?) || mapped_author.try(:deleted?) || mapped_author.try(:ephemeral?)
          return mapped_author
        end

        dummy_author(mapped_author)
      end

      # Checks whether the user is author of the given resource
      #
      # user - the user to check for authorship
      def authored_by?(user)
        user == author
      end

      # Public: Checks whether the resource is official or not.
      #
      # Returns a boolean.
      def official?
        decidim_author_type == Decidim::Organization.name
      end

      def author_name
        translated_attribute(author.name)
      end

      private

      def author_belongs_to_organization
        return if !author || !organization

        errors.add(:author, :invalid) unless author == organization || (author.respond_to?(:organization) && author.organization == organization)
      end

      # Only user entities can be represented by a dummy user, the other author
      # types (such as resources) keep their identity.
      def resource_author?(mapped_author)
        !mapped_author.is_a?(Decidim::UserBaseEntity)
      end

      def dummy_author(mapped_author)
        Decidim::User.new(
          id: 0,
          name: "",
          nickname: "",
          confirmed_at: Time.current,
          accepted_tos_version: Time.current,
          decidim_organization_id: author_organization_id(mapped_author)
        )
      end

      # The dummy author needs an organization. User entities have the
      # `decidim_organization_id` attribute; other author types, such as
      # resources (e.g. a meeting), resolve it through their component or
      # through the record they belong to.
      def author_organization_id(mapped_author)
        mapped_author.try(:decidim_organization_id) || mapped_author.try(:organization)&.id || try(:organization)&.id
      end
    end
  end
end

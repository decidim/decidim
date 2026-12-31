# frozen_string_literal: true

module Decidim
  # Interaction between a user and an organization can be done via an Assembly.
  # It is a unit of action from the Organization point of view that groups
  # several components (proposals, debates...) that can be enabled or disabled.
  #
  # An assembly can have children. This is implemented using a PostgreSQL extension: LTREE
  # The LTREE extension allows us to save, query on and manipulate trees (hierarchical data
  # structures). It uses the path enumeration algorithm, which calls for each node in the
  # tree to record the path from the root you would have to follow to reach that node.
  #
  # We use the `parents_path` column to save the path and query the tree. Example:
  #
  # A (root assembly) parent = null, parents_path = A
  # B (root assembly) parent = null, parents_path = B
  # |- C (child assembly of B, descendant of B) parent = B, parents_path = B.C
  #    |- D (child assembly of C, descendant of B,C) parent = C, parents_path = B.C.D
  #    |- E (child assembly of C, descendant of B,C) parent = C, parents_path = B.C.E
  #       |- F (child assembly of E, descendant of B,C,E) parent = E, parents_path = B.C.E.F
  #
  class Assembly < ApplicationRecord
    include Decidim::HasAttachments
    include Decidim::HasAttachmentCollections
    include Decidim::Participable
    include Decidim::Publicable
    include Decidim::Taxonomizable
    include Decidim::ScopableParticipatorySpace
    include Decidim::Followable
    include Decidim::HasReference
    include Decidim::Traceable
    include Decidim::Loggable
    include Decidim::ParticipatorySpaceResourceable
    include Decidim::ParticipatorySpace::HasMembers
    include Decidim::Searchable
    include Decidim::HasUploadValidations
    include Decidim::TranslatableResource
    include Decidim::HasArea
    include Decidim::FilterableResource
    include Decidim::SoftDeletable
    include Decidim::ShareableWithToken

    CREATED_BY = %w(city_council public others).freeze

    translatable_fields :title, :subtitle, :short_description, :description, :developer_group, :meta_scope, :local_area,
                        :target, :participatory_scope, :participatory_structure, :purpose_of_action, :composition, :created_by_other,
                        :closing_date_reason, :internal_organisation, :special_features, :announcement

    belongs_to :organization,
               foreign_key: "decidim_organization_id",
               class_name: "Decidim::Organization"
    belongs_to :area,
               foreign_key: "decidim_area_id",
               class_name: "Decidim::Area",
               optional: true
    has_many :categories,
             foreign_key: "decidim_participatory_space_id",
             foreign_type: "decidim_participatory_space_type",
             dependent: :destroy,
             as: :participatory_space

    has_many :components, as: :participatory_space, dependent: :destroy

    has_many :children, foreign_key: "parent_id", class_name: "Decidim::Assembly", inverse_of: :parent, dependent: :destroy
    belongs_to :parent, class_name: "Decidim::Assembly", inverse_of: :children, optional: true, counter_cache: :children_count

    # Trashing an assembly is a soft delete and `Decidim::AssemblyUserRole` is not soft deletable, so
    # `dependent: :destroy` would remove the roles permanently and restoring the assembly could not bring them
    # back. The roles are only removed when the assembly is permanently deleted.
    # rubocop:disable-next Rails/HasManyOrHasOneDependent
    has_many :assembly_user_roles,
             foreign_key: "decidim_assembly_id",
             class_name: "Decidim::AssemblyUserRole",
             inverse_of: :assembly

    # Query by the assembly id instead of the association, which may be a stale cached
    # collection. Run before the assembly itself is removed so the roles are deleted while the
    # parent record still exists.
    before_real_destroy { Decidim::AssemblyUserRole.where(assembly: self).destroy_all }

    has_one_attached :hero_image
    validates_upload :hero_image, uploader: Decidim::HeroImageUploader

    validates :slug, uniqueness: { scope: :organization }
    validates :slug, presence: true, format: { with: Decidim::Assembly.slug_format }

    after_create :set_parents_path
    after_update :set_parents_path, :update_children_paths, if: :saved_change_to_parent_id?

    searchable_fields({
                        scope_id: :decidim_scope_id,
                        participatory_space: :itself,
                        A: :title,
                        B: :subtitle,
                        C: :short_description,
                        D: :description,
                        datetime: :published_at
                      },
                      index_on_create: ->(_assembly) { false },
                      index_on_update: ->(assembly) { assembly.visible? })

    def self.searchable_arguments
      [:organization, :hero_image_attachment]
    end

    # Access modes are consistent across participatory spaces (assemblies and processes)
    # open: visible and accessible for all
    # transparent: visible for all but the actions require to be a member of the space
    # restricted: visible and accessible only for members fo the space
    ACCESS_MODES = { open: 0, transparent: 1, restricted: 2 }.freeze
    enum :access_mode, ACCESS_MODES

    scope_search_multi :with_any_access_mode, ACCESS_MODES.keys

    # Scope to return only the promoted assemblies.
    #
    # Returns an ActiveRecord::Relation.
    def self.promoted
      where(promoted: true)
    end

    # Return parent assemblies.
    def self.parent_assemblies
      where(parent_id: nil)
    end

    # Return child assemblies.
    def self.child_assemblies
      where.not(parent_id: nil)
    end

    def self.log_presenter_class_for(_log)
      Decidim::Assemblies::AdminLog::AssemblyPresenter
    end

    # This is a overwrite for Decidim::ParticipatorySpaceResourceable.visible?
    def visible?
      published? && (open? || transparent?)
    end

    def to_param
      slug
    end

    def self_and_ancestors
      self.class.where("#{self.class.table_name}.parents_path @> ?", parents_path).order(Arel.sql("string_to_array(#{self.class.table_name}.parents_path::text, '.')"))
    end

    def ancestors
      self_and_ancestors.where.not(id:)
    end

    def translated_title
      Decidim::AssemblyPresenter.new(self).translated_title
    end

    def closed?
      return false if closing_date.blank?

      closing_date < Date.current
    end

    def user_roles(role_name = nil)
      roles = Decidim::AssemblyUserRole.where(assembly: self_and_ancestors)
      return roles if role_name.blank?

      roles.where(role: role_name)
    end

    def attachment_context
      :admin
    end

    def self.ransackable_scopes(_auth_object = nil)
      [:with_any_taxonomies, :with_any_access_mode]
    end

    def shareable_url(share_token)
      EngineRouter.main_proxy(self).assembly_url(self, share_token: share_token.token)
    end

    def self.ransackable_attributes(auth_object = nil)
      base = %w(title short_description description id)

      return base unless auth_object&.admin?

      base + %w(published_at created_at parent_id access_mode)
    end

    def self.ransackable_associations(_auth_object = nil)
      %w(parent children taxonomies)
    end

    private

    # When an assembly changes their parent, we need to update the parents_path attribute
    # E.g. If we have the following tree:
    #
    # A (root assembly) parent = null, parents_path = A
    # B (root assembly) parent = null, parents_path = B
    # |- C (child assembly of B, descendant of B) parent = B, parents_path = B.C
    #    |- D (child assembly of C, descendant of B,C) parent = C, parents_path = B.C.D
    #
    # And we change the parent of C to A, this function updates their parents_path attribute:
    #
    # |- C (child assembly of *A*, descendant of *A*) parent = *A*, parents_path = *A*.C
    #
    # Note: updating parents_path in their descendants is done in the `update_children_paths` function.
    #
    # rubocop:disable-next Rails/SkipsModelValidations
    def set_parents_path
      update_column(:parents_path, [parent&.parents_path, id].compact_blank.join("."))
    end

    # When an assembly changes their parent, we need to update the parents_path attribute on their descendants
    # E.g. If we have the following tree:
    #
    # A (root assembly) parent = null, parents_path = A
    # B (root assembly) parent = null, parents_path = B
    # |- C (child assembly of B, descendant of B) parent = B, parents_path = B.C
    #    |- D (child assembly of C, descendant of B,C) parent = C, parents_path = B.C.D
    #    |- E (child assembly of C, descendant of B,C) parent = C, parents_path = B.C.E
    #       |- F (child assembly of E, descendant of B,C,E) parent = E, parents_path = B.C.E.F
    #
    # And we change the parent of C to A, this function updates the parents_path attribute in their
    # descendants assemblies (D, E and F):
    #
    #    |- D (child assembly of C, descendant of *A*,C) parent = C, parents_path = *A*.C.D
    #    |- E (child assembly of C, descendant of *A*,C) parent = C, parents_path = *A*.C.E
    #       |- F (child assembly of E, descendant of *A*,C,E) parent = E, parents_path = *A*.C.E.F
    #
    # Note: updating parents_path of C (the assembly in which we have changed the parent) is done in the `set_parents_path` function.
    #
    # rubocop:disable-next Rails/SkipsModelValidations
    def update_children_paths
      self.class.where(
        ["#{self.class.table_name}.parents_path <@ :old_path AND #{self.class.table_name}.id != :id", { old_path: parents_path_before_last_save, id: }]
      ).update_all(
        ["parents_path = :new_path || subpath(parents_path, nlevel(:old_path))", { new_path: parents_path, old_path: parents_path_before_last_save }]
      )
    end

    # Allow ransacker to search for a key in a hstore column (`title`.`en`)
    ransacker_i18n :title
  end
end

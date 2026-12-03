# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # The data store for a document in the Decidim::CollaborativeTexts component. It stores a
    # title, description and any other useful information to render a custom
    # document.
    class Document < CollaborativeTexts::ApplicationRecord
      include Decidim::Resourceable
      include Decidim::SoftDeletable
      include Decidim::HasComponent
      include Decidim::Publicable
      include Decidim::Traceable
      include Decidim::Loggable
      include Decidim::Searchable
      include Decidim::Coauthorable
      include Decidim::HasReference
      include Decidim::FilterableResource

      component_manifest_name "collaborative_texts"

      after_save :save_version

      has_many :document_versions, class_name: "Decidim::CollaborativeTexts::Version", inverse_of: :document, dependent: :destroy
      has_many :suggestions, through: :document_versions

      validates :title, presence: true

      scope :enabled_desc, -> { order(arel_table[:accepting_suggestions].desc, arel_table[:created_at].desc) }
      scope :with_current_draft_version, lambda {
        current_versions = Version.reorder(nil)
                                  .select("DISTINCT ON (document_id) id")
                                  .order(:document_id, created_at: :desc, id: :desc)

        where(id: Version.draft.where(id: current_versions).select(:document_id))
      }
      scope :accepting_suggestions, -> { where(accepting_suggestions: true).where.not(id: with_current_draft_version) }
      scope :not_accepting_suggestions, -> { where.not(id: accepting_suggestions) }

      scope_search_multi :with_any_state, [:accepting_suggestions, :not_accepting_suggestions]

      delegate :organization, :participatory_space, to: :component
      delegate :draft?, :draft, :draft=, :body, :body=, to: :current_version

      searchable_fields({ participatory_space: { component: :participatory_space },
                          A: :title,
                          D: :consolidated_body,
                          datetime: :published_at },
                        index_on_create: ->(document) { document.visible? },
                        index_on_update: ->(document) { document.visible? })

      def self.searchable_arguments
        [
          { component: { participatory_space: :organization } },
          :document_versions,
          :coauthorships
        ]
      end

      def self.log_presenter_class_for(_log)
        Decidim::CollaborativeTexts::AdminLog::DocumentPresenter
      end

      def self.ransackable_scopes(_auth_object = nil)
        [:with_any_state]
      end

      def self.ransackable_attributes(_auth_object = nil)
        []
      end

      def self.ransackable_associations(_auth_object = nil)
        []
      end

      # Returns the current version of the document. Currently, the last one
      def current_version
        document_versions.last || document_versions.build
      end

      def consolidated_version
        document_versions.consolidated.last
      end

      def consolidated_body
        consolidated_version&.body
      end

      # The paranoia gem (used in soft-delete) applies the removed status to the "document_versions" association
      # but it does not recursively restore them by default.
      # This model needs to have the document_versions synchronized always
      def restore(**opts)
        super(**opts.merge(recursive: true))
      end

      def contributor_count
        @contributor_count ||= coauthorships.to_a.count { |coauthorship| coauthorship.decidim_author_type != "Decidim::Organization" }
      end

      def has_suggestions?
        current_version.suggestions.any?
      end

      def suggestions_enabled?
        published? && accepting_suggestions? && !draft?
      end

      private

      def save_version
        current_version.save if current_version.changed?
      end
    end
  end
end

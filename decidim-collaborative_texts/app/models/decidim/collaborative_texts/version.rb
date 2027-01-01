# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # The data store for a document in the Decidim::CollaborativeTexts component. It stores a
    # title, description and any other useful information to render a custom
    # document.
    class Version < CollaborativeTexts::ApplicationRecord
      include Decidim::Resourceable
      include Decidim::SoftDeletable
      include Decidim::Traceable
      include Decidim::Loggable

      belongs_to :document, class_name: "Decidim::CollaborativeTexts::Document", counter_cache: :document_versions_count, inverse_of: :document_versions
      has_many :suggestions, class_name: "Decidim::CollaborativeTexts::Suggestion", foreign_key: "document_version_id", dependent: :destroy, inverse_of: :document_version

      validates :body, presence: true
      validates :draft, presence: true, uniqueness: { scope: :document_id }, if: :draft

      default_scope { order(created_at: :asc) }
      scope :consolidated, -> { where(draft: false) }
      scope :draft, -> { where(draft: true) }

      delegate :participatory_space, :organization, to: :document

      def self.log_presenter_class_for(_log)
        Decidim::CollaborativeTexts::AdminLog::VersionPresenter
      end

      def version_number
        @version_number ||= document.document_versions.where(created_at: ..created_at).count
      end

      # The rendered body is shared by all the suggestions of the version, so
      # the parsed nodes are memoized to avoid rendering it for each one.
      def rendered_body
        @rendered_body ||= RenderedBody.new(self)
      end

      def rendered_first_level_nodes
        @rendered_first_level_nodes ||= rendered_body.first_level_nodes
      end
    end
  end
end

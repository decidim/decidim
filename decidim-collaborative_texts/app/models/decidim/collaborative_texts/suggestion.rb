# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # The data store for a document in the Decidim::CollaborativeTexts component. It stores a
    # title, description and any other useful information to render a custom
    # document.
    class Suggestion < CollaborativeTexts::ApplicationRecord
      include Decidim::Traceable
      include Decidim::Authorable
      include Decidim::Loggable

      # The keys allowed in a changeset. Shared by the form validation and the
      # presenter sanitization.
      CHANGESET_KEYS = %w(original replace firstNode lastNode).freeze

      # Upper bounds for participant-supplied suggestions. They keep the
      # render-time sanitization bounded for both new and legacy records.
      MAX_CHANGESET_NODES = 1_000
      MAX_CHANGESET_BYTES = 100.kilobytes
      MAX_NODE_ID = 2_147_483_647

      after_save :update_document_counters

      enum :status, [:pending, :accepted, :rejected]
      belongs_to :document_version, class_name: "Decidim::CollaborativeTexts::Version", counter_cache: true, inverse_of: :suggestions
      has_one :document, class_name: "Decidim::CollaborativeTexts::Document", through: :document_version
      has_many :votes, class_name: "Decidim::CollaborativeTexts::SuggestionVote", dependent: :destroy, inverse_of: :suggestion

      delegate :participatory_space, :organization, to: :document_version

      def self.log_presenter_class_for(_log)
        Decidim::CollaborativeTexts::AdminLog::SuggestionPresenter
      end

      # The path presented for a logged suggestion is the one of the document it
      # belongs to, which is only reachable through `document_version`, so the
      # whole chain has to be eager loaded when a collection of logs is rendered.
      def self.log_resource_associations
        [{ document: { component: { participatory_space: :organization } } }]
      end

      def presenter
        @presenter ||= Decidim::CollaborativeTexts::SuggestionPresenter.new(self)
      end

      def up_voted_by?(user)
        votes.exists?(author: user, weight: 1)
      end

      def down_voted_by?(user)
        votes.exists?(author: user, weight: -1)
      end

      def up_votes
        votes.up
      end

      def down_votes
        votes.down
      end

      private

      def update_document_counters
        # Increment the counter cache for the document
        document.update_column(:suggestions_count, document.suggestions.count) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end

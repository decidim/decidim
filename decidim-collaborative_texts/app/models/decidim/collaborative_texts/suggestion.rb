# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # The data store for a document in the Decidim::CollaborativeTexts component. It stores a
    # title, description and any other useful information to render a custom
    # document.
    class Suggestion < CollaborativeTexts::ApplicationRecord
      include Decidim::Traceable
      include Decidim::Authorable
      include Decidim::Resourceable
      include Decidim::Comments::Commentable

      # shortcut: the same threshold is checked in suggestion.js, keep them in sync if it changes
      COMMENTS_PAGE_THRESHOLD = 3

      scope :suggestions_only, -> { where("COALESCE(changeset->>'comment_only', 'false') != 'true'") }
      scope :comment_only, -> { where("COALESCE(changeset->>'comment_only', 'false') = 'true'") }

      # The keys allowed in a changeset. Shared by the form validation and the
      # presenter sanitization.
      CHANGESET_KEYS = %w(original replace firstNode lastNode comment_only).freeze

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

      delegate :component, to: :document_version
      delegate :participatory_space, :organization, to: :document_version
      delegate :can_participate?, :title, to: :document

      def self.log_presenter_class_for(_log)
        Decidim::CollaborativeTexts::AdminLog::SuggestionPresenter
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

      # Public: Overrides the `commentable?` Commentable concern method.
      def commentable?
        return false unless document&.published?

        component&.published? && participatory_space&.published?
      end

      # Public: Overrides the `accepts_new_comments?` Commentable concern method.
      def accepts_new_comments?
        commentable?
      end

      # Public: Overrides the `user_allowed_to_comment?` Commentable concern method.
      def user_allowed_to_comment?(user)
        return false unless user

        participatory_space.can_participate?(user)
      end

      # Public: Overrides the `users_to_notify_on_comment_created` Commentable concern method.
      def users_to_notify_on_comment_created
        return Decidim::User.none unless author.is_a?(Decidim::User)

        Decidim::User.where(id: author.id)
      end

      # Suggestions targeting the same section are grouped together in the document view
      def section_suggestions
        document_version.suggestions
                        .where("changeset->>'firstNode' = ?", changeset["firstNode"].to_s)
                        .order(:created_at, :id)
      end

      def comment_only?
        ActiveModel::Type::Boolean.new.cast(changeset["comment_only"])
      end

      def comments_page?
        section_suggestions.sum(:comments_count) >= COMMENTS_PAGE_THRESHOLD
      end

      private

      def update_document_counters
        # Increment the counter cache for the document
        document.update_column(:suggestions_count, document.suggestions.suggestions_only.count) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end

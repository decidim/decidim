# frozen_string_literal: true

module Decidim
  class Follow < ApplicationRecord
    include Decidim::DownloadYourData

    belongs_to :followable, foreign_key: "decidim_followable_id", foreign_type: "decidim_followable_type", polymorphic: true, counter_cache: true
    belongs_to :user, foreign_key: "decidim_user_id", class_name: "Decidim::User", inverse_of: :following_follows

    validates :user, uniqueness: { scope: [:followable] }

    after_create :increase_following_counters
    after_create :increase_followers_counter
    after_create :increase_followers_badge_score

    after_destroy :decrease_following_counters
    after_destroy :decrease_followers_counter
    after_destroy :decrease_followers_badge_score

    def self.user_collection(user)
      where(decidim_user_id: user.id)
    end

    def self.export_serializer
      Decidim::DownloadYourDataSerializers::DownloadYourDataFollowSerializer
    end

    def self.user_follower_ids_for_participatory_spaces(spaces)
      joins(:user).where(followable: spaces).pluck(:decidim_user_id).uniq
    end

    private

    # rubocop:disable Rails/SkipsModelValidations
    def increase_following_counters
      user.increment!(:following_count)
    end

    def increase_followers_counter
      return unless followable.is_a?(Decidim::UserBaseEntity)

      followable.increment!(:followers_count)
    end

    def decrease_following_counters
      return unless user

      user.decrement!(:following_count)
    end

    def decrease_followers_counter
      return unless followable.is_a?(Decidim::UserBaseEntity)
      return unless user

      followable.decrement!(:followers_count)
    end

    # The followers badge score used to be updated from Decidim::CreateFollow and
    # Decidim::DeleteFollow. Keeping it in the follow lifecycle ensures that every
    # follow creation/destruction is accounted for, including the ones performed
    # when an account is deleted (Decidim::DestroyAccount and
    # Decidim::ProcessInactiveParticipantJob), which bypass those commands.
    def increase_followers_badge_score
      return unless followable.is_a?(Decidim::User)

      Decidim::Gamification.increment_score(followable, :followers)
    end

    def decrease_followers_badge_score
      return unless followable.is_a?(Decidim::User)

      Decidim::Gamification.decrement_score(followable, :followers)
    end
    # rubocop:enable Rails/SkipsModelValidations
  end
end

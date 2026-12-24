# frozen_string_literal: true

module Decidim
  module Gamification
    # Keeps the `followers` badge score aligned with the actual follow records.
    #
    # The score is recomputed from the follows table under a row lock on the
    # followed user instead of applying increments and decrements. This makes
    # the synchronization idempotent and serializes concurrent follow changes
    # for the same user, so they cannot overwrite the score with stale counts.
    class FollowersBadgeSynchronizer
      def self.call(user)
        new(user).call
      end

      def initialize(user)
        @user = user
      end

      def call
        return unless @user.is_a?(Decidim::User)

        @user.with_lock do
          Decidim::Gamification.set_score(@user, :followers, @user.followers.count)
        end
      end
    end
  end
end

# frozen_string_literal: true

# Repairs the `followers` gamification badge scores and the `followers_count`
# counter of the users, which can drift from the real number of incoming follows.
#
# The drift happens because the `followers` badge score used to be updated from
# Decidim::CreateFollow and Decidim::DeleteFollow only. Deleting an account
# (Decidim::DestroyAccount and Decidim::ProcessInactiveParticipantJob) destroys
# its follows directly, without going through those commands, so the followed
# users kept an inflated badge score.
#
# This migration is deliberately silent:
#
# * It defines minimal models pinned to their tables instead of loading the
#   application models, so their callbacks, scopes and validations are not run.
# * It does not call Decidim::Gamification.set_score, because that goes through
#   Decidim::Gamification::BadgeScorer, which publishes badge/level-up events and
#   enqueues notification jobs. A repair migration must not notify users nor
#   grant badges again.
# * It only reads grouped aggregates and writes with `update_all`.
#
# The `followers` badge is registered in decidim-core's engine with
# `badge.reset = ->(user) { user.followers.count }`, so its score is exactly the
# number of incoming follows. That equivalence is intentionally hardcoded here:
# using the badge definition would require loading the application user model
# and its callbacks.
#
# Run this migration during a maintenance window. Counts are read before the
# writes, so a follow created or destroyed while the migration runs can be
# overwritten with the stale value (count-then-write race).
class AlignFollowersBadgeScores < ActiveRecord::Migration[7.2]
  disable_ddl_transaction!

  BADGE_NAME = "followers"
  USER_TYPE = "Decidim::User"
  # User follows are stored as "Decidim::UserBaseEntity" because of the STI base
  # class, but "Decidim::User" is kept for records created before that changed.
  FOLLOWABLE_USER_TYPES = ["Decidim::UserBaseEntity", "Decidim::User"].freeze

  # Minimal models, pinned to their tables, to avoid loading application models
  # (and their callbacks, scopes and validations).
  class Follow < ApplicationRecord
    self.table_name = :decidim_follows
  end

  class User < ApplicationRecord
    self.table_name = :decidim_users
    # Users use STI, but this migration must not try to instantiate subclasses.
    self.inheritance_column = nil
  end

  class BadgeScore < ApplicationRecord
    self.table_name = :decidim_gamification_badge_scores
  end

  def up
    # One grouped count for every user that is followed at least once.
    follower_counts = Follow.where(decidim_followable_type: FOLLOWABLE_USER_TYPES)
                            .group(:decidim_followable_id)
                            .count

    # Grouped by user as well: the badge scores table has no unique index on
    # (user_id, badge_name), so a user may have more than one row.
    badge_scores = BadgeScore.where(badge_name: BADGE_NAME)
                             .pluck(:user_id, :value)
                             .group_by(&:first)
                             .transform_values { |rows| rows.map(&:last) }

    # Repair users with a followers badge score, incoming follows, or a stale
    # nonzero followers counter. Do not scan the whole users table.
    stale_counter_ids = User.where(type: USER_TYPE, deleted_at: nil)
                            .where.not(followers_count: 0)
                            .pluck(:id)
    target_ids = (follower_counts.keys + badge_scores.keys + stale_counter_ids).uniq
    return if target_ids.empty?

    users = User.where(id: target_ids, type: USER_TYPE, deleted_at: nil)
    total = users.count
    repaired_scores = 0
    repaired_counters = 0
    processed = 0

    Rails.logger.info("[AlignFollowersBadgeScores] Checking #{total} users")

    users.find_each do |user|
      processed += 1
      expected_score = follower_counts[user.id] || 0

      repaired_counters += 1 if repair_followers_count(user, expected_score)
      repaired_scores += 1 if repair_badge_score(user, expected_score, badge_scores[user.id])

      Rails.logger.info("[AlignFollowersBadgeScores] Processed #{processed}/#{total} users") if (processed % 100).zero?
    end

    Rails.logger.info(
      "[AlignFollowersBadgeScores] Repaired #{repaired_scores} badge scores and #{repaired_counters} followers counters"
    )
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def repair_followers_count(user, expected_score)
    return false if user.followers_count == expected_score

    User.where(id: user.id).update_all(followers_count: expected_score) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  def repair_badge_score(user, expected_score, current_scores)
    # Managed users do not earn badges, so leave their (unused) score alone.
    # Deleted users were already excluded from the scope in #up.
    return false if user.managed

    if current_scores.blank?
      # Do not create zero-value scores for stale-counter-only users.
      return false if expected_score.zero?

      BadgeScore.create!(user_id: user.id, badge_name: BADGE_NAME, value: expected_score)
      true
    elsif current_scores.any? { |value| value != expected_score }
      BadgeScore.where(user_id: user.id, badge_name: BADGE_NAME)
                .update_all(value: expected_score) # rubocop:disable Rails/SkipsModelValidations
      true
    else
      false
    end
  end
end

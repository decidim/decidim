# frozen_string_literal: true

class AddUniqueIndexToDecidimGamificationBadgeScores < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEX_NAME = "idx_gamification_badge_scores_user_and_badge"
  INDEX_COLUMNS = [:user_id, :badge_name].freeze

  def up
    deduplicate_badge_scores

    index = indexes(:decidim_gamification_badge_scores).find { |candidate| candidate.name == INDEX_NAME }

    return if valid_unique_index?(index)

    remove_index(:decidim_gamification_badge_scores, name: INDEX_NAME, algorithm: :concurrently) if index

    add_index :decidim_gamification_badge_scores, INDEX_COLUMNS, name: INDEX_NAME, unique: true, algorithm: :concurrently
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "The badge scores removed while deduplicating the table cannot be restored"
  end

  private

  def valid_unique_index?(index)
    return false unless index

    index.valid &&
      index.unique &&
      index.where.blank? &&
      index.columns == INDEX_COLUMNS.map(&:to_s)
  end

  # Keeps the highest score for each user and badge combination, dropping any
  # duplicate rows left behind by concurrent score updates.
  def deduplicate_badge_scores
    execute <<~SQL.squish
      DELETE FROM decidim_gamification_badge_scores
      WHERE id IN (
        SELECT id
        FROM (
          SELECT id,
                 ROW_NUMBER() OVER (
                   PARTITION BY user_id, badge_name
                   ORDER BY value DESC, id ASC
                 ) AS duplicate_number
          FROM decidim_gamification_badge_scores
        ) AS ranked_badge_scores
        WHERE duplicate_number > 1
      )
    SQL
  end
end

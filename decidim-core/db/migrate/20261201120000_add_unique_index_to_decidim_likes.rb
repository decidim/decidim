# frozen_string_literal: true

class AddUniqueIndexToDecidimLikes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEX_NAME = "idx_likes_rsrcs_and_authors"
  INDEX_COLUMNS = [:resource_type, :resource_id, :decidim_author_type, :decidim_author_id].freeze

  def up
    deduplicate_likes

    index = indexes(:decidim_likes).find { |candidate| candidate.name == INDEX_NAME }

    return if valid_unique_index?(index)

    remove_index(:decidim_likes, name: INDEX_NAME, algorithm: :concurrently) if index

    add_index :decidim_likes, INDEX_COLUMNS, name: INDEX_NAME, unique: true, algorithm: :concurrently
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "The likes removed while deduplicating the table cannot be restored"
  end

  private

  # An interrupted CREATE INDEX CONCURRENTLY leaves an invalid index behind, and
  # the name is also reused by a historical non-unique index. The index is only
  # considered in place when it is valid, unique, not partial and covers the
  # expected columns in the expected order.
  def valid_unique_index?(index)
    return false unless index

    index.valid &&
      index.unique &&
      index.where.blank? &&
      index.columns == INDEX_COLUMNS.map(&:to_s)
  end

  # Removes the duplicated likes keeping the oldest one for each resource and
  # author combination, and resets the likes counter of the affected resources.
  # The deletion and the counter repair share a transaction, so an interrupted
  # run cannot commit the deletions without repairing their counters.
  def deduplicate_likes
    transaction do
      affected_resources = delete_duplicated_likes

      affected_resources
        .reject { |resource_type, _resource_id| resource_type.blank? }
        .group_by(&:first)
        .each do |resource_type, resources|
          reset_likes_count(resource_type, resources.map(&:last))
        end
    end
  end

  # Deletes the duplicated likes and returns the distinct resources they
  # belonged to, so the counter repair cannot miss them when a previous run
  # was interrupted after deleting the rows.
  def delete_duplicated_likes
    select_rows(<<~SQL.squish)
      WITH deleted_likes AS (
        DELETE FROM decidim_likes
        WHERE id IN (
          SELECT id
          FROM (
            SELECT id,
                   ROW_NUMBER() OVER (
                     PARTITION BY resource_type, resource_id, decidim_author_type, decidim_author_id
                     ORDER BY created_at, id
                   ) AS duplicate_number
            FROM decidim_likes
          ) AS ranked_likes
          WHERE duplicate_number > 1
        )
        RETURNING resource_type, resource_id
      )
      SELECT DISTINCT resource_type, resource_id
      FROM deleted_likes
    SQL
  end

  def reset_likes_count(resource_type, resource_ids)
    model = resource_type.safe_constantize
    return unless model.is_a?(Class) && model < ActiveRecord::Base

    table_name = model.table_name
    return unless column_exists?(table_name, :likes_count)

    resource_ids.each_slice(1_000) do |ids|
      quoted_ids = ids.map { |id| quote(id) }.join(", ")

      # Lock the resources before counting and rewriting their counters, and keep
      # the lock until the transaction commits (see the ResetBudgetCounterCache
      # data migration). Otherwise a concurrent like or unlike could commit its
      # counter-cache increment between the count and this absolute write, and
      # the increment would be overwritten with a stale value.
      execute <<~SQL.squish
        SELECT id FROM #{quote_table_name(table_name)}
        WHERE id IN (#{quoted_ids})
        ORDER BY id
        FOR UPDATE
      SQL

      # Count with a correlated subquery instead of grouping the remaining likes,
      # so a resource whose likes were all removed concurrently is reset to 0.
      execute <<~SQL.squish
        UPDATE #{quote_table_name(table_name)} AS resources
        SET likes_count = (
          SELECT COUNT(*)
          FROM decidim_likes
          WHERE decidim_likes.resource_type = #{quote(resource_type)}
            AND decidim_likes.resource_id = resources.id
        )
        WHERE resources.id IN (#{quoted_ids})
      SQL
    end
  end
end

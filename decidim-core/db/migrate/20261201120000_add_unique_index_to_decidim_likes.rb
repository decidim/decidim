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
  def deduplicate_likes
    affected_resources = select_rows(<<~SQL.squish)
      SELECT DISTINCT resource_type, resource_id
      FROM decidim_likes
      GROUP BY resource_type, resource_id, decidim_author_type, decidim_author_id
      HAVING COUNT(*) > 1
    SQL
    return if affected_resources.empty?

    execute <<~SQL.squish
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
    SQL

    affected_resources
      .reject { |resource_type, _resource_id| resource_type.blank? }
      .group_by(&:first)
      .each do |resource_type, resources|
        reset_likes_count(resource_type, resources.map(&:last))
      end
  end

  def reset_likes_count(resource_type, resource_ids)
    model = resource_type.safe_constantize
    return unless model.is_a?(Class) && model < ActiveRecord::Base

    table_name = model.table_name
    return unless column_exists?(table_name, :likes_count)

    resource_ids.each_slice(1_000) do |ids|
      execute <<~SQL.squish
        UPDATE #{quote_table_name(table_name)} AS resources
        SET likes_count = counted_likes.likes_count
        FROM (
          SELECT resource_id, COUNT(*) AS likes_count
          FROM decidim_likes
          WHERE resource_type = #{quote(resource_type)}
            AND resource_id IN (#{ids.map { |id| quote(id) }.join(", ")})
          GROUP BY resource_id
        ) AS counted_likes
        WHERE resources.id = counted_likes.resource_id
      SQL
    end
  end
end

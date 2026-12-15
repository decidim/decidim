# frozen_string_literal: true

require "spec_helper"
require_relative "../../../db/migrate/20261201120000_add_unique_index_to_decidim_likes"

describe "AddUniqueIndexToDecidimLikes", type: :migration do
  include_context "with concurrency"

  let(:migration) { AddUniqueIndexToDecidimLikes.new }
  let(:index_name) { AddUniqueIndexToDecidimLikes::INDEX_NAME }
  let(:index_columns) { %w(resource_type resource_id decidim_author_type decidim_author_id) }
  let(:organization) { create(:organization) }
  let(:component) { create(:component, organization:, manifest_name: "dummy") }
  let(:resource) { create(:dummy_resource, component:) }
  let(:author) { create(:user, :confirmed, organization:) }
  let(:other_author) { create(:user, :confirmed, organization:) }

  before { remove_likes_index }
  after { restore_likes_index }

  describe "#migrate :up" do
    context "when there are duplicated likes" do
      before do
        create_like(author:, created_at: 3.days.ago)
        create_like(author:, created_at: 2.days.ago)
      end

      # The duplicated likes survive the rolled back migration, so they must be
      # removed before the unique index is restored.
      after { Decidim::Like.where(resource:).delete_all }

      it "keeps the oldest like" do
        oldest_like = Decidim::Like.where(resource:).order(:created_at, :id).first

        migration.migrate(:up)

        expect(Decidim::Like.where(resource:).pluck(:id)).to contain_exactly(oldest_like.id)
      end

      it "resets the likes counter of the resource" do
        expect(resource.reload.likes_count).to eq(2)

        migration.migrate(:up)

        expect(resource.reload.likes_count).to eq(1)
      end

      it "locks the resources before rewriting their counters" do
        queries = capture_queries { migration.migrate(:up) }

        lock = queries.index { |sql| sql.include?("FOR UPDATE") }
        write = queries.index { |sql| sql.include?("SET likes_count =") }

        expect(lock).not_to be_nil
        expect(write).not_to be_nil
        expect(lock).to be < write
      end

      context "when a like is created while the counters are repaired" do
        # The worker is released at the resource-lock step and the absolute counter write waits
        # for its insert, so the increment is always issued while the lock is held instead of
        # possibly finishing before the migration takes the lock.
        it "does not overwrite the concurrent counter-cache increment" do
          events = []
          mutex = Mutex.new
          lock = Queue.new
          in_flight = Queue.new

          allow(migration).to receive(:execute).and_wrap_original do |original, sql|
            original.call(sql)

            if sql.include?("FOR UPDATE")
              mutex.synchronize { events << :lock }
              lock.push(true)
              # The absolute write has to run while the concurrent like is still uncommitted, so
              # the count cannot already include it and the increment is the write at risk.
              wait_for(in_flight, "the counter write ran without a concurrent insert in flight")
            elsif sql.include?("SET likes_count =")
              mutex.synchronize { events << :counter_write }
            end
          end

          thread = Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do |connection|
              wait_for(lock, "the worker was not released at the resource-lock step")

              # A like creation writes the row and increments the counter cache in the same
              # transaction, so the increment blocks on the lock the migration already holds and
              # can only apply on top of the value the repair writes.
              connection.transaction do
                connection.execute(<<~SQL.squish)
                  INSERT INTO decidim_likes (resource_type, resource_id, decidim_author_type, decidim_author_id, created_at, updated_at)
                  VALUES (#{connection.quote(resource.class.name)}, #{resource.id}, #{connection.quote(other_author.class.name)}, #{other_author.id}, NOW(), NOW())
                SQL

                mutex.synchronize { events << :concurrent_insert }
                in_flight.push(true)

                connection.execute(
                  "UPDATE #{connection.quote_table_name(resource.class.table_name)} " \
                  "SET likes_count = COALESCE(likes_count, 0) + 1 WHERE id = #{resource.id}"
                )

                mutex.synchronize { events << :concurrent_increment }
              end
            end
          end

          migration.migrate(:up)
          thread.join

          expect(events).to eq([:lock, :concurrent_insert, :counter_write, :concurrent_increment])
          expect(resource.reload.likes_count).to eq(2)
        end
      end

      it "keeps the duplicated likes when repairing the counter fails" do
        allow(migration).to receive(:reset_likes_count).and_raise(ActiveRecord::StatementInvalid, "interrupted")

        expect { migration.migrate(:up) }.to raise_error(ActiveRecord::StatementInvalid)
        expect(Decidim::Like.where(resource:).count).to eq(2)
      end

      context "when the duplicated likes are gone when repairing the counters" do
        it "resets the likes counter of the resource to zero" do
          allow(migration).to receive(:delete_duplicated_likes) do
            Decidim::Like.where(resource:).delete_all
            [[resource.class.name, resource.id]]
          end

          migration.migrate(:up)

          expect(resource.reload.likes_count).to eq(0)
        end
      end
    end

    context "when there are likes from different authors" do
      before do
        create_like(author:, created_at: 2.days.ago)
        create_like(author: other_author, created_at: 1.day.ago)
      end

      it "keeps them all and resets the likes counter of the resource" do
        migration.migrate(:up)

        expect(Decidim::Like.where(resource:).count).to eq(2)
        expect(resource.reload.likes_count).to eq(2)
      end
    end

    it "adds a unique index on the like columns" do
      migration.migrate(:up)

      index = connection.indexes(:decidim_likes).find { |candidate| candidate.name == index_name }

      expect(index.columns).to eq(index_columns)
      expect(index.unique).to be(true)
    end

    it "rejects duplicated likes at the database level" do
      create_like(author:, created_at: 2.days.ago)

      migration.migrate(:up)

      expect do
        create_like(author:, created_at: 1.day.ago)
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end

    context "when an invalid index with the expected name already exists" do
      before do
        create_like(author:, created_at: 2.days.ago)
        create_like(author:, created_at: 1.day.ago)

        expect do
          connection.execute(<<~SQL.squish)
            CREATE UNIQUE INDEX CONCURRENTLY #{index_name}
            ON decidim_likes (#{index_columns.join(", ")})
          SQL
        end.to raise_error(ActiveRecord::RecordNotUnique)
      end

      it "replaces it with a valid unique index and deduplicates the likes" do
        migration.migrate(:up)

        index = connection.indexes(:decidim_likes).find { |candidate| candidate.name == index_name }

        expect(index.valid).to be(true)
        expect(index.unique).to be(true)
        expect(index.columns).to eq(index_columns)
        expect(Decidim::Like.where(resource:).count).to eq(1)
      end
    end
  end

  describe "#migrate :down" do
    it "raises an irreversible migration error" do
      expect { migration.migrate(:down) }.to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end

  private

  def create_like(author:, created_at:)
    build(:like, resource:, author:, created_at:, updated_at: created_at).save!(validate: false)
  end

  # Bounded wait for a coordination event, so an example that never reaches the overlap fails
  # with this message instead of hanging the test suite.
  def wait_for(queue, message, timeout: 5)
    Timeout.timeout(timeout) { queue.pop }
  rescue Timeout::Error
    raise message
  end

  def capture_queries
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") { |_, _, _, _, data| queries << data[:sql] }
    yield
    queries
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  def remove_likes_index
    return unless connection.index_exists?(:decidim_likes, name: index_name)

    connection.remove_index(:decidim_likes, name: index_name)
  end

  # Always recreate the index so that a failed example cannot leave the test
  # database with an invalid, non-unique or partial index under this name.
  def restore_likes_index
    remove_likes_index

    connection.add_index(
      :decidim_likes,
      AddUniqueIndexToDecidimLikes::INDEX_COLUMNS,
      name: index_name,
      unique: true,
      algorithm: :concurrently
    )
  end

  def connection
    ActiveRecord::Base.connection
  end
end

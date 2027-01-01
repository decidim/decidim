# frozen_string_literal: true

require "spec_helper"
require_relative "../../../db/migrate/20261221120000_add_unique_index_to_decidim_gamification_badge_scores"

describe "AddUniqueIndexToDecidimGamificationBadgeScores", type: :migration do
  include_context "with concurrency"

  let(:migration) { AddUniqueIndexToDecidimGamificationBadgeScores.new }
  let(:index_name) { AddUniqueIndexToDecidimGamificationBadgeScores::INDEX_NAME }
  let(:index_columns) { %w(user_id badge_name) }
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :confirmed, organization:) }
  let(:other_user) { create(:user, :confirmed, organization:) }

  before { remove_badge_scores_index }
  after { restore_badge_scores_index }

  describe "#migrate :up" do
    context "when there are duplicated badge scores" do
      before do
        create_badge_score(user:, badge_name: "followers", value: 2)
        create_badge_score(user:, badge_name: "followers", value: 5)
      end

      # The duplicated scores survive the rolled back migration, so they must
      # be removed before the unique index is restored.
      after { Decidim::Gamification::BadgeScore.where(user:).delete_all }

      it "keeps the highest score" do
        migration.migrate(:up)

        expect(Decidim::Gamification::BadgeScore.where(user:, badge_name: "followers").pluck(:value)).to eq([5])
      end

      it "keeps scores for different badges and users" do
        create_badge_score(user:, badge_name: "proposals", value: 3)
        create_badge_score(user: other_user, badge_name: "followers", value: 1)

        migration.migrate(:up)

        expect(Decidim::Gamification::BadgeScore.where(user:, badge_name: "proposals").pluck(:value)).to eq([3])
        expect(Decidim::Gamification::BadgeScore.where(user: other_user, badge_name: "followers").pluck(:value)).to eq([1])
      end
    end

    it "adds a unique index on the user and badge columns" do
      migration.migrate(:up)

      index = connection.indexes(:decidim_gamification_badge_scores).find { |candidate| candidate.name == index_name }

      expect(index.columns).to eq(index_columns)
      expect(index.unique).to be(true)
    end

    it "rejects duplicated badge scores at the database level" do
      create_badge_score(user:, badge_name: "followers", value: 1)

      migration.migrate(:up)

      expect do
        create_badge_score(user:, badge_name: "followers", value: 2)
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end

    context "when an invalid index with the expected name already exists" do
      before do
        create_badge_score(user:, badge_name: "followers", value: 2)
        create_badge_score(user:, badge_name: "followers", value: 5)

        expect do
          connection.execute(<<~SQL.squish)
            CREATE UNIQUE INDEX CONCURRENTLY #{index_name}
            ON decidim_gamification_badge_scores (#{index_columns.join(", ")})
          SQL
        end.to raise_error(ActiveRecord::RecordNotUnique)
      end

      after { Decidim::Gamification::BadgeScore.where(user:).delete_all }

      it "replaces it with a valid unique index and deduplicates the scores" do
        migration.migrate(:up)

        index = connection.indexes(:decidim_gamification_badge_scores).find { |candidate| candidate.name == index_name }

        expect(index.valid).to be(true)
        expect(index.unique).to be(true)
        expect(index.columns).to eq(index_columns)
        expect(Decidim::Gamification::BadgeScore.where(user:, badge_name: "followers").pluck(:value)).to eq([5])
      end
    end
  end

  describe "#migrate :down" do
    it "raises an irreversible migration error" do
      expect { migration.migrate(:down) }.to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end

  private

  def create_badge_score(user:, badge_name:, value:)
    # rubocop:disable-next Rails/SkipsModelValidations
    Decidim::Gamification::BadgeScore.insert_all!(
      [{ user_id: user.id, badge_name:, value: }]
    )
  end

  def remove_badge_scores_index
    connection.indexes(:decidim_gamification_badge_scores).each do |index|
      next unless index.unique
      next unless index.columns.sort == index_columns.sort

      connection.remove_index(:decidim_gamification_badge_scores, name: index.name, algorithm: :concurrently)
    end
  end

  def restore_badge_scores_index
    remove_badge_scores_index

    connection.add_index(
      :decidim_gamification_badge_scores,
      AddUniqueIndexToDecidimGamificationBadgeScores::INDEX_COLUMNS,
      name: index_name,
      unique: true,
      algorithm: :concurrently
    )
  end

  def connection
    ActiveRecord::Base.connection
  end
end

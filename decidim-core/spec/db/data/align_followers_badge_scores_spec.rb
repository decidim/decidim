# frozen_string_literal: true

require "spec_helper"

require "./db/data/20260930112134_align_followers_badge_scores"

describe AlignFollowersBadgeScores do
  let(:migrator) do
    described_class.new.tap do |migration|
      migration.verbose = false
    end
  end

  let(:organization) { create(:organization) }

  def create_badge_score(user, value)
    Decidim::Gamification::BadgeScore.create!(
      user:,
      badge_name: "followers",
      value:
    )
  end

  def badge_score_for(user)
    Decidim::Gamification::BadgeScore.find_by(user:, badge_name: "followers")
  end

  describe "#up" do
    context "when a user keeps an inflated score with no followers" do
      let!(:user) { create(:user, organization:) }
      let!(:badge_score) { create_badge_score(user, 5) }

      it "drops the score to the real follower count" do
        expect { migrator.migrate(:up) }
          .to change { badge_score.reload.value }
          .from(5)
          .to(0)
      end
    end

    context "when the followers count is stale" do
      let!(:user) { create(:user, organization:) }
      let!(:followers) { create_list(:user, 2, organization:) }

      before do
        followers.each { |follower| create(:follow, user: follower, followable: user) }
        user.update_column(:followers_count, 99) # rubocop:disable Rails/SkipsModelValidations
      end

      it "resyncs followers_count from the follows table" do
        expect { migrator.migrate(:up) }
          .to change { user.reload.followers_count }
          .from(99)
          .to(user.followers.count)
      end

      it "keeps the badge score in sync with the follower count" do
        migrator.migrate(:up)

        expect(badge_score_for(user).value).to eq(2)
      end
    end

    context "when the badge score does not exist" do
      let!(:user) { create(:user, organization:) }
      let!(:follower) { create(:user, organization:) }

      before do
        create(:follow, user: follower, followable: user)
        Decidim::Gamification::BadgeScore.where(user:, badge_name: "followers").delete_all
      end

      it "creates the score with the real follower count" do
        expect { migrator.migrate(:up) }
          .to change(Decidim::Gamification::BadgeScore, :count).by(1)

        expect(badge_score_for(user).value).to eq(1)
      end
    end

    context "when the badge score is already correct" do
      let!(:user) { create(:user, organization:) }
      let!(:follower) { create(:user, organization:) }

      before do
        create(:follow, user: follower, followable: user)
        create_badge_score(user, 1)
      end

      it "does not change the score" do
        badge_score = badge_score_for(user)

        expect { migrator.migrate(:up) }.not_to(change { badge_score.reload.value })
      end

      it "does not create additional scores" do
        expect { migrator.migrate(:up) }
          .not_to(change { Decidim::Gamification::BadgeScore.where(user:, badge_name: "followers").count })
      end
    end

    context "when the user is managed" do
      let!(:user) { create(:user, :managed, organization:) }
      let!(:badge_score) { create_badge_score(user, 5) }

      it "does not repair the badge score" do
        expect { migrator.migrate(:up) }.not_to(change { badge_score.reload.value })
      end
    end

    context "when the user is deleted" do
      let!(:user) { create(:user, :deleted, organization:) }
      let!(:badge_score) { create_badge_score(user, 5) }

      it "does not repair the badge score" do
        expect { migrator.migrate(:up) }.not_to(change { badge_score.reload.value })
      end
    end

    context "when the user has neither a badge score nor incoming follows" do
      let!(:user) { create(:user, organization:) }

      before do
        user.update_column(:followers_count, 99) # rubocop:disable Rails/SkipsModelValidations
      end

      it "resets the stale followers counter to zero" do
        expect { migrator.migrate(:up) }
          .to change { user.reload.followers_count }
          .from(99)
          .to(0)
      end

      it "does not create a zero-value badge score" do
        expect { migrator.migrate(:up) }.not_to change(Decidim::Gamification::BadgeScore, :count)
      end
    end

    context "when run twice" do
      let!(:user) { create(:user, organization:) }
      let!(:follower) { create(:user, organization:) }

      before do
        create(:follow, user: follower, followable: user)
        create_badge_score(user, 5)
        user.update_column(:followers_count, 42) # rubocop:disable Rails/SkipsModelValidations
      end

      it "repairs the data only once" do
        migrator.migrate(:up)
        migrator.migrate(:up)

        expect(badge_score_for(user).value).to eq(1)
        expect(user.reload.followers_count).to eq(1)
        expect(
          Decidim::Gamification::BadgeScore.where(user:, badge_name: "followers").count
        ).to eq(1)
      end
    end

    context "when repairing scores" do
      let!(:user) { create(:user, organization:) }
      let!(:badge_score) { create_badge_score(user, 5) }

      it "does not publish gamification events" do
        expect { migrator.migrate(:up) }.not_to have_enqueued_job(Decidim::EventPublisherJob)
      end
    end
  end

  describe "#down" do
    it "raises ActiveRecord::IrreversibleMigration" do
      expect { migrator.migrate(:down) }
        .to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end
end

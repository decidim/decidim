# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe CreateFollow do
    let!(:organization) { create(:organization) }
    let!(:user1) { create(:user, organization:) }
    let!(:user2) { create(:user, organization:) }

    let(:form) { double(followable: user2, invalid?: false, current_user: user1) }

    it "creates a follow" do
      expect { described_class.new(form).call }.to broadcast(:ok)
      expect(user2.reload.followers).to include(user1)
      expect(user2.follows_count).to eq(1)
    end

    it "increments the user's score" do
      described_class.new(form).call

      expect(Decidim::Gamification.status_for(user1, :followers).score).to eq(0)
      expect(Decidim::Gamification.status_for(user2, :followers).score).to eq(1)
    end

    context "when the user is already following the item" do
      let!(:follow) { create(:follow, followable: user2, user: user1) }

      it "does not raise a validation error" do
        expect { described_class.new(form).call }.to broadcast(:ok)
        expect(user2.reload.followers).to include(user1)
        expect(user2.follows_count).to eq(1)
      end

      it "does not increment the score again" do
        described_class.new(form).call

        expect { described_class.new(form).call }
          .not_to(change { Decidim::Gamification.status_for(user2, :followers).score })
        expect(Decidim::Gamification.status_for(user2, :followers).score).to eq(1)
      end
    end

    context "when follow requests overlap" do
      include_context "with concurrency"

      let!(:other_user) { create(:user, organization:) }
      let!(:follow) { create(:follow, followable: user2, user: user1) }

      it "keeps the badge score aligned with the remaining follows" do
        followable_id = user2.id
        creator_id = other_user.id
        follow_id = follow.id
        ready = Queue.new
        start = Queue.new

        threads = [
          Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do
              ready.push(true)
              start.pop
              create_form = double(
                followable: Decidim::User.find(followable_id),
                invalid?: false,
                current_user: Decidim::User.find(creator_id)
              )
              CreateFollow.new(create_form).call
            end
          end,
          Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do
              ready.push(true)
              start.pop
              delete_form = double(follow: Decidim::Follow.find(follow_id), invalid?: false)
              DeleteFollow.new(delete_form).call
            end
          end
        ]

        2.times { ready.pop }
        2.times { start.push(true) }
        threads.each(&:join)

        remaining_follows = Decidim::Follow.where(followable: user2).count
        expect(remaining_follows).to eq(1)
        expect(Decidim::Gamification.status_for(user2.reload, :followers).score).to eq(remaining_follows)
      end
    end
  end
end

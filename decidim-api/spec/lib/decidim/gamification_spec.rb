# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Gamification do
    # The API user is a machine account: a `Decidim::UserBaseEntity` which is not a `Decidim::User`, so it
    # is not badge-eligible. Scoring it raised "Invalid badge for this UserBase type", and because the
    # commands which score the author run inside the transaction that created the record, the record was
    # rolled back while the file sent in the same request stayed in storage as an orphan blob.
    let(:api_user) { create(:api_user) }

    it "does not score a machine account" do
      expect { Gamification.increment_score(api_user, :test) }.not_to raise_error
      expect(Gamification.status_for(api_user, :test).score).to eq(0)
    end

    it "keeps the scorer strict for a model which is not valid for the badge" do
      badge = Gamification.find_badge(:test)
      expect { Gamification::BadgeScorer.new(api_user, badge) }.to raise_error("Invalid badge for this UserBase type")
    end
  end
end

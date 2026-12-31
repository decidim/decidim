# frozen_string_literal: true

require "spec_helper"

describe "rake decidim_proposals:upgrade:set_categories", type: :task do
  context "when executing task" do
    it "does not throw an exception" do
      expect { task.execute }.not_to raise_exception
    end
  end

  context "when there are no errors" do
    before do
      # The records are created one by one, so there is nothing to eager load; the coauthorship
      # validation and the polymorphic amendment associations are read once per proposal.
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :component
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :amended
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :amendable
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :emendations
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :moderation
    end

    let!(:component) { create(:proposal_component, :with_amendments_enabled) }

    let(:category) { create(:category, participatory_space: component.participatory_space) }
    let(:proposal) { create(:proposal, component:, category:) }
    let!(:proposal_amendment) { create_list(:proposal_amendment, 2, amendable: proposal) }

    it "sets the category" do
      expect { task.execute }.to change(Decidim::Categorization, :count).by(2)
    end
  end
end

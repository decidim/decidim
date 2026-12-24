# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Proposals
    describe ProposalInputFilter, type: :graphql do
      include_context "with a graphql class type"

      let(:type_class) { Decidim::Proposals::ProposalsType }

      let(:model) { create(:proposal_component) }
      let!(:models) { create_list(:proposal, 3, :published, component: model) }

      before do
        # Every proposal in the connection is checked for `hidden?`, which reads its moderation; the
        # association is polymorphic, so it cannot be eager loaded and is read one by one by design.
        ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :moderation
      end

      context "when filtered by published_at" do
        include_examples "connection has before/since input filter", "proposals", "published"
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Proposals
    describe ProposalForm do
      it_behaves_like "a proposal form", i18n: false, admin: false

      describe "#map_model" do
        subject(:form) do
          described_class.from_model(proposal).with_context(
            current_component: component,
            current_organization: organization,
            current_participatory_space: participatory_space
          )
        end

        let(:organization) { create(:organization, available_locales: [:en]) }
        let(:participatory_space) { create(:participatory_process, :with_phases, organization:) }
        let(:component) { create(:proposal_component, :with_proposal_length, participatory_space:, organization:, proposal_length: 100) }
        let(:blocked_user) { create(:user, :confirmed, :blocked, organization:) }
        let(:proposal) do
          create(
            :proposal,
            component:,
            body: { en: "This body has enough text to fit the limit when references are ignored in edits #{blocked_user.to_global_id}" }
          )
        end

        it "keeps the reference to a hidden same-organization user" do
          expect(form.body).to include(blocked_user.to_global_id.to_s)
          expect(form.body).not_to include(blocked_user.nickname)
        end

        it "does not count preserved references toward the body length limit" do
          expect(form.body.length).to be > component.settings.proposal_length
          expect(form).to be_valid
        end
      end

      describe "body length validation" do
        subject(:form) do
          described_class.from_params(params).with_context(
            current_component: component,
            current_organization: organization,
            current_participatory_space: participatory_space
          )
        end

        let(:organization) { create(:organization, available_locales: [:en]) }
        let(:participatory_space) { create(:participatory_process, :with_phases, organization:) }
        let(:component) { create(:proposal_component, :with_proposal_length, participatory_space:, organization:, proposal_length: 100) }
        let(:author) { create(:user, :confirmed, organization:) }
        let(:params) do
          {
            title: "This title is long enough",
            body: "#{"a" * 80} gid://decidim/Decidim::Unknown/123",
            author:
          }
        end

        it "counts unsupported Global ID literals toward the limit" do
          expect(form).to be_invalid
        end
      end
    end
  end
end

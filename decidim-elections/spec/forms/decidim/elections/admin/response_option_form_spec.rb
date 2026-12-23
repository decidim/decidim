# frozen_string_literal: true

require "spec_helper"
require "decidim/dev/test/form_to_param_shared_examples"

module Decidim
  module Elections
    module Admin
      describe ResponseOptionForm do
        subject do
          described_class.from_params(
            response_option: attributes
          ).with_context(current_organization: organization)
        end

        let(:organization) { create(:organization) }

        let(:attributes) do
          {
            body_en: "Body en",
            body_ca: "Body ca",
            body_es: "Body es"
          }
        end

        context "when everything is OK" do
          it { is_expected.to be_valid }
        end

        context "when the main body is not present" do
          before { attributes[:body_en] = "" }

          it { is_expected.not_to be_valid }
        end

        context "when deleted is true" do
          before do
            attributes[:deleted] = true
            attributes[:body_en] = ""
          end

          it { is_expected.to be_valid }
        end

        context "when a candidate proposal ID is provided" do
          let(:proposal_component) { create(:proposal_component, organization:) }
          let(:proposal) { create(:proposal, component: proposal_component) }
          before { attributes[:proposal_id] = proposal.id }

          it { is_expected.to be_valid }
        end

        context "when listing candidate proposals" do
          let(:proposal_component) { create(:proposal_component, organization:) }
          let!(:proposal) { create(:proposal, component: proposal_component) }
          let!(:untitled_proposal) { create(:proposal, component: proposal_component, title: {}) }

          it "does not require a direct component organization accessor" do
            expect(subject.candidate_proposals).to include(proposal)
            expect(subject.candidate_proposals).not_to include(untitled_proposal)
          end

          it "provides a stable text label" do
            expect(subject.candidate_proposal_label(proposal)).to be_present
          end

          it "returns an empty list without an organization context" do
            blank_form = described_class.from_params(response_option: attributes)

            expect(blank_form.candidate_proposals).to eq([])
          end
        end

        context "when the candidate proposal does not exist" do
          before { attributes[:proposal_id] = 999_999_999 }

          it { is_expected.not_to be_valid }
        end

        it_behaves_like "form to param", default_id: "questionnaire-question-response-option-id"
      end
    end
  end
end

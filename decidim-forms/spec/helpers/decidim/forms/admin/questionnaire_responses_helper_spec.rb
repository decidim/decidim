# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    module Admin
      describe QuestionnaireResponsesHelper do
        let(:questionnaire) { create(:questionnaire) }
        let(:question_type) { "short_response" }
        let!(:question) { create(:questionnaire_question, questionnaire:, question_type:) }
        let(:submission) { create(:submission, questionnaire:) }
        let(:participant) { QuestionnaireParticipantPresenter.new(participant: submission) }

        before { helper.extend(Decidim::TranslationsHelper) }

        describe "#first_table_th" do
          it "returns the body of the first short response question" do
            expect(helper.first_table_th(participant)).to eq(translated(question.body))
          end

          context "when the questionnaire has no short response question" do
            let(:question_type) { "long_response" }

            it "returns the user identifier label" do
              expect(helper.first_table_th(participant)).to eq("User identifier")
            end
          end
        end

        describe "#first_table_td" do
          it "returns the text of the first short response" do
            create(:response, questionnaire:, question:, submission:, body: "mine")
            expect(helper.first_table_td(participant)).to eq("mine")
          end

          it "falls back to the session token" do
            expect(helper.first_table_td(participant)).to eq(submission.session_token)
          end
        end

        describe "#display_percentage" do
          context "when given a number" do
            let(:number) { 84.64 }

            it "displays the number formatted as percentage with no decimals" do
              expect(helper.display_percentage(number)).to eq("85%")
            end
          end
        end
      end
    end
  end
end

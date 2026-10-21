# frozen_string_literal: true

require "spec_helper"

module Decidim::Demographics
  describe PublishResponsesHelper do
    describe "#chart_for_question" do
      let(:question) { create(:questionnaire_question, question_type: "multiple_option") }
      let(:questionnaire) { question.questionnaire }
      let!(:option_a) { create(:response_option, question:, body: { "en" => "Option A" }) }
      let!(:option_b) { create(:response_option, question:, body: { "en" => "Option B" }) }

      before do
        create(:response_choice, response: create(:response, questionnaire:, question:), response_option: option_a, matrix_row: nil)

        response = create(:response, questionnaire:, question:)
        [option_a, option_b].each do |response_option|
          create(:response_choice, response:, response_option:, matrix_row: nil)
        end
      end

      it "counts every selected option, not the combination of options of each response" do
        expect(helper).to receive(:column_chart).with({ "Option A" => 2, "Option B" => 1 }, download: true)

        helper.chart_for_question(question.id)
      end
    end
  end
end

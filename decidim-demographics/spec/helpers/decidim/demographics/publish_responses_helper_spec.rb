# frozen_string_literal: true

require "spec_helper"

module Decidim::Demographics
  describe PublishResponsesHelper do
    describe "#chart_for_question" do
      let(:question) { create(:questionnaire_question, question_type:) }
      let(:questionnaire) { question.questionnaire }
      let!(:option_a) { create(:response_option, question:, body: { "en" => "Option A" }) }
      let!(:option_b) { create(:response_option, question:, body: { "en" => "Option B" }) }

      context "when the question type is multiple_option" do
        let(:question_type) { "multiple_option" }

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

      context "when the question type is sorting" do
        let(:question_type) { "sorting" }

        before do
          2.times { create(:response, questionnaire:, question:, value: [{ "option" => option_b.id }, { "option" => option_a.id }]) }
        end

        it "ranks every option by the stored order" do
          expect(helper).to receive(:bar_chart).with([{ name: 1, data: [["Option B", 2]] }, { name: 2, data: [["Option A", 2]] }], stacked: true, download: true)

          helper.chart_for_question(question.id)
        end
      end
    end
  end
end

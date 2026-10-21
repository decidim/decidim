# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Exporters::FormPDF do
    subject { described_class.new(participants, Decidim::Forms::UserResponsesSerializer) }

    let(:questionnaire) { create(:questionnaire, :with_all_questions) }
    let(:participants) { create_list(:submission, 4, questionnaire:) }

    before do
      participants.first(3).each do |submission|
        questionnaire.questions.each do |question|
          response = create(:response, questionnaire:, question:, submission:, user: submission.user)
          create(:response_choice, response:, response_option: question.response_options.first) if question.multiple_choice?
        end
      end
    end

    describe "#export" do
      it "exports the collection to a pdf" do
        export_data = subject.export
        expect(export_data.read).to match("%PDF-1.5")
      end
    end
  end
end

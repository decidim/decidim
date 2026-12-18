# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Surveys
    describe UserResponsesSerializer do
      subject { described_class.new(response.reload) }

      let(:questionnaire) { create(:questionnaire) }
      let(:user) { create(:user, organization: questionnaire.questionnaire_for.organization) }
      let(:submission) { create(:submission, questionnaire:, user:, ip_hash: "hashed-ip") }
      let(:question) { create(:questionnaire_question, questionnaire:, position: 3) }
      let(:response) { create(:response, questionnaire:, question:, user:, submission:) }

      describe "#serialize" do
        let(:serialized) { subject.serialize }

        it "includes the submission data" do
          expect(serialized).to include(
            id: submission.session_token,
            created_at: submission.created_at,
            ip_hash: "hashed-ip",
            user_status: "Registered participant"
          )
        end

        it "includes the question with its position" do
          expect(serialized).to include(question: "3. #{translated(question.body)}")
        end

        it "includes the text response" do
          expect(serialized).to include(body: response.value)
        end

        context "when the submission is unregistered" do
          before { submission.update!(user: nil) }

          it "marks the user as unregistered" do
            expect(serialized).to include(user_status: "Unregistered participant")
          end
        end

        context "when question is multiple choice" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "multiple_option") }
          let(:response_options) { create_list(:response_option, 2, question:) }

          before { response_options.each { |response_option| create(:response_choice, response:, response_option:) } }

          it "joins the current labels of the chosen options" do
            expect(serialized).to include(body: response_options.map { |response_option| translated(response_option.body) }.join(", "))
          end
        end

        context "when the question and its options are not translated" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "single_option", position: 3, body: { "ca" => "", "en" => "Colour" }) }
          let(:response_option) { create(:response_option, question:, body: { "ca" => "", "en" => "Red" }) }

          before { create(:response_choice, response:, response_option:) }

          it "uses the default language of the organization" do
            expect(I18n.with_locale(:ca) { serialized }).to include(question: "3. Colour", body: "Red")
          end
        end

        context "when question is single choice with free text" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "single_option") }
          let(:response_option) { create(:response_option, :free_text_enabled, question:) }

          before { create(:response_choice, response:, response_option:, custom_body: "Free text") }

          it "includes only the label of the chosen option" do
            expect(serialized).to include(body: translated(response_option.body))
          end
        end

        context "when question is a matrix" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "matrix_single") }
          let(:response_options) { create_list(:response_option, 2, question:) }
          let(:matrix_rows) { create_list(:question_matrix_row, 2, question:) }

          before do
            matrix_rows.zip(response_options).each { |matrix_row, response_option| create(:response_choice, response:, response_option:, matrix_row:) }
          end

          it "joins the labels of the options chosen in each row" do
            expect(serialized).to include(body: response_options.map { |response_option| translated(response_option.body) }.join(", "))
          end
        end

        context "when question is files" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "files") }
          let(:response) { create(:response, :with_attachments, questionnaire:, question:, user:, submission:) }

          it "leaves the body empty" do
            expect(serialized).to include(body: "")
          end
        end
      end
    end
  end
end

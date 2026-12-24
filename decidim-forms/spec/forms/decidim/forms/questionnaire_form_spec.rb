# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe QuestionnaireForm do
      subject do
        described_class.from_model(questionnaire).with_context(context)
      end

      let!(:questionnaire) { create(:questionnaire) }
      let!(:question) { create(:questionnaire_question, questionnaire:) }
      let(:current_user) { create(:user) }
      let(:session_token) { "some-token" }
      let(:context) do
        {
          session_token:
        }
      end

      it "builds empty responses for each question" do
        expect(subject.responses.length).to eq(1)
      end

      context "when tos_agreement is not accepted" do
        it { is_expected.not_to be_valid }
      end

      context "when tos_agreement is accepted" do
        before do
          subject.tos_agreement = true
        end

        context "and no token is present" do
          let(:session_token) { nil }

          it { is_expected.not_to be_valid }
        end

        context "and token is present" do
          let(:ip_hash) { nil }

          it { is_expected.to be_valid }
        end
      end

      describe "#add_responses!" do
        let(:context) { { current_user:, session_token: } }
        let(:current_user) { create(:user, organization: questionnaire.questionnaire_for.organization) }

        before do
          # The responses eager load the matrix rows of their questions, which are not read when the question is not a matrix question.
          Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::Forms::Question", association: :matrix_rows
        end

        it "prefills from the latest duplicate of a question" do
          submission = create(:submission, questionnaire:, user: current_user)
          create(:response, questionnaire:, question:, user: current_user, submission:, body: "old")
          create(:response, questionnaire:, question:, user: current_user, submission:, body: "latest")

          subject.add_responses!(questionnaire:, session_token:)

          expect(subject.responses.sole.body).to eq("latest")
        end

        it "prefills the submission of the user whatever its session token" do
          submission = create(:submission, questionnaire:, user: current_user, session_token: "legacy-token")
          create(:response, questionnaire:, question:, user: current_user, submission:, body: "legacy")

          subject.add_responses!(questionnaire:, session_token:)

          expect(subject.responses.sole.body).to eq("legacy")
        end

        it "loads the files of the responses" do
          submission = create(:submission, questionnaire:, user: current_user)
          create(:response, :with_attachments, questionnaire:, question:, user: current_user, submission:)

          subject.add_responses!(questionnaire:, session_token:)

          expect(subject.responses.sole.attachments.map { |attachment| attachment.association(:file_attachment) }).to all(be_loaded)
        end

        it "builds an empty response when nothing was submitted" do
          subject.add_responses!(questionnaire:, session_token:)

          expect(subject.responses.sole.body).to be_nil
        end
      end

      describe "responses_by_step" do
        let!(:separator) { create(:questionnaire_question, questionnaire:, position: 1, question_type: :separator) }
        let!(:question2) { create(:questionnaire_question, questionnaire:, position: 2) }

        it "groups responses by their step" do
          result = subject.responses_by_step.map { |step| step.map(&:question_id) }

          expect(result).to eq(
            [
              [question.id.to_s],
              [question2.id.to_s]
            ]
          )
        end

        context "with no questions" do
          before do
            questionnaire.questions.delete_all
          end

          it "returns an empty spec" do
            result = subject.responses_by_step

            expect(result).to eq([])
          end
        end
      end

      describe "total_steps" do
        let!(:separator) { create(:questionnaire_question, questionnaire:, position: 1, question_type: :separator) }
        let!(:question2) { create(:questionnaire_question, questionnaire:, position: 2) }

        it "counts the total steps" do
          expect(subject.total_steps).to eq 2
        end
      end
    end
  end
end

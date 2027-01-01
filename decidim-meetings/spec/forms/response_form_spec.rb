# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Meetings
    describe ResponseForm do
      subject do
        described_class.from_model(response).with_context(context)
      end

      let(:current_organization) { create(:organization) }
      let(:user) { create(:user, organization: meeting_component.organization) }
      let(:meeting_component) { create(:meeting_component) }
      let(:meeting) { create(:meeting, component: meeting_component) }
      let(:poll) { create(:poll, meeting:) }
      let(:questionnaire) { create(:meetings_poll_questionnaire, questionnaire_for: poll) }
      let(:question_type) { "multiple_option" }
      let(:max_choices) { nil }

      let!(:question) do
        create(
          :meetings_poll_question,
          questionnaire:,
          question_type:,
          max_choices:
        )
      end

      let!(:response) { build(:meetings_poll_response, user:, questionnaire:, question:) }

      # The choices are checked against the question's own options, so the specs use their
      # real ids instead of arbitrary ones.
      let(:option_ids) { question.response_options.map(&:id) }

      let(:context) do
        {
          question_id: question.id
        }
      end

      context "when question type is multiple choice" do
        it "is valid when the selected options belong to the question" do
          subject.choices = [
            { "response_option_id" => option_ids[0], "body" => "foo" },
            { "response_option_id" => option_ids[1], "body" => "bar" }
          ]

          expect(subject).to be_valid
        end

        it "is not valid if choices are empty" do
          subject.choices = []
          expect(subject).not_to be_valid
        end

        it "is not valid when the choice belongs to an option of another question" do
          other_question = create(:meetings_poll_question, questionnaire:, question_type:)

          subject.choices = [
            { "response_option_id" => other_question.response_options.first.id, "body" => "foo" }
          ]

          expect(subject).not_to be_valid
          expect(subject.errors[:choices]).to be_present
        end
      end

      context "when the question has max_choices set" do
        let(:max_choices) { 2 }

        it "is valid if few enough options checked" do
          subject.choices = [
            { "response_option_id" => option_ids[0], "body" => "foo" },
            { "response_option_id" => option_ids[1], "body" => "bar" }
          ]

          expect(subject).to be_valid
        end

        it "is not valid if too many options checked" do
          subject.choices = [
            { "response_option_id" => option_ids[0], "body" => "foo" },
            { "response_option_id" => option_ids[1], "body" => "bar" },
            { "response_option_id" => option_ids[2], "body" => "baz" }
          ]

          expect(subject).not_to be_valid
        end
      end
    end
  end
end

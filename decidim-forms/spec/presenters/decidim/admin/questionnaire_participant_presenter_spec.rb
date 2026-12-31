# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Forms::Admin::QuestionnaireParticipantPresenter, type: :helper do
    subject { described_class.new(participant: submission) }

    let(:questionnaire) { create(:questionnaire) }
    let(:user) { create(:user, organization: questionnaire.questionnaire_for.organization) }
    let(:submission) { create(:submission, questionnaire:, user:) }
    let!(:short_question) { create(:questionnaire_question, questionnaire:, position: 1) }
    let!(:separator) { create(:questionnaire_question, :separator, questionnaire:, position: 2) }
    let!(:long_question) { create(:questionnaire_question, questionnaire:, position: 3, question_type: "long_response") }
    let!(:title) { create(:questionnaire_question, :title_and_description, questionnaire:, position: 4) }
    let!(:option_question) { create(:questionnaire_question, questionnaire:, position: 5, question_type: "single_option") }
    let!(:files_question) { create(:questionnaire_question, questionnaire:, position: 6, question_type: "files") }
    let!(:short_response) { create(:response, questionnaire:, question: short_question, submission:, user:) }
    let!(:long_response) { create(:response, questionnaire:, question: long_question, submission:, user:) }

    describe "#ip_hash" do
      it "returns the ip hash of the submission" do
        submission.update!(ip_hash: "some ip")
        expect(subject.ip_hash).to eq("some ip")
      end

      it "returns a hyphen when missing" do
        expect(subject.ip_hash).to eq("-")
      end
    end

    describe "#responded_at" do
      it "returns when the submission was created" do
        expect(subject.responded_at).to eq(submission.created_at)
      end
    end

    describe "#registered?" do
      it { is_expected.to be_registered }

      context "when the submission is anonymous" do
        before { submission.update!(user: nil) }

        it { is_expected.not_to be_registered }
      end
    end

    describe "#responses" do
      it "presents every question but the separators and titles, in position order" do
        files_question.update!(position: 0)

        expect(subject.responses.map { |presenter| presenter.response.question }).to eq([files_question, short_question, long_question, option_question])
      end

      it "presents the unanswered questions with a hyphen" do
        expect(subject.responses.map(&:body)).to eq([short_response.value, long_response.value, "-", "-"])
      end
    end

    describe "#first_short_response" do
      it "returns the response to the first short response question" do
        expect(subject.first_short_response).to eq(short_response)
      end

      context "when the short response question is unanswered" do
        before do
          short_response.destroy!
          submission.reload
        end

        it { expect(subject.first_short_response).to be_nil }
      end
    end

    describe "#completion" do
      it "returns the percentage of answered questions" do
        expect(subject.completion).to eq(50)
      end

      it "counts a files answer" do
        files_response = create(:response, :with_attachments, questionnaire:, question: files_question, submission:, user:)
        files_response.update!(value: files_response.attachments.ids)

        expect(subject.completion).to eq(75)
      end

      it "does not count a response without a value" do
        create(:response, questionnaire:, question: option_question, submission:, user:)
        expect(subject.completion).to eq(50)
      end

      it "does not count a duplicated legacy response twice" do
        create(:response, questionnaire:, question: short_question, submission:, user:)
        expect(subject.completion).to eq(50)
      end

      context "when the submission has no responses" do
        subject { described_class.new(participant: create(:submission, questionnaire:)) }

        it { expect(subject.completion).to eq(0) }
      end

      context "when the questionnaire has no answerable questions" do
        subject { described_class.new(participant: create(:submission, questionnaire: other_questionnaire)) }

        let(:other_questionnaire) { create(:questionnaire) }

        before { create(:questionnaire_question, :title_and_description, questionnaire: other_questionnaire) }

        it { expect(subject.completion).to eq(0) }
      end
    end
  end
end

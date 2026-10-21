# frozen_string_literal: true

require "spec_helper"

describe Decidim::Forms::QuestionnaireParticipants do
  subject { described_class.new(questionnaire) }

  let(:questionnaire) { create(:questionnaire) }
  let(:created_at) { 1.day.ago }
  let!(:latest) { create(:submission, questionnaire:) }
  let!(:earliest) { create(:submission, questionnaire:, created_at:) }
  let!(:tie) { create(:submission, questionnaire:, created_at:) }
  let!(:other_participant) { create(:submission) }

  describe "#participants" do
    it "returns the submissions of the questionnaire by creation time and id" do
      expect(subject.participants).to eq([earliest, tie, latest])
    end
  end

  describe "#participant" do
    it "finds the submission by id" do
      expect(subject.participant(tie.id)).to eq(tie)
    end

    it "raises when the submission belongs to another questionnaire" do
      expect { subject.participant(other_participant.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "#count_participants" do
    it "counts one participant per submission" do
      expect(subject.count_participants).to eq(3)
    end
  end
end

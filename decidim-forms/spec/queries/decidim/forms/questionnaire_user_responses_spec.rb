# frozen_string_literal: true

require "spec_helper"

describe Decidim::Forms::QuestionnaireUserResponses do
  subject { described_class.new(questionnaire) }

  let!(:questionnaire) { create(:questionnaire) }
  let(:user) { create(:user, organization: questionnaire.questionnaire_for.organization) }
  let!(:newer_submission) { create(:submission, questionnaire:, user:) }
  let!(:older_submission) { create(:submission, questionnaire:, created_at: 1.day.ago) }

  before { create(:submission) }

  it "returns the submissions of the questionnaire, oldest first" do
    expect(subject.query).to eq([older_submission, newer_submission])
  end

  it "shares the questionnaire object with every submission" do
    expect(subject.query.map(&:questionnaire)).to all(equal(questionnaire))
  end

  context "when a user has several submissions" do
    let!(:legacy_submission) { create(:submission, questionnaire:, user:, session_token: "legacy") }

    it "returns each of them" do
      expect(subject.query).to eq([older_submission, newer_submission, legacy_submission])
    end
  end
end

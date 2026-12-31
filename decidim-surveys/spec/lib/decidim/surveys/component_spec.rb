# frozen_string_literal: true

require "spec_helper"

describe "Surveys component" do # rubocop:disable RSpec/DescribeClass
  subject { component }

  let(:component) { create(:surveys_component) }
  let(:new_component) { create(:surveys_component) }

  context "when copying component" do
    it "does not raise any error" do
      expect { subject.manifest.run_hooks(:copy, old_component: component, new_component:) }.not_to raise_error
    end
  end

  describe "component exports" do
    subject do
      component
        .manifest
        .export_manifests
        .find { |manifest| manifest.name == :survey_user_responses }
        &.collection
        &.call(component, user, survey2.id)
    end

    let(:component) { create(:surveys_component) }
    let(:survey) { create(:survey, component:) }
    let(:survey2) { create(:survey, component:) }
    let!(:survey_responses) { create_list(:response, 3, questionnaire: survey.questionnaire) }
    let!(:other_survey_responses) { create_list(:response, 4, questionnaire: survey2.questionnaire) }
    let(:organization) { component.participatory_space.organization }

    context "when the user is an admin" do
      let!(:user) { create(:user, admin: true, organization:) }

      it "exports the submissions of the requested survey only" do
        expect(subject.count).to eq(4)
        expect(subject.map(&:id)).to match_array(other_survey_responses.map(&:decidim_submission_id))
      end
    end
  end

  describe "published responses export" do
    subject { component.manifest.export_manifests.find { |manifest| manifest.name == :published_survey_user_responses }.collection.call(component) }

    let(:survey) { create(:survey, component:) }
    let(:question) { create(:questionnaire_question, questionnaire: survey.questionnaire, survey_responses_published_at: Time.current) }
    let!(:answered) { create(:response, questionnaire: survey.questionnaire, question:) }

    before do
      create(:response, questionnaire: survey.questionnaire, question:, value: nil)
      create(:response, questionnaire: survey.questionnaire, question: create(:questionnaire_question, questionnaire: survey.questionnaire))
    end

    it "exports the answered responses of the published questions only" do
      expect(subject).to contain_exactly(answered)
    end
  end

  describe "surveys_count stat" do
    subject { component.manifest.stats.resolve(:surveys_count, component) }

    let(:survey) { create(:survey, component:) }
    let(:submission) { create(:submission, questionnaire: survey.questionnaire) }

    before do
      create_list(:response, 2, questionnaire: survey.questionnaire, user: submission.user, submission:)
      create(:submission, questionnaire: survey.questionnaire)
    end

    it "counts the surveys and their submissions" do
      expect(subject).to eq([1, 2])
    end
  end
end

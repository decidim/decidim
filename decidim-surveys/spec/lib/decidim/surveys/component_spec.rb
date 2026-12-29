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

      it "exports responses only for the requested survey" do
        expect(subject.count).to eq(4)
        expect(subject.flatten.map(&:id)).to match_array(other_survey_responses.map(&:id))
      end
    end
  end

  describe "published survey user responses export" do
    subject(:collection) { export_manifest.collection.call(component) }

    let(:export_manifest) do
      component.manifest.export_manifests.find { |manifest| manifest.name == :published_survey_user_responses }
    end

    def published_response_for(survey)
      question = create(:questionnaire_question, questionnaire: survey.questionnaire, survey_responses_published_at: Time.current)
      create(:response, questionnaire: survey.questionnaire, question:)
    end

    it "is included in open data" do
      expect(export_manifest.include_in_open_data?).to be(true)
    end

    context "when the component has no surveys" do
      it "returns no responses" do
        expect(collection).to be_empty
      end
    end

    context "when the component has several surveys" do
      let!(:first_response) { published_response_for(create(:survey, :published, component:)) }
      let!(:second_response) { published_response_for(create(:survey, :published, component:)) }

      it "returns the published responses of all of them" do
        expect(collection).to contain_exactly(first_response, second_response)
      end
    end

    context "when a response belongs to a question that is not published" do
      let(:survey) { create(:survey, :published, component:) }
      let(:question) { create(:questionnaire_question, questionnaire: survey.questionnaire, survey_responses_published_at: nil) }

      before { create(:response, questionnaire: survey.questionnaire, question:) }

      it "is not exported" do
        expect(collection).to be_empty
      end
    end

    context "when the survey belongs to another component" do
      before { published_response_for(create(:survey, :published)) }

      it "is not exported" do
        expect(collection).to be_empty
      end
    end

    context "when the survey is not published" do
      before { published_response_for(create(:survey, component:)) }

      it "is not exported" do
        expect(collection).to be_empty
      end
    end

    context "when the component has both published and unpublished surveys" do
      let!(:published_response) { published_response_for(create(:survey, :published, component:)) }
      let!(:unpublished_response) { published_response_for(create(:survey, component:)) }

      it "exports only the responses of the published surveys" do
        expect(collection).to contain_exactly(published_response)
      end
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

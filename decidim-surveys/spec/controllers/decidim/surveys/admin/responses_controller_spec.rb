# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Surveys
    module Admin
      describe ResponsesController do
        let(:component) { survey.component }
        let(:survey) { create(:survey, published_at: Time.current) }
        let(:user) { create(:user, :confirmed, :admin, organization: component.organization) }

        let(:responses) do
          survey.questionnaire.questions.map do |question|
            create(:response, questionnaire: survey.questionnaire, question:, user:)
          end
        end

        before do
          request.env["decidim.current_organization"] = component.organization
          request.env["decidim.current_component"] = component
          sign_in user, scope: :user
        end

        describe "index" do
          let(:params) do
            {
              component_id: survey.component.id,
              participatory_process_slug: survey.component.participatory_space.slug,
              survey_id: survey.id
            }
          end

          it "renders the index template" do
            get(:index, params:)
            expect(response).to render_template(:index)
          end
        end

        describe "show" do
          let(:submission) { create(:submission, questionnaire: survey.questionnaire, user:) }
          let(:params) do
            {
              component_id: survey.component.id,
              participatory_process_slug: survey.component.participatory_space.slug,
              survey_id: survey.id,
              id: submission.id
            }
          end

          before { create(:response, questionnaire: survey.questionnaire, question: survey.questionnaire.questions.first, user:, submission:) }

          it "renders the show template" do
            get(:show, params:)
            expect(response).to render_template(:show)
          end

          it "does not find the submission of another questionnaire" do
            expect { get(:show, params: params.merge(id: create(:submission).id)) }.to raise_error(ActiveRecord::RecordNotFound)
          end
        end

        describe "export_response" do
          let(:submission) { create(:submission, questionnaire: survey.questionnaire, user:) }
          let(:params) do
            {
              component_id: survey.component.id,
              participatory_process_slug: survey.component.participatory_space.slug,
              survey_id: survey.id,
              id: submission.id
            }
          end

          it "redirects with a flash notice message" do
            get(:export_response, params:)

            expect(response).to be_redirect
            expect(flash[:notice]).to be_present
          end

          it "enqueues the export of the participant" do
            expect { get(:export_response, params:) }
              .to have_enqueued_job(Decidim::Forms::ExportQuestionnaireResponsesJob)
              .with(user, "survey_user_responses_#{submission.session_token}", [submission], :survey_user_responses)
          end

          it "does not find the submission of another questionnaire" do
            expect { get(:export_response, params: params.merge(id: create(:submission).id)) }.to raise_error(ActiveRecord::RecordNotFound)
          end
        end

        describe "destroy_all" do
          let!(:responses) do
            survey.questionnaire.questions.map do |question|
              create(:response, questionnaire: survey.questionnaire, question:, user:)
            end
          end
          let(:params) do
            {
              component_id: survey.component.id,
              participatory_process_slug: survey.component.participatory_space.slug,
              survey_id: survey.id
            }
          end

          it "deletes all responses" do
            expect { delete(:destroy_all, params:) }.to change(Decidim::Forms::Response, :count).by(-responses.size)
            expect(survey.questionnaire.reload.responses).to be_empty
          end

          it "does not delete responses from other questionnaires" do
            other_questionnaire = create(:questionnaire)
            other_question = create(:questionnaire_question, questionnaire: other_questionnaire)
            other_response = create(:response, questionnaire: other_questionnaire, question: other_question)

            delete(:destroy_all, params:)

            expect(other_response.reload).to be_present
          end

          it "redirects with a success notice" do
            delete(:destroy_all, params:)

            expect(response).to be_redirect
            expect(response.location).to include("/surveys/#{survey.id}/responses")
            expect(flash[:notice]).to eq("All responses have been successfully deleted.")
          end

          it "redirects with an error alert if deletion fails" do
            survey.questionnaire.destroy!

            delete(:destroy_all, params:)

            expect(response).to be_redirect
            expect(response.location).to include("/surveys/#{survey.id}/responses")
            expect(flash[:alert]).to eq("There was a problem deleting all responses.")
          end
        end
      end
    end
  end
end

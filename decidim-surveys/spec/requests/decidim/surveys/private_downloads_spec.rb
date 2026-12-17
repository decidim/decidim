# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Surveys
    describe "Private downloads of survey response attachments" do
      include ::Devise::Test::IntegrationHelpers

      let(:organization) { create(:organization) }
      let(:headers) { { "HOST" => organization.host } }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:component) { create(:surveys_component, :published, organization:, participatory_space: participatory_process) }
      let(:survey) { create(:survey, :published, component:) }
      let(:questionnaire) { survey.questionnaire }
      let(:question) { create(:questionnaire_question, questionnaire:) }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:form_response) { create(:response, questionnaire:, question:, user:) }
      let!(:attachment) { create(:attachment, :with_pdf, attached_to: form_response) }

      it "serves the attachment through the private download endpoint" do
        expect(attachment.url).to include("/private_downloads/")
      end

      context "when the user is a collaborator of the participatory space" do
        let(:collaborator) { create(:process_collaborator, :confirmed, participatory_process:) }

        it "serves the attachment" do
          sign_in collaborator

          get(attachment.url, headers:)

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("application/pdf")
        end
      end
    end
  end
end

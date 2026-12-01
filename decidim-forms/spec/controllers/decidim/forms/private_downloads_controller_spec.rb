# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe Decidim::PrivateDownloadsController do
      routes { Decidim::Core::Engine.routes }

      let(:organization) { create(:organization) }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:questionnaire) { create(:questionnaire, questionnaire_for: participatory_process) }
      let(:question) { create(:questionnaire_question, questionnaire:) }
      let(:form_response) { create(:response, questionnaire:, question:, user:) }
      let(:attachment) { create(:attachment, :with_pdf, attached_to: form_response) }
      let(:token) { Decidim::PrivateDownload.for(attachment, attachment_name: :file).token }

      before do
        request.env["decidim.current_organization"] = organization
        sign_in user
      end

      describe "GET show" do
        it "allows the response owner to download the attachment" do
          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("application/pdf")
        end

        it "rejects other users" do
          sign_in create(:user, :confirmed, organization:)

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:not_found)
        end

        it "does not serve the file to unauthenticated users" do
          sign_out user

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).not_to have_http_status(:ok)
          expect(response.content_type).not_to eq("application/pdf")
        end

        it "allows organization admins to download the attachment" do
          sign_in create(:user, :admin, :confirmed, organization:)

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
        end

        it "rejects admins from another organization" do
          sign_in create(:user, :admin, :confirmed, organization: create(:organization))

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end
end

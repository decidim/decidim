# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Meetings
    describe "Private downloads of meeting attachments" do
      include ::Devise::Test::IntegrationHelpers

      let(:organization) { create(:organization) }
      let(:headers) { { "HOST" => organization.host } }
      let(:component) { create(:meeting_component, :published, organization:) }
      let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: false) }
      let!(:attachment) { create(:attachment, :with_pdf, attached_to: meeting) }

      it "serves the attachment through the private download endpoint" do
        expect(attachment.url).to include("/private_downloads/")
      end

      it "does not serve the attachment to an anonymous visitor" do
        get(attachment.url, headers:)

        expect(response).to have_http_status(:redirect)
        expect(response.location).to include("/users/sign_in")
      end

      context "when the user is not a participant of the meeting" do
        let(:user) { create(:user, :confirmed, organization:) }

        it "does not serve the attachment" do
          sign_in user

          get(attachment.url, headers:)

          expect(response).not_to have_http_status(:ok)
        end
      end

      context "when the user is a participant of the meeting" do
        let(:user) { create(:user, :confirmed, organization:) }

        before { create(:registration, meeting:, user:) }

        it "serves the attachment" do
          sign_in user

          get(attachment.url, headers:)

          expect(response).to have_http_status(:ok)
        end
      end

      context "when the meeting is public in a restricted space" do
        let(:participatory_space) { create(:participatory_process, :private, organization:) }
        let(:component) { create(:meeting_component, :published, organization:, participatory_space:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: false) }

        it "serves the attachment through the private download endpoint" do
          expect(attachment.url).to include("/private_downloads/")
        end

        context "when the user is not a member of the space" do
          let(:user) { create(:user, :confirmed, organization:) }

          it "does not serve the attachment" do
            sign_in user

            get(attachment.url, headers:)

            expect(response).to have_http_status(:not_found)
          end
        end

        context "when the user is a member of the space" do
          let(:user) { create(:user, :confirmed, organization:) }

          before { create(:participatory_space_private_user, user:, privatable_to: participatory_space) }

          it "serves the attachment" do
            sign_in user

            get(attachment.url, headers:)

            expect(response).to have_http_status(:ok)
          end
        end
      end
    end
  end
end

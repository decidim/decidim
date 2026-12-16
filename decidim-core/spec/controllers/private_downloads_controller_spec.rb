# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe PrivateDownloadsController do
    routes { Decidim::Core::Engine.routes }

    let(:organization) { create(:organization) }
    let(:user) { create(:user, :confirmed, organization:) }
    let(:other_user) { create(:user, :confirmed, organization:) }

    before do
      request.env["decidim.current_organization"] = organization
      sign_in user
    end

    describe "GET show" do
      context "with a private export" do
        let(:private_export) { create(:private_export, attached_to: user, organization:) }
        let(:token) { Decidim::PrivateDownload.for(private_export, attachment_name: :file).token }

        it "serves the file through send_data" do
          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("application/zip")
          expect(response.headers["Content-Disposition"]).to include("attachment")
          expect(response.headers["Content-Disposition"]).to include("dummy-export.zip")
          expect(response.headers["Cache-Control"]).to eq("private, no-store")
        end

        it "rejects other users" do
          token_for_other = Decidim::PrivateDownload.for(create(:private_export, attached_to: other_user, organization:), attachment_name: :file).token

          get :show, params: { locale: I18n.default_locale, id: token_for_other }

          expect(response).to have_http_status(:not_found)
        end
      end

      context "with an authorization verification attachment" do
        let(:authorization) do
          create(
            :authorization,
            :pending,
            name: "id_documents",
            user: other_user,
            verification_attachment: Decidim::Dev.test_file("id.jpg", "image/jpeg")
          )
        end
        let(:token) { Decidim::PrivateDownload.for(authorization, attachment_name: :verification_attachment).token }

        it "allows organization admins to download" do
          admin = create(:user, :admin, :confirmed, organization:)
          sign_in admin

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("image/jpeg")
          expect(response.headers["Cache-Control"]).to eq("private, no-store")
        end

        it "rejects regular users" do
          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:not_found)
        end
      end

      context "with an attachment from a restricted space" do
        let(:restricted_process) { create(:participatory_process, :restricted, :published, organization:) }
        let(:member) { create(:member, participatory_space: restricted_process, user:) }
        let(:attachment) { create(:attachment, :with_pdf, attached_to: restricted_process) }
        let(:token) { Decidim::PrivateDownload.for(attachment, attachment_name: :file).token }

        it "allows members to download" do
          member

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("application/pdf")
        end

        it "rejects non members" do
          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:not_found)
        end

        it "redirects anonymous visitors to sign in" do
          sign_out user

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:found)
          expect(response.location).to include("/users/sign_in")
        end

        context "with an image attachment" do
          let(:attachment) { create(:attachment, :with_image, attached_to: restricted_process) }

          [:thumbnail, :big].each do |variant|
            context "with the #{variant} variant" do
              let(:token) { Decidim::PrivateDownload.for(attachment, attachment_name: :file, variant:).token }

              it "serves the #{variant} variant to members" do
                member

                get :show, params: { locale: I18n.default_locale, id: token }

                expect(response).to have_http_status(:ok)
                expect(response.content_type).to eq("image/jpeg")
                expect(response.body).to eq(attachment.attached_uploader(:file).variant(variant).processed.download)
                expect(response.headers["Cache-Control"]).to eq("private, no-store")
              end

              it "rejects the #{variant} variant to non members" do
                get :show, params: { locale: I18n.default_locale, id: token }

                expect(response).to have_http_status(:not_found)
              end

              it "redirects anonymous visitors for the #{variant} variant" do
                sign_out user

                get :show, params: { locale: I18n.default_locale, id: token }

                expect(response).to have_http_status(:found)
                expect(response.location).to include("/users/sign_in")
              end
            end
          end
        end
      end

      context "with a private meeting in an open space" do
        let(:open_process) { create(:participatory_process, :open, :published, organization:) }
        let(:meeting_component) { create(:meeting_component, :published, participatory_space: open_process) }
        let(:meeting) { create(:meeting, :published, component: meeting_component, private_meeting: true, transparent: false) }
        let(:attachment) { create(:attachment, :with_image, attached_to: meeting) }
        let(:token) { Decidim::PrivateDownload.for(attachment, attachment_name: :file, variant: :thumbnail).token }

        it "rejects non-registered users" do
          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:not_found)
        end

        it "serves the thumbnail to registered participants" do
          create(:registration, meeting:, user:)

          get :show, params: { locale: I18n.default_locale, id: token }

          expect(response).to have_http_status(:ok)
          expect(response.content_type).to eq("image/jpeg")
        end
      end

      context "with a private meeting in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :restricted, :published, organization:) }
        let(:meeting_component) { create(:meeting_component, :published, participatory_space: restricted_process) }
        let(:meeting) { create(:meeting, :published, component: meeting_component, private_meeting: true, transparent: true) }
        let(:attachment) { create(:attachment, :with_image, attached_to: meeting) }
        let(:token) { Decidim::PrivateDownload.for(attachment, attachment_name: :file, variant: :thumbnail).token }

        context "when the user is a member of the space but not registered for the meeting" do
          before { create(:member, participatory_space: restricted_process, user:) }

          it "serves the thumbnail" do
            get :show, params: { locale: I18n.default_locale, id: token }

            expect(response).to have_http_status(:ok)
            expect(response.content_type).to eq("image/jpeg")
            expect(response.body).to eq(attachment.attached_uploader(:file).variant(:thumbnail).processed.download)
          end

          context "when the meeting is hidden" do
            let(:meeting) { create(:meeting, :published, :hidden, component: meeting_component, private_meeting: true, transparent: true) }

            it "rejects the thumbnail" do
              get :show, params: { locale: I18n.default_locale, id: token }

              expect(response).to have_http_status(:not_found)
            end
          end
        end

        context "when the user is not a member of the space" do
          before { sign_in other_user }

          it "rejects the thumbnail" do
            get :show, params: { locale: I18n.default_locale, id: token }

            expect(response).to have_http_status(:not_found)
          end
        end
      end

      it "returns not found with an invalid token" do
        get :show, params: { locale: I18n.default_locale, id: "invalid-token" }

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end

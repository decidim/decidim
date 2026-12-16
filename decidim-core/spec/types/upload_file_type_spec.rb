# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Core
    describe UploadFileType, type: :graphql do
      include_context "with a graphql class mutation"

      let(:variables) do
        {
          input: { file: }
        }
      end

      let(:root_klass) { Decidim::Api::MutationType }
      let(:api_response) do
        response["uploadFile"]
      end
      let(:file) do
        api_upload(
          Rack::Test::UploadedFile.new(
            Decidim::Dev.asset("city.jpeg"),
            "image/jpeg",
            original_filename: "city.jpeg"
          )
        )
      end

      let(:query) do
        <<~GRAPHQL
          mutation($input: UploadFileInput!) {
            uploadFile(input: $input) {
              blob { id filename byteSize signedId checksum }
            }
          }
        GRAPHQL
      end

      context "with an api user" do
        let(:user_type) { :api_user }
        let(:api_scopes) { ::Doorkeeper::OAuth::Scopes.from_array(["api:read", "api:write", "admin:read", "admin:write"]) }

        it_behaves_like "file upload validation rules"

        it "records the machine account as the author of the audit trail entry" do
          expect { response }.to change(Decidim::ActionLog, :count).by(1)

          log = Decidim::ActionLog.last
          expect(log.user).to eq(current_user)
          expect(log.resource_type).to eq("ActiveStorage::Blob")
        end
      end

      context "with an admin user" do
        let(:user_type) { :admin }

        it_behaves_like "file upload validation rules"

        # What the entry point does with the stored file is checked here, as the
        # shared examples only check the blob, which is the result common to every
        # entry point which receives an upload.
        it "returns the stored blob" do
          expect { response }.to change(ActiveStorage::Blob, :count).by(1)

          blob = ActiveStorage::Blob.last
          expect(api_response["blob"]).to include(
            "id" => blob.id.to_s,
            "filename" => blob.filename,
            "checksum" => blob.checksum,
            "signedId" => blob.signed_id,
            "byteSize" => blob.byte_size
          )
        end

        it "writes the audit trail for the blob, without the client filename" do
          expect { response }.to change(Decidim::ActionLog, :count).by(1)

          log = Decidim::ActionLog.last
          expect(log.action).to eq("create")
          expect(log.resource).to eq(ActiveStorage::Blob.last)
          expect(log.user).to eq(current_user)

          # The entry references the blob; the filename the client sent is not recorded.
          expect(log.extra["resource"]).to eq({})
        end
      end

      context "with unauthorized user" do
        it "does not upload file" do
          expect { response }.to raise_error(Decidim::Api::Errors::MutationNotAuthorizedError, /You do not have permission/)
        end
      end

      context "with an api user granted only the participant scopes" do
        # Uploading a file is an administrative action, so the administrative
        # scopes are required even when the token has the participant write one.
        let!(:user_type) { :api_user }

        it "does not upload the file" do
          expect { response }.to raise_error(Decidim::Api::Errors::UnauthorizedFieldError, /you do not have permission/)
        end

        it "does not store the file" do
          count = ActiveStorage::Blob.count

          expect { response }.to raise_error(Decidim::Api::Errors::UnauthorizedFieldError)

          expect(ActiveStorage::Blob.count).to eq(count)
        end
      end
    end
  end
end

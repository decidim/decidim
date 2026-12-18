# frozen_string_literal: true

require "spec_helper"

# The multipart requests are handled by `ApolloUploadServer::Middleware`, which
# maps the uploaded files to the operation variables before the request reaches
# the controller. `Decidim::Api::Middleware::MultipartUploadValidation` validates
# the payload in front of it. The middleware is only applied to the full request
# stack, so these checks are done through a request spec instead of a controller
# one.
describe "Multipart requests" do
  let(:organization) { create(:organization) }
  let(:sign_in_path) { "/api/sign_in" }
  let(:api_path) { "/api" }

  let(:query) { "mutation ($input: UploadFileInput!) { uploadFile(input: $input) { blob { id filename } } }" }
  let(:operations) { { query:, variables: { input: { file: nil } } }.to_json }
  let(:map) { { "0" => ["variables.input.file"] }.to_json }
  let(:uploaded_file) { Decidim::Dev.test_file("city.jpeg", "image/jpeg") }

  before do
    host! organization.host
  end

  def multipart(operations_value, map_value)
    post api_path,
         params: {
           :operations => operations_value,
           :map => map_value,
           "0" => uploaded_file
         },
         headers: {
           "Authorization" => authorization
         }
  end

  def validation_error
    response.parsed_body.dig("errors", 0)
  end

  context "with an API user" do
    let(:key) { "dummykey123456" }
    let(:secret) { "decidim123456789" }
    let!(:user) { create(:api_user, organization:, api_key: key, api_secret: secret) }
    let(:authorization) do
      post sign_in_path, params: { api_user: { key:, secret: } }
      response.headers["Authorization"]
    end

    it "executes the operation of the multipart payload with the mapped file" do
      post api_path,
           params: {
             :operations => operations,
             :map => map,
             "0" => uploaded_file
           },
           headers: {
             "Authorization" => authorization
           }

      expect(response).to have_http_status(:success)
      expect(response.parsed_body["errors"]).to be_nil
      expect(response.parsed_body.dig("data", "uploadFile", "blob", "filename")).to eq("city.jpeg")
    end

    it "rejects operations which is not a JSON document" do
      expect { multipart("not a json document", map) }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["extensions"]["code"]).to eq("VALIDATION_ERROR")
      expect(validation_error["message"]).to include("operations field is not a valid JSON document")
    end

    it "rejects map which is not a JSON document" do
      expect { multipart(operations, "not a json document") }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("map field is not a valid JSON document")
    end

    it "rejects a map which is not an object of file indexes" do
      expect { multipart(operations, '["variables.input.file"]') }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("map field must be an object")
    end

    it "rejects a map value which is not an array of paths" do
      expect { multipart(operations, '{ "0": "variables.input.file" }') }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("map field must be an object")
    end

    it "rejects operations which is an array, because the API executes a single operation" do
      expect { multipart("[#{operations}]", map) }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("operations field must be a JSON object")
    end

    it "rejects a path which points to a field that is not an upload placeholder" do
      variables_with_title = { query:, variables: { input: { file: nil, title: { "en" => "the title" } } } }.to_json

      expect { multipart(variables_with_title, '{ "0": ["variables.input.title"] }') }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("does not point to an upload placeholder")
    end

    it "rejects a path outside the operation variables" do
      expect { multipart(operations, '{ "0": ["query"] }') }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("does not point to an upload placeholder")
    end

    it "rejects a path which resolves to an out-of-bounds array index" do
      variables_with_array = { query:, variables: { input: { attachments: [{ file: nil }] } } }.to_json

      expect { multipart(variables_with_array, '{ "0": ["variables.input.attachments.5.file"] }') }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:bad_request)
      expect(validation_error["message"]).to include("does not point to an upload placeholder")
    end

    it "lets a path which resolves to an upload placeholder inside an array reach the operation" do
      variables_with_array = { query:, variables: { input: { attachments: [{ file: nil }] } } }.to_json

      multipart(variables_with_array, '{ "0": ["variables.input.attachments.0.file"] }')

      expect(response).to have_http_status(:success)
      expect(response.parsed_body.dig("errors", 0, "message")).to include("invalid value for attachments")
    end

    it "passes through a multipart request without operations or map" do
      post api_path, params: { "0" => uploaded_file }, headers: { "Authorization" => authorization }

      expect(response).to have_http_status(:success)
      expect(response.parsed_body.dig("errors", 0, "message")).to include("No query string was present")
    end
  end
end

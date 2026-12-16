# frozen_string_literal: true

module Decidim
  module Core
    class UploadFileType < Decidim::Api::Types::BaseMutation
      include Decidim::Api::GraphqlPermissions
      include Decidim::Core::FileUpload

      description "Upload a file via multipart form"

      # The permission system only checks the role of the user, so the token scopes are checked here.
      # Uploading is an administrative action, so the participant scopes are not enough even with
      # `api:write`; the administrative scopes also make `api_scope` return `:admin`.
      required_scopes "api:read", "api:write", "admin:read", "admin:write"

      argument :file, ApolloUploadServer::Upload, description: "File being uploaded", required: true

      field :blob, Decidim::Core::BlobType, description: "Blob of the uploaded file", null: true

      def resolve(file:)
        blob = create_blob!(file)
        log_blob(blob)

        { blob: }
      end

      def authorized?(file:)
        raise Decidim::Api::Errors::MutationNotAuthorizedError, I18n.t("decidim.api.errors.unauthorized_mutation") unless super && allowed_to?(:create, :blob, nil, context)

        true
      end

      private

      def log_blob(blob)
        user = context[:current_user]
        return if user.blank?

        Decidim::ActionLogger.log(:create, user, blob, nil, resource: { title: blob.key })
      end
    end
  end
end

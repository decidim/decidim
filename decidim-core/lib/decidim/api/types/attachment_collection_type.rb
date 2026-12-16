# frozen_string_literal: true

module Decidim
  module Core
    # This type represents an attachment collection
    class AttachmentCollectionType < Decidim::Api::Types::BaseObject
      description "A file attachment collection"

      field :description, Decidim::Core::TranslatedFieldType, "The description of this AttachmentCollection.", null: false
      field :name, Decidim::Core::TranslatedFieldType, "The name of this AttachmentCollection.", null: false

      field :attachments, [Decidim::Core::AttachmentType, { null: true }], "The collection's attachments", null: false
      field :id, GraphQL::Types::ID, "The id of this attachment collection", null: false
      field :key, GraphQL::Types::String, "A technical key for the attachment collection to identify a specific correct collection", null: true
      field :weight, GraphQL::Types::Int, "The weight of this attachment collection", null: false

      def attachments
        # The attachment type reads the blob through the `file_blob` association (the file attachment joined
        # to the blob), so a collection with several attachments cost one query per row. Preloading the
        # through association at the resolver which returns the collection's records keeps the read at one
        # query per table: the rows, their file attachments, and their blobs.
        object.attachments.preload(:file_blob)
      end
    end
  end
end

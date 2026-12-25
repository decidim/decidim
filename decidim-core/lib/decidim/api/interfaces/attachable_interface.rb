# frozen_string_literal: true

module Decidim
  module Core
    # This interface represents a attachable object.
    module AttachableInterface
      include Decidim::Api::Types::BaseInterface

      description "An interface that can be used in objects with attachments"

      field :attachments, [Decidim::Core::AttachmentType, { null: true }], "This object's attachments", null: false

      def attachments
        # AttachmentType reads the blob through the `file_blob` association (the file attachment joined to the
        # blob), so a collection with several attachments cost one query per row. Preloading it at the resolver
        # which returns the records keeps the read at one query per table. An object which is not an
        # ActiveRecord relation (a fixture or an already loaded association) is returned as it is.
        attachments = object.attachments
        attachments.respond_to?(:preload) ? attachments.preload(:file_blob) : attachments
      end
    end
  end
end

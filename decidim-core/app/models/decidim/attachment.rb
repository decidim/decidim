# frozen_string_literal: true

module Decidim
  # Attachment can be any type of document or images related to a partcipatory
  # process.
  class Attachment < ApplicationRecord
    include Decidim::HasUploadValidations
    include Decidim::TranslatableResource
    include Traceable

    before_save :set_content_type_and_size, if: :attached?
    before_validation :set_link_content_type_and_size, if: :editable_link?

    translatable_fields :title, :description
    belongs_to :attachment_collection, class_name: "Decidim::AttachmentCollection", optional: true, inverse_of: :attachments
    belongs_to :attached_to, polymorphic: true

    has_one_attached :file
    validates_upload :file, uploader: Decidim::AttachmentUploader
    validates :content_type, presence: true

    delegate :attached?, to: :file

    default_scope { order(arel_table[:weight].asc, arel_table[:id].asc) }

    # Returns the organization related to this attachment in case the
    # attached_to model belongs to an organization. Otherwise will return nil.
    #
    # Returns Decidim::Organization or nil.
    def organization
      return unless attached_to
      return attached_to if attached_to.is_a?(Decidim::Organization)
      return unless attached_to.respond_to?(:organization)

      attached_to.organization
    end

    # The context of the attachments defines which file upload settings
    # constraints should be used when the file is uploaded. The different
    # contexts can limit for instance which file types the user is allowed to
    # upload.
    #
    # Returns Symbol.
    def context
      return attached_to.attachment_context if attached_to.respond_to?(:attachment_context)

      :participant
    end

    # Whether this attachment is a photo or not.
    #
    # Returns Boolean.
    def photo?
      @photo ||= file.attached? && file.image?
    end
    alias image? photo?

    # Whether this attachment is a document or not.
    #
    # Returns Boolean.
    def document?
      !photo?
    end

    # Whether this attachment is a link or not.
    #
    # Returns Boolean.
    def link?
      link.present?
    end

    # Whether this attachment is a link that can be edited or not.
    #
    # Returns Boolean.
    def editable_link?
      !destroyed? && !frozen? && link?
    end

    # Whether this attachment has a file or not.
    #
    # Returns Boolean.
    def file?
      file.attached?
    end

    # Which kind of file this is.
    #
    # Returns String.
    def file_type
      if file?
        file.filename.extension&.downcase
      elsif link?
        "link"
      end
    end

    # The URL that points to the attachment
    #
    # Returns String.
    def url
      @url ||=
        if file?
          private_download_required? ? private_download_url : attached_uploader(:file).url
        elsif link?
          link
        end
    end

    # The URL to download the thumbnail of the file. Only works with images.
    #
    # Returns String.
    def thumbnail_url
      return unless photo?

      @thumbnail_url ||= variant_url(:thumbnail)
    end

    # The URL to download the a big version of the file. Only works with images.
    #
    # Returns String.
    def big_url
      return unless photo?

      @big_url ||= variant_url(:big)
    end

    def set_content_type_and_size
      self.content_type = file.content_type
      self.file_size = file.byte_size
    end

    def set_link_content_type_and_size
      self.content_type = "text/uri-list"
      self.file_size = 0
    end

    def self.log_presenter_class_for(_log)
      Decidim::AdminLog::AttachmentPresenter
    end

    def can_participate?(user)
      return true unless attached_to
      return true unless attached_to.respond_to?(:can_participate?)

      attached_to.can_participate?(user)
    end

    def private_download_authorized?(user, requested_attachment_name)
      return false unless requested_attachment_name.to_s == "file"
      return private_download_authorized_for_meeting?(user) if attached_to.respond_to?(:current_user_can_visit_meeting?)

      can_participate?(user)
    end

    def private_download_required?
      return attached_to.restricted? if attached_to.respond_to?(:restricted?)
      return false unless attached_to.respond_to?(:component)

      attached_to.component&.restricted_space? ||
        (attached_to.respond_to?(:resource_visible?) && !attached_to.resource_visible?)
    end

    private

    # Meeting attachments are downloadable by space participants who can visit
    # the meeting page; unlike `can_participate?`, this does not require being
    # registered for a private meeting. Hidden meetings are not visitable, so
    # their attachments must not be downloadable either.
    def private_download_authorized_for_meeting?(user)
      return false if attached_to.hidden?

      attached_to.can_participate_in_space?(user) && attached_to.current_user_can_visit_meeting?(user)
    end

    def variant_url(variant)
      return attached_uploader(:file).variant_url(variant) unless private_download_required?

      private_download_url(variant:)
    end

    def private_download_url(variant: nil)
      Decidim::Core::Engine.routes.url_helpers.private_download_path(
        Decidim::PrivateDownload.for(self, attachment_name: :file, variant:).token
      )
    end
  end
end

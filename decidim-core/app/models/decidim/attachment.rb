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
    # host - The host to use for absolute URLs. This is necessary when the URL
    #        is used outside a request context, such as in exported files.
    #        Defaults to nil, which returns the relative private download path.
    #
    # Returns String.
    def url(host: nil)
      if file?
        if private_download_required?
          return Decidim::Core::Engine.routes.url_helpers.private_download_url(private_download_token, **url_options(host)) if host.present?

          @url ||= Decidim::Core::Engine.routes.url_helpers.private_download_path(private_download_token)
        elsif host.present?
          attached_uploader(:file).url(**url_options(host))
        else
          @url ||= attached_uploader(:file).url
        end
      elsif link?
        link
      end
    end

    # The URL to download the thumbnail of the file. Only works with images.
    #
    # Returns String.
    def thumbnail_url
      return unless photo?

      @thumbnail_url ||= attached_uploader(:file).variant_url(:thumbnail)
    end

    # The URL to download the a big version of the file. Only works with images.
    #
    # Returns String.
    def big_url
      return unless photo?

      @big_url ||= attached_uploader(:file).variant_url(:big)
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
      return attached_to.private_download_authorized?(user, requested_attachment_name) if attached_to.respond_to?(:private_download_authorized?)

      can_participate?(user)
    end

    def private_download_required?
      return true if attached_to.respond_to?(:private_download_required?) && attached_to.private_download_required?
      return attached_to.restricted? if attached_to.respond_to?(:restricted?)

      attached_to.respond_to?(:component) && attached_to.component&.restricted_space?
    end

    private

    def private_download_token
      Decidim::PrivateDownload.for(self, attachment_name: :file).token
    end

    # Rails route and uploader helpers default to HTTP and omit non-default
    # ports when only the host is given. Use the configured URL options so that
    # the absolute URLs generated outside a request context (e.g. exports and
    # emails) keep the configured protocol and port.
    def url_options(host)
      Decidim::UrlOptionResolver.new.options(host:)
    end
  end
end

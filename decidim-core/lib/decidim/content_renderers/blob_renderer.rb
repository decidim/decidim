# frozen_string_literal: true

module Decidim
  module ContentRenderers
    # A renderer that searches Global IDs representing blobs in content and
    # replaces it with a URL to these blobs.
    #
    # e.g. gid://<APP_NAME>/ActiveStorage::Blob/1
    #
    # OR for representations
    #
    # e.g. gid://<APP_NAME>/ActiveStorage::Blob/1/<encoded variant transformations>
    #
    # The `<encoded variant transformations>` part of the URL is a Base64
    # encoded string that contains an unencrypted JSON-encoded value about the
    # blob transformations. This way the specific representations can be stored
    # in the database without having these values expiring.
    #
    # @see BaseRenderer Examples of how to use a content renderer
    class BlobRenderer < BaseRenderer
      # Matches a global id representing an ActiveStorage::Blob (optionally with a variant key)
      GLOBAL_ID_REGEX = %r{(gid://[\w-]+/ActiveStorage::Blob/\d+)(/([\w=-]+))?(?:[^\s"'<>]*)}

      # Replaces found Global IDs matching an existing blob with a URL to
      # that blob. The Global IDs representing an invalid ActiveStorage::Blob
      # are replaced with an empty string.
      #
      # Blobs attached to records that require private downloads (for example
      # verification documents or private exports) are rendered through the
      # authorized private download endpoint instead of exposing a signed
      # Active Storage URL. Blobs that are not attached to any record, that
      # belong to a record that is not visible to the viewer (see
      # `BaseRenderer#visible_to_viewer?`), or that belong to another
      # organization when the organization is known, are not rendered at all.
      # When the organization is unknown the blob would be a signed URL that
      # works across tenants, so the public URL is not rendered either.
      #
      # @param options [Hash, nil] rendering options. The `:organization`
      #   option is used to scope the rendered blobs to the current tenant. The
      #   `:editor` option keeps the original reference when it cannot be
      #   converted to a URL that will be converted back to the same reference
      #   later (private downloads and non-public blobs), so editing and saving
      #   a form does not rewrite or lose the reference.
      # @return [String] the content ready to display (contains HTML)
      def render(options = nil)
        @organization = render_organization(options)
        @viewer = render_viewer(options)
        @editor = options.is_a?(Hash) && (options[:editor] || options["editor"])

        replace_pattern(content, GLOBAL_ID_REGEX)
      end

      protected

      def replace_pattern(text, pattern)
        replace_pattern_by_context(text, pattern) do |match, _context|
          match_data = match.match(GLOBAL_ID_REGEX)
          blob_gid = match_data[1]
          variation_key = match_data[3]

          blob = GlobalID::Locator.locate(blob_gid)
          render_blob(blob, variation_key, match)
        end
      end

      # Blobs attached to these attachment names hold personal data exports and
      # must never be rendered in content.
      UNDISCLOSABLE_ATTACHMENT_NAMES = %w(download_your_data_file).freeze

      def render_blob(blob, variation_key, reference)
        attachments = blob.attachments.to_a
        return preserve_or_blank(reference) if undisclosable_attachment?(attachments)

        private_attachment = attachments.find { |attachment| private_attachment?(attachment) }
        return render_private_blob(private_attachment, reference) if private_attachment

        render_public_blob(blob, variation_key, attachments, reference)
      end

      # Private attachments are only served through the private download
      # endpoint. In editor mode the reference is kept, because that URL cannot
      # be converted back to the original blob reference when the form is saved.
      def render_private_blob(attachment, reference)
        return preserve_or_blank(reference) unless private_attachment_renderable?(attachment)
        return preserve_or_blank(reference) if editor_mode?

        private_download_url(attachment)
      end

      def render_public_blob(blob, variation_key, attachments, reference)
        return preserve_or_blank(reference) unless public_blob_renderable?(attachments)

        variation = Decidim::BlobVariation.parse(variation_key)
        variation = nil unless variation && blob.respond_to?(:variable?) && blob.variable?

        blob_url(blob, variation)
      end

      # Whether the content is being prepared for an editor or a form field.
      # In this mode only references that can be converted back to the same
      # blob reference when the form is submitted are replaced.
      def editor_mode?
        @editor
      end

      # `BlobParser` only converts Active Storage URLs back to blob references.
      # In editor mode, a private download URL or a removed reference would
      # corrupt the content when the form is saved, so keep the original
      # reference instead.
      def preserve_or_blank(reference)
        editor_mode? ? reference : ""
      end

      # Blobs holding a personal data export are never rendered.
      def undisclosable_attachment?(attachments)
        attachments.any? { |attachment| UNDISCLOSABLE_ATTACHMENT_NAMES.include?(attachment.name.to_s) }
      end

      # Whether the attachment must be served through the private download
      # endpoint. This includes verification documents and private exports, as
      # well as attachments in restricted spaces.
      def private_attachment?(attachment)
        record = attachment.record
        record.respond_to?(:private_download_required?) && record.private_download_required?
      end

      # A private attachment may only be referenced from the organization that
      # owns its record. When the organization is unknown (for example in a
      # background job), the private download URL is still safe to render
      # because it is not a bearer credential and the endpoint authorizes
      # every request.
      def private_attachment_renderable?(attachment)
        return true if @organization.blank?

        record_organization(attachment.record) == @organization
      end

      # A blob can only be rendered with its public URL when it is attached to
      # at least one record, all the records using it are visible to the
      # viewer, and, when the current organization is known, all the records
      # using it belong to that organization. Unattached blobs are rejected because they may be
      # uploads that are not yet attached to a record (for example an
      # in-progress verification document). Without a known organization the
      # public URL is not rendered either, because it would work across
      # tenants.
      def public_blob_renderable?(attachments)
        records = attachments.map(&:record).compact
        return false if records.empty?
        return false if @organization.blank?
        return false unless records.all? { |record| visible_to_viewer?(record) }

        records.all? { |record| record_organization(record) == @organization }
      end

      def record_organization(record)
        return record if record.is_a?(Decidim::Organization)
        return unless record.respond_to?(:organization)

        record.organization
      end

      # The URL is absolute when the organization is known, because the content
      # is also rendered outside a request context (e.g. emails and exports).
      def private_download_url(attachment)
        token = Decidim::PrivateDownload.for(attachment.record, attachment_name: attachment.name).token
        return Decidim::Core::Engine.routes.url_helpers.private_download_path(token) if @organization.blank?

        Decidim::Core::Engine.routes.url_helpers.private_download_url(token, host: @organization.host)
      end

      def blob_url(blob, variation = nil)
        url = begin
          if variation
            blob.variant(variation).url
          else
            blob.url
          end
        rescue ArgumentError
          # ArgumentError is raised in case the blob's service is set to
          # ActiveStorage::Service::DiskService and
          # `ActiveStorage::Current.url_options` is not set.
        end
        raise URI::InvalidURIError if url.blank?

        url
      rescue URI::InvalidURIError
        local_blob_url(blob, variation)
      end

      def local_blob_url(blob, variation = nil)
        if variation
          routes.rails_representation_url(blob.variant(variation), only_path: true)
        else
          routes.rails_blob_url(blob, only_path: true)
        end
      end

      def routes
        @routes ||= Rails.application.routes.url_helpers
      end
    end
  end
end

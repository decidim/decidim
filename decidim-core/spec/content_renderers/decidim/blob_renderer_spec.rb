# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::BlobRenderer do
    let(:renderer) { described_class.new(content) }
    let(:current_host) { "https://example.lvh.me" }

    let(:organization) { create(:organization) }
    let(:public_record) { create(:dummy_resource, :published, organization:) }
    let(:image_blob) { create(:editor_image, organization:).file.blob }
    let(:document_blob) { create(:attachment, :with_pdf, attached_to: public_record).file.blob }
    let(:image_variant) { image_blob.variant(image_variant_transforms) }
    let(:image_variant_transforms) { { format: "png", resize_to_limit: [100, 100] } }
    let(:image_variant_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(image_variant_transforms)) }

    let(:image_variant_processed) { image_blob.variant(image_variant_processed_transforms).processed }
    let(:image_variant_processed_transforms) { { format: "jpeg", resize_to_limit: [20, 20] } }
    let(:image_variant_processed_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(image_variant_processed_transforms)) }

    let(:routes) { Rails.application.routes.url_helpers }
    let(:asset_host) { "http://example.lvh.me" }
    let(:image_representation_path) { routes.rails_representation_path(image_variant, only_path: true) }
    let(:image_variant_processed_representation_path) { routes.rails_representation_path(image_variant_processed, only_path: true) }
    let(:image_blob_url) { routes.rails_disk_service_url(image_blob.signed_id, image_blob.filename, host: asset_host) }
    let(:document_blob_url) { routes.rails_disk_service_url(document_blob.signed_id, document_blob.filename, host: asset_host) }
    let(:invalid_blob_url) { image_blob.to_global_id.to_s.gsub("Blob/", "Blob/123") }
    let(:suffix) { "" }

    let(:content) do
      <<~HTML.squish
        <p><img src="#{image_blob.to_global_id}/#{image_variant_encoded}#{suffix}" alt="Representation image"></p>
        <p><img src="#{image_blob.to_global_id}/#{image_variant_processed_encoded}#{suffix}" alt="Representation image processed"></p>
        <p><img src='#{image_blob.to_global_id}#{suffix}' alt="Blob image"></p>
        <p><a href='#{document_blob.to_global_id}#{suffix}'>Link to document</a></p>
        <p class="document-url">#{document_blob.to_global_id}#{suffix}</p>
        <p><img src="#{invalid_blob_url}" alt="Invalid blob"></p>
      HTML
    end

    before do
      ActiveStorage::Current.url_options = { host: current_host } if current_host
    end

    describe "#render" do
      subject { renderer.render(organization:) }

      shared_examples "correctly rendered blob URLs" do
        it "renders the correct result" do
          expect(subject).to match(%(<p><img src="#{image_representation_path}" alt="Representation image"></p>))
          expect(subject).to match(%(<p><img src="#{image_variant_processed_representation_path}" alt="Representation image processed"></p>))

          doc = Nokogiri::HTML(subject)
          expect(doc.at("img[alt='Blob image']").attr(:src)).to be_blob_url(image_blob)
          expect(doc.at("a").attr(:href)).to be_blob_url(document_blob)
          expect(doc.at("p.document-url").inner_html).to be_blob_url(document_blob)
          # Note, the invalid blob URL is replaced with an empty string,
          # This might change in the future if we decide to keep the invalid URL instead of removing it
          expect(doc.at("img[alt='Invalid blob']").attr(:src)).to be_blank
        end
      end

      it_behaves_like "correctly rendered blob URLs"

      context "when current host is not set" do
        let(:current_host) { nil }

        it_behaves_like "correctly rendered blob URLs"
      end

      context "when the content references existing blobs" do
        let(:content) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}/#{image_variant_encoded}" alt="Representation image"></p>
            <p><img src="#{image_blob.to_global_id}" alt="Blob image"></p>
            <p><a href="#{document_blob.to_global_id}">Link to document</a></p>
          HTML
        end

        it "preloads the blobs instead of locating them one by one" do
          expect(GlobalID::Locator).not_to receive(:locate)

          document = Nokogiri::HTML(subject)
          expect(document.at("a").attr(:href)).to be_blob_url(document_blob)
          expect(document.at("img[alt='Blob image']").attr(:src)).to be_blob_url(image_blob)
        end
      end

      context "when the same blob is referenced multiple times" do
        let(:single_reference) { %(<p>#{document_blob.to_global_id}</p>) }
        let(:repeated_references) { Array.new(5) { single_reference }.join }

        before { document_blob }

        it "does not run additional queries for each reference" do
          count_queries = lambda do |html|
            count = 0
            callback = lambda do |_name, _start, _finish, _id, payload|
              count += 1 unless payload[:name] == "SCHEMA"
            end

            ActiveRecord::Base.connection.clear_query_cache
            ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
              described_class.new(html).render(organization:)
            end
            count
          end

          single_count = count_queries.call(single_reference)
          expect(count_queries.call(repeated_references)).to eq(single_count)
        end

        it "renders the same replacement for every reference" do
          rendered = described_class.new(repeated_references).render(organization:)
          sources = Nokogiri::HTML(rendered).css("p").map(&:inner_html)

          expect(sources.uniq.size).to eq(1)
          expect(sources.first).to be_blob_url(document_blob)
        end
      end

      context "when blob GID is inside a code tag" do
        let(:content) do
          <<~HTML.squish
            <p><code>#{image_blob.to_global_id}</code></p>
          HTML
        end

        it "does not replace blob GID inside code tags" do
          rendered = Loofah.fragment(subject)
          code = rendered.at_css("code")

          expect(code.text).to eq(image_blob.to_global_id.to_s)
        end
      end

      context "when blob GID is inside a pre tag" do
        let(:content) do
          <<~HTML.squish
            <pre>Image URL: #{image_blob.to_global_id}</pre>
          HTML
        end

        it "does not replace blob GID inside pre tags" do
          rendered = Loofah.fragment(subject)
          pre = rendered.at_css("pre")

          expect(pre.text).to include(image_blob.to_global_id.to_s)
        end
      end

      context "when blob GID is inside a script tag" do
        let(:content) do
          <<~HTML.squish
            <script>var blobId = "#{image_blob.to_global_id}";</script>
          HTML
        end

        it "does not replace blob GID inside script tags" do
          rendered = Loofah.fragment(subject)
          script = rendered.at_css("script")

          expect(script.text).to include(image_blob.to_global_id.to_s)
        end
      end

      context "when blob GID is inside a style tag" do
        let(:content) do
          <<~HTML.squish
            <style>.bg { background: url('#{image_blob.to_global_id}'); }</style>
          HTML
        end

        it "does not replace blob GID inside style tags" do
          rendered = Loofah.fragment(subject)
          style = rendered.at_css("style")

          expect(style.text).to include(image_blob.to_global_id.to_s)
        end
      end

      context "when there is a query string after the gid" do
        let(:suffix) { "?some=strange&suffix=after" }

        it_behaves_like "correctly rendered blob URLs"
      end

      context "when there is some strange suffix after the gid" do
        let(:suffix) { "%something" }

        it_behaves_like "correctly rendered blob URLs"
      end

      context "when the blob is attached to a private record" do
        let(:private_export) { create(:private_export, organization:) }
        let(:content) { %(<p>#{private_export.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the private download path instead of an Active Storage URL" do
          expect(subject).to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
        end

        it "renders an absolute private download URL" do
          expect(subject).to include("http://#{organization.host}/private_downloads/")
        end

        context "when the application forces SSL" do
          before { allow(Rails.application.config).to receive(:force_ssl).and_return(true) }

          it "renders an HTTPS private download URL" do
            expect(subject).to include("https://#{organization.host}/private_downloads/")
          end
        end
      end

      context "when the blob is attached to an attachment in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :restricted, organization:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: restricted_process) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the private download path instead of an Active Storage URL" do
          expect(subject).to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
        end
      end

      context "when the blob is attached to a published record in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :published, :restricted, organization:) }
        let(:component) { create(:proposal_component, :published, participatory_space: restricted_process) }
        let(:proposal) { create(:proposal, :published, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: proposal) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the private download path without a viewer" do
          expect(subject).to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
        end
      end

      context "when the blob is attached to a verification document" do
        let(:user) { create(:user, :confirmed, organization:) }
        let(:authorization) do
          create(
            :authorization,
            :pending,
            name: "id_documents",
            user:,
            verification_attachment: Decidim::Dev.test_file("id.jpg", "image/jpeg")
          )
        end
        let(:content) { %(<p>#{authorization.verification_attachment.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the private download path instead of an Active Storage URL" do
          expect(subject).to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
        end
      end

      context "when the blob is attached to an unpublished record in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :published, :restricted, organization:) }
        let(:component) { create(:proposal_component, :published, participatory_space: restricted_process) }
        let(:draft) { create(:proposal, :unpublished, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: draft) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render the blob" do
          expect(subject).not_to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end

        context "when rendering in editor mode" do
          subject { renderer.render(organization:, editor: true) }

          it "keeps the blob reference" do
            expect(subject).to include(attachment.file.blob.to_global_id.to_s)
            expect(subject).not_to include("/private_downloads/")
          end
        end
      end

      context "when the blob is attached to a hidden record in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :published, :restricted, organization:) }
        let(:component) { create(:proposal_component, :published, participatory_space: restricted_process) }
        let(:hidden) { create(:proposal, :hidden, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: hidden) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render the blob" do
          expect(subject).not_to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end

        context "when rendering in editor mode" do
          subject { renderer.render(organization:, editor: true) }

          it "keeps the blob reference" do
            expect(subject).to include(attachment.file.blob.to_global_id.to_s)
            expect(subject).not_to include("/private_downloads/")
          end
        end
      end

      context "when the blob is attached to a record in an unpublished restricted space" do
        let(:restricted_process) { create(:participatory_process, :unpublished, :restricted, organization:) }
        let(:component) { create(:proposal_component, :published, participatory_space: restricted_process) }
        let(:proposal) { create(:proposal, :published, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: proposal) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render the blob" do
          expect(subject).not_to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob is attached to a private non-transparent meeting attachment" do
        let(:component) { create(:meeting_component, :published, organization:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: false) }
        let(:attachment) { create(:attachment, :with_pdf, attached_to: meeting) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }
        let(:participant) { create(:user, :confirmed, organization:) }

        before { create(:registration, meeting:, user: participant) }

        context "when the viewer is a registered participant" do
          subject { renderer.render(organization:, viewer: participant) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(subject).to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the viewer is not a participant" do
          let(:viewer) { create(:user, :confirmed, organization:) }

          subject { renderer.render(organization:, viewer:) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(subject).to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the viewer is anonymous" do
          it "renders the private download path instead of an Active Storage URL" do
            rendered = renderer.render(organization:)

            expect(rendered).to include("/private_downloads/")
            expect(rendered).not_to include("/rails/active_storage/")
          end
        end
      end

      context "when the blob is attached to a private transparent meeting attachment" do
        let(:component) { create(:meeting_component, :published, organization:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: true) }
        let(:attachment) { create(:attachment, :with_pdf, attached_to: meeting) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the Active Storage URL" do
          expect(subject).to include("/rails/active_storage/")
          expect(subject).not_to include("/private_downloads/")
        end
      end

      context "when the blob is attached to a private record of another organization" do
        let(:other_organization) { create(:organization) }
        let(:private_export) { create(:private_export, organization: other_organization) }
        let(:content) { %(<p>#{private_export.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render the blob" do
          expect(subject).not_to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob is attached to an attachment in a restricted space of another organization" do
        let(:other_organization) { create(:organization) }
        let(:restricted_process) { create(:participatory_process, :restricted, organization: other_organization) }
        let(:attachment) { create(:attachment, :with_image, attached_to: restricted_process) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render the blob" do
          expect(subject).not_to include("/private_downloads/")
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the organization is unknown and the blob is attached to a private record" do
        let(:private_export) { create(:private_export, organization:) }
        let(:content) { %(<p>#{private_export.file.blob.to_global_id}</p>) }

        before { RequestStore.store[:current_organization] = nil }

        it "renders the private download path" do
          expect(renderer.render).to include("/private_downloads/")
          expect(renderer.render).not_to include("/rails/active_storage/")
        end
      end

      context "when the organization is unknown and the blob belongs to a public record" do
        let(:content) { %(<p>#{image_blob.to_global_id}</p>) }

        before { RequestStore.store[:current_organization] = nil }

        it "does not render a blob URL" do
          expect(renderer.render).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(renderer.render).at("p").text).to be_blank
        end
      end

      context "when the blob is attached to an unpublished record" do
        let(:component) { create(:proposal_component, organization:) }
        let(:draft) { create(:proposal, :unpublished, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: draft) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        it "does not render a blob URL" do
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob is attached to a hidden record" do
        let(:component) { create(:proposal_component, organization:) }
        let(:hidden) { create(:proposal, :hidden, component:) }
        let(:attachment) { create(:attachment, :with_image, attached_to: hidden) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        it "does not render a blob URL" do
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob is a user data export" do
        let(:user) { create(:user, :confirmed, organization:) }
        let(:content) { %(<p>#{user.download_your_data_file.blob.to_global_id}</p>) }

        before do
          user.download_your_data_file.attach(Decidim::Dev.test_file("city.jpeg", "image/jpeg"))
        end

        it "does not render a blob URL" do
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob is not attached to any record" do
        let(:unattached_blob) { create(:blob, :image) }
        let(:content) { %(<p>#{unattached_blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render a blob URL" do
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the blob belongs to another organization" do
        let(:other_organization) { create(:organization) }
        let(:other_editor_image) { create(:editor_image, organization: other_organization) }
        let(:content) { %(<p>#{other_editor_image.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "does not render a blob URL" do
          expect(subject).not_to include("/rails/active_storage/")
          expect(Nokogiri::HTML(subject).at("p").text).to be_blank
        end
      end

      context "when the organization is only available in the request store" do
        around do |example|
          RequestStore.store[:current_organization] = organization
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        context "when the blob belongs to the current organization" do
          let(:content) { %(<p>#{image_blob.to_global_id}</p>) }

          it "renders the blob URL" do
            expect(Nokogiri::HTML(renderer.render).at("p").inner_html).to be_blob_url(image_blob)
          end
        end

        context "when the blob belongs to another organization" do
          let(:other_organization) { create(:organization) }
          let(:other_editor_image) { create(:editor_image, organization: other_organization) }
          let(:content) { %(<p>#{other_editor_image.file.blob.to_global_id}</p>) }

          it "does not render a blob URL" do
            expect(renderer.render).not_to include("/rails/active_storage/")
            expect(Nokogiri::HTML(renderer.render).at("p").text).to be_blank
          end
        end

        context "when the blob is attached to a private record of another organization" do
          let(:other_organization) { create(:organization) }
          let(:private_export) { create(:private_export, organization: other_organization) }
          let(:content) { %(<p>#{private_export.file.blob.to_global_id}</p>) }

          it "does not render the blob" do
            expect(renderer.render).not_to include("/private_downloads/")
            expect(Nokogiri::HTML(renderer.render).at("p").text).to be_blank
          end
        end
      end

      context "when the blob belongs to the current organization" do
        let(:content) { %(<p>#{image_blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the blob URL" do
          expect(Nokogiri::HTML(subject).at("p").inner_html).to be_blob_url(image_blob)
        end
      end

      context "when rendering in editor mode" do
        subject { renderer.render(organization:, editor: true) }

        context "when the blob is publicly visible" do
          let(:content) { %(<p>#{image_blob.to_global_id}</p>) }

          it "renders the Active Storage URL" do
            expect(Nokogiri::HTML(subject).at("p").inner_html).to be_blob_url(image_blob)
          end
        end

        context "when the blob is attached to a private record" do
          let(:private_export) { create(:private_export, organization:) }
          let(:content) { %(<p>#{private_export.file.blob.to_global_id}</p>) }

          it "keeps the blob reference instead of a private download URL" do
            expect(subject).to include(private_export.file.blob.to_global_id.to_s)
            expect(subject).not_to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the blob is attached to a restricted space" do
          let(:restricted_process) { create(:participatory_process, :restricted, organization:) }
          let(:attachment) { create(:attachment, :with_image, attached_to: restricted_process) }
          let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

          it "keeps the blob reference instead of a private download URL" do
            expect(subject).to include(attachment.file.blob.to_global_id.to_s)
            expect(subject).not_to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the blob belongs to another organization" do
          let(:other_organization) { create(:organization) }
          let(:other_editor_image) { create(:editor_image, organization: other_organization) }
          let(:content) { %(<p>#{other_editor_image.file.blob.to_global_id}</p>) }

          it "keeps the blob reference instead of deleting it" do
            expect(subject).to include(other_editor_image.file.blob.to_global_id.to_s)
            expect(subject).not_to include("/rails/active_storage/")
            expect(subject).not_to include("/private_downloads/")
          end
        end

        context "when the blob is not attached to any record" do
          let(:unattached_blob) { create(:blob, :image) }
          let(:content) { %(<p>#{unattached_blob.to_global_id}</p>) }

          it "keeps the blob reference instead of deleting it" do
            expect(subject).to include(unattached_blob.to_global_id.to_s)
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the blob is a user data export" do
          let(:user) { create(:user, :confirmed, organization:) }
          let(:content) { %(<p>#{user.download_your_data_file.blob.to_global_id}</p>) }

          before do
            user.download_your_data_file.attach(Decidim::Dev.test_file("city.jpeg", "image/jpeg"))
          end

          it "keeps the blob reference instead of deleting it" do
            expect(subject).to include(user.download_your_data_file.blob.to_global_id.to_s)
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the organization is unknown" do
          let(:content) { %(<p>#{image_blob.to_global_id}</p>) }

          subject { renderer.render(editor: true) }

          around do |example|
            RequestStore.store[:current_organization] = nil
            example.run
          ensure
            RequestStore.store[:current_organization] = nil
          end

          it "keeps the blob reference instead of deleting it" do
            expect(subject).to include(image_blob.to_global_id.to_s)
            expect(subject).not_to include("/rails/active_storage/")
          end
        end
      end

      context "when the variation contains an unsafe transformation" do
        let(:unsafe_transforms) do
          {
            "instance_eval" => "-> { File.write(\"/tmp/decidim_blob_rce_marker\", \"pwned\") }",
            "format" => "png"
          }
        end
        let(:unsafe_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(unsafe_transforms)) }
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/#{unsafe_encoded}" alt="Unsafe variation"></p>) }

        it "does not render a representation URL" do
          expect(subject).not_to include("/rails/active_storage/representations/")
        end

        it "renders the original blob URL" do
          doc = Nokogiri::HTML(subject)
          expect(doc.at("img[alt='Unsafe variation']").attr(:src)).to be_blob_url(image_blob)
        end
      end

      context "when the variation contains an unsupported format" do
        let(:unsupported_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(format: "html")) }
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/#{unsupported_encoded}" alt="Unsupported format"></p>) }

        it "falls back to the original blob URL" do
          expect(subject).not_to include("/rails/active_storage/representations/")
        end
      end

      context "when the variation has an oversized dimension" do
        let(:oversized_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(resize_to_limit: [100, 99_999])) }
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/#{oversized_encoded}" alt="Oversized"></p>) }

        it "falls back to the original blob URL" do
          expect(subject).not_to include("/rails/active_storage/representations/")
        end
      end

      context "when the variation has an incomplete resize_and_pad dimension" do
        let(:incomplete_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(resize_and_pad: [100, nil])) }
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/#{incomplete_encoded}" alt="Incomplete padding"></p>) }

        it "falls back to the original blob URL" do
          expect(subject).not_to include("/rails/active_storage/representations/")

          doc = Nokogiri::HTML(subject)
          expect(doc.at("img[alt='Incomplete padding']").attr(:src)).to be_blob_url(image_blob)
        end
      end

      context "when the variation is not valid base64" do
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/a" alt="Invalid base64"></p>) }

        it "falls back to the original blob URL without raising" do
          expect { subject }.not_to raise_error
          expect(subject).not_to include("/rails/active_storage/representations/")
        end
      end

      context "when the variation is applied to a non-image blob" do
        let(:variation_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(format: "png", resize_to_limit: [100, 100])) }
        let(:content) { %(<p><img src="#{document_blob.to_global_id}/#{variation_encoded}" alt="Non-image"></p>) }

        it "falls back to the original blob URL without raising" do
          expect { subject }.not_to raise_error
          expect(subject).not_to include("/rails/active_storage/representations/")
        end
      end

      context "when the variation uses a supported transformation" do
        let(:supported_encoded) { Base64.strict_encode64(ActiveSupport::JSON.encode(format: "png", resize_to_fit: [100, 100])) }
        let(:content) { %(<p><img src="#{image_blob.to_global_id}/#{supported_encoded}" alt="Supported"></p>) }

        it "renders a representation URL" do
          expect(subject).to include("/rails/active_storage/representations/")
        end
      end
    end
  end
end

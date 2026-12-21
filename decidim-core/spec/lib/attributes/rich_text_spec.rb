# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Attributes::RichText do
    let(:attribute) { described_class.new }

    describe "#type" do
      it "returns :decidim/attributes/rich_text" do
        expect(subject.type).to be(:"decidim/attributes/rich_text")
      end
    end

    describe "#serialize" do
      subject { attribute.serialize(value) }

      context "with a regular string value" do
        let(:value) { "foo" }

        it "returns the unconverted value" do
          expect(subject).to eq(value)
        end
      end

      context "when the string includes a blob URL" do
        let(:current_host) { "https://example.lvh.me" }
        let(:image_blob) { create(:blob, :image) }
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.url}" alt="Image blob"></p>
          HTML
        end

        before do
          ActiveStorage::Current.url_options = { host: current_host }
        end

        it "converts the blob URL to a blob reference" do
          expect(subject).to eq(
            <<~HTML.squish
              <p><img src="#{image_blob.to_global_id}" alt="Image blob"></p>
            HTML
          )
        end
      end
    end

    describe "#cast" do
      subject { attribute.cast(value) }

      context "with a regular string value" do
        let(:value) { "foo" }

        it "returns the unconverted value" do
          expect(subject).to eq(value)
        end
      end

      context "when the string includes a reference to a blob" do
        let(:organization) { create(:organization) }
        let(:current_host) { "https://example.lvh.me" }
        let(:image_blob) { create(:editor_image, organization:).file.blob }
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}" alt="Image blob"></p>
          HTML
        end

        before do
          ActiveStorage::Current.url_options = { host: current_host }
        end

        around do |example|
          RequestStore.store[:current_organization] = organization
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        it "converts the blob reference to a blob URL" do
          doc = Nokogiri::HTML(subject)

          blob_regex = %r{/rails/active_storage/disk/([^/]+)/[^/]}
          image_src = doc.at("img").attr(:src)
          expect(image_src).to match(blob_regex)

          expect(image_src).to be_blob_url(image_blob)
        end

        it "round-trips the blob reference when the form is saved" do
          expect(attribute.serialize(subject)).to include(image_blob.to_global_id.to_s)
        end
      end

      context "when the blob requires a private download" do
        let(:organization) { create(:organization) }
        let(:private_export) { create(:private_export, organization:) }
        let(:image_blob) { private_export.file.blob }
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}" alt="Private export"></p>
          HTML
        end

        around do |example|
          RequestStore.store[:current_organization] = organization
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        it "keeps the blob reference instead of a private download URL" do
          image_src = Nokogiri::HTML(subject).at("img").attr(:src)
          expect(image_src).to eq(image_blob.to_global_id.to_s)
          expect(subject).not_to include("/private_downloads/")
        end

        it "round-trips the blob reference when the form is saved" do
          expect(attribute.serialize(subject)).to include(image_blob.to_global_id.to_s)
        end
      end

      context "when the organization is unknown" do
        let(:organization) { create(:organization) }
        let(:image_blob) { create(:editor_image, organization:).file.blob }
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}" alt="Image blob"></p>
          HTML
        end

        around do |example|
          RequestStore.store[:current_organization] = nil
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        it "keeps the blob reference instead of deleting it" do
          expect(Nokogiri::HTML(subject).at("img").attr(:src)).to eq(image_blob.to_global_id.to_s)
        end
      end

      context "when the blob belongs to another organization" do
        let(:organization) { create(:organization) }
        let(:other_organization) { create(:organization) }
        let(:image_blob) { create(:editor_image, organization: other_organization).file.blob }
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}" alt="Image blob"></p>
          HTML
        end

        around do |example|
          RequestStore.store[:current_organization] = organization
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        it "keeps the blob reference without rendering a URL" do
          image_src = Nokogiri::HTML(subject).at("img").attr(:src)
          expect(image_src).to eq(image_blob.to_global_id.to_s)
          expect(subject).not_to include("/rails/active_storage/")
          expect(subject).not_to include("/private_downloads/")
        end
      end

      context "when the string includes an unsafe blob variation" do
        let(:organization) { create(:organization) }
        let(:current_host) { "https://example.lvh.me" }
        let(:image_blob) { create(:editor_image, organization:).file.blob }
        let(:unsafe_variation) do
          Base64.strict_encode64(ActiveSupport::JSON.encode("instance_eval" => "1", "format" => "png"))
        end
        let(:value) do
          <<~HTML.squish
            <p><img src="#{image_blob.to_global_id}/#{unsafe_variation}" alt="Image blob"></p>
          HTML
        end

        before do
          ActiveStorage::Current.url_options = { host: current_host }
        end

        around do |example|
          RequestStore.store[:current_organization] = organization
          example.run
        ensure
          RequestStore.store[:current_organization] = nil
        end

        it "falls back to the original blob URL" do
          expect(subject).not_to include("/rails/active_storage/representations/")
          expect(Nokogiri::HTML(subject).at("img").attr(:src)).to be_blob_url(image_blob)
        end
      end
    end
  end
end

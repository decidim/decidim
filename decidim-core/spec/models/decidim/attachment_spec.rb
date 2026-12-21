# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Attachment do
    subject { build(:attachment) }

    RSpec::Matchers.define :be_url do |_expected|
      match do |actual|
        actual =~ URI::DEFAULT_PARSER.make_regexp
      end
    end

    let(:organization) { subject.organization }

    it { is_expected.to be_valid }

    describe "validations" do
      context "when the file is too big" do
        before do
          organization.settings.tap do |settings|
            settings.upload.maximum_file_size.default = 5
          end
          allow(subject.file.blob).to receive(:byte_size).and_return(11.megabytes)
        end

        it { is_expected.not_to be_valid }
      end

      # See UploaderImageDimensionsValidator#validate_image_size
      context "when the file is a malicious image" do
        subject do
          build(
            :attachment,
            file: ActiveStorage::Blob.create_and_upload!(
              io: File.open(attachment_path),
              filename: "image.jpeg",
              content_type: "image/jpeg"
            )
          )
        end

        let(:attachment_path) { Decidim::Dev.asset("malicious.jpg") }

        it { is_expected.not_to be_valid }

        it "shows the correct error" do
          expect(subject.valid?).to be(false)
          expect(subject.errors[:file]).to contain_exactly("File resolution is too large")
        end
      end

      # See UploaderImageContentValidator#validate_image_content
      context "when the file is a spoofed image" do
        subject do
          build(
            :attachment,
            file: ActiveStorage::Blob.create_and_upload!(
              io: File.open(attachment_path),
              filename: "image.png",
              content_type: "image/png",
              identify: false
            )
          )
        end

        let(:attachment_path) { Decidim::Dev.asset("spoofed_image.png") }

        it { is_expected.not_to be_valid }

        it "shows the correct error" do
          expect(subject.valid?).to be(false)
          expect(subject.errors[:file]).to contain_exactly("The file is not a valid image")
        end
      end

      # See UploaderImageContentValidator#read_attached. When a file is
      # attached to a new record, its blob is not persisted until the record is
      # saved, so the bytes are checked from the pending attachable.
      context "when the file is a spoofed image pending in a new record" do
        subject do
          build(:attachment, file: Decidim::Dev.test_file("spoofed_image_binary.png", "image/png"))
        end

        it { is_expected.not_to be_valid }

        it "shows the correct error" do
          expect(subject.valid?).to be(false)
          expect(subject.errors[:file]).to contain_exactly("The file is not a valid image")
        end
      end

      # See Decidim::SvgContentValidator. SVG documents can contain scripts and
      # other active content, so their contents are validated before the file
      # is stored.
      context "when the file is an SVG with active content" do
        subject do
          build(
            :attachment,
            file: ActiveStorage::Blob.create_and_upload!(
              io: File.open(Decidim::Dev.asset("malicious_svg_script.svg")),
              filename: "logo.svg",
              content_type: "image/svg+xml",
              identify: false
            )
          )
        end

        it { is_expected.not_to be_valid }

        it "shows the correct error" do
          expect(subject.valid?).to be(false)
          expect(subject.errors[:file]).to contain_exactly("The file contains unsafe content")
        end
      end
    end

    describe "file_type" do
      it "returns the file extension" do
        expect(subject.file_type).to eq("jpeg")
      end

      context "when the url is in S3" do
        before do
          allow(subject).to receive(:url).and_return("https://s3.example.com/1234?response-content-disposition=inline&filename=image.jpeg&response-content-type=image%2Fjpeg")
        end

        it "returns the file extension" do
          expect(subject.file_type).to eq("jpeg")
        end
      end

      context "when the attachment requires a private download" do
        let(:organization) { create(:organization) }
        let(:restricted_process) { create(:participatory_process, :published, :restricted, organization:) }

        subject { create(:attachment, :with_pdf, attached_to: restricted_process) }

        it "returns the file extension" do
          expect(subject.file_type).to eq("pdf")
        end
      end
    end

    context "when it has an image" do
      subject { create(:attachment, :with_image) }

      it "has a thumbnail" do
        expect(subject.thumbnail_url).not_to be_nil
      end

      it "has a big version" do
        expect(subject.big_url).not_to be_nil
      end

      context "when the image is an invariable format" do
        before do
          allow(ActiveStorage).to receive(:variable_content_types).and_return(%w(image/bmp))
        end

        it "has a thumbnail" do
          expect(subject.thumbnail_url).not_to be_nil
        end

        it "has a big version" do
          expect(subject.big_url).not_to be_nil
        end
      end

      describe "link?" do
        it "returns false" do
          expect(subject.link?).to be(false)
        end
      end

      describe "photo?" do
        it "returns true" do
          expect(subject.photo?).to be(true)
        end
      end

      describe "document?" do
        it "returns false" do
          expect(subject.document?).to be(false)
        end
      end
    end

    context "when it has a document" do
      subject { create(:attachment, :with_pdf) }

      describe "url" do
        context "when attached to an open space" do
          it "returns the ActiveStorage URL" do
            expect(subject.url).to include("/rails/active_storage/")
          end

          it "returns the ActiveStorage URL for the given host" do
            url = URI.parse(subject.url(host: organization.host))

            expect(url.host).to eq(organization.host)
            expect(url.port).to eq(Capybara.server_port)
            expect(url.path).to include("/rails/active_storage/")
          end

          it "returns an HTTP URL for the given host when SSL is not forced" do
            expect(subject.url(host: organization.host)).to start_with("http://")
          end

          context "when a non-default port is configured" do
            before do
              allow(ENV).to receive(:fetch).and_call_original
              allow(ENV).to receive(:fetch).with("HTTP_PORT", instance_of(Integer)).and_return("3000")
            end

            it "returns the ActiveStorage URL with the configured port" do
              url = URI.parse(subject.url(host: organization.host))

              expect(url.host).to eq(organization.host)
              expect(url.port).to eq(3000)
            end
          end

          context "when the application forces SSL" do
            before { allow(Rails.application.config).to receive(:force_ssl).and_return(true) }

            it "returns an HTTPS URL for the given host" do
              expect(subject.url(host: organization.host)).to start_with("https://")
            end
          end

          context "when a CDN host is configured" do
            before do
              allow(Decidim).to receive(:storage_cdn_host).and_return("https://cdn.example.org")
              allow(ENV).to receive(:fetch).and_call_original
              allow(ENV).to receive(:fetch).with("HTTP_PORT", instance_of(Integer)).and_return("3000")
            end

            it "returns the ActiveStorage URL on the CDN host without the application port" do
              expect(subject.url(host: organization.host)).to start_with("https://cdn.example.org/rails/active_storage/")
            end
          end
        end

        context "when attached to a restricted space" do
          let(:restricted_process) { create(:participatory_process, :restricted, :published, organization: subject.organization) }

          before do
            subject.attached_to = restricted_process
          end

          it "returns the private download URL" do
            expect(subject.url).to include("/private_downloads/")
          end

          it "returns the private download URL for the given host as an absolute URL" do
            expected_url = Decidim::Core::Engine.routes.url_helpers.private_download_url(
              Decidim::PrivateDownload.for(subject, attachment_name: :file).token,
              host: organization.host,
              port: Capybara.server_port
            )

            expect(subject.url(host: organization.host)).to eq(expected_url)
          end

          it "returns an HTTP URL for the given host when SSL is not forced" do
            expect(subject.url(host: organization.host)).to start_with("http://")
          end

          context "when a non-default port is configured" do
            before do
              allow(ENV).to receive(:fetch).and_call_original
              allow(ENV).to receive(:fetch).with("HTTP_PORT", instance_of(Integer)).and_return("3000")
            end

            it "returns the private download URL with the configured port" do
              url = URI.parse(subject.url(host: organization.host))

              expect(url.host).to eq(organization.host)
              expect(url.port).to eq(3000)
              expect(url.path).to include("/private_downloads/")
            end
          end

          context "when the application forces SSL" do
            before { allow(Rails.application.config).to receive(:force_ssl).and_return(true) }

            it "returns an HTTPS URL for the given host" do
              expect(subject.url(host: organization.host)).to start_with("https://")
            end
          end

          context "when a CDN host is configured" do
            before do
              allow(Decidim).to receive(:storage_cdn_host).and_return("https://cdn.example.org")
              allow(ENV).to receive(:fetch).and_call_original
              allow(ENV).to receive(:fetch).with("HTTP_PORT", instance_of(Integer)).and_return("3000")
            end

            it "keeps the private download URL on the application host with the configured port" do
              url = URI.parse(subject.url(host: organization.host))

              expect(url.host).to eq(organization.host)
              expect(url.port).to eq(3000)
              expect(url.path).to include("/private_downloads/")
            end
          end
        end
      end

      describe "private downloads" do
        let(:user) { create(:user) }
        let(:organization) { user.organization }
        let(:other_user) { create(:user, organization:) }
        let(:owner) { create(:private_export, attached_to: user, organization:) }
        let(:attachment) { build(:attachment, :with_pdf, attached_to: owner) }

        describe "#private_download_required?" do
          it "returns true when the attached record requires a private download" do
            expect(attachment.private_download_required?).to be(true)
          end

          context "when the attached record does not require a private download" do
            let(:owner) { create(:participatory_process, :published, organization:) }

            it "falls back to the restricted space check" do
              expect(attachment.private_download_required?).to be(false)
            end
          end
        end

        describe "#private_download_authorized?" do
          it "delegates the authorization to the attached record" do
            expect(attachment.private_download_authorized?(user, "file")).to be(true)
            expect(attachment.private_download_authorized?(other_user, "file")).to be(false)
          end

          it "rejects attachment names other than file" do
            expect(attachment.private_download_authorized?(user, "other")).to be(false)
          end
        end

        describe "#url" do
          let(:attachment) { create(:attachment, :with_pdf, attached_to: owner) }

          it "returns the private download URL as an absolute URL for the given host" do
            url = URI.parse(attachment.url(host: organization.host))

            expect(url.host).to eq(organization.host.split(":").first)
            expect(url.path).to include("/private_downloads/")
          end
        end
      end

      it "does not have a thumbnail" do
        expect(subject.thumbnail_url).to be_nil
      end

      it "does not have a big version" do
        expect(subject.big_url).to be_nil
      end

      describe "link?" do
        it "returns false" do
          expect(subject.link?).to be(false)
        end
      end

      describe "photo?" do
        it "returns false" do
          expect(subject.photo?).to be(false)
        end
      end

      describe "document?" do
        it "returns true" do
          expect(subject.document?).to be(true)
        end
      end
    end

    context "when it has a link" do
      subject { build(:attachment, :with_link) }

      it "has a correct link url" do
        expect(subject.link).to be_url
      end

      it "returns the link url for the given host" do
        expect(subject.url(host: "example.org")).to eq(subject.link)
      end

      describe "link?" do
        it "returns true" do
          expect(subject.link?).to be(true)
        end
      end

      describe "photo?" do
        it "returns false" do
          expect(subject.photo?).to be(false)
        end
      end

      describe "document?" do
        it "returns true" do
          expect(subject.document?).to be(true)
        end
      end
    end
  end
end

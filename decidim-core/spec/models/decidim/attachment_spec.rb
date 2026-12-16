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

      it "uses the ActiveStorage URL for the thumbnail in an open space" do
        expect(subject.thumbnail_url).to include("/rails/active_storage/")
      end

      it "uses the ActiveStorage URL for the big version in an open space" do
        expect(subject.big_url).to include("/rails/active_storage/")
      end

      context "when attached to a restricted space" do
        subject { create(:attachment, :with_image, attached_to: restricted_process) }

        let(:restricted_process) { create(:participatory_process, :restricted, :published) }

        it "returns a private download URL for the thumbnail" do
          expect(subject.thumbnail_url).to include("/private_downloads/")
          expect(subject.thumbnail_url).not_to include("/rails/active_storage/")
        end

        it "returns a private download URL for the big version" do
          expect(subject.big_url).to include("/private_downloads/")
          expect(subject.big_url).not_to include("/rails/active_storage/")
        end

        it "uses different tokens for the thumbnail and big versions" do
          thumbnail_token = Rack::Utils.unescape(URI.parse(subject.thumbnail_url).path.split("/").last)
          big_token = Rack::Utils.unescape(URI.parse(subject.big_url).path.split("/").last)

          expect(subject.thumbnail_url).not_to eq(subject.big_url)
          expect(Decidim::PrivateDownload.from_token(thumbnail_token).variant).to eq(:thumbnail)
          expect(Decidim::PrivateDownload.from_token(big_token).variant).to eq(:big)
        end
      end

      context "when attached to a meeting" do
        let(:participatory_space) { create(:participatory_process, :published, :open) }
        let(:meeting_component) { create(:meeting_component, :published, participatory_space:) }
        let(:meeting) { create(:meeting, :published, component: meeting_component, private_meeting:, transparent:) }
        let(:private_meeting) { true }
        let(:transparent) { false }

        subject { create(:attachment, :with_image, attached_to: meeting) }

        it "returns private download URLs for a private non-transparent meeting in an open space" do
          expect(subject.url).to include("/private_downloads/")
          expect(subject.thumbnail_url).to include("/private_downloads/")
          expect(subject.big_url).to include("/private_downloads/")
          expect(subject.thumbnail_url).not_to include("/rails/active_storage/")
          expect(subject.big_url).not_to include("/rails/active_storage/")
        end

        context "when the space is transparent" do
          let(:participatory_space) { create(:participatory_process, :published, :transparent) }

          it "returns private download URLs for a private non-transparent meeting" do
            expect(subject.url).to include("/private_downloads/")
            expect(subject.thumbnail_url).to include("/private_downloads/")
            expect(subject.big_url).to include("/private_downloads/")
          end
        end

        context "when the meeting is public" do
          let(:private_meeting) { false }

          it "returns ActiveStorage URLs" do
            expect(subject.url).to include("/rails/active_storage/")
            expect(subject.thumbnail_url).to include("/rails/active_storage/")
            expect(subject.big_url).to include("/rails/active_storage/")
          end
        end

        context "when the meeting is private but transparent" do
          let(:transparent) { true }

          it "returns ActiveStorage URLs" do
            expect(subject.url).to include("/rails/active_storage/")
            expect(subject.thumbnail_url).to include("/rails/active_storage/")
            expect(subject.big_url).to include("/rails/active_storage/")
          end
        end

        context "when the meeting is hidden" do
          let(:meeting) { create(:meeting, :published, :hidden, component: meeting_component, private_meeting: false) }

          before { meeting.reload }

          it "returns private download URLs" do
            expect(subject.url).to include("/private_downloads/")
            expect(subject.thumbnail_url).to include("/private_downloads/")
            expect(subject.big_url).to include("/private_downloads/")
          end
        end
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
        end

        context "when attached to a restricted space" do
          let(:restricted_process) { create(:participatory_process, :restricted, :published, organization: subject.organization) }

          before do
            subject.attached_to = restricted_process
          end

          it "returns the private download URL" do
            expect(subject.url).to include("/private_downloads/")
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

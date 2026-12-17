# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::BlobRenderer do
    let(:renderer) { described_class.new(content) }
    let(:organization) { create(:organization) }

    describe "#render" do
      subject { renderer.render(organization:) }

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
    end
  end
end

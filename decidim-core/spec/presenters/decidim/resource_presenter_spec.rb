# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ResourcePresenter, type: :helper do
    let(:organization) { create(:organization) }
    let(:resource) { create(:dummy_resource, component: create(:component, manifest_name: "dummy", organization:)) }

    subject { described_class.new(resource) }

    describe "#editor_locales" do
      let(:user) { create(:user, :confirmed, organization:) }
      let(:user2) { create(:user, :confirmed, organization:) }

      let(:data) { html }
      let(:html) do
        <<~HTML
          <p>Paragraph with a user mention #{user.to_global_id} and another user mention #{user2.to_global_id}</p>
        HTML
      end
      let(:editor_html) do
        <<~HTML
          <p>Paragraph with a user mention #{html_mention(user)} and another user mention #{html_mention(user2)}</p>
        HTML
      end

      it "converts the mentions to WYSIWYG editor ready elements" do
        expect(subject.editor_locales(data, false)).to eq(editor_html)
      end

      context "when modifying all locales" do
        let(:data) { { en: html, es: html } }

        it "converts the mentions to WYSIWYG editor ready elements" do
          expect(subject.editor_locales(data, true)).to eq(en: editor_html, es: editor_html)
        end
      end

      context "when the content references a private blob" do
        let(:private_export) { create(:private_export, organization:) }
        let(:blob) { private_export.file.blob }
        let(:data) { "Image #{blob.to_global_id}" }

        it "keeps the blob reference instead of a private download URL" do
          content = subject.editor_locales(data, false)

          expect(content).to include(blob.to_global_id.to_s)
          expect(content).not_to include("/private_downloads/")
        end
      end

      def html_mention(mentionable)
        mention = "@#{mentionable.nickname}"
        label = mention
        %(<span data-type="mention" data-id="#{mention}" data-label="#{label}">#{label}</span>)
      end
    end

    describe "#plain_locales" do
      let(:proposal) { create(:proposal, component: create(:proposal_component, organization:), title: { en: "Fish & Chips proposal" }) }
      let(:data) { "Look at #{proposal.to_global_id}" }

      it "returns the plain mention title without HTML escaping" do
        result = subject.plain_locales(data, false)

        expect(result).to eq("Look at Fish & Chips proposal")
        expect(result).not_to be_html_safe
      end

      context "when modifying all locales" do
        let(:data) { { en: "Look at #{proposal.to_global_id}", es: "Look at #{proposal.to_global_id}" } }

        it "returns the plain mention titles for all locales" do
          expect(subject.plain_locales(data, true)).to eq(
            en: "Look at Fish & Chips proposal",
            es: "Look at Fish & Chips proposal"
          )
        end
      end

      context "when the content references a private blob" do
        let(:private_export) { create(:private_export, organization:) }
        let(:blob) { private_export.file.blob }
        let(:data) { { "en" => "Image #{blob.to_global_id}" } }

        it "keeps the blob reference instead of a private download URL" do
          content = subject.plain_locales(data, true)["en"]

          expect(content).to include(blob.to_global_id.to_s)
          expect(content).not_to include("/private_downloads/")
        end
      end
    end

    describe "#title" do
      let(:blob) { create(:editor_image, organization: blob_organization).file.blob }
      let(:data) { { "en" => "Title with #{blob.to_global_id}" } }

      context "when the blob belongs to another organization" do
        let(:blob_organization) { create(:organization) }

        it "does not render the blob URL" do
          expect(subject.title(data, false, false)).not_to include("/rails/active_storage/")
          expect(subject.title(data, false, false)).not_to include("/private_downloads/")
        end
      end

      context "when the blob belongs to the current organization" do
        let(:blob_organization) { organization }

        it "renders the blob URL" do
          expect(subject.title(data, false, false)).to include("/rails/active_storage/")
        end
      end
    end
  end
end

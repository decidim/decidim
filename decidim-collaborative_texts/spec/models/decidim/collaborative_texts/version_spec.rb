# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe Version do
      subject { collaborative_text_version }

      let(:collaborative_text_version) { build(:collaborative_text_version, draft:) }
      let(:draft) { false }

      it { is_expected.to be_valid }
      it { is_expected.not_to be_draft }

      it "returns the version number" do
        expect(collaborative_text_version.version_number).to eq(0)
      end

      it "has a document" do
        expect(collaborative_text_version.document).to be_a(Decidim::CollaborativeTexts::Document)
      end

      it "is invalid without a body" do
        collaborative_text_version.body = nil
        expect(collaborative_text_version).to be_invalid
      end

      it "is invalid without a document" do
        collaborative_text_version.document = nil
        expect(collaborative_text_version).to be_invalid
      end

      context "when it is a draft" do
        let(:draft) { true }

        it { is_expected.to be_valid }
        it { is_expected.to be_draft }
      end

      context "when version already exists" do
        let!(:previous_version) { create(:collaborative_text_version, document: collaborative_text_version.document, draft: previous_draft) }
        let(:previous_draft) { false }

        it { is_expected.to be_valid }
        it { is_expected.not_to be_draft }

        it "returns the version number" do
          expect(collaborative_text_version.version_number).to eq(1)
        end

        context "when previous version is a draft" do
          let(:previous_draft) { true }

          it { is_expected.to be_valid }
        end

        context "when it is a draft" do
          let(:draft) { true }

          it { is_expected.to be_valid }
          it { is_expected.to be_draft }

          context "when previous version is a draft" do
            let(:previous_draft) { true }

            it { is_expected.to be_invalid }
          end
        end
      end

      describe "#rendered_first_level_nodes" do
        let(:body) { "<p>First</p><img src=\"x\"><p>Second   paragraph</p>" }
        let(:collaborative_text_version) { build(:collaborative_text_version, body:) }

        it "returns the identifiers and normalized text of the scrubbed first-level elements" do
          expect(collaborative_text_version.rendered_first_level_nodes).to eq(
            [
              { id: 1, text: "First" },
              { id: 2, text: "Second paragraph" }
            ]
          )
        end

        context "when the body has saved node ids" do
          let(:body) { "<p id=\"ct-node-5\">One</p><p id=\"ct-node-9\">Two</p>" }

          it "keeps the saved identifiers" do
            expect(collaborative_text_version.rendered_first_level_nodes).to eq(
              [
                { id: 5, text: "One" },
                { id: 9, text: "Two" }
              ]
            )
          end
        end

        it "memoizes the rendered body" do
          rendered_body = instance_double(RenderedBody, first_level_nodes: [{ id: 1, text: "First" }])
          allow(RenderedBody).to receive(:new).and_return(rendered_body)

          2.times { collaborative_text_version.rendered_first_level_nodes }

          expect(RenderedBody).to have_received(:new).once
        end
      end

      context "when it has suggestions" do
        let(:collaborative_text_version) { create(:collaborative_text_version) }
        let!(:suggestions) { create_list(:collaborative_text_suggestion, 3, document_version: collaborative_text_version) }

        it "has suggestions" do
          expect(collaborative_text_version.suggestions.count).to eq(3)
          expect(collaborative_text_version.suggestions_count).to eq(3)
          expect(collaborative_text_version.suggestions.first).to be_a(Decidim::CollaborativeTexts::Suggestion)
          expect(collaborative_text_version.suggestions.first.document_version).to eq(collaborative_text_version)
          expect(collaborative_text_version.document.suggestions.count).to eq(3)
          expect(collaborative_text_version.document.reload.suggestions_count).to eq(3)
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe SuggestionForm do
      subject(:form) { described_class.from_params(attributes).with_context(context) }

      let(:context) { { current_user: user } }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:organization) { create(:organization) }
      let(:document) { create(:collaborative_text_document, component:, document_versions: [document_version]) }
      let(:document_version) { build(:collaborative_text_version) }
      let(:component) { create(:collaborative_text_component, organization:) }
      let(:attributes) do
        {
          changeset: {
            original: ["original text"],
            replace: ["replacement text"],
            firstNode: 1,
            lastNode: 2
          },
          document_id: document.id,
          render_format: RenderedBody::FORMAT
        }
      end

      describe "attributes" do
        it "has a changeset" do
          expect(form.changeset).to eq(
            {
              "original" => ["original text"],
              "replace" => ["replacement text"],
              "firstNode" => 1,
              "lastNode" => 2
            }
          )
        end

        it "has a status" do
          expect(form.status).to eq("pending")
        end

        it "has a document_id" do
          expect(form.document_id).to eq(document.id)
        end

        it "has a render format" do
          expect(form.render_format).to eq(RenderedBody::FORMAT)
        end

        it "has an author" do
          expect(form.author).to eq(user)
        end

        it "has a document" do
          expect(form.document).to eq(document)
        end

        it "has a document_version" do
          expect(form.document_version).to eq(document.current_version)
        end
      end

      describe "validations" do
        context "when changeset is blank" do
          let(:attributes) { { changeset: {}, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Changeset cannot be blank.")
          end
        end

        context "when changeset is not a hash" do
          let(:attributes) { { changeset: "invalid", document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Changeset is invalid.")
          end
        end

        context "when the changeset has unknown keys" do
          let(:attributes) do
            {
              changeset: {
                original: ["original text"],
                replace: ["replacement text"],
                firstNode: 1,
                lastNode: 2,
                junk: "x" * 20_000
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Changeset is invalid.")
          end
        end

        context "when original is not an array of strings" do
          let(:attributes) do
            {
              changeset: {
                original: "original text",
                replace: ["replacement text"],
                firstNode: 1,
                lastNode: 2
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Changeset is invalid.")
          end
        end

        context "when replace is not an array of strings" do
          let(:attributes) do
            {
              changeset: {
                original: ["original text"],
                replace: [1],
                firstNode: 1,
                lastNode: 2
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Changeset is invalid.")
          end
        end

        context "when firstNode is zero" do
          let(:attributes) { { changeset: { firstNode: 0, lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode is not a number" do
          let(:attributes) { { changeset: { firstNode: "not a number", lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode has trailing characters" do
          let(:attributes) { { changeset: { firstNode: "1abc", lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode is an array" do
          let(:attributes) { { changeset: { firstNode: [1], lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid without raising an error" do
            expect { form.valid? }.not_to raise_error
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode is a hash" do
          let(:attributes) { { changeset: { firstNode: { "a" => 1 }, lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid without raising an error" do
            expect { form.valid? }.not_to raise_error
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode is an oversized digit string" do
          let(:attributes) { { changeset: { firstNode: "1#{"0" * 20_000}", lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid without raising an error" do
            expect { form.valid? }.not_to raise_error
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when firstNode is greater than the maximum node id" do
          let(:attributes) { { changeset: { firstNode: Suggestion::MAX_NODE_ID + 1, lastNode: 2 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when the node ids are sent as top-level attributes" do
          let(:attributes) do
            {
              firstNode: first_node,
              lastNode: "2",
              original: ["original text"],
              replace: ["replacement text"],
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end
          let(:first_node) { "1" }

          it "keeps the node ids and is valid" do
            expect(form).to be_valid
            expect(form.changeset).to include("firstNode" => "1", "lastNode" => "2")
          end

          context "when the node id is an integer" do
            let(:first_node) { 1 }

            it "is valid" do
              expect(form).to be_valid
            end
          end

          context "when firstNode has trailing characters" do
            let(:first_node) { "1abc" }

            it "is invalid" do
              expect(form).not_to be_valid
              expect(form.errors[:base]).to include("Invalid selected nodes.")
            end
          end

          context "when firstNode is an array" do
            let(:first_node) { [1] }

            it "is invalid without raising an error" do
              expect { form.valid? }.not_to raise_error
              expect(form).not_to be_valid
              expect(form.errors[:base]).to include("Invalid selected nodes.")
            end
          end
        end

        context "when lastNode is zero" do
          let(:attributes) { { changeset: { firstNode: 1, lastNode: 0 }, document_id: document.id, render_format: RenderedBody::FORMAT } }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("Invalid selected nodes.")
          end
        end

        context "when the changeset has too many nodes" do
          let(:attributes) do
            {
              changeset: {
                original: Array.new(Suggestion::MAX_CHANGESET_NODES + 1, "a"),
                replace: ["replacement text"],
                firstNode: 1,
                lastNode: 2
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("The suggestion affects too many nodes.")
          end
        end

        context "when the changeset is too large" do
          let(:attributes) do
            {
              changeset: {
                original: ["a" * (Suggestion::MAX_CHANGESET_BYTES + 1)],
                replace: ["replacement text"],
                firstNode: 1,
                lastNode: 2
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("The suggestion is too large.")
          end
        end

        context "when the changeset is built with symbol keys and is too large" do
          let(:symbol_changeset) do
            {
              original: ["a" * (Suggestion::MAX_CHANGESET_BYTES + 1)],
              replace: ["replacement text"],
              firstNode: 1,
              lastNode: 2
            }
          end
          let(:direct_form) { described_class.new(changeset: symbol_changeset, document_id: document.id, render_format: RenderedBody::FORMAT) }

          it "is invalid" do
            expect(direct_form).not_to be_valid
            expect(direct_form.errors[:base]).to include("The suggestion is too large.")
          end

          it "is invalid when the changeset is read with symbol keys" do
            allow(direct_form).to receive(:changeset).and_return(symbol_changeset)

            expect(direct_form).not_to be_valid
            expect(direct_form.errors[:base]).to include("The suggestion is too large.")
          end
        end

        context "when the changeset is exactly at the limits" do
          let(:attributes) do
            {
              changeset: {
                original: ["a" * Suggestion::MAX_CHANGESET_BYTES],
                replace: Array.new(Suggestion::MAX_CHANGESET_NODES, "b"),
                firstNode: 1,
                lastNode: 2
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is valid" do
            expect(form).to be_valid
          end
        end

        context "when the node ids are digit strings" do
          let(:attributes) do
            {
              changeset: {
                original: ["original text"],
                replace: ["replacement text"],
                firstNode: "1",
                lastNode: "2"
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is valid" do
            expect(form).to be_valid
          end
        end

        context "when the node ids are at the maximum allowed value" do
          let(:attributes) do
            {
              changeset: {
                original: ["original text"],
                replace: ["replacement text"],
                firstNode: Suggestion::MAX_NODE_ID,
                lastNode: Suggestion::MAX_NODE_ID.to_s
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            }
          end

          it "is valid" do
            expect(form).to be_valid
          end
        end

        context "when the render format is missing" do
          let(:attributes) { super().except(:render_format) }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("This page is outdated. Reload the page and try again.")
          end
        end

        context "when the render format is outdated" do
          let(:attributes) { super().merge(render_format: 0) }

          it "is invalid" do
            expect(form).not_to be_valid
            expect(form.errors[:base]).to include("This page is outdated. Reload the page and try again.")
          end
        end

        context "when all attributes are valid" do
          it "is valid" do
            expect(form).to be_valid
          end
        end
      end
    end
  end
end

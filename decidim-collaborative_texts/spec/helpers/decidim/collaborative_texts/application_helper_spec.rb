# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe ApplicationHelper do
      let(:component) { double("Component", name: { en: "Collaborative Texts on fire!" }) }

      before do
        allow(helper).to receive(:current_component).and_return(component)
      end

      describe "#component_name" do
        it "returns the translated name of the current component when defined" do
          expect(helper.component_name).to eq("Collaborative Texts on fire!")
        end
      end

      describe "#document_i18n" do
        it "returns the expected i18n keys with translations" do
          expect(helper.document_i18n.keys).to contain_exactly(:commentsPage, :consolidateConfirm, :rolloutConfirm, :selectionActive)
        end
      end

      describe "#collaborative_texts_snippet" do
        let(:body) do
          "<p>Safe content</p><p>Danger <script>alert('xss')</script><img src=\"x\" onerror=\"alert('xss')\"></p>"
        end
        let(:version) { build(:collaborative_text_version, body:) }
        let(:suggestions) do
          [double("Suggestion", changeset: { "firstNode" => "2", "lastNode" => "2" })]
        end

        it "sanitizes malicious document content" do
          html = helper.collaborative_texts_snippet(version, suggestions)

          expect(html).to include("Danger")
          expect(html).not_to include("<script")
          expect(html).not_to include("onerror")
        end

        context "when an unsupported element precedes the selected node" do
          let(:body) { "<img src=\"x\"><p>Target paragraph</p><p>Other paragraph</p>" }
          let(:suggestions) do
            [double("Suggestion", changeset: { "firstNode" => "1", "lastNode" => "1" })]
          end

          it "renders the selected node from the scrubbed nodes" do
            html = helper.collaborative_texts_snippet(version, suggestions)

            expect(html).to include("Target paragraph")
            expect(html).not_to include("<img")
            expect(html).not_to include("Other paragraph")
          end
        end

        context "when the nodes have saved identifiers" do
          let(:body) { "<p id=\"ct-node-5\">One</p><p id=\"ct-node-9\">Two</p>" }
          let(:suggestions) do
            [double("Suggestion", changeset: { "firstNode" => "9", "lastNode" => "9" })]
          end

          it "selects the nodes by their saved identifiers" do
            html = helper.collaborative_texts_snippet(version, suggestions)

            expect(html).to include("Two")
            expect(html).not_to include("One")
          end
        end
      end

      describe "#collaborative_texts_suggestion_change" do
        let(:suggestion) do
          double(
            "Suggestion",
            changeset: {
              "replace" => ["<p>Safe content</p><script>alert('xss')</script><img src=\"x\" onerror=\"alert('xss')\">"]
            }
          )
        end

        it "sanitizes malicious suggestion content" do
          html = helper.collaborative_texts_suggestion_change(suggestion)

          expect(html).to include("Safe content")
          expect(html).not_to include("<script")
          expect(html).not_to include("onerror")
          expect(html).not_to include("<img")
        end
      end
    end
  end
end

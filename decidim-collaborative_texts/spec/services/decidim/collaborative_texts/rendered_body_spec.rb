# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe RenderedBody do
      subject(:rendered_body) { described_class.new(version) }

      let(:version) { build(:collaborative_text_version, body:) }

      describe "#first_level_nodes" do
        let(:body) { "<p>Default</p>" }

        context "when the body has no saved node ids" do
          let(:body) do
            "<p>First <b>paragraph</b></p>
            <img src=\"x\" onerror=\"alert('xss')\">
            <p>Second   paragraph</p>"
          end

          it "returns the scrubbed elements with 1-based positions" do
            expect(rendered_body.first_level_nodes).to eq(
              [
                { id: 1, text: "First paragraph" },
                { id: 2, text: "Second paragraph" }
              ]
            )
          end
        end

        context "when the body has saved node ids" do
          let(:body) { "<p id=\"ct-node-5\">One</p><p id=\"ct-node-9\">Two</p>" }

          it "returns the saved identifiers" do
            expect(rendered_body.first_level_nodes).to eq(
              [
                { id: 5, text: "One" },
                { id: 9, text: "Two" }
              ]
            )
          end
        end

        context "when the body mixes saved and unsaved node ids" do
          let(:body) do
            "<p id=\"ct-node-5\">One</p><p>Two</p><p id=\"ct-node-9\">Three</p><p id=\"other\">Four</p>"
          end

          it "uses the saved identifiers where present and positions otherwise" do
            expect(rendered_body.first_level_nodes).to eq(
              [
                { id: 5, text: "One" },
                { id: 2, text: "Two" },
                { id: 9, text: "Three" },
                { id: 4, text: "Four" }
              ]
            )
          end
        end

        context "when the body only contains text" do
          let(:body) { "Plain text without elements" }

          it "returns no nodes" do
            expect(rendered_body.first_level_nodes).to eq([])
          end
        end

        it "memoizes the rendered body" do
          allow(rendered_body).to receive(:decidim_sanitize).and_call_original

          2.times { rendered_body.first_level_nodes }

          expect(rendered_body).to have_received(:decidim_sanitize).once
        end
      end

      describe "#first_level_structure_changed?" do
        let(:body) { "<p>Same</p>" }

        context "when a first-level media element is removed" do
          let(:body) { "<img src=\"x\"><p>Same</p><p>Same</p>" }

          it "returns true" do
            expect(rendered_body.first_level_structure_changed?).to be(true)
          end
        end

        context "when the body has no media" do
          let(:body) { "<p>Same</p><p>Same</p>" }

          it "returns false" do
            expect(rendered_body.first_level_structure_changed?).to be(false)
          end
        end

        context "when the media element is nested" do
          let(:body) { "<p><img src=\"x\"></p><p>Same</p>" }

          it "returns false" do
            expect(rendered_body.first_level_structure_changed?).to be(false)
          end
        end

        context "when an element is removed by both scrubbers" do
          let(:body) { "<form><p>Same</p></form><p>Same</p>" }

          it "returns false" do
            expect(rendered_body.first_level_structure_changed?).to be(false)
          end
        end

        it "memoizes the result" do
          allow(rendered_body).to receive(:decidim_sanitize).and_call_original

          2.times { rendered_body.first_level_structure_changed? }

          expect(rendered_body).to have_received(:decidim_sanitize).twice
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe SuggestionPresenter, type: :helper do
      subject(:presenter) { described_class.new(suggestion) }

      let(:suggestion) { build(:collaborative_text_suggestion) }

      describe "#summary" do
        let(:document_version) { build(:collaborative_text_version, body: "<p>A</p><p>b</p>") }
        let(:changeset) { { "original" => %w(A b), "replace" => %w(a b c), "firstNode" => 1, "lastNode" => 2 } }
        let(:suggestion) { build(:collaborative_text_suggestion, document_version:, changeset:) }

        it "summarizes as a replace" do
          expect(presenter.text).to eq("a b c")
          expect(presenter.original).to eq("A b")
          expect(presenter.type).to eq(:replace)
          expect(presenter.summary).to include("a b c")
          expect(presenter.summary).to include("Replace:")
          expect(presenter.summary).not_to include("Remove:")
          expect(presenter.summary).not_to include("Add:")
          expect(presenter.safe_json).to eq(
            id: suggestion.id,
            changeset: suggestion.changeset,
            summary: presenter.summary,
            status: suggestion.status,
            type: presenter.type,
            applicable: true,
            error: nil,
            createdAt: suggestion.created_at,
            commentsCount: suggestion.comments_count,
            upVotesCount: 0,
            downVotesCount: 0,
            voteWeight: 0
          )
        end

        context "when changeset is empty" do
          let(:changeset) { {} }

          it "returns an empty string" do
            expect(presenter.text).to eq("")
            expect(presenter.original).to eq("")
            expect(presenter.type).to eq(:remove)
            expect(presenter.summary).to include("Remove:")
            expect(presenter.summary).not_to include("Replace:")
            expect(presenter.summary).not_to include("Add:")
          end
        end

        context "when no original text" do
          let(:changeset) { { "replace" => %w(a b c) } }

          it "summarizes as an add" do
            expect(presenter.text).to eq("a b c")
            expect(presenter.original).to eq("")
            expect(presenter.type).to eq(:add)
            expect(presenter.summary).to include("a b c")
            expect(presenter.summary).not_to include("Remove:")
            expect(presenter.summary).not_to include("Replace:")
            expect(presenter.summary).to include("Add:")
          end
        end

        context "when no replace text" do
          let(:changeset) { { "original" => %w(A b) } }

          it "summarizes as a remove" do
            expect(presenter.text).to eq("")
            expect(presenter.original).to eq("A b")
            expect(presenter.type).to eq(:remove)
            expect(presenter.summary).to include("Remove:")
            expect(presenter.summary).not_to include("Replace:")
            expect(presenter.summary).not_to include("Add:")
          end
        end

        context "when changeset is big" do
          let(:changeset) { { "original" => ["A" * 100], "replace" => ["a" * 100, "b" * 100] } }
          let(:length) { 150 + "Replace: ".length }

          it "truncates the summary to 150 characters" do
            expect(suggestion.presenter.text.length).to be > length
            expect(strip_tags(suggestion.presenter.summary).length).to be <= length
          end

          context "when changeset has html" do
            let(:changeset) do
              { "replace" => ["<script>alert('xss')</script>"] }
            end

            it "sanitizes the summary" do
              expect(suggestion.presenter.text).not_to include("<script>")
            end
          end
        end
      end

      describe "#safe_json votes" do
        let(:suggestion) { create(:collaborative_text_suggestion) }
        let(:user) { create(:user, :confirmed, organization: suggestion.organization) }

        before do
          create(:collaborative_text_suggestion_vote, suggestion:, author: user, weight: 1)
          create(:collaborative_text_suggestion_vote, suggestion:, weight: 1)
          create(:collaborative_text_suggestion_vote, suggestion:, weight: -1)
        end

        it "returns the vote counts and the current user vote" do
          json = presenter.safe_json(user)

          expect(json[:upVotesCount]).to eq(2)
          expect(json[:downVotesCount]).to eq(1)
          expect(json[:voteWeight]).to eq(1)
        end

        it "returns a neutral vote when the user has not voted" do
          expect(presenter.safe_json(create(:user, organization: suggestion.organization))[:voteWeight]).to eq(0)
        end

        it "uses the given vote data without querying the votes" do
          json = presenter.safe_json(user, vote_counts: { 1 => 3, -1 => 2 }, user_vote_weight: -1)

          expect(json).to include(upVotesCount: 3, downVotesCount: 2, voteWeight: -1)
        end
      end

      describe "#vote_data" do
        let(:suggestion) { create(:collaborative_text_suggestion) }
        let(:user) { create(:user, :confirmed, organization: suggestion.organization) }

        before do
          create(:collaborative_text_suggestion_vote, suggestion:, author: user, weight: 1)
          create(:collaborative_text_suggestion_vote, suggestion:, weight: 1)
          create(:collaborative_text_suggestion_vote, suggestion:, weight: -1)
        end

        it "returns only the counters and the current user vote" do
          expect(presenter.vote_data(user)).to eq(upVotesCount: 2, downVotesCount: 1, voteWeight: 1)
        end

        it "returns a neutral vote when the user has not voted" do
          expect(presenter.vote_data(create(:user, organization: suggestion.organization))).to eq(
            upVotesCount: 2,
            downVotesCount: 1,
            voteWeight: 0
          )
        end
      end

      describe "#safe_json" do
        let(:document_version) { build(:collaborative_text_version, body: "<p>Hello</p>") }
        let(:changeset) do
          {
            "original" => ["<p>Hello</p><script>alert('xss')</script>"],
            "replace" => [
              "<p onmouseover=\"alert('xss')\">Hello</p>" \
              "<img src=\"x\" onerror=\"alert('xss')\">" \
              "<iframe src=\"https://example.org\"></iframe>" \
              "<video controls><source src=\"x\"></video>" \
              "<audio src=\"x\"></audio>"
            ]
          }
        end
        let(:suggestion) { build(:collaborative_text_suggestion, document_version:, changeset:) }

        it "sanitizes the changeset HTML before sending it to the client" do
          json = presenter.safe_json
          sanitized_original = json[:changeset]["original"].join
          sanitized_replace = json[:changeset]["replace"].join

          expect(sanitized_original).not_to include("<script")
          expect(sanitized_replace).not_to include("onmouseover")
          expect(sanitized_replace).not_to include("onerror")
          expect(sanitized_replace).not_to include("<img")
          expect(sanitized_replace).not_to include("<iframe")
          expect(sanitized_replace).not_to include("<video")
          expect(sanitized_replace).to include("<p>Hello</p>")
        end

        it "sanitizes each node only once" do
          allow(presenter).to receive(:decidim_sanitize).and_call_original

          presenter.safe_json

          expect(presenter).to have_received(:decidim_sanitize).twice
        end

        context "when a legacy changeset leaves less than the default omission size" do
          let(:changeset) do
            { "original" => ["a" * (Suggestion::MAX_CHANGESET_BYTES - remaining), "bb"] }
          end

          context "with one byte remaining" do
            let(:remaining) { 1 }

            it "truncates the node without raising" do
              sanitized = presenter.safe_json[:changeset]["original"]

              expect(sanitized).to eq(["a" * (Suggestion::MAX_CHANGESET_BYTES - 1), "b"])
              expect(sanitized.join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
            end
          end

          context "with two bytes remaining" do
            let(:remaining) { 2 }

            it "keeps the node unchanged" do
              sanitized = presenter.safe_json[:changeset]["original"]

              expect(sanitized).to eq(["a" * (Suggestion::MAX_CHANGESET_BYTES - 2), "bb"])
              expect(sanitized.join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
            end
          end
        end

        context "when the changeset is within the limits" do
          let(:document_version) { build(:collaborative_text_version, body: "<p>ab</p>") }
          let(:changeset) { { "original" => ["ab"], "replace" => ["cd"], "firstNode" => 1, "lastNode" => 1 } }

          it "keeps the strings unchanged" do
            expect(presenter.safe_json[:changeset]).to eq(changeset)
          end

          it "is applicable" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
          end
        end

        context "when the replacement only contains unsupported content" do
          let(:changeset) { { "original" => ["<p>Hello</p>"], "replace" => [replacement] } }

          shared_examples "an unsupported replacement" do
            it "marks the suggestion as not applicable" do
              json = presenter.safe_json

              expect(json[:applicable]).to be(false)
              expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.unsupported_content"))
            end
          end

          context "with an image" do
            let(:replacement) { "<img src=\"x\">" }

            it_behaves_like "an unsupported replacement"

            it "removes the replacement content when sanitizing" do
              expect(presenter.safe_json[:changeset]["replace"]).to eq([""])
            end
          end

          context "with an iframe" do
            let(:replacement) { "<iframe src=\"https://example.org\"></iframe>" }

            it_behaves_like "an unsupported replacement"
          end

          context "with an image inside a paragraph" do
            let(:replacement) { "<p><img src=\"x\"></p>" }

            it_behaves_like "an unsupported replacement"
          end
        end

        context "when the replacement contains text and unsupported content" do
          let(:changeset) do
            {
              "original" => ["<p>Hello</p>"],
              "replace" => ["<p>Hello<img src=\"x\"></p>"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end

          it "keeps the text and is applicable" do
            json = presenter.safe_json

            expect(json[:changeset]["replace"]).to eq(["<p>Hello</p>"])
            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
          end
        end

        context "when the replacement is legitimately empty" do
          let(:changeset) do
            {
              "original" => ["<p>Hello</p>"],
              "replace" => replacement,
              "firstNode" => 1,
              "lastNode" => 1
            }
          end

          shared_examples "an applicable empty replacement" do
            it "is applicable" do
              json = presenter.safe_json

              expect(json[:applicable]).to be(true)
              expect(json[:error]).to be_nil
            end
          end

          context "with an empty array" do
            let(:replacement) { [] }

            it_behaves_like "an applicable empty replacement"
          end

          context "with an empty string" do
            let(:replacement) { [""] }

            it_behaves_like "an applicable empty replacement"
          end

          context "with an empty paragraph" do
            let(:replacement) { ["<p></p>"] }

            it_behaves_like "an applicable empty replacement"
          end
        end

        context "when the changeset includes node ids as strings" do
          let(:changeset) do
            { "original" => ["ab"], "replace" => ["cd"], "firstNode" => "1", "lastNode" => "2" }
          end

          it "normalizes the node ids to integers" do
            expect(presenter.safe_json[:changeset]).to eq(
              "original" => ["ab"],
              "replace" => ["cd"],
              "firstNode" => 1,
              "lastNode" => 2
            )
          end
        end

        context "when a legacy changeset has unknown keys and an invalid first node" do
          let(:changeset) do
            {
              "firstNode" => "1#{"z" * 20_000}",
              "lastNode" => "2",
              "original" => ["Original"],
              "replace" => ["Replacement"],
              "junk" => "x" * 20_000
            }
          end

          it "returns only the known keys and normalizes the invalid node id to nil" do
            changeset = presenter.safe_json[:changeset]

            expect(changeset).to eq(
              "original" => ["Original"],
              "replace" => ["Replacement"],
              "firstNode" => nil,
              "lastNode" => 2
            )
            expect(changeset.keys).to contain_exactly("original", "replace", "firstNode", "lastNode")
          end
        end

        context "when a legacy changeset has an oversized numeric first node" do
          let(:changeset) do
            {
              "firstNode" => "1#{"0" * 20_000}",
              "lastNode" => "2",
              "original" => ["Original"],
              "replace" => ["Replacement"]
            }
          end

          it "normalizes the node id to nil without serializing a huge number" do
            changeset = presenter.safe_json[:changeset]

            expect(changeset["firstNode"]).to be_nil
            expect(changeset["lastNode"]).to eq(2)
          end
        end

        context "when changeset is not a hash" do
          let(:changeset) { "invalid" }

          it "returns empty changeset data" do
            expect(presenter.safe_json[:changeset]).to eq({})
          end
        end

        context "when a legacy changeset exceeds the node limit" do
          let(:changeset) do
            {
              "original" => Array.new(Suggestion::MAX_CHANGESET_NODES + 10, "a"),
              "replace" => ["b"]
            }
          end

          it "bounds the sanitized output and marks the suggestion as not applicable" do
            json = presenter.safe_json

            expect(json[:changeset]["original"].length).to be <= Suggestion::MAX_CHANGESET_NODES
            expect(json[:changeset]["original"].join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.not_applicable"))
          end
        end

        context "when a legacy changeset exceeds the bytes limit" do
          let(:changeset) do
            {
              "original" => ["a"],
              "replace" => ["b" * (Suggestion::MAX_CHANGESET_BYTES + 1)]
            }
          end

          it "bounds the sanitized output and marks the suggestion as not applicable" do
            json = presenter.safe_json

            expect(json[:changeset]["replace"].join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.not_applicable"))
          end
        end

        context "when the sanitized replacement exceeds the bytes limit" do
          let(:changeset) do
            {
              "original" => ["Original"],
              "replace" => ["&" * Suggestion::MAX_CHANGESET_BYTES]
            }
          end

          it "bounds the sanitized output and marks the suggestion as not applicable" do
            expect(presenter.send(:applicable?)).to be(false)

            json = presenter.safe_json

            expect(json[:changeset]["replace"].join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.not_applicable"))
          end
        end

        context "when the sanitized replacement expands but stays within the bytes limit" do
          let(:document_version) { build(:collaborative_text_version, body: "<p>Original</p>") }
          let(:changeset) do
            {
              "original" => ["Original"],
              "replace" => ["&"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end

          it "keeps the suggestion applicable" do
            json = presenter.safe_json

            expect(json[:changeset]["replace"]).to eq(["&amp;"])
            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
            expect(presenter.text).to eq("&amp;")
          end
        end
      end

      describe "node anchors" do
        let(:body) { "<p>Hello</p>" }
        let(:document_version) { build(:collaborative_text_version, body:) }
        let(:changeset) do
          {
            "original" => ["<p>Hello</p>"],
            "replace" => ["<p>Bye</p>"],
            "firstNode" => 1,
            "lastNode" => 1
          }
        end
        let(:suggestion) { build(:collaborative_text_suggestion, document_version:, changeset:) }

        it "is applicable when the original matches the rendered node" do
          json = presenter.safe_json

          expect(json[:applicable]).to be(true)
          expect(json[:error]).to be_nil
        end

        context "when the rendered nodes have saved ids" do
          let(:body) { "<p id=\"ct-node-5\">One</p><p id=\"ct-node-9\">Two</p>" }
          let(:changeset) do
            {
              "original" => ["<p>One</p>", "<p>Two</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 5,
              "lastNode" => 9
            }
          end

          it "is applicable when the original matches the saved anchors" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
          end

          context "when one of the saved anchors does not exist" do
            let(:changeset) do
              {
                "original" => ["<p>One</p>", "<p>Two</p>"],
                "replace" => ["<p>Bye</p>"],
                "firstNode" => 5,
                "lastNode" => 7
              }
            end

            it "is not applicable with the document changed error" do
              json = presenter.safe_json

              expect(json[:applicable]).to be(false)
              expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
            end
          end
        end

        context "when a node id is missing" do
          let(:changeset) { { "original" => ["<p>Hello</p>"], "replace" => ["<p>Bye</p>"] } }

          it "is not applicable" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when the original no longer matches the rendered node" do
          let(:changeset) do
            {
              "original" => ["<p>Stale content</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end

          it "is not applicable with the document changed error" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when the stored node count does not match the original" do
          let(:body) { "<p>One</p><p>Two</p>" }
          let(:changeset) do
            {
              "original" => ["<p>One</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 1,
              "lastNode" => 2
            }
          end

          it "is not applicable" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when a first-level media element was removed before the target" do
          let(:body) { "<img src=\"x\"><p>Target paragraph</p><p>Other paragraph</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Target paragraph</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 2,
              "lastNode" => 2
            }
          end

          it "is not applicable with the document changed error" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when a legacy suggestion targets duplicate text after a removed media element" do
          let(:body) { "<img src=\"x\"><p>Same</p><p>Same</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Same</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 2,
              "lastNode" => 2
            }
          end

          it "is not applicable with the document changed error" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end

          context "when it was created against the current render format" do
            let(:suggestion) do
              build(:collaborative_text_suggestion, document_version:, changeset:, render_format: RenderedBody::FORMAT)
            end

            it "is applicable" do
              json = presenter.safe_json

              expect(json[:applicable]).to be(true)
              expect(json[:error]).to be_nil
            end
          end
        end

        context "when a legacy suggestion targets duplicate text without media" do
          let(:body) { "<p>Same</p><p>Same</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Same</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 2,
              "lastNode" => 2
            }
          end

          it "is applicable" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
          end
        end

        context "when the render format is unknown" do
          let(:body) { "<p>Same</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Same</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end
          let(:suggestion) do
            build(:collaborative_text_suggestion, document_version:, changeset:, render_format: 999)
          end

          it "is not applicable with the document changed error" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when a legacy suggestion was frozen as unverifiable" do
          let(:body) { "<p>Same</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Same</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end
          let(:suggestion) do
            build(
              :collaborative_text_suggestion,
              document_version:,
              changeset:,
              render_format: RenderedBody::UNVERIFIABLE_FORMAT
            )
          end

          it "is not applicable with the document changed error" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end

        context "when a new suggestion targets the sanitized render" do
          let(:body) { "<img src=\"x\"><p>Target paragraph</p><p>Other paragraph</p>" }
          let(:changeset) do
            {
              "original" => ["<p>Target paragraph</p>"],
              "replace" => ["<p>Bye</p>"],
              "firstNode" => 1,
              "lastNode" => 1
            }
          end
          let(:suggestion) do
            build(:collaborative_text_suggestion, document_version:, changeset:, render_format: RenderedBody::FORMAT)
          end

          it "is applicable" do
            json = presenter.safe_json

            expect(json[:applicable]).to be(true)
            expect(json[:error]).to be_nil
          end
        end
      end
    end
  end
end

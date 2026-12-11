# frozen_string_literal: true

require "spec_helper"

describe "Document rendering" do
  include_context "with a component"

  let(:manifest_name) { "collaborative_texts" }
  let!(:component) do
    create(:collaborative_text_component,
           manifest:,
           participatory_space: participatory_process)
  end
  let!(:document) { create(:collaborative_text_document, :published, component:, body:) }
  let(:body) do
    "<h2>Safe title</h2>
    <p>Safe paragraph</p>
    <iframe src=\"https://example.org\"></iframe>
    <img src=\"x\" onerror=\"alert('xss')\">
    <video controls><source src=\"x\"></video>
    <audio src=\"x\"></audio>"
  end

  it "renders the supported text content and strips media elements" do
    visit_component
    click_on document.title

    within ".collaborative-texts-container" do
      expect(page).to have_css("h2", text: "Safe title")
      expect(page).to have_css("p", text: "Safe paragraph")
      expect(page).to have_no_css("iframe", visible: :all)
      expect(page).to have_no_css("img", visible: :all)
      expect(page).to have_no_css("video", visible: :all)
      expect(page).to have_no_css("audio", visible: :all)
    end
  end

  context "when a suggestion no longer matches the rendered document" do
    let!(:media_document) do
      create(
        :collaborative_text_document,
        :published,
        component:,
        title: "Document with media",
        body: media_body
      )
    end
    let(:media_body) do
      "<img src=\"x\" onerror=\"alert('xss')\">
      <p>Target paragraph</p>
      <p>Other paragraph</p>"
    end
    let!(:suggestion) do
      create(
        :collaborative_text_suggestion,
        document_version: media_document.current_version,
        changeset: {
          firstNode: "2",
          lastNode: "2",
          original: ["<p>Target paragraph</p>"],
          replace: ["<p>Replacement paragraph</p>"]
        }
      )
    end

    before do
      visit_component
      click_on media_document.title
      expect(page).to have_css(".collaborative-texts-suggestions-box-item", text: "Replace: Replacement paragraph", visible: :all)
      click_on "1 suggestions"
    end

    it "shows the document changed error and does not allow to apply it" do
      expect(page).to have_text(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
      expect(page).to have_no_button("Apply")
      expect(page).to have_no_button("Suggestion controls")
    end
  end

  context "when a legacy suggestion targets duplicate text after a removed media element" do
    let!(:duplicate_document) do
      create(
        :collaborative_text_document,
        :published,
        component:,
        title: "Document with duplicate text",
        body: "<img src=\"x\"><p>Same</p><p>Same</p>"
      )
    end
    let!(:suggestion) do
      create(
        :collaborative_text_suggestion,
        document_version: duplicate_document.current_version,
        changeset: {
          firstNode: "2",
          lastNode: "2",
          original: ["<p>Same</p>"],
          replace: ["<p>Replacement paragraph</p>"]
        }
      )
    end

    before do
      visit_component
      click_on duplicate_document.title
      expect(page).to have_css(".collaborative-texts-suggestions-box-item", text: "Replace: Replacement paragraph", visible: :all)
      click_on "1 suggestions"
    end

    it "shows the document changed error and does not allow to apply it" do
      expect(page).to have_text(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
      expect(page).to have_no_button("Apply")
      expect(page).to have_no_button("Suggestion controls")
    end
  end
end

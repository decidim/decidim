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

  before do
    visit_component
    click_on document.title
  end

  it "renders the supported text content and strips media elements" do
    within ".collaborative-texts-container" do
      expect(page).to have_css("h2", text: "Safe title")
      expect(page).to have_css("p", text: "Safe paragraph")
      expect(page).to have_no_css("iframe")
      expect(page).to have_no_css("img")
      expect(page).to have_no_css("video")
      expect(page).to have_no_css("audio")
    end
  end
end

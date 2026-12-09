# frozen_string_literal: true

require "spec_helper"

describe "Admin edits documents" do
  include_context "with a component"

  let(:manifest_name) { "collaborative_texts" }
  let!(:component) do
    create(:collaborative_text_component,
           manifest:,
           participatory_space: participatory_process)
  end
  let!(:document) { create(:collaborative_text_document, :published, component:, body:) }
  let(:body) do
    "<h2>First title</h2>
    <p>First <b>paragraph</b></p>
    <p>Second paragraph</p>
    <h2>Second title</h2>
    <p>Third paragraph</p>"
  end

  let!(:suggestion1) { create(:collaborative_text_suggestion, changeset: changeset1, document_version: document.current_version) }
  let(:changeset1) do
    {
      firstNode: "5",
      lastNode: "5",
      original: ["<p>Third paragraph</p>"],
      replace: ["<p>A new content</p>"]
    }
  end
  let!(:suggestion2) { create(:collaborative_text_suggestion, changeset: changeset2, document_version: document.current_version) }
  let(:changeset2) do
    {
      firstNode: "4",
      lastNode: "5",
      original: ["<h2>Second title</h2>", "<p>Third paragraph</p>"],
      replace: ["<p>A meaningful content</p>"]
    }
  end
  let!(:suggestion3) { create(:collaborative_text_suggestion, changeset: changeset3, document_version: document.current_version) }
  let(:changeset3) do
    {
      firstNode: "5",
      lastNode: "5",
      original: ["<p>Third paragraph</p>"],
      replace: ["<p>Third paragraph</p>", "<p>Added content</p>"]
    }
  end
  let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

  before do
    login_as user, scope: :user
    visit_component
    click_on document.title
    wait_for_suggestions_to_load
  end

  # The suggestions are fetched and rendered with JavaScript after the page
  # loads. The boxes are positioned with a CSS transition, so we need to wait
  # until they are connected and positioned before interacting with them.
  def wait_for_suggestions_to_load
    expect(page).to have_css(".collaborative-texts-suggestions-box-item-dropdown[aria-expanded]", count: 3, visible: :all)
    expect(page).to have_css(".collaborative-texts-suggestions-box[style*='top']", count: 2, visible: :all)
    sleep 0.5 # Wait for the 300ms position transition to finish
  end

  # The order in which the suggestions are returned by the API is not
  # guaranteed, so we need to find them by their summary.
  def suggestions_box_item(summary)
    find(".collaborative-texts-suggestions-box-item", text: summary)
  end

  it "can apply a suggestion" do
    expect(page).to have_text(translated(document.title))

    expect(page).to have_text("1 suggestions")
    expect(page).to have_text("2 suggestions")
    expect(page).to have_text("First title", count: 2) # TOC & content
    expect(page).to have_text("Second title", count: 2)
    expect(page).to have_text("Third paragraph")
    expect(page).to have_no_text("A new content")
    expect(page).to have_no_text("Added content")
    expect(page).to have_no_text("A meaningful content")
    expect(page).to have_no_button("Cancel")
    expect(page).to have_no_button("Draft a new version")
    expect(page).to have_no_button("Consolidate accepted suggestions")

    click_on "2 suggestions"
    within suggestions_box_item("Replace: A new content") do
      click_on "Suggestion controls"
    end
    click_on "Apply"
    expect(page).to have_no_text("Third paragraph")
    expect(page).to have_text("A new content")
    expect(page).to have_button("Cancel")
    expect(page).to have_button("Draft a new version")
    expect(page).to have_button("Consolidate accepted suggestions")

    click_on "2 suggestions"
    within suggestions_box_item("Add: Third paragraph Added content") do
      click_on "Suggestion controls"
    end
    click_on "Apply"
    expect(page).to have_text("Third paragraph")
    expect(page).to have_no_text("A new content")
    expect(page).to have_text("Added content")

    click_on "1 suggestions"
    click_on "Suggestion controls"
    click_on "Apply"
    expect(page).to have_no_text("Second title")
    expect(page).to have_no_text("A new content")
    expect(page).to have_no_text("Added content")
    expect(page).to have_text("A meaningful content")

    click_on "2 suggestions"
    suggestions_box_item("Replace: A new content").hover
    expect(page).to have_no_text("A meaningful content")
    expect(page).to have_text("Second title", count: 1) # TOC is not rendered on hover
    expect(page).to have_text("A new content")
  end

  it "can cancel applied suggestions" do
    click_on "2 suggestions"
    within suggestions_box_item("Replace: A new content") do
      click_on "Suggestion controls"
    end
    click_on "Apply"
    expect(page).to have_no_text("Third paragraph")
    expect(page).to have_text("A new content")

    click_on "2 suggestions"
    within suggestions_box_item("Replace: A new content") do
      click_on "Suggestion controls"
    end
    click_on "Restore"
    expect(page).to have_text("Third paragraph")
    expect(page).to have_no_text("A new content")

    click_on "1 suggestions"
    click_on "Suggestion controls"
    click_on "Apply"

    expect(page).to have_text("First title", count: 2)
    expect(page).to have_no_text("Second title")
    expect(page).to have_no_text("Third paragraph")
    expect(page).to have_no_text("A new content")
    expect(page).to have_text("A meaningful content")

    within ".collaborative-texts-manager" do
      click_on "Cancel"
    end

    expect(page).to have_no_button("Cancel")
    expect(page).to have_no_button("Draft a new version")
    expect(page).to have_no_button("Consolidate accepted suggestions")
    expect(page).to have_text("First title", count: 2)
    expect(page).to have_text("Second title", count: 2)
    expect(page).to have_text("Third paragraph")
    expect(page).to have_no_text("A new content")
    expect(page).to have_no_text("Added content")
    expect(page).to have_no_text("A meaningful content")
  end

  it "can draft a new version" do
    click_on "1 suggestions"
    click_on "Suggestion controls"
    click_on "Apply"

    within ".collaborative-texts-manager" do
      accept_confirm { click_on "Draft a new version" }
    end

    expect(page).to have_text("Edit collaborative texts")
    expect(page).to have_checked_field("Draft version")
    expect(page).to have_text("Version 1")
    expect(page).to have_text("Version 2")
    expect(page).to have_text("(Draft version)")
    document.document_versions.reload
    expect(document.body).to include("First title")
    expect(document.body).to include("First <b>paragraph</b>")
    expect(document.body).to include("Second paragraph")
    expect(document.body).not_to include("Second title")
    expect(document.body).not_to include("A new content")
    expect(document.body).not_to include("Added content")
    expect(document.body).to include("A meaningful content")
    expect(document.consolidated_body).to include("First title")
    expect(document.consolidated_body).to include("First <b>paragraph</b>")
    expect(document.consolidated_body).to include("Second paragraph")
    expect(document.consolidated_body).to include("Second title")
    expect(document.consolidated_body).to include("Third paragraph")
    expect(document.consolidated_body).not_to include("A new content")
    expect(document.consolidated_body).not_to include("Added content")
    expect(document.consolidated_body).not_to include("A meaningful content")
  end

  it "can consolidate accepted suggestions" do
    click_on "1 suggestions"
    click_on "Suggestion controls"
    click_on "Apply"

    within ".collaborative-texts-manager" do
      accept_confirm { click_on "Consolidate accepted suggestions" }
    end

    expect(page).to have_text("First title", count: 2)
    expect(page).to have_no_text("Second title")
    expect(page).to have_text("Second paragraph")
    expect(page).to have_text("A meaningful content")
    document.document_versions.reload
    expect(document.body).to include("First title")
    expect(document.body).to include("First <b>paragraph</b>")
    expect(document.body).to include("Second paragraph")
    expect(document.body).not_to include("Second title")
    expect(document.body).not_to include("A new content")
    expect(document.body).not_to include("Added content")
    expect(document.body).to include("A meaningful content")
    expect(document.consolidated_body).to eq(document.body)
  end

  it "keeps pending suggestion text when consolidating with an open preview" do
    item = find(".collaborative-texts-suggestions-box-item", text: "A new content", visible: :all)
    item.execute_script("this.querySelector('.collaborative-texts-suggestions-box-item-dropdown').click()")
    item.execute_script("this.querySelector('.button-apply').click()")
    expect(page).to have_no_text("Third paragraph")

    find(".collaborative-texts-suggestions-box-item", text: "A meaningful content", visible: :all).execute_script(
      "this.dispatchEvent(new Event('touchstart', { bubbles: true }))"
    )
    expect(page).to have_css(".collaborative-texts-highlight")

    within ".collaborative-texts-manager" do
      accept_confirm { click_on "Consolidate accepted suggestions" }
    end
    expect(page).to have_no_button("Consolidate accepted suggestions")

    document.document_versions.reload
    expect(document.consolidated_body).to include("Second title")
    expect(document.consolidated_body).to include("A new content")
    expect(document.consolidated_body).not_to include("A meaningful content")
  end
end

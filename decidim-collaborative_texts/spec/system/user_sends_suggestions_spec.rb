# frozen_string_literal: true

require "spec_helper"

describe "User adds suggestions" do
  include Decidim::FrontEndPointerTestHelpers

  include_context "with a component"

  let(:manifest_name) { "collaborative_texts" }
  let!(:component) do
    create(:collaborative_text_component,
           manifest:,
           participatory_space: participatory_process)
  end

  context "with no documents" do
    it "shows an empty page with a message" do
      visit_component

      expect(page).to have_text("No collaborative texts match your search criteria.")
    end
  end

  context "with documents" do
    let!(:unpublished_document) { create(:collaborative_text_document, component:) }
    let!(:document) { create(:collaborative_text_document, :published, component:, body:) }
    let(:body) do
      "<h2>First title</h2>
      <p>First <b>paragraph</b></p>
      <p>Second paragraph</p>
      <h2>Second title</h2>
      <p>Third paragraph</p>"
    end
    let!(:suggestion) { create(:collaborative_text_suggestion, changeset:, document_version: document.current_version) }
    let(:changeset) do
      {
        firstNode: "2",
        lastNode: "2",
        original: ["<p>First paragraph</p>"],
        replace: ["<p>A new content</p>"]
      }
    end

    before do
      visit_component
    end

    it "lists all the documents" do
      within("aside.layout-2col__aside") do
        expect(page).to have_text(translated(component.name))
      end

      expect(page).to have_text(document.title)
      expect(page).to have_no_text(unpublished_document.title)
    end

    it "shows the document details" do
      click_on document.title

      expect(page).to have_text(translated(document.title))
      within("aside.layout-2col__aside") do
        expect(page).to have_text("Index")
        expect(page).to have_text("First title")
        expect(page).to have_no_text("First paragraph")
        expect(page).to have_text("Second title")
        expect(page).to have_no_text("Second paragraph")
      end
      expect(page).to have_text("Suggestions are not allowed at this time")
      within ".collaborative-texts-container" do
        expect(page).to have_css("h2", id: "ct-node-1", text: "First title")
        expect(page).to have_css("p", id: "ct-node-2", text: "First paragraph")
        expect(page).to have_css("p", id: "ct-node-3", text: "Second paragraph")
        expect(page).to have_css("h2", id: "ct-node-4", text: "Second title")
        expect(page).to have_css("p", id: "ct-node-5", text: "Third paragraph")
        expect(page).to have_css(".collaborative-texts-suggestions-box", count: 1)
        within(".collaborative-texts-suggestions-box") do
          expect(page).to have_text("1 suggestions")
          click_on("1 suggestions", exact: false)
          expect(page).to have_text("Replace: A new content")
        end
        expect(page).to have_text("A new content", count: 1)
        expect(page).to have_text("First paragraph")
        find(".collaborative-texts-suggestions-box-item").hover
      end

      expect(all(".collaborative-texts-highlight del").map(&:text).join(" ")).to eq("First paragraph")
      expect(all(".collaborative-texts-highlight ins").map(&:text).join(" ")).to eq("A new content")

      find("aside.layout-2col__aside").click # to force a "blur" event
      expect(page).to have_text("A new content", count: 1)
      expect(page).to have_text("First paragraph")
    end

    it "toggles the suggestion highlight on touch" do
      click_on document.title

      within(".collaborative-texts-suggestions-box") do
        click_on "1 suggestions"
      end

      item = find(".collaborative-texts-suggestions-box-item")
      item.execute_script("this.dispatchEvent(new Event('touchstart', { bubbles: true }))")

      expect(all(".collaborative-texts-highlight del").map(&:text).join(" ")).to eq("First paragraph")
      expect(all(".collaborative-texts-highlight ins").map(&:text).join(" ")).to eq("A new content")

      item.execute_script("this.dispatchEvent(new Event('touchstart', { bubbles: true }))")
      expect(page).to have_no_css(".collaborative-texts-highlight")
    end

    context "when suggestions are enabled" do
      let!(:document) { create(:collaborative_text_document, :published, accepting_suggestions: true, component:, body:) }

      it "shows the login modal" do
        click_on document.title

        expect(page).to have_text("To suggest changes, select or double-click")

        select_text("#ct-node-3")
        click_on "Add suggestion"
        expect(page).to have_button("Suggest changes", disabled: true)
        within(".collaborative-texts-editor-container") do
          expect(page).to have_text("Second paragraph")
        end
        select_text("#ct-node-5")
        click_on "Add suggestion"
        expect(page).to have_no_text("A selection is active")
        expect(page).to have_button("Suggest changes", disabled: true)
        within(".collaborative-texts-editor-container") do
          expect(page).to have_text("Third paragraph")
        end
        find(".collaborative-texts-editor-container").send_keys("Edited ")
        select_text("#ct-node-3")
        expect(page).to have_text("A selection is active")
        within(".collaborative-texts-editor-container") do
          expect(page).to have_text("Edited Third paragraph")
        end

        click_on "Suggest changes"
        expect(page).to have_text("Please log in")
      end

      context "and user is logged in" do
        let(:user) { create(:user, :confirmed, organization: component.organization) }

        before do
          login_as user, scope: :user
          visit_component
          sleep 0.1
        end

        it "allows to create suggestions" do
          click_on document.title

          select_text("#ct-node-3")
          click_on "Add suggestion"
          find(".collaborative-texts-editor-container").send_keys("Edited ")

          click_on "Suggest changes"
          expect(page).to have_css(".collaborative-texts-suggestions-box", count: 2)
          expect(page).to have_text("1 suggestions", count: 2)

          page.all(".collaborative-texts-suggestions-box").each do |box|
            page.execute_script("arguments[0].click()", box.find("button[data-controls]"))
          end

          expect(page).to have_text("Edited Second paragraph", count: 1)
          expect(page).to have_text("A new content", count: 1)
          find(".collaborative-texts-suggestions-box-item-content", text: "A new content").execute_script(
            "this.dispatchEvent(new MouseEvent('mouseenter'))"
          )
          expect(all(".collaborative-texts-highlight del").map(&:text).join(" ")).to eq("First paragraph")
          expect(all(".collaborative-texts-highlight ins").map(&:text).join(" ")).to eq("A new content")
        end

        it "does not offer to add a second suggestion for the same section" do
          click_on document.title
          click_on("1 suggestions", exact: false)

          select_text("#ct-node-2 b")

          within("[role='tooltip']") do
            expect(page).to have_button("Comment")
            expect(page).to have_no_button("Add suggestion")
          end
        end

        context "when the section suggestion has 3 comments" do
          let!(:comments) do
            create_list(:comment, 3, commentable: suggestion, author: user, body: "A section comment")
          end

          it "opens the full interaction page on the comments tab" do
            click_on document.title
            click_on("1 suggestions", exact: false)

            expect(page).to have_link("View full interaction")
            click_on "Comment"

            expect(page).to have_css(".tab-x", count: 2)
            expect(page).to have_text("Suggestions (1)")
            expect(page).to have_text("Comments (3)")
            expect(page).to have_text("A section comment", count: 3, wait: 10)
          end
        end
      end
    end
  end
end

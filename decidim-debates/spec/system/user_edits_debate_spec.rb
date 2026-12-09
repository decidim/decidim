# frozen_string_literal: true

require "spec_helper"

describe "User edits a debate" do
  include_context "with a component"
  include_context "with taxonomy filters context"

  let(:manifest_name) { "debates" }
  let(:attachments_allowed) { false }
  let(:participatory_space_manifests) { [participatory_process.manifest.name] }
  let(:taxonomies) { [taxonomy] }
  let!(:debate) do
    create(
      :debate,
      author:,
      component:
    )
  end

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
    component_settings = component["settings"]["global"].merge!(taxonomy_filters: [taxonomy_filter.id], attachments_allowed:)
    component.update!(settings: component_settings)
  end

  context "when editing my debate" do
    let(:user) { create(:user, :confirmed, organization:) }
    let(:author) { user }

    context "and empties the form" do
      it "allows submission and show errors" do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"

        expect(page).to have_no_css("*[type=submit][data-disable='true']")

        fill_in :debate_title, with: ""

        within ".edit_debate" do
          find("*[type=submit]").click

          expect(page).to have_css("div.sr-announce")
          within "div.sr-announce" do
            expect(page).to have_text("There are errors on the form, please correct them to continue.")
          end

          expect(page).to have_text("There is an error in this field.")
          expect(page).to have_no_css("*[type=submit][data-disable='true']")
          expect(find("button[type='submit']")).not_to be_disabled
        end
      end
    end

    it "allows editing my debate", :slow do
      visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
      find("#dropdown-trigger-resource-#{debate.id}").click
      click_on "Edit"

      within ".edit_debate" do
        fill_in :debate_title, with: "Should every organization use Decidim?"
        fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
        select decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}"

        find("*[type=submit]").click
      end

      expect(page).to have_text("Debate successfully updated.")
      expect(page).to have_text("Should every organization use Decidim?")
      expect(page).to have_text("Add your comments on whether Decidim is useful for every organization.")
      expect(page).to have_text(decidim_sanitize_translated(taxonomy.name))
      expect(page).to have_css("[data-author]", text: user.name)
    end

    context "when attachments are disallowed" do
      it "does not show the attachments form" do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"

        expect(page).to have_no_css("#debate_attachments_button")
      end
    end

    context "when attachments are allowed", :slow do
      let(:attachments_allowed) { true }
      let(:attached_image_filename) { "city2.jpeg" }
      let(:attached_image_path) { Decidim::Dev.asset(attached_image_filename) }
      let(:document_filename) { "Exampledocument.pdf" }
      let(:document_path) { Decidim::Dev.asset(document_filename) }

      before do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"
      end

      it "allows editing my debate", :slow do
        within ".edit_debate" do
          fill_in :debate_title, with: "Should every organization use Decidim?"
          fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
        end

        dynamically_attach_file(:debate_attachments, attached_image_path)
        dynamically_attach_file(:debate_attachments, document_path)

        within ".edit_debate" do
          find("*[type=submit]").click
        end

        expect(page).to have_text("Debate successfully updated.")
        expect(page).to have_css("[data-author]", text: user.name)
        expect(page).to have_css("img[src*='#{attached_image_filename}']")

        click_on "Documents"

        expect(page).to have_css("a[href*='#{document_filename}']")
        expect(page).to have_text("Download file", count: 1)
      end

      context "when attaching an invalid file format" do
        it "shows an error message" do
          dynamically_attach_file(:debate_attachments, Decidim::Dev.asset("participatory_text.odt"), keep_modal_open: true) do
            expect(page).to have_text("Accepted formats: #{Decidim::OrganizationSettings.for(organization).upload_allowed_file_extensions.join(", ")}")
          end
          expect(page).to have_text("Validation error! Check that the file has an allowed extension or size.")
        end
      end
    end

    context "when the debate has an attachment", :slow do
      let(:attachments_allowed) { true }
      let(:attached_image_filename) { "city.jpeg" }
      let(:document_filename) { "Exampledocument.pdf" }
      let(:document_path) { Decidim::Dev.asset(document_filename) }
      let!(:image_attachment) { create(:attachment, :with_image, attached_to: debate) }

      it "can remove an attachment" do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"

        click_on("Edit attachments")
        within "li[data-filename='#{image_attachment.file.blob.filename}']" do
          click_on("Remove")
        end

        click_on("Save")
        expect(page).to have_no_css("img[src*='#{attached_image_filename}']")
      end

      it "can attach a file" do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)

        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"

        within ".edit_debate" do
          fill_in :debate_title, with: "Should every organization use Decidim?"
          fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
        end

        dynamically_attach_file(:debate_attachments, document_path)
        click_on("Save")

        click_on("Documents")
        expect(page).to have_text("Exampledocument.pdf")
      end

      it "can edit a debate with an attachment" do
        visit Decidim::EngineRouter.main_proxy(component).debate_path(debate)
        find("#dropdown-trigger-resource-#{debate.id}").click
        click_on "Edit"

        within ".edit_debate" do
          fill_in :debate_title, with: "Should every organization use Decidim?"
          fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
          find("*[type=submit]").click
        end

        expect(page).to have_text("Debate successfully updated.")
        expect(page).to have_css("img[src*='#{attached_image_filename}']")
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

describe "User creates debate" do
  include_context "with a component"
  include_context "with taxonomy filters context"

  let(:manifest_name) { "debates" }
  let(:participatory_space_manifests) { [participatory_process.manifest.name] }
  let(:taxonomies) { [taxonomy] }

  before do
    switch_to_host(organization.host)
  end

  context "when creating a new debate" do
    let(:user) { create(:user, :confirmed, organization:) }

    context "when the user is logged in" do
      before do
        login_as user, scope: :user
      end

      context "with creation enabled" do
        let!(:component) do
          create(:debates_component,
                 :with_creation_enabled,
                 participatory_space: participatory_process,
                 settings: { taxonomy_filters: [taxonomy_filter.id] })
        end

        context "with an empty form" do
          it "allows submission and show errors" do
            visit_component
            click_on "New debate"

            expect(page).to have_no_css("*[type=submit][data-disable='true']")

            within ".new_debate" do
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

        context "and attachments are not allowed" do
          before do
            component_settings = component["settings"]["global"].merge!(attachments_allowed: false)
            component.update!(settings: component_settings)
            visit_component
            click_on "New debate"
          end

          it "does not show the attachments form" do
            expect(page).to have_no_css("#debate_attachments_button")
          end
        end

        context "and attachments are allowed" do
          let(:attachments_allowed) { true }
          let(:attached_image_filename) { "city2.jpeg" }
          let(:attached_image_path) { Decidim::Dev.asset(attached_image_filename) }
          let(:document_filename) { "Exampledocument.pdf" }
          let(:document_path) { Decidim::Dev.asset(document_filename) }

          before do
            component_settings = component["settings"]["global"].merge!(attachments_allowed: true)
            component.update!(settings: component_settings)
            visit_component
            click_on "New debate"
          end

          it "creates a new debate" do
            within ".new_debate" do
              fill_in :debate_title, with: "Should every organization use Decidim?"
              fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
            end

            dynamically_attach_file(:debate_attachments, attached_image_path)
            dynamically_attach_file(:debate_attachments, document_path)

            within ".new_debate" do
              find("*[type=submit]").click
            end

            expect(page).to have_text("Debate successfully created.")
            expect(page).to have_text("Should every organization use Decidim?")
            expect(page).to have_text("Add your comments on whether Decidim is useful for every organization.")
            expect(page).to have_css("[data-author]", text: user.name)
            expect(page).to have_css("img[src*='#{attached_image_filename}']")

            click_on "Documents"

            expect(page).to have_css("a[href*='#{document_filename}']")
            expect(page).to have_text("Download file", count: 1)
          end

          it "shows validation error when format is not accepted" do
            dynamically_attach_file(:debate_attachments, Decidim::Dev.asset("dummy-dummies-example.xlsx"), keep_modal_open: true) do
              expect(page).to have_text("Accepted formats: #{Decidim::OrganizationSettings.for(organization).upload_allowed_file_extensions.join(", ")}")
            end
            expect(page).to have_text("Validation error!")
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

        context "and rich_editor_public_view component setting is enabled" do
          before do
            organization.update(rich_text_editor_in_public_views: true)
            visit_component
            click_on "New debate"
          end

          it_behaves_like "having a rich text editor", "new_debate", "basic"
        end

        it "creates a new debate", :slow do
          visit_component

          click_on "New debate"

          within ".new_debate" do
            fill_in :debate_title, with: "Should every organization use Decidim?"
            fill_in :debate_description, with: "Add your comments on whether Decidim is useful for every organization."
            select decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}"

            find("*[type=submit]").click
          end

          expect(page).to have_text("Debate successfully created.")
          expect(page).to have_text("Should every organization use Decidim?")
          expect(page).to have_text("Add your comments on whether Decidim is useful for every organization.")
          expect(page).to have_text(decidim_sanitize_translated(taxonomy.name))
          expect(page).to have_css("[data-author]", text: user.name)
        end
      end

      context "when creation is not enabled" do
        it "does not show the creation button" do
          visit_component
          expect(page).to have_no_link("New debate")
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

describe "Proposals" do
  include_context "with a component"

  let(:manifest_name) { "proposals" }
  let!(:user) { create(:user, :confirmed, organization:) }
  let!(:component) do
    create(:proposal_component,
           :with_creation_enabled,
           manifest:,
           participatory_space: participatory_process,
           settings: { new_proposal_body_template: body_template })
  end
  let(:body_template) do
    { "en" => "<p>This test has <strong>many</strong> characters </p>" }
  end

  context "when the user has not logged in" do
    before do
      visit_component
    end

    shared_examples "clicking the 'New proposal' button" do |selector|
      it "clicks the 'New proposal' button, logs in and redirects to the 'New proposal' form - using #{selector}" do
        expect(page).to have_css("a[data-redirect-url='#{main_component_path(component)}/new']")
        expect(page).to have_css("a[data-dialog-open='loginModal']")

        # We cannot use the click_on method because it clicks the span and we need to click various elements in button
        find(:xpath, selector).click

        within "#loginModal" do
          fill_in "Email", with: user.email
          fill_in "Password", with: user.password
          click_on "Log in"
        end

        expect(page).to have_text "Create your proposal"
        expect(page).to have_text "Title"
        expect(page).to have_text "Body"
      end
    end

    include_examples "clicking the 'New proposal' button", "//a[span[contains(text(), 'New proposal')]]"
    include_examples "clicking the 'New proposal' button", "//a[span[contains(text(), 'New proposal')]]/span"
    include_examples "clicking the 'New proposal' button", "//a[span[contains(text(), 'New proposal')]]/*[local-name()='svg']"

    context "when creating a proposal requires an authorization that the user does not have" do
      let!(:organization) { create(:organization, available_authorizations: %w(dummy_authorization_handler)) }

      before do
        component.update!(
          permissions: {
            create: {
              authorization_handlers: {
                "dummy_authorization_handler" => { "options" => {} }
              }
            }
          }
        )
      end

      it "shows the unauthorized message after logging in from the 'New proposal' page" do
        visit "#{main_component_path(component)}/new"

        within "form.new_user" do
          fill_in "Email", with: user.email
          fill_in "Password", with: user.password
          click_on "Log in"
        end

        expect(page).to have_text("You are not authorized to perform this action")
        expect(page).to have_current_path(decidim.root_path)
      end
    end
  end

  context "when creating a new proposal" do
    before do
      login_as user, scope: :user
      visit_component
    end

    context "with an empty form" do
      it "allows submission and show errors" do
        visit_component
        click_on "New proposal"

        expect(page).to have_no_css("*[type=submit][data-disable='true']")

        within ".new_proposal" do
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

    context "with unsaved changes" do
      before do
        click_on "New proposal"
      end

      it_behaves_like "a public form with unsaved changes", ".new_proposal", "Title", "Back"
    end

    context "and draft proposal exists for current users" do
      let!(:draft) { create(:proposal, :draft, component:, users: [user]) }

      it "redirects to edit draft" do
        click_on "New proposal"
        path = "#{main_component_path(component)}/#{draft.id}/edit_draft?component_id=#{component.id}&question_slug=#{component.participatory_space.slug}"
        expect(page).to have_current_path(path)
      end
    end

    context "when rich text editor is enabled for participants" do
      before do
        organization.update(rich_text_editor_in_public_views: true)
        click_on "New proposal"
      end

      it_behaves_like "having a rich text editor", "new_proposal", "basic"

      it "has helper character counter" do
        within "form.new_proposal" do
          within ".editor .input-character-counter__text" do
            expect(page).to have_text("At least 15 characters", count: 1)
          end
        end
      end

      it "displays the text with rich text in the input body" do
        within "form.new_proposal" do
          within ".editor-input" do
            expect(find("p").text).to eq("This test has many characters")
            expect(find("strong").text).to eq("many")
          end
        end
      end
    end

    context "when the rich text editor is disabled for participants" do
      before do
        organization.update(rich_text_editor_in_public_views: false)
        click_on "New proposal"
      end

      it "does not displays HTML tags in the body template" do
        within "form.new_proposal" do
          expect(find_by_id("proposal_body").value).not_to include("<p>")
          expect(find_by_id("proposal_body").value).not_to include("</p>")
          expect(find_by_id("proposal_body").value).not_to include("<strong>")
          expect(find_by_id("proposal_body").value).not_to include("</strong>")
          expect(find_by_id("proposal_body").value).to have_text("This test has many characters")
        end
      end
    end

    describe "validating the form" do
      before do
        click_on "New proposal"
      end

      context "when focus shifts to body" do
        it "displays error when title is empty" do
          fill_in :proposal_title, with: " "
          find_by_id("proposal_body").click

          expect(page).to have_css(".form-error.is-visible", text: "There is an error in this field.")
        end

        it "displays error when title is invalid" do
          fill_in :proposal_title, with: "invalid-title"
          find_by_id("proposal_body").click

          expect(page).to have_css(".form-error.is-visible", text: "There is an error in this field")
        end
      end

      context "when focus remains on title" do
        it "does not display error when title is empty" do
          fill_in :proposal_title, with: " "
          find_by_id("proposal_title").click

          expect(page).to have_no_css(".form-error.is-visible", text: "There is an error in this field.")
        end

        it "does not display error when title is invalid" do
          fill_in :proposal_title, with: "invalid-title"
          find_by_id("proposal_title").click

          expect(page).to have_no_css(".form-error.is-visible", text: "There is an error in this field")
        end
      end
    end
  end
end

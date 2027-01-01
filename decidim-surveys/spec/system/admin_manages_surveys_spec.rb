# frozen_string_literal: true

require "spec_helper"

require "decidim/forms/test/shared_examples/questionnaire_admin_access"

describe "Admin manages surveys" do
  let(:manifest_name) { "surveys" }
  let(:callout_success) { "Survey questions successfully saved." }
  let(:callout_failure) { "There was a problem saving" }
  let!(:component) do
    create(:component,
           manifest:,
           participatory_space:,
           published_at: nil)
  end
  let!(:questionnaire) { create(:questionnaire) }
  let!(:survey) { create(:survey, :published, component:, questionnaire:) }

  include_context "when managing a component as an admin"
  it_behaves_like "access component permissions form"
  it_behaves_like "questionnaire admin access", denied_error: 404
  it_behaves_like "manage questionnaires"
  it_behaves_like "manage questionnaire responses"
  it_behaves_like "export survey user responses"
  it_behaves_like "manage announcements"

  context "with an unsaved question" do
    let!(:question) { create(:questionnaire_question, questionnaire:, body: { en: "This is the first question" }) }

    before do
      visit manage_questions_path
      find(".button.expand-all").click
    end

    it_behaves_like "an admin form with unsaved changes", "form.edit_questions_survey", :unsaved_form_question_body, "Main"

    def unsaved_form_question_body
      find("[id$=body_en]")["id"]
    end
  end

  context "with a new survey" do
    before do
      within "tr", text: decidim_sanitize_translated(survey.title) do
        find("button[data-controller='dropdown']").click
        click_on "Questions"
      end
    end

    it_behaves_like "uses questionnaire templates", :survey
  end

  context "when survey is not published" do
    before do
      component.unpublish!
    end

    let!(:question) { create(:questionnaire_question, questionnaire:) }

    it "allows to preview survey" do
      visit manage_questions_path
      expect(page).to have_link("See survey", href: [questionnaire_public_path, "surveys/#{survey.id}"].join)
    end

    it "shows a warning message" do
      survey.unpublish!

      visit questionnaire_public_path
      expect(page).to have_text("No surveys match your search criteria or there is not any survey open.")
    end

    it "redirects to the survey" do
      visit questionnaire_public_path

      expect(page).to have_current_path(Decidim::EngineRouter.main_proxy(component).survey_path(survey), ignore_query: true)
    end

    context "when the survey has responses" do
      let!(:response) { create(:response, question:, questionnaire:) }

      it_behaves_like "access permissions form" do
        let!(:row_text) { decidim_sanitize_translated(survey.title) }
      end

      it "shows warning message" do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          click_on "Questions"
        end
        expect(page).to have_text("The form is not published")
      end

      it "allows editing questions" do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          click_on "Questions"
        end
        click_on "Expand all"
        expect(page).to have_css("#questions_questions_#{question.id}_body_en")
        expect(page).to have_no_css("#questions_questions_#{question.id}_body_en[disabled]")
      end

      it "shows the unpublish modal" do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          expect(accept_confirm { click_on "Unpublish" }).to eq("Are you sure you want to unpublish this survey?")
        end
      end

      context "when publishing the questions' responses" do
        context "and the survey is open" do
          let!(:survey) { create(:survey, :published, :allow_responses, component:, questionnaire:) }

          it "does not show the 'Publish responses' button" do
            visit manage_questions_path
            click_on "Responses"

            expect(page).to have_no_text "Publish responses"
          end
        end

        context "and the survey is closed" do
          let!(:survey) { create(:survey, :published, component:, questionnaire:) }

          it "shows the 'Publish responses' button" do
            visit manage_questions_path
            click_on "Responses"
            expect(page).to have_text "Publish responses"
          end
        end

        context "and the questions are unsupported" do
          let!(:question) { create(:questionnaire_question, questionnaire:) }
          let!(:question1) { create(:questionnaire_question, question_type: "short_response", questionnaire:) }
          let!(:question2) { create(:questionnaire_question, question_type: "long_response", questionnaire:) }
          let!(:question3) { create(:questionnaire_question, question_type: "files", questionnaire:) }
          let!(:question4) { create(:questionnaire_question, question_type: "separator", questionnaire:) }

          let!(:response) { create(:response, question:, questionnaire:) }
          let!(:response1) { create(:response, question: question1, questionnaire:) }
          let!(:response2) { create(:response, question: question2, questionnaire:) }
          let!(:response3) { create(:response, question: question3, questionnaire:) }
          let!(:response4) { create(:response, question: question4, questionnaire:) }

          before do
            visit manage_questions_path
            click_on "Responses"
            click_on "Publish responses"
          end

          it "has not the buttons for publishing them" do
            within ".item__edit-form" do
              expect(page).to have_no_text "Not published"
            end
          end

          it "does not show the separator question type" do
            within ".item__edit-form" do
              expect(page).to have_css("li", count: 4)
            end
          end
        end

        context "and the questions are supported" do
          let(:question_single_option) { create(:questionnaire_question, :with_response_options, position: 0, question_type: "single_option", questionnaire:) }

          let(:question_multiple_option) { create(:questionnaire_question, :with_response_options, position: 1, question_type: "multiple_option", questionnaire:) }

          let(:question_matrix_single) { create(:questionnaire_question, :with_response_options, position: 2, question_type: "matrix_single", questionnaire:) }
          let!(:question_matrix_row_single1) { create(:question_matrix_row, question: question_matrix_single) }
          let!(:question_matrix_row_single2) { create(:question_matrix_row, question: question_matrix_single) }
          let!(:question_matrix_row_single3) { create(:question_matrix_row, question: question_matrix_single) }

          let(:question_matrix_multiple) { create(:questionnaire_question, :with_response_options, position: 3, question_type: "matrix_multiple", questionnaire:) }
          let!(:question_matrix_row_multiple1) { create(:question_matrix_row, question: question_matrix_multiple) }
          let!(:question_matrix_row_multiple2) { create(:question_matrix_row, question: question_matrix_multiple) }
          let!(:question_matrix_row_multiple3) { create(:question_matrix_row, question: question_matrix_multiple) }

          let(:question_sorting) { create(:questionnaire_question, :with_response_options, position: 4, question_type: "sorting", questionnaire:) }

          before do
            10.times do
              response = create(:response, question: question_single_option, questionnaire:)
              response_option = question_single_option.response_options.sample
              create(:response_choice, response_option:, response:, matrix_row: nil)

              response = create(:response, question: question_multiple_option, questionnaire:)
              response_option = question_multiple_option.response_options.sample
              create(:response_choice, response_option:, response:, matrix_row: nil)

              response = create(:response, question: question_matrix_single, questionnaire:)
              response_option = question_matrix_single.response_options.sample
              matrix_row = question_matrix_single.matrix_rows.sample
              create(:response_choice, response_option:, response:, matrix_row:)

              response = create(:response, question: question_matrix_multiple, questionnaire:)
              response_option = question_matrix_multiple.response_options.sample
              matrix_row = question_matrix_multiple.matrix_rows.sample
              create(:response_choice, response_option:, response:, matrix_row:)

              response = create(:response, question: question_sorting, questionnaire:)
              response_option = question_sorting.response_options.sample
              position = (0..(question_sorting.response_options.count - 1)).to_a.sample
              create(:response_choice, response_option:, response:, position:, matrix_row: nil)
            end

            visit manage_questions_path
            click_on "Responses"
            click_on "Publish responses"
          end

          # We do not do this in separate examples as the performance would be bad
          it "allows publishing and unpublishing the questions responses" do
            # shows the charts for each of the questions
            expect(page.html).to include('new Chartkick["ColumnChart"]("chart-1"')
            expect(page.html).to include('new Chartkick["ColumnChart"]("chart-2"')
            expect(page.html).to include('new Chartkick["ColumnChart"]("chart-3"')
            expect(page.html).to include('new Chartkick["ColumnChart"]("chart-4"')
            expect(page.html).to include('new Chartkick["BarChart"]("chart-5"')

            # has the buttons for publishing them
            within ".item__edit-form" do
              expect(page).to have_text "Not published"
            end

            # publishes them
            page.find("[for='publish_response_#{question_single_option.id}']").click

            within ".item__edit-form" do
              expect(page).to have_text "Published"
            end

            # Is still published on page reload
            visit current_path

            within ".item__edit-form" do
              expect(page).to have_text "Published"
            end

            # unpublishes them
            page.find("[for='publish_response_#{question_single_option.id}']").click

            within ".item__edit-form" do
              expect(page).to have_text "Not published"
            end

            # Is still not published on page reload
            visit current_path

            within ".item__edit-form" do
              expect(page).to have_text "Not published"
            end
          end
        end
      end
    end
  end

  context "when the survey has more than 1 response" do
    let!(:question) do
      create(:questionnaire_question, questionnaire:)
    end
    let!(:response) { create_list(:response, 10, questionnaire:, question:) }

    before do
      visit manage_questionnaire_path
    end

    it "allows access to responses" do
      within "tr", text: decidim_sanitize_translated(survey.title) do
        find("button[data-controller='dropdown']").click
        expect(page).to have_link("Responses")
      end
    end

    context "when managing the responses page" do
      before do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          click_on "Responses"
        end
      end

      it "shows the delete all responses button" do
        expect(page).to have_link("Delete all responses")
      end

      it "deletes all responses when confirmed" do
        accept_confirm { click_on "Delete all responses" }

        expect(page).to have_callout("All responses have been successfully deleted.")
        expect(page).to have_text("There are no responses yet")
        expect(questionnaire.reload.responses).to be_empty
      end

      it "displays the warning modal before deleting all responses" do
        click_on "Delete all responses"

        expect(page).to have_text("Are you sure you want to delete all #{questionnaire.responses.count} responses? This action cannot be undone.")
      end
    end
  end

  context "when the survey has only 1 response" do
    let!(:question) { create(:questionnaire_question, questionnaire:) }
    let!(:response) { create(:response, questionnaire:, question:) }

    before do
      visit manage_questionnaire_path
      within "tr", text: decidim_sanitize_translated(survey.title) do
        find("button[data-controller='dropdown']").click
        click_on "Responses"
      end
    end

    it "displays the warning modal before deleting all responses" do
      click_on "Delete all responses"

      expect(page).to have_text("Are you sure you want to delete the 1 response? This action cannot be undone.")
    end
  end

  context "when the survey has no responses" do
    let!(:question) { create(:questionnaire_question, questionnaire:) }

    it "does not show the Responses button" do
      within "tr", text: decidim_sanitize_translated(survey.title) do
        find("button[data-controller='dropdown']").click
        expect(page).to have_no_link("Responses")
      end
    end
  end

  context "when managing question descriptions with images" do
    include Decidim::FrontEndFileTestHelpers

    let!(:question) { create(:questionnaire_question, questionnaire:, body: { en: "Existing question" }) }

    before do
      visit manage_questions_path
      page.execute_script <<~JS
        const meta = document.createElement("meta");
        meta.name = "csrf-token";
        meta.content = "abcdef0123456789";
        document.head.append(meta);
      JS
    end

    it "uploads images into existing and newly added question descriptions using one shared modal" do
      find(".button.expand-all").click
      expect(page).to have_css(".upload-modal", count: 1, visible: :all)

      existing_editor = find(".questionnaire-question .editor[id$='_description_en']", visible: :all)[:id]
      upload_question_image(existing_editor, "Existing image")

      click_on "Add question"
      find(".button.expand-all").click

      expect(page).to have_css(".upload-modal", count: 1, visible: :all)
      expect(page).to have_no_css("template .upload-modal", visible: :all)

      new_question = page.all(".questionnaire-question").last
      new_editor = new_question.find(".editor[id$='_description_en']", visible: :all)[:id]
      upload_question_image(new_editor, "New image")

      expect(page).to have_css("##{existing_editor} .editor-input img[alt='Existing image']", visible: :all)
      expect(page).to have_no_css("##{existing_editor} .editor-input img[alt='New image']", visible: :all)
      expect(page).to have_css("##{new_editor} .editor-input img[alt='New image']", visible: :all)
    end

    def upload_question_image(locator, alt)
      reveal_editor(locator)
      within "##{locator}" do
        find("button[data-editor-type='image']").click
      end
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: alt
        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(page).to have_css("##{locator} .editor-input img[alt='#{alt}']", visible: :all)
    end
  end

  context "when updates the questionnaire" do
    let(:description) do
      {
        en: "<p>New description</p>",
        ca: "<p>Nova descripció</p>",
        es: "<p>Nueva descripción</p>"
      }
    end
    let!(:questionnaire) { create(:questionnaire, description:) }
    let!(:survey) { create(:survey, :published, component:, questionnaire:) }

    it "updates the questionnaire description" do
      visit questionnaire_public_path

      expect(page).to have_text("New description")
    end
  end

  def manage_questions_path
    Decidim::EngineRouter.admin_proxy(component).edit_questions_questions_survey_path(survey)
  end

  def update_component_settings_or_attributes
    survey.update!(allow_responses: true)
  end

  def see_questionnaire_questions
    # The survey is rendered directly, there is no intermediate list to navigate from.
  end

  def questionnaire_public_path
    main_component_path(component)
  end

  def manage_questionnaire_path
    Decidim::EngineRouter.admin_proxy(component).surveys_path
  end

  private

  def find_nested_form_field(attribute, visible: :visible)
    current_scope.find(nested_form_field_selector(attribute), visible:)
  end

  def nested_form_field_selector(attribute)
    "[id$=#{attribute}]"
  end
end

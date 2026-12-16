# frozen_string_literal: true

require "spec_helper"

require "decidim/forms/test/shared_examples/manage_questionnaires/add_questions"
require "decidim/forms/test/shared_examples/manage_questionnaires/update_questions"
require "decidim/forms/test/shared_examples/questionnaire_admin_access"

describe "Admin manages demographic questions" do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let!(:questionnaire_for) { create(:demographic, organization:, collect_data: true) }
  let!(:questionnaire) { create(:questionnaire, questionnaire_for:) }

  let(:body) do
    {
      en: "This is the first question",
      ca: "Aquesta es la primera pregunta",
      es: "Esta es la primera pregunta"
    }
  end

  let(:title_and_description_body) do
    {
      en: "Este es el primer separador de texto",
      ca: "Aquest és el primer separador de text",
      es: "Esta es la primera pregunta"
    }
  end

  before do
    Capybara.raise_server_errors = false
    switch_to_host(organization.host)
    login_as user, scope: :user

    visit decidim_admin_demographics.edit_questions_questions_path
  end

  it_behaves_like "needs admin TOS accepted" do
    let(:user) { create(:user, :admin, :confirmed, admin_terms_accepted_at: nil, organization:) }
  end

  it_behaves_like "questionnaire admin access", allow_process_admin: false, denied_error: 403

  context "with an unsaved question" do
    let!(:question) { create(:questionnaire_question, questionnaire:, body: { en: "This is the first question" }) }

    before do
      visit decidim_admin_demographics.edit_questions_questions_path
      expand_all_questions
    end

    it_behaves_like "an admin form with unsaved changes", "form.edit_questions_survey", :unsaved_form_question_body, "Settings"

    def unsaved_form_question_body
      find_nested_form_field_locator("body_en")
    end
  end

  shared_examples_for "add questions" do
    shared_examples_for "updating the max choices selector according to the configured options" do
      it "updates them" do
        expect(page).to have_no_select("Maximum number of choices")

        select "Multiple option", from: "Type"
        expect(page).to have_select("Maximum number of choices", options: %w(Any 2))

        click_on "Add response option"
        expect(page).to have_select("Maximum number of choices", options: %w(Any 2 3))

        click_on "Add response option"
        expect(page).to have_select("Maximum number of choices", options: %w(Any 2 3 4))

        within(".questionnaire-question-response-option:last-of-type") { click_on "Remove" }
        expect(page).to have_select("Maximum number of choices", options: %w(Any 2 3))

        within(".questionnaire-question-response-option:last-of-type") { click_on "Remove" }
        expect(page).to have_select("Maximum number of choices", options: %w(Any 2))

        click_on "Add question"
        expand_all_questions

        within(".questionnaire-question:last-of-type") do
          select multiple_option_string, from: "Type"
          expect(page).to have_select("Maximum number of choices", options: %w(Any 2))

          select single_option_string, from: "Type"
          expect(page).to have_no_select("Maximum number of choices")
        end
      end
    end

    it "adds a few questions and separators to the questionnaire" do
      fields_body = ["This is the first question", "This is the second question", "This is the first title and description"]
      click_on "Add question"
      click_on "Add question"
      click_on "Add question"

      expect(page).to have_css(".questionnaire-question", count: 3)

      expand_all_questions

      page.all(".questionnaire-question .collapsible").each_with_index do |field, idx|
        within field do
          fill_in find_nested_form_field_locator("body_en"), with: fields_body[idx]
        end
      end

      click_on "Save"

      expect(page).to have_callout("Survey questions successfully saved.")

      visit_manage_questions_and_expand_all

      expect(page).to have_css("input[value='This is the first question']")
      expect(page).to have_css("input[value='This is the second question']")
      expect(page).to have_css("input[value='This is the first title and description']")
    end

    it "adds a question with response options" do
      question_body = ["This is the first question", "This is the second question"]
      response_options_body = [
        [
          "This is the Q1 first option",
          "This is the Q1 second option",
          "This is the Q1 third option"
        ],
        [
          "This is the Q2 first option",
          "This is the Q2 second option",
          "This is the Q2 third option"
        ]
      ]

      click_on "Add question"
      click_on "Add question"
      expand_all_questions

      page.all(".questionnaire-question").each_with_index do |question, idx|
        within question do
          fill_in find_nested_form_field_locator("body_en"), with: question_body[idx]
        end
      end

      expect(page).to have_no_text "Add response option"

      page.all(".questionnaire-question").each do |question|
        within question do
          select "Single option", from: "Type"
          click_on "Add response option"
        end
      end

      page.all(".questionnaire-question").each_with_index do |question, question_idx|
        question.all(".questionnaire-question-response-option").each_with_index do |question_response_option, response_option_idx|
          within question_response_option do
            fill_in find_nested_form_field_locator("body_en"), with: response_options_body[question_idx][response_option_idx]
          end
        end
      end

      click_on "Save"

      expect(page).to have_callout("Survey questions successfully saved.")

      visit_manage_questions_and_expand_all

      expect(page).to have_css("input[value='This is the first question']")
      expect(page).to have_css("input[value='This is the Q1 first option']")
      expect(page).to have_css("input[value='This is the Q1 second option']")
      expect(page).to have_css("input[value='This is the Q1 third option']")
      expect(page).to have_css("input[value='This is the second question']")
      expect(page).to have_css("input[value='This is the Q2 first option']")
      expect(page).to have_css("input[value='This is the Q2 second option']")
      expect(page).to have_css("input[value='This is the Q2 third option']")
    end

    it "adds a sane number of options for each attribute type" do
      click_on "Add question"
      expand_all_questions

      select "Long response", from: "Type"
      expect(page).to have_no_css(".questionnaire-question-response-option")
      expect(page).to have_no_css(".questionnaire-question-matrix-row")

      select "Single option", from: "Type"
      expect(page).to have_css(".questionnaire-question-response-option", count: 2)
      expect(page).to have_no_css(".questionnaire-question-matrix-row")

      select "Multiple option", from: "Type"
      expect(page).to have_css(".questionnaire-question-response-option", count: 2)
      expect(page).to have_no_css(".questionnaire-question-matrix-row")

      select "Matrix (Multiple option)", from: "Type"
      expect(page).to have_css(".questionnaire-question-response-option", count: 2)
      expect(page).to have_css(".questionnaire-question-matrix-row", count: 2)

      select "Short response", from: "Type"
      expect(page).to have_no_css(".questionnaire-question-response-option")
      expect(page).to have_no_css(".questionnaire-question-matrix-row")

      select "Matrix (Single option)", from: "Type"
      expect(page).to have_css(".questionnaire-question-response-option", count: 2)
      expect(page).to have_css(".questionnaire-question-matrix-row", count: 2)
    end

    it "does not incorrectly reorder when clicking response options" do
      click_on "Add question"
      expand_all_questions

      select "Single option", from: "Type"
      2.times { click_on "Add response option" }

      within ".questionnaire-question-response-option:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      within ".questionnaire-question-response-option:last-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Else"
      end

      # If JS events for option reordering are incorrectly bound, clicking on
      # the field to gain focus can cause the options to get inverted... :S
      within ".questionnaire-question-response-option:first-of-type" do
        find_nested_form_field("body_en").click
      end

      within ".questionnaire-question-response-option:first-of-type" do
        expect(page).to have_nested_field("body_en", with: "Something")
      end

      within ".questionnaire-question-response-option:last-of-type" do
        expect(page).to have_nested_field("body_en", with: "Else")
      end
    end

    it "does not incorrectly reorder when clicking matrix rows" do
      click_on "Add question"
      expand_all_questions

      select "Matrix (Multiple option)", from: "Type"
      2.times { click_on "Add row" }

      within ".questionnaire-question-matrix-row:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      within ".questionnaire-question-matrix-row:last-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Else"
      end

      # If JS events for option reordering are incorrectly bound, clicking on
      # the field to gain focus can cause the options to get inverted... :S
      within ".questionnaire-question-matrix-row:first-of-type" do
        find_nested_form_field("body_en").click
      end

      within ".questionnaire-question-matrix-row:first-of-type" do
        expect(page).to have_nested_field("body_en", with: "Something")
      end

      within ".questionnaire-question-matrix-row:last-of-type" do
        expect(page).to have_nested_field("body_en", with: "Else")
      end
    end

    it "preserves question form across submission failures" do
      click_on "Add question"
      expand_all_questions

      expect(page).to have_text("Type")
      select "Long response", from: "Type"
      click_on "Save"

      expand_all_questions
      expect(page).to have_select("Type", selected: "Long response", wait: 10)
    end

    it "does not preserve spurious response options from previous type selections" do
      click_on "Add question"
      expand_all_questions

      select "Single option", from: "Type"

      within ".questionnaire-question-response-option:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      select "Long response", from: "Type"

      click_on "Save"
      expand_all_questions

      expect(page).to have_text("Type")
      select "Single option", from: "Type"

      within ".questionnaire-question-response-option:first-of-type" do
        expect(page).to have_no_nested_field("body_en", with: "Something")
      end
    end

    it "does not preserve spurious matrix rows from previous type selections" do
      click_on "Add question"
      expand_all_questions

      select "Matrix (Single option)", from: "Type"

      within ".questionnaire-question-matrix-row:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      select "Long response", from: "Type"

      click_on "Save"
      expand_all_questions

      expect(page).to have_text("Type")
      select "Matrix (Single option)", from: "Type"

      within ".questionnaire-question-matrix-row:first-of-type" do
        expect(page).to have_no_nested_field("body_en", with: "Something")
      end
    end

    it "preserves response options form across submission failures" do
      click_on "Add question"
      expand_all_questions

      select "Multiple option", from: "Type"

      within ".questionnaire-question-response-option:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      click_on "Add response option"

      within ".questionnaire-question-response-option:last-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Else"
      end

      select "3", from: "Maximum number of choices"

      click_on "Save"
      expand_all_questions

      expect(page).to have_css(".questionnaire-question-response-option")
      within ".questionnaire-question-response-option:first-of-type" do
        expect(page).to have_nested_field("body_en", with: "Something")
      end

      within ".questionnaire-question-response-option:last-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Else"
      end

      expect(page).to have_select("Maximum number of choices", selected: "3")
    end

    it "preserves matrix rows form across submission failures" do
      click_on "Add question"
      expand_all_questions

      select "Matrix (Multiple option)", from: "Type"

      within ".questionnaire-question-matrix-row:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Something"
      end

      click_on "Add row"

      click_on "Save"
      expand_all_questions

      within ".questionnaire-question-matrix-row:first-of-type" do
        expect(page).to have_nested_field("body_en", with: "Something")
      end
    end

    it "allows switching translated field tabs after form failures" do
      click_on "Add question"

      expand_all_questions

      within ".questionnaire-question:first-of-type" do
        fill_in find_nested_form_field_locator("body_en"), with: "Bye"
        click_on "Català", match: :first

        fill_in find_nested_form_field_locator("body_ca"), with: "Adeu"
        click_on "English", match: :first

        expect(page).to have_nested_field("body_en", with: "Bye")
        expect(page).to have_no_selector(nested_form_field_selector("body_ca"))
        expect(page).to have_no_text("Adeu")
      end
    end

    context "when adding a multiple option question" do
      let(:multiple_option_string) { "Multiple option" }
      let(:single_option_string) { "Single option" }

      before do
        click_on "Add question"

        expand_all_questions

        within ".questionnaire-question" do
          fill_in find_nested_form_field_locator("body_en"), with: "This is the first question"
        end

        expect(page).to have_no_text "Add response option"
        expect(page).to have_no_select("Maximum number of choices")
      end

      it "updates the free text option selector according to the selected question type" do
        expect(page).to have_no_css("input[type=checkbox][id$=_free_text]")

        select "Multiple option", from: "Type"
        expect(page).to have_css("input[type=checkbox][id$=_free_text]")

        select "Short response", from: "Type"
        expect(page).to have_no_css("input[type=checkbox][id$=_free_text]")

        select "Single option", from: "Type"
        expect(page).to have_css("input[type=checkbox][id$=_free_text]")
      end

      it_behaves_like "updating the max choices selector according to the configured options"
    end

    context "when adding a matrix question" do
      let(:multiple_option_string) { "Matrix (Multiple option)" }
      let(:single_option_string) { "Matrix (Single option)" }

      before do
        click_on "Add question"
        expand_all_questions

        within ".questionnaire-question" do
          fill_in find_nested_form_field_locator("body_en"), with: "This is the first question"
        end

        expect(page).to have_no_text "Add response option"
        expect(page).to have_no_text "Add row"
        expect(page).to have_no_select("Maximum number of choices")
      end

      it "updates the free text option selector according to the selected question type" do
        expect(page).to have_no_css("input[type=checkbox][id$=_free_text]")

        select "Matrix (Multiple option)", from: "Type"
        expect(page).to have_css("input[type=checkbox][id$=_free_text]")

        select "Short response", from: "Type"
        expect(page).to have_no_css("input[type=checkbox][id$=_free_text]")

        select "Matrix (Single option)", from: "Type"
        expect(page).to have_css("input[type=checkbox][id$=_free_text]")
      end

      it_behaves_like "updating the max choices selector according to the configured options"
    end
  end

  shared_examples_for "update questions" do
    context "when a questionnaire has an existing question" do
      let!(:question) { create(:questionnaire_question, questionnaire:, body:) }

      before do
        click_on "Save"
        visit_manage_questions_and_expand_all
      end

      it "modifies the question when the information is valid" do
        within ".questionnaire-question" do
          fill_in "questions_questions_#{question.id}_body_en", with: "Modified question"
          fill_in "questions_questions_#{question.id}_max_characters", with: 30
          check "Mandatory"
          select "Long response", from: "Type"
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        visit_manage_questions_and_expand_all

        expect(page).to have_css("input[value='Modified question']")
        expect(page).to have_no_css("input[value='This is the first question']")
        expect(page).to have_css("input#questions_questions_#{question.id}_mandatory[checked]")
        expect(page).to have_css("input#questions_questions_#{question.id}_max_characters[value='30']")
        expect(page).to have_css("select#questions_questions_#{question.id}_question_type option[value='long_response'][selected]")
      end

      it "re-renders the form when the information is invalid and displays errors" do
        expand_all_questions

        within ".questionnaire-question" do
          expect(page).to have_text("Statement*")
          fill_in "questions_questions_#{question.id}_body_en", with: ""
          fill_in "questions_questions_#{question.id}_max_characters", with: -3
          check "Mandatory"
          select "Matrix (Multiple option)", from: "Type"
          select "2", from: "Maximum number of choices"
        end

        click_on "Save"
        expand_all_questions

        expect(page).to have_callout("There was a problem saving")
        expect(page).to have_text("cannot be blank", count: 5)
        expect(page).to have_text("must be greater than or equal to 0", count: 1)

        expect(page).to have_css("input[value='']")
        expect(page).to have_no_css("input[value='This is the first question']")
        expect(page).to have_css("input#questions_questions_#{question.id}_mandatory[checked]")
        expect(page).to have_css("input#questions_questions_#{question.id}_max_characters[value='-3']")
        expect(page).to have_css("select#questions_questions_#{question.id}_question_type option[value='matrix_multiple'][selected]")
        expect(page).to have_select("Maximum number of choices", selected: "2")
      end

      it "preserves deleted status across submission failures" do
        within ".questionnaire-question" do
          click_on "Remove"
        end

        click_on "Add question"

        click_on "Save"

        expect(page).to have_css(".questionnaire-question", count: 1)

        within ".questionnaire-question" do
          expect(page).to have_css(".card-title", text: "#1")
          expect(page).to have_no_button("Up")
        end
      end

      it "removes the question" do
        within ".questionnaire-question" do
          click_on "Remove"
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        click_on "Questions"

        expect(page).to have_css(".questionnaire-question", count: 0)
      end

      it "cannot be moved up" do
        within ".questionnaire-question" do
          expect(page).to have_no_button("Up")
        end
      end

      it "cannot be moved down" do
        within ".questionnaire-question" do
          expect(page).to have_no_button("Down")
        end
      end
    end

    context "when a questionnaire has a title and description" do
      let!(:question) { create(:questionnaire_question, :title_and_description, questionnaire:, body: title_and_description_body) }

      before do
        click_on "Save"
        visit_manage_questions_and_expand_all
      end

      it "modifies the question when the information is valid" do
        within ".questionnaire-question" do
          fill_in "questions_questions_#{question.id}_body_en", with: "Modified title and description"
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        visit_manage_questions_and_expand_all

        expect(page).to have_css("input[value='Modified title and description']")
        expect(page).to have_no_css("input[value='This is the first title and description']")
      end

      it "re-renders the form when the information is invalid and displays errors" do
        expand_all_questions

        within ".questionnaire-question" do
          fill_in "questions_questions_#{question.id}_body_en", with: ""
        end

        click_on "Save"

        expand_all_questions

        expect(page).to have_callout("There was a problem saving")
        expect(page).to have_text("cannot be blank", count: 1)
        expect(page).to have_css("input[value='']")
        expect(page).to have_no_css("input[value='This is the first title and description']")
      end

      it "preserves deleted status across submission failures" do
        within ".questionnaire-question" do
          click_on "Remove"
        end

        click_on "Add question"

        click_on "Save"

        expect(page).to have_css(".questionnaire-question", count: 1)

        within ".questionnaire-question" do
          expect(page).to have_css(".card-title", text: "#1")
          expect(page).to have_no_button("Up")
        end
      end

      it "removes the question" do
        within ".questionnaire-question" do
          click_on "Remove"
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        click_on "Questions"

        expect(page).to have_css(".questionnaire-question", count: 0)
      end

      it "cannot be moved up" do
        within ".questionnaire-question" do
          expect(page).to have_no_button("Up")
        end
      end

      it "cannot be moved down" do
        within ".questionnaire-question" do
          expect(page).to have_no_button("Down")
        end
      end
    end

    context "when a questionnaire has an existing question with response options" do
      let!(:question) do
        create(
          :questionnaire_question,
          questionnaire:,
          body:,
          question_type: "single_option",
          options: [
            { "body" => { "en" => "cacatua" } },
            { "body" => { "en" => "cat" } },
            { "body" => { "en" => "dog" } }

          ]
        )
      end

      before do
        click_on "Save"
        click_on "Questions"
      end

      it "allows deleting response options" do
        expand_all_questions

        within ".questionnaire-question-response-option:last-of-type" do
          click_on "Remove"
        end

        click_on "Save"

        visit_manage_questions_and_expand_all

        expect(page).to have_css(".questionnaire-question-response-option", count: 2)
      end

      it "still removes the question even if previous editions rendered the options invalid" do
        expect(page).to have_css(".questionnaire-question", count: 1)

        expand_all_questions

        within ".questionnaire-question-response-option:first-of-type" do
          fill_in find_nested_form_field_locator("body_en"), with: ""
        end

        within ".questionnaire-question" do
          click_on "Remove", match: :first
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        visit_manage_questions_and_expand_all

        expect(page).to have_css(".questionnaire-question", count: 0)
      end
    end

    context "when a questionnaire has an existing question with matrix rows" do
      let!(:other_question) { create(:questionnaire_question, questionnaire:, position: 1) }
      let!(:question) do
        create(
          :questionnaire_question,
          questionnaire:,
          body:,
          question_type: "matrix_single",
          position: 2,
          options: [
            { "body" => { "en" => "cacatua" } },
            { "body" => { "en" => "cat" } },
            { "body" => { "en" => "dog" } }
          ],
          rows: [
            { "body" => { "en" => "cute" } },
            { "body" => { "en" => "ugly" } },
            { "body" => { "en" => "meh" } }
          ]
        )
      end

      before do
        click_on "Save"
        visit_manage_questions_and_expand_all
      end

      it "allows deleting matrix rows" do
        within ".questionnaire-question-matrix-row:last-of-type" do
          click_on "Remove"
        end

        click_on "Save"

        visit_manage_questions_and_expand_all

        within ".questionnaire-question:last-of-type" do
          expect(page).to have_css(".questionnaire-question-matrix-row", count: 2)
          expect(page).to have_css(".questionnaire-question-response-option", count: 3)
        end
      end

      it "still removes the question even if previous editions rendered the rows invalid" do
        expect(page).to have_css(".questionnaire-question", count: 2)

        within ".questionnaire-question-matrix-row:first-of-type" do
          fill_in find_nested_form_field_locator("body_en"), with: ""
        end

        within ".questionnaire-question:last-of-type" do
          click_on "Remove", match: :first
        end

        click_on "Save"

        expect(page).to have_callout("Survey questions successfully saved.")

        visit_manage_questions_and_expand_all

        expect(page).to have_css(".questionnaire-question", count: 1)
      end
    end

    context "when a questionnaire has multiple existing questions" do
      let!(:question1) do
        create(:questionnaire_question, questionnaire:, body: first_body, position: 0)
      end

      let!(:question2) do
        create(:questionnaire_question, questionnaire:, body: second_body, position: 1)
      end

      let!(:question3) do
        create(:questionnaire_question, questionnaire:, body: third_body, position: 2)
      end

      let(:first_body) do
        { en: "First", ca: "Primera", es: "Primera" }
      end

      let(:second_body) do
        { en: "Second", ca: "Segona", es: "Segunda" }
      end

      let(:third_body) do
        { en: "Third", ca: "Tercera", es: "Tercera" }
      end

      before do
        click_on "Save"
        visit_manage_questions_and_expand_all
      end

      describe "collapsible questions" do
        context "when clicking on Expand all button" do
          it "expands all questions" do
            click_on "Expand all questions"
            expect(page).to have_css(".collapsible", visible: :all)
            expect(page).to have_css(".question--collapse .icon-collapse", count: questionnaire.questions.count)
          end
        end

        context "when clicking on Collapse all button" do
          it "collapses all questions" do
            click_on "Collapse all questions"
            expect(page).to have_no_css(".collapsible", visible: :visible)
            expect(page).to have_css(".question--collapse .icon-expand", count: questionnaire.questions.count)
          end
        end

        shared_examples_for "collapsing a question" do
          it "changes the toggle button" do
            within ".questionnaire-question:last-of-type" do
              expect(page).to have_css(".icon-expand")
            end
          end

          it "hides the question card section" do
            within ".questionnaire-question:last-of-type" do
              expect(page).to have_no_css(".collapsible", visible: :visible)
            end
          end
        end

        context "when collapsing an existing question" do
          before do
            expand_all_questions
            within ".questionnaire-question:last-of-type" do
              page.find(".question--collapse").click
            end
          end

          it_behaves_like "collapsing a question"
        end

        context "when adding a new question" do
          before do
            click_on "Add question"
            expand_all_questions

            within ".questionnaire-question:last-of-type" do
              page.find(".question--collapse").click
            end
          end

          it_behaves_like "collapsing a question"
        end

        context "when submitting a new question with an error" do
          before do
            expect(page).to have_text("Add question")
            click_on "Add question"
            click_on "Save"

            sleep(1)
            within ".questionnaire-question:last-of-type" do
              page.find(".question--collapse").click
            end
          end

          it_behaves_like "collapsing a question"

          it "can be expanded" do
            within ".questionnaire-question:last-of-type" do
              page.find(".question--collapse").click
            end

            within ".questionnaire-question:last-of-type" do
              expect(page).to have_css(".icon-collapse")
            end
          end
        end
      end

      it "properly decides which button to show after adding/removing questions" do
        click_on "Add question"
        expand_all_questions

        question_cards = page.all(".questionnaire-question")
        expect(question_cards.size).to eq(4)

        within question_cards[1] do
          expect(find("input[name*='[body_en]']").value).to eq("Second")
        end
        within question_cards[2] do
          expect(find("input[name*='[body_en]']").value).to eq("Third")
        end

        within ".questionnaire-question:first-of-type" do
          click_on "Remove"
        end

        remaining_cards = page.all(".questionnaire-question")
        expect(remaining_cards.size).to eq(3)

        # Check that the first question is now what was previously the second
        within remaining_cards.first do
          expect(find("input[name*='[body_en]']").value).to eq("Second")
        end

        # Check that the second question is now what was previously the third
        within remaining_cards[1] do
          expect(find("input[name*='[body_en]']").value).to eq("Third")
        end

        # The last question should be the new empty question
        within remaining_cards.last do
          expect(find("input[name*='[body_en]']").value).to eq("")
        end
      end

      it "does not duplicate editors when adding new questions" do
        expect do
          click_on "Add question"
          expand_all_questions
        end.to change { page.all(".editor-container").size }.by(1)

        # The container count above only proves that one container was added.
        # Reveal the new question's editors to also check that each container
        # holds a single editor instance, catching duplicates within a container.
        new_question = page.all(".questionnaire-question").last
        new_question.all(".editor", visible: :all).each do |editor|
          reveal_editor(editor[:id])
        end

        containers = new_question.all(".editor-container", visible: :all)
        expect(containers).to all(have_css(".ProseMirror", count: 1, visible: :all))
        expect(containers).to all(have_css(".editor-toolbar", count: 1, visible: :all))
      end

      it "properly decides which button to show after adding/removing response options" do
        click_on "Add question"
        expand_all_questions

        within ".questionnaire-question:last-of-type" do
          select "Single option", from: "Type"

          within ".questionnaire-question-response-options-list" do
            expect(page).to have_no_button("Remove")
          end

          click_on "Add response option"

          expect(page.all(".questionnaire-question-response-option")).to all(have_button("Remove"))

          within ".questionnaire-question-response-option:first-of-type" do
            click_on "Remove"
          end

          within ".questionnaire-question-response-options-list" do
            expect(page).to have_no_button("Remove")
          end
        end

        click_on "Save"

        within ".questionnaire-question:last-of-type" do
          within ".questionnaire-question-response-options-list" do
            expect(page).to have_no_button("Remove")
          end
        end
      end

      context "when reordering questions with drag and drop", :js do
        before do
          expand_all_questions
        end

        it "allows moving questions using drag and drop" do
          question_cards = all(".questionnaire-question")

          # Verify initial order by checking the body field values
          within question_cards[0] do
            expect(find("input[name*='[body_en]']").value).to eq("First")
          end
          within question_cards[1] do
            expect(find("input[name*='[body_en]']").value).to eq("Second")
          end
          within question_cards[2] do
            expect(find("input[name*='[body_en]']").value).to eq("Third")
          end

          # JavaScript to simulate drag and drop.
          page.execute_script(<<~JS)
            var questions = document.querySelectorAll('.questionnaire-question');
            var container = questions[0].parentNode;
            var second = questions[1];
            var first = questions[0];

            // Move second question before first
            container.insertBefore(second, first);

            // Update position values
            var updatedQuestions = container.querySelectorAll('.questionnaire-question');
            updatedQuestions.forEach(function(question, index) {
              var positionInput = question.querySelector('input[name$="[position]"]');
              if (positionInput) positionInput.value = index;
            });
          JS

          sleep 0.5

          question_cards = all(".questionnaire-question")
          within question_cards[0] do
            expect(find("input[name*='[body_en]']").value).to eq("Second")
          end
          within question_cards[1] do
            expect(find("input[name*='[body_en]']").value).to eq("First")
          end
          within question_cards[2] do
            expect(find("input[name*='[body_en]']").value).to eq("Third")
          end
        end

        it "persists drag and drop changes when saving" do
          # Move second question to last position
          page.execute_script(<<~JS)
            var questions = document.querySelectorAll('.questionnaire-question');
            var container = questions[0].parentNode;
            var second = questions[1];

            container.appendChild(second);

            // Update the positions of questions
            var updatedQuestions = container.querySelectorAll('.questionnaire-question');
            updatedQuestions.forEach(function(question, index) {
              var positionInput = question.querySelector('input[name$="[position]"]');
              if (positionInput) positionInput.value = index;
            });
          JS

          sleep 0.5

          click_on "Save"
          expect(page).to have_callout("Survey questions successfully saved.")

          visit_manage_questions_and_expand_all

          question_cards = all(".questionnaire-question")
          within question_cards[0] do
            expect(find("input[name*='[body_en]']").value).to eq("First")
          end
          within question_cards[1] do
            expect(find("input[name*='[body_en]']").value).to eq("Third")
          end
          within question_cards[2] do
            expect(find("input[name*='[body_en]']").value).to eq("Second")
          end
        end
      end

      private

      def look_like_first_question
        have_no_button("Up").and have_button("Down")
      end

      def look_like_intermediate_question
        have_button("Up").and have_button("Down")
      end

      def look_like_last_question
        have_button("Up").and have_no_button("Down")
      end
    end
  end

  it_behaves_like "add questions"
  it_behaves_like "update questions"

  context "when the questionnaire has recorded answers" do
    let!(:question) do
      create(
        :questionnaire_question,
        questionnaire:,
        question_type: "single_option",
        options: [
          { "body" => { "en" => "First response" } },
          { "body" => { "en" => "Second response" } },
          { "body" => { "en" => "Third response" } }
        ]
      )
    end
    let!(:response) { create(:response, questionnaire:, question:) }
    let!(:choice) { create(:response_choice, response:, response_option: question.response_options.first) }

    before do
      visit manage_questions_path
      expand_all_questions
    end

    it "shows why the answered option cannot be removed instead of erroring" do
      within ".questionnaire-question-response-option:first-of-type" do
        click_on "Remove"
      end

      click_on "Save"

      expect(page).to have_callout("First response cannot be removed because it has responses.")

      visit manage_questions_path
      expand_all_questions

      expect(page).to have_css(".questionnaire-question-response-option", count: 3)
    end

    # The refused entry keeps its flag set, so saving again would be refused forever.
    # The command releases the flag, which allows saving without reloading the page.
    it "lets the admin save again after a refused removal without reloading" do
      within ".questionnaire-question-response-option:nth-of-type(1)" do
        click_on "Remove"
      end

      within ".questionnaire-question-response-option:nth-of-type(2)" do
        fill_in find_nested_form_field_locator("body_en"), with: "Renamed option"
      end

      click_on "Save"

      expect(page).to have_callout("First response cannot be removed because it has responses.")

      click_on "Save"

      expect(page).to have_callout("Survey questions successfully saved.")

      expect(question.reload.response_options.map { |option| option.body["en"] }).to eq(
        ["First response", "Renamed option", "Third response"]
      )
    end

    # The callout renders the flash as HTML, so the saved text must appear as text.
    it "renders the saved option text as text in the error callout" do
      question.response_options.first.update!(body: { "en" => "<script>alert(1)</script>" })

      within ".questionnaire-question-response-option:first-of-type" do
        click_on "Remove"
      end

      click_on "Save"

      expect(page).to have_callout("<script>alert(1)</script> cannot be removed because it has responses.")
    end

    # Removing the question marks its options as deleted as well, so the whole question
    # is removed together with its recorded answers.
    it "removes an answered question with its recorded answer" do
      within ".questionnaire-question" do
        # The options have their own "Remove" buttons, so the question's own button is
        # targeted by class.
        find(".remove-question").click
      end

      click_on "Save"

      expect(page).to have_callout("Survey questions successfully saved.")

      expect(Decidim::Forms::Question.exists?(question.id)).to be(false)
      expect(Decidim::Forms::Response.exists?(response.id)).to be(false)
      expect(Decidim::Forms::ResponseChoice.exists?(choice.id)).to be(false)
    end
  end

  def expand_all_questions
    sleep(1)
    expect(page).to have_text("Expand all questions")
    click_on "Expand all questions"
  end

  def find_nested_form_field(attribute, visible: :visible)
    current_scope.find(nested_form_field_selector(attribute), visible:)
  end

  def find_nested_form_field_locator(attribute, visible: :visible)
    find_nested_form_field(attribute, visible:)["id"]
  end

  def have_no_nested_field(attribute, with:)
    have_no_field(find_nested_form_field_locator(attribute), with:)
  end

  def have_nested_field(attribute, with:)
    have_field find_nested_form_field_locator(attribute), with:
  end

  def visit_manage_questions_and_expand_all
    click_on "Questions"
    expand_all_questions
  end

  def nested_form_field_selector(attribute)
    "[id$=#{attribute}]"
  end

  def manage_questions_path
    decidim_admin_demographics.edit_questions_questions_path
  end
end

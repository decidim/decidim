# frozen_string_literal: true

require "spec_helper"

describe "Respond a survey" do
  let(:manifest_name) { "surveys" }

  let(:title) do
    {
      "en" => "Survey's title",
      "ca" => "Títol de l'enquesta'",
      "es" => "Título de la encuesta"
    }
  end
  let(:description) do
    {
      "en" => "<p>Survey's content</p>",
      "ca" => "<p>Contingut de l'enquesta</p>",
      "es" => "<p>Contenido de la encuesta</p>"
    }
  end
  let(:question_description) do
    {
      "en" => "<p>Survey's content</p>",
      "ca" => "<p>Contingut de l'enquesta</p>",
      "es" => "<p>Contenido de la encuesta</p>"
    }
  end
  let(:user) { create(:user, :confirmed, organization: component.organization) }
  let!(:questionnaire) { create(:questionnaire, title:, description:) }
  let!(:survey) { create(:survey, :published, component:, questionnaire:) }
  let!(:question) { create(:questionnaire_question, questionnaire:, position: 0, description: question_description) }

  include_context "with a component"

  it_behaves_like "preview component with a share_token" do
    let(:resource_path) { Decidim::EngineRouter.main_proxy(component).survey_path(survey) }
  end

  context "when the survey does not allow responses" do
    it "does not allow responding the survey" do
      visit_component

      expect(page).to have_i18n_content(questionnaire.title)
      expect(page).to have_i18n_content(questionnaire.description)

      expect(page).to have_no_i18n_content(question.body)

      expect(page).to have_text("The form is closed and cannot be responded.")
    end

    context "when the survey has questions' responses published" do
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
      end

      it "shows the charts when questions responses are published" do
        visit_component

        # does not show the charts if not published
        expect(page.html).not_to include('new Chartkick["ColumnChart"]("chart-1"')
        expect(page.html).not_to include('new Chartkick["ColumnChart"]("chart-2"')
        expect(page.html).not_to include('new Chartkick["ColumnChart"]("chart-3"')
        expect(page.html).not_to include('new Chartkick["ColumnChart"]("chart-4"')
        expect(page.html).not_to include('new Chartkick["BarChart"]("chart-5"')

        [question_single_option, question_multiple_option, question_matrix_single, question_matrix_multiple, question_sorting].each do |question|
          question.update!(survey_responses_published_at: Time.current)
        end

        visit current_path

        # shows the charts
        expect(page.html).to include('new Chartkick["ColumnChart"]("chart-1"')
        expect(page.html).to include('new Chartkick["ColumnChart"]("chart-2"')
        expect(page.html).to include('new Chartkick["ColumnChart"]("chart-3"')
        expect(page.html).to include('new Chartkick["ColumnChart"]("chart-4"')
        expect(page.html).to include('new Chartkick["BarChart"]("chart-5"')
      end
    end
  end

  context "when the survey requires permissions to be responded" do
    before do
      permissions = {
        respond: {
          authorization_handlers: {
            "dummy_authorization_handler" => { "options" => {} }
          }
        }
      }

      component.update!(permissions:)
      visit_component
    end

    it_behaves_like "accessible page"

    it "shows a page" do
      expect(page).to have_text("Authorization required")
    end
  end

  context "when the survey requires an ephemeral authorization to be responded" do
    let!(:organization) do
      create(:organization, available_authorizations: %w(ephemeral_dummy_authorization_handler dummy_authorization_handler))
    end

    before do
      permissions = {
        respond: {
          authorization_handlers: {
            "ephemeral_dummy_authorization_handler" => { "options" => { "allowed_postal_codes" => "1234, 4567" } }
          }
        }
      }

      component.update!(permissions:)
      survey.update!(allow_responses: true, starts_at: 1.week.ago, ends_at: 1.day.from_now)
      visit_component
    end

    it "renders the inline authorization page with a verification call to action" do
      expect(page).to have_text("Authorization required")
      expect(page).to have_link(text: /Authorize with/)
    end

    it "lets an unregistered user verify their identity without signing in" do
      expect do
        click_on "Authorize with \"Ephemeral example authorization\""
      end.to change { Decidim::User.ephemeral.count }.by(1)

      expect(page).to have_css("h1", text: "Verify with Ephemeral example authorization")
      expect(page).to have_no_css("#loginModal", visible: :visible)
    end
  end

  context "when the survey allow responses" do
    context "when the survey is closed by start and end dates" do
      before do
        survey.update!(starts_at: 1.week.ago, ends_at: 1.day.ago)
      end

      it "does not allow responding the survey" do
        visit_component

        expect(page).to have_i18n_content(questionnaire.title)
        expect(page).to have_i18n_content(questionnaire.description)

        expect(page).to have_no_i18n_content(question.body)

        expect(page).to have_text("The form is closed and cannot be responded.")
      end
    end

    context "when the survey is open" do
      let(:callout_failure) { "There was a problem responding the survey." }
      let(:callout_success) { "Survey successfully responded." }
      let!(:questionnaire) { create(:questionnaire) }

      before do
        survey.update!(allow_responses: true, starts_at: 1.week.ago, ends_at: 1.day.from_now)
      end

      it_behaves_like "has questionnaire"

      context "when a mandatory file question is left blank" do
        let!(:question) do
          create(
            :questionnaire_question,
            questionnaire:,
            position: 0,
            question_type: "files",
            mandatory: true
          )
        end

        before do
          login_as user, scope: :user
          visit Decidim::EngineRouter.main_proxy(component).survey_path(survey)
          check "questionnaire_tos_agreement"
          accept_confirm { click_on "Submit" }
        end

        it "renders the validation error only once" do
          expect(page).to have_callout(callout_failure)

          within ".response-questionnaire__question" do
            expect(page).to have_css(".form-error", count: 1)
            expect(page).to have_text(/blank/i)
          end
        end
      end

      context "when a mandatory matrix question is left blank" do
        let!(:question) do
          create(
            :questionnaire_question,
            :with_response_options,
            questionnaire:,
            position: 0,
            question_type: "matrix_single",
            mandatory: true,
            rows: [
              { "body" => Decidim::Faker::Localized.sentence },
              { "body" => Decidim::Faker::Localized.sentence }
            ]
          )
        end

        before do
          login_as user, scope: :user
          visit Decidim::EngineRouter.main_proxy(component).survey_path(survey)
          check "questionnaire_tos_agreement"
          accept_confirm { click_on "Submit" }
        end

        it "renders the validation error only once" do
          expect(page).to have_callout(callout_failure)

          within ".response-questionnaire__question" do
            expect(page).to have_css(".form-error", count: 1)
            expect(page).to have_text(/blank/i)
          end
        end
      end
    end

    context "when displaying questionnaire rich content" do
      before do
        survey.update!(
          allow_responses: true,
          allow_unregistered: true,
          starts_at: 1.week.ago,
          ends_at: 1.day.from_now
        )
        visit_component
      end

      context "when displaying questionnaire description" do
        it_behaves_like "has embedded video in description", :description
      end

      context "when displaying question description" do
        it_behaves_like "has embedded video in description", :question_description
      end
    end

    context "when the survey allows to edit responses, and question has display conditions" do
      let!(:question_two) do
        create(:questionnaire_question,
               questionnaire:,
               question_type: "short_response",
               position: 1,
               options: [])
      end
      let!(:display_condition) do
        create(:display_condition,
               condition_type: "not_responded",
               question: question_two,
               condition_question: question)
      end

      before do
        survey.update!(
          allow_responses: true,
          allow_editing_responses: true
        )
        login_as user, scope: :user
        visit_component
        fill_in "questionnaire_responses_0", with: "test"
        check "questionnaire_tos_agreement"
        click_on "Submit"
        expect(page).to have_callout("Survey successfully responded.")

        visit decidim.root_path
        visit questionnaire_public_path
      end

      it "allows to edit the responses" do
        click_on "Edit your responses"
        expect(page).to have_text(translated_attribute(survey.title))
        expect(page).to have_text(translated_attribute(question.body))
      end
    end
  end

  context "when survey has a custom announcement" do
    let!(:survey) { create(:survey, :published, :announcement, :allow_responses, :allow_unregistered, component:, questionnaire:) }

    before do
      visit_component
    end

    it "displays the announcement in the survey" do
      expect(page).to have_text("This is a custom announcement.")
    end
  end

  context "when the component has a custom announcement" do
    let(:announcement) { { en: "Important announcement" } }
    let(:survey_path) { Decidim::EngineRouter.main_proxy(component).survey_path(survey) }

    context "with the component's settings" do
      before do
        component.update!(settings: { announcement: })
        visit survey_path
      end

      it "displays the component announcement in the survey" do
        expect(page).to have_text("Important announcement")
      end
    end

    context "with the phase's settings" do
      before do
        component.update!(
          phase_settings: {
            component.participatory_space.active_phase.id => { announcement: }
          }
        )
        visit survey_path
      end

      it "displays the component announcement in the survey" do
        expect(page).to have_text("Important announcement")
      end
    end
  end

  context "when survey has a reference" do
    let!(:survey) { create(:survey, :published, :allow_responses, :allow_unregistered, component:, questionnaire:) }

    before do
      visit_component
    end

    it "shows the survey reference" do
      within ".layout-container__reference" do
        expect(page).to have_text(survey.reference)
      end
    end
  end

  context "when survey has action log entry" do
    let!(:action_log) do
      create(:action_log, user:, action: "publish", organization: component.organization, resource: survey, component:, participatory_space: component.participatory_space,
                          visibility: "all")
    end

    let(:router) { Decidim::EngineRouter.main_proxy(component) }

    it "shows action log entry" do
      page.visit decidim.profile_activity_path(nickname: user.nickname)
      expect(page).to have_text("New survey: #{translated(survey.questionnaire.title)}")
      expect(page).to have_text(translated(survey.component.participatory_space.title))
      expect(page).to have_link(translated(survey.questionnaire.title), href: router.survey_path(survey))
    end
  end

  def questionnaire_public_path
    Decidim::EngineRouter.main_proxy(component).survey_path(survey)
  end

  def see_questionnaire_questions
    # The survey is rendered directly, there is no intermediate list to navigate from.
  end
end

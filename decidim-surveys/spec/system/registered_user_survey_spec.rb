# frozen_string_literal: true

require "spec_helper"

describe "Respond a survey" do
  before do
    allow(InvisibleCaptcha).to receive(:honeypots).and_return([:honeypot_id])
    allow(InvisibleCaptcha).to receive(:visual_honeypots).and_return(true)
  end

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
  let!(:questionnaire) { create(:questionnaire, title:, description:) }
  let!(:survey) { create(:survey, :published, component:, questionnaire:) }
  let!(:question) { create(:questionnaire_question, questionnaire:, position: 0) }
  let(:mailer) { double(deliver_later: true) }

  include_context "with a component"

  context "when the survey does not allow responses" do
    it "does not allow responding the survey" do
      visit_component

      expect(page).to have_i18n_content(questionnaire.title)
      expect(page).to have_i18n_content(questionnaire.description)

      expect(page).to have_no_i18n_content(question.body)

      expect(page).to have_text("The form is closed and cannot be responded.")
    end
  end

  context "when the survey allow responses" do
    let(:organization) { create(:organization) }
    let!(:user) { create(:user, :confirmed, organization:) }
    let!(:survey) { create(:survey, :published, :allow_responses, allow_unregistered: false, component:, questionnaire:) }

    before do
      login_as user, scope: :user
    end

    it_behaves_like "editable survey responses"

    it "allows responding the questionnaire" do
      allow(Decidim::Surveys::SurveyConfirmationMailer).to receive(:confirmation).and_return(mailer)

      visit_component

      expect(page).to have_i18n_content(questionnaire.title)
      expect(page).to have_i18n_content(questionnaire.description)

      fill_in question.body["en"], with: "My first response"

      check "questionnaire_tos_agreement"

      accept_confirm { click_on "Submit" }

      expect(page).to have_callout("Survey successfully responded.")
      expect(page).to have_no_text("You have already responded this form.")
      expect(page).to have_no_i18n_content(question.body)
      expect(page).to have_no_css(".form.response-questionnaire")

      visit decidim.root_path
      visit questionnaire_public_path

      expect(page).to have_text("You have already responded this form.")
      expect(page).to have_no_css(".form.response-questionnaire")

      expect(questionnaire.responses.last.session_token).not_to be_empty
      expect(questionnaire.responses.last.ip_hash).not_to be_empty

      expect(Decidim::Surveys::SurveyConfirmationMailer).to have_received(:confirmation).with(user, questionnaire, [[questionnaire.responses.last]])
      expect(mailer).to have_received(:deliver_later)
    end

    def questionnaire_public_path
      Decidim::EngineRouter.main_proxy(component).survey_path(survey)
    end
  end
end

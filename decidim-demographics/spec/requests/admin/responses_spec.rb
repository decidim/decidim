# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Admin demographics responses" do
  let(:organization) { create(:organization) }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }
  let(:demographic) { create(:demographic, organization:, collect_data: true) }
  let(:questionnaire) { create(:questionnaire, questionnaire_for: demographic) }
  let!(:age_question) { create(:questionnaire_question, questionnaire:, position: 0, body: { en: "Your age" }) }
  let!(:city_question) { create(:questionnaire_question, questionnaire:, position: 1, question_type: "single_option", body: { en: "Your city" }) }
  let(:option) { create(:response_option, question: city_question, body: { en: "Barcelona" }) }
  let(:html) { Capybara.string(response.body) }

  def visit_admin(path)
    get("/en/admin/demographics/#{path}", headers: { "HOST" => organization.host })
  end

  before { login_as admin, scope: :user }

  context "when nobody has responded" do
    before { visit_admin("responses") }

    it "shows that there are no responses" do
      expect(response).to have_http_status(:ok)
      expect(html).to have_text("0 total responses")
      expect(html).to have_text("There are no responses yet")
    end
  end

  context "when a participant has responded" do
    let(:user) { create(:user, :confirmed, organization:) }
    let(:submission) { create(:submission, questionnaire:, user:) }
    let(:age) { "Thirty" }

    before do
      create(:response, questionnaire:, question: age_question, submission:, user:, value: age)
      create(:response, questionnaire:, question: city_question, submission:, user:, value: { "option" => option.id })
    end

    it "lists the participant with the first short response and a link to the responses" do
      visit_admin("responses")

      expect(html).to have_text("1 total responses")
      expect(html).to have_css("#responses th", text: "Your age")
      expect(html).to have_css("#responses td", text: "100%")
      expect(html).to have_css("#responses td", text: "Thirty")
      expect(html).to have_link("Show responses", href: %r{/responses/#{submission.id}\b})
    end

    it "shows every question followed by its response" do
      visit_admin("responses/#{submission.id}")

      expect(html.all("#responses dt, #responses dd").map { |element| element.text.strip }).to eq(["Your age", "Thirty", "Your city", "Barcelona"])
    end

    it "does not find the submission of another questionnaire" do
      visit_admin("responses/#{create(:submission).id}")

      expect(response).to have_http_status(:not_found)
    end

    it "enqueues the export of the participant" do
      expect { visit_admin("responses/#{submission.id}/export_response") }
        .to have_enqueued_job(Decidim::Forms::ExportQuestionnaireResponsesJob)
        .with(admin, include(submission.session_token), [submission], :survey_user_responses)
    end

    it "counts the responses of every question and draws the charts" do
      visit_admin("publish_responses")

      expect(html).to have_text("Your age (1 response)")
      expect(html).to have_text("Your city (1 response)")
      expect(response.body).to include('[["Barcelona",1]]')
    end

    context "when the response contains a malicious script" do
      let(:age) { "<script>alert('XSS');</script>" }

      it "escapes it in the list instead of rendering the script" do
        visit_admin("responses")

        expect(response.body).not_to include(age)
        expect(html).to have_css("#responses td", text: age)
      end

      it "escapes it in the response page instead of rendering the script" do
        visit_admin("responses/#{submission.id}")

        expect(response.body).not_to include(age)
        expect(html).to have_css("#responses dd", text: age)
      end
    end
  end
end

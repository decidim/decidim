# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Survey show" do
  let(:organization) { component.participatory_space.organization }
  let(:component) { create(:surveys_component) }
  let(:survey) { create(:survey, :published, :allow_responses, component:) }
  let(:questionnaire) { survey.questionnaire }
  let(:request_path) { Decidim::EngineRouter.main_proxy(component).survey_path(survey) }

  def count_queries
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:cached] || payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

    queries
  end

  def matrix_rows_queries(queries)
    queries.grep(/FROM "decidim_forms_question_matrix_rows"/)
  end

  def create_matrix_questions(count)
    Array.new(count) do |index|
      create(
        :questionnaire_question,
        :with_response_options,
        question_type: "matrix_single",
        body: { "en" => "Matrix question #{index}" },
        rows: [{ "body" => { "en" => "Matrix row #{index}" } }],
        questionnaire:
      )
    end
  end

  def matrix_rows_in_html
    response.parsed_body.css(".response-questionnaire__single-matrix tbody tr").map { |row| row.text.strip }
  end

  def visit_survey
    get(request_path, headers: { "HOST" => organization.host })
  end

  before do
    # The routing constraints eager load these associations of the participatory space, which the survey page does not use.
    Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :variant_records
    Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :preview_image_attachment
    Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::ParticipatoryProcess", association: :hero_image_attachment
    Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::ParticipatoryProcess", association: :attachments
  end

  context "when the visitor is not logged in" do
    before do
      create_matrix_questions(1)
    end

    it "renders the questionnaire in read-only mode" do
      visit_survey

      html = response.parsed_body
      expect(response).to have_http_status(:ok)
      expect(html.css("[data-question-readonly]")).not_to be_empty
      expect(html.text).to include("Matrix question 0")
      expect(html.text).to include("Matrix row 0")
    end

    it "does not query the matrix rows for each question" do
      queries = count_queries { visit_survey }

      expect(response).to have_http_status(:ok)
      expect(matrix_rows_queries(queries).grep(/"decidim_question_id" = \$/)).to be_empty
    end

    it "does not increase the number of queries when there are more matrix questions" do
      create_matrix_questions(1)

      few_queries = count_queries { visit_survey }
      create_matrix_questions(4)

      many_queries = count_queries { visit_survey }

      expect(matrix_rows_queries(many_queries).size).to eq(matrix_rows_queries(few_queries).size)
    end
  end

  context "when the visitor is logged in" do
    let(:user) { create(:user, :confirmed, organization:) }

    before do
      login_as user, scope: :user
    end

    it "renders the matrix questions in the response form" do
      create_matrix_questions(1)

      visit_survey

      html = response.parsed_body
      expect(response).to have_http_status(:ok)
      expect(html.css(".response-questionnaire__single-matrix")).not_to be_empty
      expect(html.text).to include("Matrix question 0")
      expect(html.text).to include("Matrix row 0")
    end

    it "does not query the matrix rows for each question" do
      create_matrix_questions(2)

      queries = count_queries { visit_survey }

      expect(response).to have_http_status(:ok)
      expect(matrix_rows_queries(queries).grep(/"decidim_question_id" = \$/)).to be_empty
    end

    it "renders the matrix rows ordered by position" do
      question = create(
        :questionnaire_question,
        :with_response_options,
        question_type: "matrix_single",
        body: { "en" => "Matrix question ordered by position" },
        questionnaire:
      )
      create(:question_matrix_row, question:, position: 2, body: { "en" => "Row at position 2" })
      create(:question_matrix_row, question:, position: 1, body: { "en" => "Row at position 1" })

      visit_survey

      expect(matrix_rows_in_html).to eq(["Row at position 1", "Row at position 2"])
    end
  end
end

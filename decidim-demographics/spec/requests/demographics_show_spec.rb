# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Demographics show" do
  let(:organization) { create(:organization) }
  let(:demographic) { create(:demographic, organization:, collect_data: true) }
  let(:questionnaire) { create(:questionnaire, questionnaire_for: demographic) }
  let(:user) { create(:user, :confirmed, organization:) }

  def count_queries(&)
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:cached] || payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

    queries
  end

  # The display conditions the view renders are read through the question association. The
  # `mandatory` filter `ResponseForm#display_conditions_fulfilled?` applies is a separate relation
  # query per response, so it is not part of the eager loaded association counted here.
  def display_conditions_queries(queries)
    queries.grep(/^SELECT "decidim_forms_display_conditions"\.\*/).reject { |query| query.include?("mandatory") }
  end

  # The choices and the attachments of the saved responses are read by `ResponseForm#map_model`.
  def response_choices_queries(queries)
    queries.grep(/^SELECT "decidim_forms_response_choices"\.\*/)
  end

  def response_attachments_queries(queries)
    queries.grep(/^SELECT "decidim_attachments"\.\*/)
  end

  # With more than one record, an eager loaded association is fetched in batches, so a query
  # filtering by a single id means the association was loaded per record.
  def per_record_queries(queries)
    queries.reject { |query| query.include?("IN (") }
  end

  def create_questions_with_conditions(count)
    condition_question = create(:questionnaire_question, :with_response_options, question_type: "single_option", questionnaire:, position: 0)
    Array.new(count) do |index|
      question = create(:questionnaire_question, :with_response_options, questionnaire:, position: index + 1)
      create(:display_condition, question:, condition_question:, condition_type: :responded)
      question
    end
  end

  def respond_to(question)
    response = create(:response, question:, questionnaire:, user:)
    create(:response_choice, response:, response_option: question.response_options.first)
    create(:attachment, :with_image, attached_to: response)
    response
  end

  def visit_demographics
    get("/demographics?locale=en", headers: { "HOST" => organization.host })
  end

  before do
    # The questions are eager loaded with associations that only some question types read.
    Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::Forms::Question", association: :matrix_rows
    Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::Forms::Question", association: :response_options
    login_as user, scope: :user
  end

  it "eager loads the display conditions of the questions instead of querying them per question" do
    create_questions_with_conditions(1)
    few_queries = count_queries { visit_demographics }

    create_questions_with_conditions(3)
    many_queries = count_queries { visit_demographics }

    expect(response).to have_http_status(:ok)
    expect(display_conditions_queries(few_queries)).to all(include("IN ("))
    expect(display_conditions_queries(many_queries)).to all(include("IN ("))
    expect(display_conditions_queries(many_queries).size).to eq(display_conditions_queries(few_queries).size)
    expect(per_record_queries(display_conditions_queries(many_queries))).to be_empty
  end

  context "when the user has already responded" do
    let(:questions) { create_questions_with_conditions(3) }

    before do
      questions.each { |question| respond_to(question) }
    end

    it "does not query the display conditions for each saved response" do
      queries = count_queries { visit_demographics }

      expect(response).to have_http_status(:ok)
      expect(per_record_queries(display_conditions_queries(queries))).to be_empty
    end

    it "does not query the choices for each saved response" do
      queries = count_queries { visit_demographics }

      expect(response).to have_http_status(:ok)
      expect(response_choices_queries(queries)).to all(include("IN ("))
      expect(per_record_queries(response_choices_queries(queries))).to be_empty
    end

    it "does not query the attachments for each saved response" do
      queries = count_queries { visit_demographics }

      expect(response).to have_http_status(:ok)
      expect(response_attachments_queries(queries)).to all(include("IN ("))
      expect(per_record_queries(response_attachments_queries(queries))).to be_empty
    end
  end
end

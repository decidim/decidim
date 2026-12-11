# frozen_string_literal: true

require "spec_helper"

describe "Admin adds display condition to template's questionnaire question" do
  let!(:organization) { create(:organization) }
  let!(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:template) { create(:questionnaire_template, organization:) }
  let(:matrix_rows) { Array.new(2) { { "body" => Decidim::Faker::Localized.sentence } } }
  let(:response_options) { Array.new(2) { { "body" => Decidim::Faker::Localized.sentence } } }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  it "adds display condition to questionnaire question" do
    questionnaire = template.templatable
    question_one = create(:questionnaire_question, position: 0, mandatory: true, question_type: "matrix_single", rows: matrix_rows, options: response_options, questionnaire:)
    question_two = create(:questionnaire_question, :with_response_options, position: 1, questionnaire:)

    visit decidim_admin_templates.edit_questions_questionnaire_template_path(template.id)
    # expand question two
    find("[data-controls=panel-questionnaire_question_#{question_two.id}-question-card]").click
    # add display condition
    find(".add-display-condition").click
    within ".questionnaire-question-display-condition" do
      select translated(question_one.body), from: "Question"
      select "Equal", from: "Condition"
      expect(page).to have_select("Response option", with_options: question_one.response_options.map { |option| translated(option.body) })
    end
  end
end

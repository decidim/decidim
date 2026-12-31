# frozen_string_literal: true

require "spec_helper"

shared_examples_for "uses questionnaire templates" do |_questionnaire_for|
  describe "choose a template" do
    context "when there are no templates" do
      before do
        questionnaire.update!(
          created_at: 1.day.ago,
          updated_at: Time.zone.now
        )
      end

      it "does not show the template selection screen" do
        expect(page).to have_no_text("Select template")
      end
    end

    context "when there are templates" do
      let!(:templates) { create_list(:questionnaire_template, 6, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization) }
      let(:template) { templates.first }
      let(:question) { template.templatable.questions.first }

      context "when it is an existing questionnaire" do
        before do
          questionnaire.update!(
            created_at: 1.day.ago,
            updated_at: Time.zone.now
          )
        end

        it "does not show the template selection screen" do
          expect(page).to have_no_text("Select template")
        end
      end

      context "when it is a newly created questionnaire" do
        before do
          time = Time.zone.now
          questionnaire.update!(
            created_at: time,
            updated_at: time,
            title: {},
            description: {},
            tos: {}
          )
          visit current_path
        end

        it "shows the template choosing screen" do
          expect(page).to have_text("Select template")
        end

        it "loads the templates in the select" do
          choose("Select template")
          page.find_field(name: "select-template").click

          within "#template-list", visible: :hidden do
            expect(page).to have_css("option", visible: :hidden, count: 6)
          end
        end

        it "displays the preview when a template is selected" do
          choose("Select template")
          select(template.name["en"], from: "select-template")

          within ".questionnaire-template-preview" do
            expect(page).to have_i18n_content(template.name)
            expect(page).to have_i18n_content(question.body)
          end
        end
      end
    end
  end

  describe "apply a template" do
    let!(:templates) { create_list(:questionnaire_template, 6, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization) }
    let(:template) { templates.first }
    let(:question) { template.templatable.questions.first }
    let(:questionnaire_question) { questionnaire.questions.first }

    before do
      time = Time.zone.now
      questionnaire.update!(
        created_at: time,
        updated_at: time,
        title: {},
        description: {},
        tos: {}
      )
      visit current_path

      choose("Select template")
      select(template.name["en"].squish, from: "select-template")

      within ".questionnaire-template-preview" do
        expect(page).to have_text(template.templatable.title["en"])
      end

      click_on "Continue"
    end

    shared_examples "applies the template" do
      it "copies the template data to the questionnaire on submit" do
        click_on "Expand all"
        expect(page.find("#questions_questions_#{questionnaire_question.id}_body_en").value).to eq(question.body["en"])
      end
    end

    it_behaves_like "applies the template"

    context "when the template name has special characters" do
      let!(:templates) do
        [create(:questionnaire_template, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization,
                                                          name: { en: "Test: Use of special characters ?!-&" })] +
          create_list(:questionnaire_template, 2, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization)
      end

      it_behaves_like "applies the template"
    end

    context "when the template name has a trailing space" do
      let!(:templates) do
        [create(:questionnaire_template, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization,
                                                          name: { en: "Plantilla inscripció trobades " })] +
          create_list(:questionnaire_template, 2, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization)
      end

      it_behaves_like "applies the template"
    end
  end

  describe "skip the template" do
    let!(:templates) { create_list(:questionnaire_template, 6, :with_questions, skip_injection: true, organization: questionnaire.questionnaire_for.organization) }

    before do
      questionnaire.update!(
        created_at: 1.hour.ago,
        updated_at: 1.hour.ago,
        title: {},
        description: {},
        tos: {}
      )
      visit current_path
    end

    it "continues to the questionnaire without applying any template" do
      choose("Create new form")

      expect(page).to have_css("a[data-create-new-form-button]")
      click_on "Continue"

      expect(page).to have_text("Add question")
      expect(page).to have_no_text("Select template")
      expect(questionnaire.reload.updated_at).not_to eq(questionnaire.created_at)
    end
  end
end

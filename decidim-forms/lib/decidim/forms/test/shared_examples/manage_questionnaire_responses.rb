# frozen_string_literal: true

require "spec_helper"

shared_examples_for "manage questionnaire responses" do
  let(:first_type) { "short_response" }
  let!(:first) do
    create(:questionnaire_question, questionnaire:, position: 1, question_type: first_type)
  end
  let!(:second) do
    create(:questionnaire_question, questionnaire:, position: 2, question_type: "single_option")
  end
  let!(:third) do
    create(:questionnaire_question, questionnaire:, position: 3, question_type: "files")
  end
  let(:questions) do
    [first, second, third]
  end

  context "when there are responses" do
    let!(:submission1) { create(:submission, questionnaire:) }
    let!(:submission2) { create(:submission, questionnaire:) }
    let!(:submission3) { create(:submission, questionnaire:) }
    let!(:response1) { create(:response, questionnaire:, question: first, submission: submission1) }
    let!(:response2) { create(:response, body: "second response", questionnaire:, question: first, submission: submission2) }
    let!(:response3) { create(:response, questionnaire:, question: second, submission: submission3) }
    let!(:file_response) { create(:response, :with_attachments, questionnaire:, question: third, body: nil, submission: submission3) }

    it "shows the response admin link" do
      within "tr", text: decidim_sanitize_translated(survey.title) do
        find("button[data-controller='dropdown']").click
        click_on "Questions"
      end
      expect(page).to have_text("Responses")
    end

    context "and managing responses page" do
      before do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          click_on "Questions"
        end
        click_on "Responses"
      end

      it "shows the responses page" do
        expect(page).to have_text(response1.body)
        expect(page).to have_text(response1.question.body["en"])
        expect(page).to have_text(response2.body)
        expect(page).to have_text(response2.question.body["en"])
      end

      it "shows the percentage" do
        expect(page).to have_text("33%")
      end

      it "has a detail link" do
        within "tr", text: decidim_sanitize_translated(response1.body) do
          find("button[data-controller='dropdown']").click
          expect(page).to have_link("Show responses")
        end
      end

      it "has an export link" do
        expect(page).to have_link(response1.body)
        expect(page).to have_link(response2.body)
        within "tr", text: decidim_sanitize_translated(response1.body) do
          find("button[data-controller='dropdown']").click
          expect(page).to have_link("Export")
        end
      end

      context "when no short response exist" do
        let(:first_type) { "long_response" }

        it "shows session token" do
          expect(page).to have_no_text(response1.body)
          expect(page).to have_text(submission1.session_token)
          expect(page).to have_text(submission2.session_token)
          expect(page).to have_text(submission3.session_token)
          expect(page).to have_text("User identifier")
        end
      end

      context "when multiple response choice" do
        let(:first_type) { "multiple_option" }
        let!(:response1) { create(:response, questionnaire:, question: first, body: nil, submission: submission1) }
        let!(:response_option) { create(:response_option, question: first) }
        let!(:response_choice) { create(:response_choice, response: response1, response_option:) }

        it "shows the responses page with custom body" do
          within "tr", text: decidim_sanitize_translated(submission1.session_token) do
            find("button[data-controller='dropdown']").click
            new_window = window_opened_by { click_on "Show responses" }
            page.within_window(new_window) do
              within "#responses" do
                expect(page).to have_css("dt", text: translated(first.body))
                expect(page).to have_css("li", text: translated(response_option.body))
              end
            end
          end
        end
      end
    end

    context "and managing individual response page" do
      let!(:response11) { create(:response, questionnaire:, body: "", question: second, submission: submission1) }

      before do
        within "tr", text: decidim_sanitize_translated(survey.title) do
          find("button[data-controller='dropdown']").click
          click_on "Questions"
        end
        click_on "Responses"
      end

      it "shows all the questions and responses" do
        click_on response1.body, match: :first
        expect(page).to have_text(first.body["en"])
        expect(page).to have_text(second.body["en"])
        expect(page).to have_text(response1.body)
      end

      it "first response has a next link" do
        click_on response1.body, match: :first
        expect(page).to have_text("Response #1")
        expect(page).to have_link("Next ›")
        expect(page).to have_no_link("‹ Prev")

        click_on "Next ›"
        expect(page).to have_text("Response #2")
        expect(page).to have_text(submission2.session_token)
      end

      it "second response has prev/next links" do
        click_on response2.body, match: :first
        expect(page).to have_link("Next ›")
        expect(page).to have_link("‹ Prev")
      end

      it "third response has prev link" do
        click_on submission3.session_token, match: :first
        expect(page).to have_no_link("Next ›")
        expect(page).to have_link("‹ Prev")
      end

      it "third response has download link for the attachments" do
        click_on submission3.session_token, match: :first
        expect(page).to have_text(translated(file_response.attachments.first.title))
        expect(page).to have_text(translated(file_response.attachments.second.title))
      end

      context "when the file response does not have a title for the attachment" do
        let!(:file_response) { create(:response, questionnaire:, question: third, body: nil, submission: submission3) }

        before do
          create(:attachment, :with_image, attached_to: file_response, title: {}, description: {})
        end

        it "third response has download link for the attachments" do
          click_on submission3.session_token, match: :first
          expect(page).to have_text("Download attachment")
        end
      end
    end
  end
end

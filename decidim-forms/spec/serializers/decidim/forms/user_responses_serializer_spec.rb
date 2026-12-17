# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe UserResponsesSerializer do
      subject { described_class.new(submission) }

      let!(:questionable) { create(:dummy_resource) }
      let!(:questionnaire) { create(:questionnaire, questionnaire_for: questionable) }
      let!(:user) { create(:user, organization: questionable.organization) }
      let!(:submission) { create(:submission, questionnaire:, user:) }
      let!(:questions) { create_list(:questionnaire_question, 3, questionnaire:) }
      let!(:responses) { questions.map { |question| create(:response, questionnaire:, question:, user:, submission:) } }

      let!(:multichoice_question) { create(:questionnaire_question, questionnaire:, question_type: "multiple_option") }
      let!(:multichoice_response_options) { create_list(:response_option, 2, question: multichoice_question) }
      let!(:multichoice_response) { create(:response, questionnaire:, question: multichoice_question, user:, submission:, body: nil) }
      let!(:multichoice_response_choices) do
        multichoice_response_options.map do |response_option|
          create(:response_choice, response: multichoice_response, response_option:, body: response_option.body[I18n.locale.to_s])
        end
      end

      let!(:singlechoice_question) { create(:questionnaire_question, questionnaire:, question_type: "single_option") }
      let!(:singlechoice_response_options) { create_list(:response_option, 2, question: singlechoice_question) }
      let!(:singlechoice_response) { create(:response, questionnaire:, question: singlechoice_question, user:, submission:, body: nil) }
      let!(:singlechoice_response_choice) do
        response_option = singlechoice_response_options.first
        create(:response_choice, response: singlechoice_response, response_option:, body: response_option.body[I18n.locale.to_s], custom_body: "Free text")
      end

      let!(:matrixmultiple_question) { create(:questionnaire_question, questionnaire:, question_type: "matrix_multiple") }
      let!(:matrixmultiple_response_options) { create_list(:response_option, 3, question: matrixmultiple_question) }
      let!(:matrixmultiple_rows) { create_list(:question_matrix_row, 3, question: matrixmultiple_question) }
      let!(:matrixmultiple_response) { create(:response, questionnaire:, question: matrixmultiple_question, user:, submission:, body: nil) }
      let!(:matrixmultiple_response_choices) do
        matrixmultiple_rows.flat_map do |row|
          [matrixmultiple_response_options.first, matrixmultiple_response_options.last].map do |response_option|
            create(:response_choice, response: matrixmultiple_response, response_option:, matrix_row: row, body: response_option.body[I18n.locale.to_s])
          end
        end
      end

      let!(:files_question) { create(:questionnaire_question, questionnaire:, question_type: "files") }
      let!(:files_response) { create(:response, :with_attachments, questionnaire:, question: files_question, user:, submission:, body: nil) }

      let!(:title_question) { create(:questionnaire_question, :title_and_description, questionnaire:) }

      let(:all_questions) { [*questions, multichoice_question, singlechoice_question, matrixmultiple_question, files_question, title_question] }

      before { all_questions.reverse_each.with_index { |question, idx| question.update!(position: idx) } }

      def key_for(question)
        "#{question.position + 1}. #{translated(question.body, locale: I18n.locale)}"
      end

      describe "#serialize" do
        let(:serialized) { subject.serialize }
        let(:serialized_matrix_response) do
          matrixmultiple_rows.to_h do |row|
            [translated(row.body), [translated(matrixmultiple_response_options.first.body), nil, translated(matrixmultiple_response_options.last.body)]]
          end
        end

        it "includes the response for each question" do
          questions.each_with_index do |question, idx|
            expect(serialized).to include(key_for(question) => responses[idx].value)
          end

          expect(serialized).to include(
            key_for(multichoice_question) => multichoice_response_options.map { |option| translated(option.body) },
            key_for(singlechoice_question) => ["#{translated(singlechoice_response_options.first.body)} (Free text)"],
            key_for(matrixmultiple_question) => serialized_matrix_response,
            key_for(title_question) => ""
          )

          serialized_files = serialized[key_for(files_question)]
          expected_files = files_response.attachments.map do |attachment|
            Decidim::Core::Engine.routes.url_helpers.private_download_url(
              Decidim::PrivateDownload.for(attachment, attachment_name: :file).token,
              host: files_response.organization.host
            )
          end

          expect(serialized_files.size).to eq(files_response.attachments.size)
          expect(serialized_files).to match_array(expected_files)
          expect(serialized_files).to all(include("/private_downloads/"))
          expect(serialized_files).not_to include(a_string_including("/rails/active_storage/"))
        end

        it "orders the questions by position" do
          expect(serialized.keys.grep(/\A\d+\. /)).to eq(all_questions.reverse.map { |question| key_for(question) })
        end

        context "when a question has duplicated legacy responses" do
          let!(:latest) { create(:response, questionnaire:, question: questions.first, user:, submission:, value: "latest") }

          it "serializes the latest one" do
            expect(serialized[key_for(questions.first)]).to eq("latest")
          end
        end

        context "and includes the attributes" do
          it "the session token of the submission" do
            key = I18n.t(:id, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key]).to eq submission.session_token
          end

          it "the creation of the submission" do
            key = I18n.t(:created_at, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key]).to be_within(1.second).of submission.created_at
          end

          it "the IP hash of the user" do
            key = I18n.t(:ip_hash, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key]).to eq submission.ip_hash
          end

          it "the user status" do
            key = I18n.t(:user_status, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key]).to eq "Registered"
          end

          context "when user is not registered" do
            before { submission.update!(decidim_user_id: nil) }

            it "the user status is unregistered" do
              key = I18n.t(:user_status, scope: "decidim.forms.user_responses_serializer")
              expect(serialized[key]).to eq "Unregistered"
            end
          end
        end

        context "when conditional question is not responded by user" do
          let!(:conditional_question) { create(:questionnaire_question, :conditioned, questionnaire:, position: 4) }

          it "includes conditional question as empty" do
            expect(serialized).to include("5. #{translated(conditional_question.body, locale: I18n.locale)}" => "")
          end
        end

        context "when the participant left every question blank" do
          subject { described_class.new(create(:submission, questionnaire:)) }

          it "includes the empty shape of each question type" do
            expect(serialized).to include(
              key_for(questions.first) => "",
              key_for(multichoice_question) => [],
              key_for(singlechoice_question) => [],
              key_for(files_question) => [],
              key_for(matrixmultiple_question) => matrixmultiple_rows.to_h { |row| [translated(row.body), [nil, nil, nil]] },
              key_for(title_question) => ""
            )
          end
        end

        context "when a response has no stored value" do
          before { multichoice_response.update!(value: nil) }

          it "includes it as unanswered" do
            expect(serialized).to include(key_for(multichoice_question) => [])
          end
        end

        context "when a chosen option was deleted" do
          before { multichoice_response.update!(value: [{ "option" => 0, "label" => "Gone" }, { "option" => multichoice_response_options.last.id }]) }

          it "uses the label stored with the selection" do
            expect(serialized).to include(key_for(multichoice_question) => ["Gone", translated(multichoice_response_options.last.body)])
          end
        end

        context "when a chosen option of a matrix was deleted" do
          let(:row) { matrixmultiple_rows.first }

          before do
            matrixmultiple_response.update!(value: { row.id.to_s => [{ "option" => matrixmultiple_response_options.first.id }, { "option" => 0, "label" => "Gone" }] })
          end

          it "adds the label stored with the selection after the current options" do
            expect(serialized[key_for(matrixmultiple_question)]).to include(translated(row.body) => [translated(matrixmultiple_response_options.first.body), nil, nil, "Gone"])
          end
        end

        context "when the type of a question was changed after the response" do
          before do
            questions.first.update!(question_type: "single_option")
            singlechoice_question.update!(question_type: "short_response")
          end

          it "keeps the response" do
            expect(serialized).to include(
              key_for(questions.first) => responses.first.value,
              key_for(singlechoice_question) => ["#{translated(singlechoice_response_options.first.body)} (Free text)"]
            )
          end
        end

        context "when the question and its options are not translated" do
          before do
            multichoice_question.update!(body: { "ca" => "", "en" => "Colours" })
            multichoice_response_options.each { |response_option| response_option.update!(body: { "ca" => "", "en" => "Red" }) }
          end

          it "uses the default language of the organization" do
            expect(I18n.with_locale(:ca) { serialized }).to include("#{multichoice_question.position + 1}. Colours" => %w(Red Red))
          end
        end

        context "when time zone is UTC" do
          let(:time_zone) { "UTC" }
          let(:created_at) { Time.new(2000, 1, 2, 3, 4, 5, 0) }

          before do
            questionable.organization.update!(time_zone:)
            submission.update!(created_at:)
          end

          it "Time uses UTC time zone in exported data" do
            key = I18n.t(:created_at, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key].to_s).to include "UTC"
          end
        end

        context "when time zone is non-UTC" do
          let(:time_zone) { "Hawaii" }
          let(:created_at) { Time.new(2000, 1, 2, 3, 4, 5, 0) }

          before do
            questionable.organization.update!(time_zone:)
            submission.update!(created_at:)
          end

          it "Time uses UTC time zone in exported data" do
            key = I18n.t(:created_at, scope: "decidim.forms.user_responses_serializer")
            expect(serialized[key].to_s).to include "UTC"
          end
        end

        context "when the questionnaire body is very long" do
          let!(:questionnaire) { create(:questionnaire, questionnaire_for: questionable, description: questionnaire_description) }
          let(:questionnaire_description) do
            Decidim::Faker::Localized.wrapped("<p>", "</p>") do
              Decidim::Faker::Localized.localized { "a" * 1_000_000 }
            end
          end
          let!(:users) { create_list(:user, 100, organization: questionable.organization) }

          before do
            users.each do |user|
              questions.each do |question|
                create(:response, questionnaire:, question:, user:)
              end
            end
          end

          it "does not load the questionnaire description to memory for every submission" do
            # Only the serialization is measured.
            submissions = Decidim::Forms::QuestionnaireUserResponses.for(questionnaire).load

            initial_memory = memory_usage
            submissions.each { |submission| described_class.new(submission).serialize }
            expect(memory_usage - initial_memory).to be < 10_000
          end

          def memory_usage
            `ps -o rss #{Process.pid}`.lines.last.to_i
          end
        end
      end
    end
  end
end

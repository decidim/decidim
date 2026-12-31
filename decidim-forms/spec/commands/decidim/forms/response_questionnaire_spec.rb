# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe ResponseQuestionnaire do
      let(:command) { described_class.new(form, questionnaire) }
      let(:form) do
        QuestionnaireForm.from_params(
          form_params
        ).with_context(
          current_organization:,
          current_user:,
          session_token:,
          ip_hash:
        )
      end
      let(:form_params) do
        {
          "responses" => [
            {
              "body" => "This is my first response",
              "question_id" => question1.id
            },
            {
              "choices" => [
                { "response_option_id" => response_option_ids[0], "body" => "My", "matrix_row_id" => matrix_row_ids[0] },
                { "response_option_id" => response_option_ids[1], "body" => "second", "matrix_row_id" => matrix_row_ids[1] },
                { "response_option_id" => response_option_ids[2], "body" => "response", "matrix_row_id" => matrix_row_ids[2] }
              ],
              "question_id" => question2.id
            },
            {
              "choices" => [
                { "response_option_id" => sorting_options[0].id, "body" => "Third", "position" => 0 },
                { "response_option_id" => sorting_options[1].id, "body" => "response", "position" => 1 }
              ],
              "question_id" => question3.id
            }
          ],
          "tos_agreement" => "1"
        }
      end
      let(:matrix_row_ids) { matrix_rows.pluck(:id).map(&:to_s) }
      let(:matrix_rows) { create_list(:question_matrix_row, 3, question: question2) }
      let(:response_option_ids) { response_options.pluck(:id).map(&:to_s) }
      let(:response_options) { create_list(:response_option, 5, question: question2) }
      let(:sorting_options) { create_list(:response_option, 2, question: question3) }
      let(:question3) { create(:questionnaire_question, questionnaire:, question_type: "sorting") }
      let(:question2) { create(:questionnaire_question, questionnaire:, question_type: "matrix_single") }
      let(:question1) { create(:questionnaire_question, questionnaire:) }
      let(:questionnaire) { create(:questionnaire, questionnaire_for: participatory_process) }
      let(:participatory_process) { create(:participatory_process, organization: current_organization) }
      let(:request) do
        double(
          session: { session_id: },
          remote_ip:
        )
      end
      let(:ip_hash) { tokenize(remote_ip) }
      let(:remote_ip) { "1.1.1.1" }
      let(:session_token) { tokenize(current_user&.id || session_id) }
      let(:session_id) { "session-string" }
      let(:current_user) { create(:user, organization: current_organization) }
      let(:current_organization) { create(:organization) }

      it_behaves_like "fires an ActiveSupport::Notification event", "decidim.forms.response_questionnaire:after"

      def tokenize(id)
        "fake-hash-for-#{id}"
      end

      describe "when the form is invalid" do
        before do
          allow(form).to receive(:invalid?).and_return(true)
        end

        it "broadcasts invalid" do
          expect { command.call }.to broadcast(:invalid)
        end

        it "does not create questionnaire responses" do
          expect do
            command.call
          end.not_to change(Response, :count)
        end
      end

      describe "when the form is valid" do
        it "broadcasts ok" do
          expect { command.call }.to broadcast(:ok)
        end

        it "creates a questionnaire response for each question responded" do
          expect do
            command.call
          end.to change(Response, :count).by(3)
          expect(Response.all.map(&:questionnaire)).to eq([questionnaire, questionnaire, questionnaire])
        end

        it "creates responses with the correct information" do
          command.call

          expect(Response.first.body).to eq("This is my first response")
          expect(Response.second.choices.map { |a| [a.body, a.matrix_row.body] }).to eq([["My", matrix_rows.first.body], ["second", matrix_rows.second.body], ["response", matrix_rows.third.body]])
          expect(Response.third.choices.pluck(:body, :position)).to eq([["Third", 0], ["response", 1]])
        end

        it "stores the value of every response" do
          command.call
          expect(Response.first.value).to eq("This is my first response")
          expect(Response.second.value).to eq(
            matrix_rows[0].id.to_s => { "option" => response_options[0].id },
            matrix_rows[1].id.to_s => { "option" => response_options[1].id },
            matrix_rows[2].id.to_s => { "option" => response_options[2].id }
          )
          expect(Response.third.value).to eq([{ "option" => sorting_options[0].id }, { "option" => sorting_options[1].id }])
        end

        it "uses the array order of a sorting as rank, whatever the positions say" do
          form_params["responses"].last["choices"].reverse!
          command.call
          expect(Response.third.value).to eq([{ "option" => sorting_options[1].id }, { "option" => sorting_options[0].id }])
        end

        context "when a question is left blank" do
          let!(:blank_question) { create(:questionnaire_question, questionnaire:, question_type: "short_response") }

          before { form_params["responses"] << { "body" => "", "question_id" => blank_question.id } }

          it "does not save a response for it" do
            command.call
            expect(questionnaire.responses.where(question: blank_question)).not_to exist
            expect(questionnaire.responses.count).to eq(3)
          end
        end

        context "when the form includes a title and description" do
          let!(:title_question) { create(:questionnaire_question, :title_and_description, questionnaire:) }

          before { form_params["responses"] << { "body" => "title-and-description", "question_id" => title_question.id } }

          it "does not save a response for it" do
            command.call
            expect(questionnaire.responses.where(question: title_question)).not_to exist
          end
        end

        it "groups all responses under one submission" do
          command.call
          submission = questionnaire.submissions.sole
          expect(submission.user).to eq(current_user)
          expect(submission.session_token).to eq(session_token)
          expect(submission.ip_hash).to eq(ip_hash)
          expect(submission.responses.map(&:question)).to contain_exactly(question1, question2, question3)
        end

        context "when the submission was created by a concurrent request" do
          before { create(:submission, questionnaire:, user: current_user, session_token:) }

          it "reuses it instead of failing" do
            allow(questionnaire).to receive(:responded_by?).and_return(false)
            allow(questionnaire).to receive(:submission_for).and_return(nil)
            expect { command.call }.to broadcast(:ok)
            expect(questionnaire.submissions.count).to eq(1)
          end
        end

        context "when editing is allowed" do
          let(:command) { described_class.new(form, questionnaire, allow_editing_responses: true) }
          let!(:submission) { create(:submission, questionnaire:, user: current_user, session_token: "legacy-token") }
          let!(:existing_response) { create(:response, questionnaire:, question: question1, user: current_user, submission:, body: "old") }

          it "updates the same submission in place" do
            expect { command.call }.not_to change(Submission, :count)
            expect(existing_response.reload.body).to eq("This is my first response")
            expect(submission.reload.updated_at).to be > submission.created_at
            expect(submission.ip_hash).to eq(ip_hash)
          end

          it "keeps the session token of the submission on its responses" do
            command.call
            expect(submission.responses.pluck(:session_token).uniq).to eq(["legacy-token"])
          end

          it "publishes the submission and its session token with the after event" do
            payloads = []
            subscriber = ActiveSupport::Notifications.subscribe("decidim.forms.response_questionnaire:after") { |_name, payload| payloads << payload }
            command.call
            expect(payloads.sole[:extra]).to include(session_token: "legacy-token", submission_id: submission.id)
          ensure
            ActiveSupport::Notifications.unsubscribe(subscriber)
          end

          it "removes the stored response of a question left blank" do
            form_params["responses"].first["body"] = ""
            command.call
            expect(Response.where(id: existing_response.id)).not_to exist
            expect(submission.reload.responses.map(&:question)).to contain_exactly(question2, question3)
          end

          it "removes responses to questions that are no longer displayed" do
            hidden_question = create(:questionnaire_question, questionnaire:)
            create(:display_condition, question: hidden_question, condition_question: question1, condition_type: :not_responded)
            hidden_response = create(:response, questionnaire:, question: hidden_question, user: current_user, submission:)
            form_params["responses"] << { "body" => "Hidden response", "question_id" => hidden_question.id }
            command.call
            expect(Response.where(id: hidden_response.id)).not_to exist
          end

          it "updates the latest duplicate of a re-answered question and removes the older one" do
            latest = create(:response, questionnaire:, question: question1, user: current_user, submission:, body: "latest")
            command.call
            expect(submission.responses.where(question: question1)).to contain_exactly(latest)
            expect(latest.reload.body).to eq("This is my first response")
          end

          it "replaces the stored choices of a re-answered question" do
            existing = create(:response, questionnaire:, question: question2, user: current_user, submission:, body: nil)
            create(:response_choice, response: existing, response_option: response_options[4], matrix_row: matrix_rows[0])
            command.call
            expect(existing.reload.choices.pluck(:decidim_response_option_id)).to match_array(response_options.first(3).map(&:id))
          end

          it "removes the attachments of a re-answered question that no longer accepts files" do
            create(:attachment, :with_pdf, attached_to: existing_response)
            command.call
            expect(existing_response.reload.attachments).to be_empty
          end

          it "keeps the responses of other participants" do
            other = create(:response, questionnaire:, question: question1)
            command.call
            expect(Response.where(id: other.id)).to exist
          end
        end

        # This is to ensure that always exists a uniq identifier per-user
        context "and user is registered" do
          let(:ip_hash) { nil }

          it "broadcasts ok" do
            expect { command.call }.to broadcast(:ok)
          end

          it "have responses with session_token information" do
            command.call

            expect(Response.first.session_token).to eq(tokenize(current_user.id))
            expect(Response.first.ip_hash).to be_nil
            expect(Response.second.session_token).to eq(tokenize(current_user.id))
            expect(Response.second.ip_hash).to be_nil
            expect(Response.third.session_token).to eq(tokenize(current_user.id))
            expect(Response.third.ip_hash).to be_nil
          end
        end

        context "with attachments" do
          let(:question1) { create(:questionnaire_question, questionnaire:, question_type: :files) }
          let(:uploaded_files) do
            [
              {
                title: "Picture of the city",
                file: upload_test_file(Decidim::Dev.test_file("city.jpeg", "image/jpeg"))
              },
              {
                title: "Example document",
                file: upload_test_file(Decidim::Dev.test_file("Exampledocument.pdf", "application/pdf"))
              }
            ]
          end
          let(:form_params) do
            {
              "responses" => [
                {
                  "add_attachments" => uploaded_files,
                  "question_id" => question1.id
                }
              ],
              "tos_agreement" => "1"
            }
          end

          context "when attachments are allowed" do
            it "creates multiple attachments for the proposal" do
              expect { command.call }.to change(Decidim::Attachment, :count).by(2)
              last_attachment = Decidim::Attachment.last
              expect(last_attachment.attached_to).to be_a(Decidim::Forms::Response)
              expect(Response.last.value).to eq(Response.last.attachments.ids)
              expect(Response.last.value.size).to eq(2)
            end
          end

          context "when no file is attached" do
            let(:form_params) { { "responses" => [{ "question_id" => question1.id }], "tos_agreement" => "1" } }

            it "does not save a response" do
              expect { command.call }.to broadcast(:ok)
              expect(questionnaire.responses).not_to exist
            end
          end

          context "when attachments are allowed and file is invalid" do
            let(:uploaded_files) do
              [
                {
                  title: "Picture of the city",
                  file: upload_test_file(Decidim::Dev.asset("city.jpeg"), content_type: "image/jpeg")
                },
                {
                  title: "Text document",
                  file: upload_test_file(Decidim::Dev.asset("invalid_extension.log"), content_type: "text/plain")
                }
              ]
            end

            it "does not create attachments for the proposal" do
              expect { command.call }.not_to change(Decidim::Attachment, :count)
            end

            it "does not create a submission" do
              expect { command.call }.not_to change(Decidim::Forms::Submission, :count)
            end

            it "broadcasts invalid" do
              expect { command.call }.to broadcast(:invalid)
            end
          end

          context "when the user has responded the survey" do
            let!(:response) { create(:response, questionnaire:, question: question1, user: current_user) }

            it "does not create questionnaire responses" do
              expect { command.call }.not_to change(Response, :count)
            end

            it "broadcasts invalid" do
              expect { command.call }.to broadcast(:invalid)
            end
          end

          context "when editing is allowed and an existing attachment is kept" do
            let(:command) { described_class.new(form, questionnaire, allow_editing_responses: true) }
            let(:submission) { create(:submission, questionnaire:, user: current_user) }
            let!(:existing_response) { create(:response, :with_attachments, questionnaire:, question: question1, user: current_user, submission:) }
            let(:existing_attachment) { existing_response.attachments.first }
            let(:form_params) do
              {
                "responses" => [
                  {
                    "attachments" => [existing_attachment.id],
                    "question_id" => question1.id
                  }
                ],
                "tos_agreement" => "1"
              }
            end

            it "keeps the attachment on the same response" do
              expect { command.call }.to broadcast(:ok)
              expect(existing_response.reload.attachments).to eq([existing_attachment])
              expect(existing_response.reload.value).to eq([existing_attachment.id])
            end
          end

          context "when editing is allowed and a new attachment is invalid" do
            let(:command) { described_class.new(form, questionnaire, allow_editing_responses: true) }
            let(:submission) { create(:submission, questionnaire:, user: current_user) }
            let!(:existing_response) { create(:response, :with_attachments, questionnaire:, question: question1, user: current_user, submission:) }
            let(:uploaded_files) { [{ title: "Text document", file: upload_test_file(Decidim::Dev.asset("invalid_extension.log"), content_type: "text/plain") }] }

            it "keeps the stored response, its attachments and the submission" do
              updated_at = existing_response.reload.updated_at
              expect { command.call }.to broadcast(:invalid)
              expect(existing_response.reload.updated_at).to eq(updated_at)
              expect(existing_response.attachments.count).to eq(2)
              expect(submission.reload.responses).to contain_exactly(existing_response)
            end
          end

          context "when editing is allowed and an attachment is kept by id and another one added" do
            let(:command) { described_class.new(form, questionnaire, allow_editing_responses: true) }
            let(:submission) { create(:submission, questionnaire:, user: current_user) }
            let!(:existing_response) { create(:response, :with_attachments, questionnaire:, question: question1, user: current_user, submission:) }
            let(:existing_attachment) { existing_response.attachments.first }
            let(:form_params) do
              { "responses" => [{ "add_attachments" => [{ id: existing_attachment.id }, uploaded_files.first], "question_id" => question1.id }], "tos_agreement" => "1" }
            end

            it "stores the kept and the new attachment ids in order" do
              expect { command.call }.to broadcast(:ok)
              expect(existing_response.reload.value).to eq([existing_attachment.id, Decidim::Attachment.last.id])
            end
          end

          context "when editing is allowed and every attachment is removed" do
            let(:command) { described_class.new(form, questionnaire, allow_editing_responses: true) }
            let(:submission) { create(:submission, questionnaire:, user: current_user) }
            let!(:existing_response) { create(:response, :with_attachments, questionnaire:, question: question1, user: current_user, submission:) }
            let(:form_params) { { "responses" => [{ "question_id" => question1.id }], "tos_agreement" => "1" } }

            before { existing_response.update!(value: existing_response.attachments.ids) }

            it "removes the response together with its attachments" do
              attachment_ids = existing_response.attachments.ids
              expect { command.call }.to broadcast(:ok)
              expect(Response.where(id: existing_response.id)).not_to exist
              expect(Decidim::Attachment.where(id: attachment_ids)).not_to exist
            end
          end
        end

        context "when display_conditions are not mandatory on the same question but are fulfilled" do
          let(:questionnaire_conditioned) { create(:questionnaire, questionnaire_for: participatory_process) }
          let!(:option1) { create(:response_option, question: condition_question) }
          let!(:option2) { create(:response_option, question: condition_question) }
          let!(:option3) { create(:response_option, question: condition_question) }
          let!(:condition_question) do
            create(
              :questionnaire_question,
              questionnaire: questionnaire_conditioned,
              mandatory: false,
              question_type: "single_option"
            )
          end
          let!(:question) { create(:questionnaire_question, questionnaire: questionnaire_conditioned, question_type: "short_response") }
          let!(:display_condition) { create(:display_condition, question:, condition_question:, condition_type: :equal, response_option: option1, mandatory: false) }
          let!(:display_condition2) { create(:display_condition, question:, condition_question:, condition_type: :equal, response_option: option3, mandatory: false) }
          let(:form_params) do
            {
              "responses" => [
                {
                  "choices" => [
                    { "body" => option1.body, "response_option_id" => option1.id }
                  ],
                  "question_id" => condition_question.id
                },
                {
                  "body" => "response_test",
                  "question_id" => question.id
                }
              ],
              "tos_agreement" => "1"
            }
          end
          let(:command) { described_class.new(form, questionnaire_conditioned) }

          it "broadcasts ok" do
            expect { command.call }.to broadcast(:ok)
          end

          it "creates a questionnaire response for each question responded" do
            expect do
              command.call
            end.to change(Response, :count).by(2)
            expect(Response.all.map(&:questionnaire)).to eq([questionnaire_conditioned, questionnaire_conditioned])
          end

          it "creates responses with the correct information" do
            command.call

            expect(Response.first.choices.first.response_option).to eq(option1)
            expect(Response.second.body).to eq("response_test")
          end
        end

        context "when questionnaire component is a survey" do
          let(:manifest_name) { "surveys" }
          let(:manifest) { Decidim.find_component_manifest(manifest_name) }

          let!(:component) do
            create(:component,
                   manifest:,
                   participatory_space: participatory_process,
                   published_at: nil)
          end
          let!(:survey) { create(:survey, component:, questionnaire:) }

          let(:responses) do
            survey.questionnaire.questions.map do |question|
              create(:response, questionnaire: survey.questionnaire, question:, user: current_user)
            end
          end

          let(:event_arguments) do
            {
              resource: questionnaire,
              extra: {
                session_token:,
                questionnaire:,
                event_author: current_user
              }
            }
          end
          let(:mailer) { double :mailer }

          it_behaves_like "fires an ActiveSupport::Notification event", "decidim.forms.response_questionnaire:after"
        end
      end

      describe "when the user is unregistered" do
        let(:current_user) { nil }

        context "and session exists" do
          it "broadcasts ok" do
            expect { command.call }.to broadcast(:ok)
          end

          it "have responses session/ip information" do
            command.call

            expect(Response.first.session_token).to eq(tokenize(session_id))
            expect(Response.first.ip_hash).to eq(ip_hash)
            expect(Response.second.session_token).to eq(tokenize(session_id))
            expect(Response.second.ip_hash).to eq(ip_hash)
            expect(Response.third.session_token).to eq(tokenize(session_id))
            expect(Response.third.ip_hash).to eq(ip_hash)
          end
        end

        context "and visitor has responded the survey" do
          let!(:response) { create(:response, questionnaire:, question: question1, session_token: tokenize(session_id)) }

          it "does not create questionnaire responses" do
            expect { command.call }.not_to change(Response, :count)
          end

          it "broadcasts invalid" do
            expect { command.call }.to broadcast(:invalid)
          end
        end

        context "and session is missing" do
          let(:session_token) { nil }

          it "broadcasts invalid" do
            expect { command.call }.to broadcast(:invalid)
          end

          it "does not create questionnaire responses" do
            expect do
              command.call
            end.not_to change(Response, :count)
          end
        end
      end
    end
  end
end

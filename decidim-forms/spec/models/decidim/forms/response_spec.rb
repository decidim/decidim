# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe Response do
      subject { response }

      let(:organization) { create(:organization) }
      let(:user) { create(:user, organization:) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:questionnaire) { create(:questionnaire, questionnaire_for: participatory_process) }
      let(:question) { create(:questionnaire_question, questionnaire:) }
      let(:response) { create(:response, questionnaire:, question:, user:) }

      it { is_expected.to be_valid }

      it "has an association of questionnaire" do
        expect(subject.questionnaire).to eq(questionnaire)
      end

      it "has an association of question" do
        expect(subject.question).to eq(question)
      end

      it "has an association of user" do
        expect(subject.user).to eq(user)
      end

      describe "counter cache" do
        it "increments the questionnaire responses_count when a response is created" do
          expect do
            create(:response, questionnaire:, question:, user:)
          end.to change { questionnaire.reload.responses_count }.by(1)
        end

        it "decrements the questionnaire responses_count when a response is destroyed" do
          response

          expect do
            response.destroy!
          end.to change { questionnaire.reload.responses_count }.by(-1)
        end

        it "updates both questionnaires responses_count when a response is reassigned to another questionnaire" do
          other_questionnaire = create(:questionnaire, questionnaire_for: participatory_process)
          other_question = create(:questionnaire_question, questionnaire: other_questionnaire)

          response.update!(questionnaire: other_questionnaire, question: other_question)

          expect(questionnaire.reload.responses_count).to eq(0)
          expect(other_questionnaire.reload.responses_count).to eq(1)
        end

        context "with concurrent creations" do
          it_behaves_like "a concurrency safe counter cache" do
            let(:counter_parent) { questionnaire }
            let(:counter_column) { :responses_count }
            let(:counter_children) do
              item = question
              users = create_list(:user, 5, organization:)

              users.map do |respondent|
                ->(parent) { create(:response, questionnaire: parent, question: item, user: respondent) }
              end
            end
          end
        end
      end

      context "when the user does not belong to the same organization" do
        it "is not valid" do
          subject.user = create(:user)
          expect(subject).not_to be_valid
        end
      end

      context "when question does not belong to the questionnaire" do
        it "is not valid" do
          subject.question = create(:questionnaire_question)
          expect(subject).not_to be_valid
        end
      end

      describe "#text_value" do
        let(:response) { create(:response, questionnaire:, question: create(:questionnaire_question, questionnaire:, question_type:), body: "legacy", value:) }

        context "with a text question" do
          let(:question_type) { "long_response" }
          let(:value) { "hello" }

          it { expect(response.text_value).to eq("hello") }
        end

        context "with a value that is not a text" do
          let(:question_type) { "long_response" }
          let(:value) { [{ "option" => 1 }] }

          it { expect(response.text_value).to be_nil }
        end

        context "with a choice question" do
          let(:question_type) { "single_option" }
          let(:value) { { "option" => 1 } }

          it { expect(response.text_value).to be_nil }
        end

        context "with a text stored before the question became a choice" do
          let(:question_type) { "single_option" }
          let(:value) { "hello" }

          it { expect(response.text_value).to eq("hello") }
        end
      end

      describe "#selections" do
        let(:response) { create(:response, questionnaire:, question: create(:questionnaire_question, questionnaire:, question_type:), body: nil, value:) }

        context "with a single option" do
          let(:question_type) { "single_option" }
          let(:value) { { "option" => 1, "text" => "mine" } }

          it { expect(response.selections).to eq([{ "option" => 1, "text" => "mine" }]) }
        end

        context "with a sorting" do
          let(:question_type) { "sorting" }
          let(:value) { [{ "option" => 3 }, { "option" => 1 }, { "option" => 2 }] }

          it { expect(response.selections).to eq([{ "option" => 3 }, { "option" => 1 }, { "option" => 2 }]) }
        end

        context "with a matrix single" do
          let(:question_type) { "matrix_single" }
          let(:value) { { "101" => { "option" => 1 } } }

          it { expect(response.selections).to eq([{ "option" => 1, "row" => 101 }]) }
        end

        context "with a matrix multiple" do
          let(:question_type) { "matrix_multiple" }
          let(:value) { { "101" => [{ "option" => 1 }], "102" => [{ "option" => 2 }, { "option" => 3, "text" => "mine" }] } }

          it "flattens the rows keeping the row id" do
            expect(response.selections).to eq([{ "option" => 1, "row" => 101 }, { "option" => 2, "row" => 102 }, { "option" => 3, "text" => "mine", "row" => 102 }])
          end
        end

        context "with a matrix whose rows were reordered" do
          let(:question_type) { "matrix_multiple" }
          let(:question) { create(:questionnaire_question, questionnaire:, question_type:) }
          let(:response) { create(:response, questionnaire:, question:, body: nil, value:) }
          let!(:first_row) { create(:question_matrix_row, question:, position: 1) }
          let!(:second_row) { create(:question_matrix_row, question:, position: 0) }
          let(:unknown_row_id) { second_row.id + 1 }
          let(:value) { { first_row.id.to_s => [{ "option" => 1 }], second_row.id.to_s => [{ "option" => 2 }], unknown_row_id.to_s => [{ "option" => 3 }] } }

          it "follows the row order of the question, unknown rows last" do
            expect(response.selections.map { |selection| selection["row"] }).to eq([second_row.id, first_row.id, unknown_row_id])
          end
        end

        context "without a value" do
          let(:question_type) { "multiple_option" }
          let(:value) { nil }

          it { expect(response.selections).to eq([]) }
        end

        context "with a text question" do
          let(:question_type) { "short_response" }
          let(:value) { "hello" }

          it { expect(response.selections).to eq([]) }
        end

        context "with an option stored before the question became a text" do
          let(:question_type) { "short_response" }
          let(:value) { { "option" => 1 } }

          it { expect(response.selections).to eq([{ "option" => 1 }]) }
        end

        context "with several options stored before the question became a matrix" do
          let(:question_type) { "matrix_multiple" }
          let(:value) { [{ "option" => 1 }, { "option" => 2 }] }

          it { expect(response.selections).to eq([{ "option" => 1 }, { "option" => 2 }]) }
        end

        context "with a matrix stored before the question became a choice" do
          let(:question_type) { "single_option" }
          let(:value) { { "101" => { "option" => 1 } } }

          it { expect(response.selections).to eq([{ "option" => 1, "row" => 101 }]) }
        end

        context "with a deleted option that only has a label" do
          let(:question_type) { "single_option" }
          let(:value) { { "label" => "Gone" } }

          it { expect(response.selections).to eq([{ "label" => "Gone" }]) }
        end

        context "with files" do
          let(:question_type) { "files" }
          let(:value) { [1, 2] }

          it { expect(response.selections).to eq([]) }
        end
      end

      describe "#selection_label" do
        let(:question) { create(:questionnaire_question, :with_response_options, questionnaire:, question_type: "single_option") }
        let(:option) { question.response_options.first }

        it "returns the current label of the option" do
          expect(response.selection_label({ "option" => option.id, "label" => "Old" })).to eq(option.body["en"])
        end

        it "returns the label in the default language of the organization when it is not translated" do
          option.update!(body: { "ca" => "", "en" => "Yes" })

          expect(I18n.with_locale(:ca) { response.selection_label({ "option" => option.id }) }).to eq("Yes")
        end

        it "falls back to the label stored with a deleted option" do
          expect(response.selection_label({ "option" => option.id + 1000, "label" => "Gone" })).to eq("Gone")
        end

        it "translates a label stored as translations" do
          expect(response.selection_label({ "option" => option.id + 1000, "label" => { "en" => "Gone", "ca" => "Fora" } })).to eq("Gone")
        end

        it "is empty without an option or a label" do
          expect(response.selection_label({ "option" => option.id + 1000 })).to eq("")
        end
      end

      describe "#matrix_row_label" do
        let(:question) { create(:questionnaire_question, questionnaire:, question_type: "matrix_single") }
        let(:row) { create(:question_matrix_row, question:) }

        it "returns the current label of the row" do
          expect(response.matrix_row_label({ "option" => 1, "row" => row.id })).to eq(row.body["en"])
        end

        it "is empty when the row is deleted" do
          expect(response.matrix_row_label({ "option" => 1, "row" => row.id + 1000 })).to eq("")
        end
      end

      describe ".user_collection" do
        let(:other_user) { create(:user, organization:) }
        let!(:answered) { create(:response, questionnaire:, question:, user: other_user, submission: create(:submission, questionnaire:, user:)) }

        before do
          create(:response, questionnaire:, question:)
          create(:response, questionnaire:, question: create(:questionnaire_question, :title_and_description, questionnaire:), user:, value: "title")
          create(:response, questionnaire:, question: create(:questionnaire_question, questionnaire:), user:, value: nil)
        end

        it "returns the answered responses of the user's submissions" do
          expect(described_class.user_collection(user)).to contain_exactly(answered)
        end

        it "loads the questions with their options and the files" do
          create(:attachment, :with_image, attached_to: answered)
          response = described_class.user_collection(user).first

          expect(response.question.association(:response_options)).to be_loaded
          expect(response.attachments.map { |attachment| attachment.association(:file_attachment) }).to all(be_loaded)
        end
      end

      describe ".newsletter_participant_ids" do
        let(:component) { create(:surveys_component, participatory_space: participatory_process) }
        let(:other_user) { create(:user, organization:) }

        before do
          create(:survey, component:, questionnaire:)
          create(:submission, questionnaire:, user:)
          create(:submission, questionnaire:, user: other_user)
          create(:submission, questionnaire:, user: other_user, session_token: "legacy")
          create(:submission, questionnaire:, user: nil)
        end

        it "returns each user with a submission once" do
          expect(described_class.newsletter_participant_ids(component)).to contain_exactly(user.id, other_user.id)
        end
      end

      describe "#private_download_required?" do
        it "returns true" do
          expect(response.private_download_required?).to be(true)
        end
      end

      describe "#private_download_authorized?" do
        let(:other_user) { create(:user, organization:) }
        let(:admin) { create(:user, :admin, organization:) }
        let(:other_organization) { create(:organization) }
        let(:other_organization_admin) { create(:user, :admin, organization: other_organization) }

        it "returns false when the requested attachment is not the file" do
          expect(response.private_download_authorized?(user, "attachments")).to be(false)
        end

        it "returns false without a user" do
          expect(response.private_download_authorized?(nil, "file")).to be(false)
        end

        it "returns true for the response owner" do
          expect(response.private_download_authorized?(user, "file")).to be(true)
        end

        it "returns false for another user" do
          expect(response.private_download_authorized?(other_user, "file")).to be(false)
        end

        it "returns true for an organization admin" do
          expect(response.private_download_authorized?(admin, "file")).to be(true)
        end

        it "returns false for an admin from another organization" do
          expect(response.private_download_authorized?(other_organization_admin, "file")).to be(false)
        end

        context "when the questionnaire belongs to a participatory space" do
          let(:component) { create(:component, manifest_name: "surveys", participatory_space: participatory_process) }
          let(:survey) { create(:survey, component:) }
          let(:questionnaire) { create(:questionnaire, questionnaire_for: survey) }
          let(:space_admin) { create(:process_admin, participatory_process:) }
          let(:collaborator) { create(:process_collaborator, participatory_process:) }
          let(:evaluator) { create(:process_evaluator, participatory_process:) }
          let(:moderator) { create(:process_moderator, participatory_process:) }

          it "returns true for an admin of the participatory space" do
            expect(response.private_download_authorized?(space_admin, "file")).to be(true)
          end

          it "returns true for a collaborator of the participatory space" do
            expect(response.private_download_authorized?(collaborator, "file")).to be(true)
          end

          it "returns true for an evaluator of the participatory space" do
            expect(response.private_download_authorized?(evaluator, "file")).to be(true)
          end

          it "returns false for a moderator of the participatory space" do
            expect(response.private_download_authorized?(moderator, "file")).to be(false)
          end

          it "returns false for a regular participant" do
            expect(response.private_download_authorized?(other_user, "file")).to be(false)
          end
        end
      end

      describe "attachments" do
        let(:response) { create(:response, :with_attachments, questionnaire:, question:, user:) }
        let(:attachment) { response.attachments.first }

        it "requires private downloads" do
          expect(attachment.private_download_required?).to be(true)
        end

        it "returns a private download URL" do
          expect(attachment.url).to include("/private_downloads/")
          expect(attachment.url).not_to include("/rails/active_storage/")
        end

        it "authorizes the owner through the attachment" do
          expect(attachment.private_download_authorized?(user, "file")).to be(true)
        end

        it "does not authorize other users through the attachment" do
          expect(attachment.private_download_authorized?(create(:user, organization:), "file")).to be(false)
        end

        describe "rendering through the blob renderer" do
          let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }
          let(:rendered) { Decidim::ContentRenderers::BlobRenderer.new(content).render(organization:) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(rendered).to include("/private_downloads/")
            expect(rendered).not_to include("/rails/active_storage/")
          end
        end
      end
    end
  end
end

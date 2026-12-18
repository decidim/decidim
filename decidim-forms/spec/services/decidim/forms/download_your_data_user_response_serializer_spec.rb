# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe DownloadYourDataUserResponsesSerializer do
      subject { described_class.new(response.reload) }

      let(:questionnaire) { create(:questionnaire) }
      let(:user) { create(:user, organization: questionnaire.questionnaire_for.organization) }
      let(:question) { create(:questionnaire_question, questionnaire:) }
      let(:response) { create(:response, questionnaire:, question:, user:) }

      describe "#serialize" do
        let(:serialized) { subject.serialize }

        it "includes the response id" do
          expect(serialized).to include(id: response.id)
        end

        it "includes the questionnaire information" do
          expect(serialized[:questionnaire]).to eq(
            id: questionnaire.id,
            title: translated(questionnaire.title),
            description: translated(questionnaire.description),
            tos: translated(questionnaire.tos)
          )
        end

        it "includes the question info" do
          expect(serialized[:question]).to eq(id: question.id, body: translated(question.body), description: translated(question.description))
        end

        it "uses the default language of the organization for the texts that are not translated" do
          question.update!(body: { "ca" => "", "en" => "Your name" })

          expect(I18n.with_locale(:ca) { serialized }[:question]).to include(body: "Your name")
        end

        it "includes the text response" do
          expect(serialized).to include(response: response.value)
        end

        context "when question is files" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: :files) }
          let(:response) { create(:response, :with_attachments, questionnaire:, question:, user:) }

          it "includes the attachment urls" do
            expected_urls = response.attachments.map do |attachment|
              Decidim::Core::Engine.routes.url_helpers.private_download_url(
                Decidim::PrivateDownload.for(attachment, attachment_name: :file).token,
                host: response.organization.host
              )
            end

            expect(serialized[:response].size).to eq(response.attachments.size)
            expect(serialized[:response]).to match_array(expected_urls)
            expect(serialized[:response]).to all(include("/private_downloads/"))
            expect(serialized[:response]).not_to include(a_string_including("/rails/active_storage/"))
          end
        end

        context "when question is multiple choice" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "multiple_option") }
          let(:response_options) { create_list(:response_option, 2, question:) }

          before { response_options.each { |response_option| create(:response_choice, response:, response_option:) } }

          it "includes the current labels of the chosen options" do
            expect(serialized).to include(response: response_options.map { |response_option| translated(response_option.body) })
          end
        end

        context "when question is single choice" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "single_option") }
          let(:response_options) { create_list(:response_option, 2, question:) }

          before { create(:response_choice, response:, response_option: response_options.first) }

          it "includes the current label of the chosen option" do
            expect(serialized).to include(response: [translated(response_options.first.body)])
          end
        end

        context "when a chosen option was deleted" do
          let(:question) { create(:questionnaire_question, questionnaire:, question_type: "multiple_option") }
          let(:response) { create(:response, questionnaire:, question:, user:, value: [{ "option" => 0, "label" => "Deleted option" }]) }

          it "includes the label stored with the response" do
            expect(serialized).to include(response: ["Deleted option"])
          end
        end
      end
    end
  end
end

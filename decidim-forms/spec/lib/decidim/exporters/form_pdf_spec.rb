# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Exporters::FormPDF do
    subject { described_class.new(participants, Decidim::Forms::UserResponsesSerializer) }

    describe "#export" do
      context "with several participants and all the question types" do
        let(:questionnaire) { create(:questionnaire, :with_all_questions) }
        let(:participants) { create_list(:submission, 4, questionnaire:) }

        before do
          participants.first(3).each do |submission|
            questionnaire.questions.each do |question|
              response = create(:response, questionnaire:, question:, submission:, user: submission.user)
              create(:response_choice, response:, response_option: question.response_options.first) if question.multiple_choice?
            end
          end
        end

        it "exports the collection to a pdf" do
          export_data = subject.export
          expect(export_data.read).to match("%PDF-1.5")
        end
      end

      context "with the answers of a participant" do
        let(:questionnaire) { create(:questionnaire) }
        let(:submission) { create(:submission, questionnaire:) }
        let(:participants) { Decidim::Forms::QuestionnaireUserResponses.for(questionnaire) }
        let(:options) { [{ "body" => { "en" => "Red" } }, { "body" => { "en" => "Other" }, "free_text" => true }] }
        let(:rows) { [{ "body" => { "en" => "Circle" } }] }
        let(:report) { create(:attachment, :with_pdf, title: { en: "Annual report" }, attached_to: create_response(create_question("files", "Report"), nil)) }

        before do
          create_response(create_question("short_response", "Name"), "Ada")
          create_question("short_response", "Nickname")
          colour = create_question("single_option", "Colour", options:)
          create_response(colour, { "option" => colour.response_options.last.id, "text" => "Teal" })
          shapes = create_question("matrix_multiple", "Shapes", options:, rows:)
          create_response(shapes, shapes.matrix_rows.first.id => [{ "option" => shapes.response_options.first.id }, { "option" => 0, "label" => { "en" => "Deleted" } }])
          report
        end

        def create_question(question_type, title, **)
          create(:questionnaire_question, questionnaire:, question_type:, body: { en: title }, position: questionnaire.questions.count, **)
        end

        def create_response(question, value)
          create(:response, questionnaire:, question:, submission:, user: submission.user, value:)
        end

        def texts_of(pdf)
          texts = []
          processor = Class.new(HexaPDF::Content::Processor) do
            define_method(:show_text) { |data| texts << decode_text(data) }
            alias_method :show_text_with_positioning, :show_text
          end
          HexaPDF::Document.new(io: StringIO.new(pdf)).pages.each { |page| page.process_contents(processor.new) }
          texts.without("•")
        end

        it "shows every question followed by its answer" do
          texts = texts_of(subject.export.read)
          file_info = " (pdf #{ActiveSupport::NumberHelper.number_to_human_size(report.file_size)})"

          expect(texts.drop_while { |text| text != "Name" }).to eq(
            ["Name", "Ada", "Nickname", "-", "Colour", "Other (Teal)", "Shapes", "Circle: Red", "Circle: Deleted", "Report", "Annual report", file_info]
          )
        end

        it "uses the default language of the organization for a title that is not translated" do
          questionnaire.update!(title: { "ca" => "", "en" => "Survey title" })

          expect(I18n.with_locale(:ca) { texts_of(subject.export.read) }).to include("Survey title")
        end
      end

      context "when a response has attachments" do
        let(:questionnaire) { create(:questionnaire) }
        let(:organization) { questionnaire.questionnaire_for.organization }
        let(:files_question) { create(:questionnaire_question, questionnaire:, question_type: :files) }
        let(:response) { create(:response, :with_attachments, questionnaire:, question: files_question, body: nil) }
        let(:participants) { [response.submission] }

        it "includes absolute private download links" do
          subject.export

          links = subject.send(:document).pages.flat_map do |page|
            page[:Annots].to_a.filter_map { |annotation| annotation[:A]&.[](:URI) }
          end

          expected_urls = response.attachments.map do |attachment|
            Decidim::Core::Engine.routes.url_helpers.private_download_url(
              Decidim::PrivateDownload.for(attachment, attachment_name: :file).token,
              host: organization.host
            )
          end

          expect(links.uniq).to match_array(expected_urls)
        end
      end
    end
  end
end

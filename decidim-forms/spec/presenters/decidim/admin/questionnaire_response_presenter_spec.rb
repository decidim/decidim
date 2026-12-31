# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Forms::Admin::QuestionnaireResponsePresenter, type: :helper do
    subject { described_class.new(response:) }

    let(:questionnaire) { create(:questionnaire) }
    let(:question_type) { "short_response" }
    let(:question) { create(:questionnaire_question, questionnaire:, question_type:) }
    let(:response) { create(:response, questionnaire:, question:) }

    describe "#question" do
      it "returns the title in the default language of the organization when it is not translated" do
        question.update!(body: { "ca" => "", "en" => "Your name" })

        expect(I18n.with_locale(:ca) { subject.question }).to eq("Your name")
      end
    end

    describe "#body" do
      context "when the response has a text" do
        let(:response) { create(:response, questionnaire:, question:, value: "abc") }

        it "returns the text" do
          expect(subject.body).to eq("abc")
        end
      end

      context "when the response has no value" do
        let(:question_type) { "multiple_option" }

        it "returns a hyphen" do
          expect(subject.body).to eq("-")
        end
      end

      context "when the response has one selected option" do
        let(:question_type) { "single_option" }
        let(:response_option) { create(:response_option, question:) }
        let(:label) { translated(response_option.body) }

        before { create(:response_choice, response:, response_option:) }

        it "returns the option label as a <li> element inside a <ul>" do
          expect(subject.body).to eq("<ul><li>#{label}</li></ul>")
        end

        context "when it is a multiple option question" do
          let(:question_type) { "multiple_option" }

          it "returns the option label as a <li> element inside a <ul>" do
            expect(subject.body).to eq("<ul><li>#{label}</li></ul>")
          end
        end
      end

      context "when the response has many selected options" do
        let(:question_type) { "multiple_option" }
        let(:response_options) { create_list(:response_option, 2, question:) }
        let(:labels) { response_options.map { |option| translated(option.body) } }
        let(:custom_body) { nil }

        before { response_options.each { |response_option| create(:response_choice, response:, response_option:, custom_body:) } }

        it "returns the option labels wrapped in <li> elements inside a <ul>" do
          expect(subject.body).to eq("<ul><li>#{labels.first}</li><li>#{labels.last}</li></ul>")
        end

        context "when the options have a free text" do
          let(:custom_body) { "custom" }

          it "appends the free text to the option labels" do
            expect(subject.body).to eq("<ul><li>#{labels.first} (custom)</li><li>#{labels.last} (custom)</li></ul>")
          end
        end
      end

      context "when the selected option was deleted" do
        let(:question_type) { "multiple_option" }
        let(:response) { create(:response, questionnaire:, question:, value: [{ "option" => 0, "label" => "Gone" }]) }

        it "returns the label stored with the selection" do
          expect(subject.body).to eq("<ul><li>Gone</li></ul>")
        end
      end

      context "when the label and the free text contain a malicious script" do
        let(:question_type) { "multiple_option" }
        let(:payload) { "<script>alert('XSS');</script>" }
        let(:response) { create(:response, questionnaire:, question:, value: [{ "option" => 0, "label" => payload, "text" => payload }]) }

        it "escapes them instead of rendering the script" do
          expect(subject.body).to eq("<ul><li>#{ERB::Util.h(payload)} (#{ERB::Util.h(payload)})</li></ul>")
        end
      end

      context "when the response is a matrix" do
        let(:question_type) { "matrix_single" }
        let(:response_option) { create(:response_option, question:) }
        let(:matrix_row) { create(:question_matrix_row, question:) }

        before { create(:response_choice, response:, response_option:, matrix_row:) }

        it "prefixes the option label with the row label" do
          expect(subject.body).to eq("<ul><li><strong>#{translated(matrix_row.body)}</strong>: #{translated(response_option.body)}</li></ul>")
        end
      end

      context "when the response has an attachment" do
        let(:question_type) { "files" }
        let!(:attachment) { create(:attachment, :with_image, attached_to: response) }

        it "returns the download attachment link" do
          regexp = %r{^<ul><li>(<a target="_blank" rel="noopener noreferrer" href="([^"]+)">(((?!</a>).)*)</a>)</li></ul>}
          expect(subject.body).to match(regexp)

          match = subject.body.match(regexp)
          href = match[2]
          inner = match[3]

          expect(inner).to eq(%(<span>#{decidim_escape_translated(attachment.title)}</span> <small>jpeg 105 KB</small>))
          expect(href).to include("/private_downloads/")
          expect(href).not_to include("/rails/active_storage/")
        end

        context "when the attachment does not have a title" do
          let!(:attachment) { create(:attachment, :with_image, attached_to: response, title: {}, description: {}) }

          it "returns the download attachment link" do
            regexp = %r{^<ul><li><a target="_blank" rel="noopener noreferrer" href="([^"]+)"><span>Download attachment</span> <small>jpeg 105 KB</small></a></li></ul>$}
            expect(subject.body).to match(regexp)

            match = subject.body.match(regexp)
            href = match[1]

            expect(href).to include("/private_downloads/")
            expect(href).not_to include("/rails/active_storage/")
          end
        end
      end
    end
  end
end

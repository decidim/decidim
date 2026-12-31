# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Exporters::FormPDF do
    subject do
      described_class.new(participants, Decidim::Forms::UserResponsesSerializer)
    end

    let(:questionnaire) { create(:questionnaire) }
    let(:participants) { 5.times.map { create_list(:response, 5, questionnaire:) } }

    describe "#export" do
      it "exports the collection to a pdf" do
        export_data = subject.export
        expect(export_data.read).to match("%PDF-1.5")
      end

      context "when a response has attachments" do
        let(:questionnaire) { create(:questionnaire) }
        let(:organization) { questionnaire.questionnaire_for.organization }
        let(:files_question) { create(:questionnaire_question, questionnaire:, question_type: :files) }
        let(:response) { create(:response, :with_attachments, questionnaire:, question: files_question, body: nil) }
        let(:participants) { [[response]] }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("HTTP_PORT", instance_of(Integer)).and_return("3000")
        end

        it "includes absolute private download links" do
          subject.export

          links = subject.send(:document).pages.flat_map do |page|
            page[:Annots].to_a.filter_map { |annotation| annotation[:A]&.[](:URI) }
          end

          expected_urls = response.attachments.map do |attachment|
            Decidim::Core::Engine.routes.url_helpers.private_download_url(
              Decidim::PrivateDownload.for(attachment, attachment_name: :file).token,
              host: organization.host,
              port: 3000
            )
          end

          expect(links.uniq).to match_array(expected_urls)
        end
      end
    end
  end
end

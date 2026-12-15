# frozen_string_literal: true

module Decidim
  module Forms
    class ExportQuestionnaireResponsesJob < ApplicationJob
      include Decidim::PrivateDownloadHelper

      queue_as :exports

      def perform(user, file_name, submissions, export_type = nil)
        return if user&.email.blank?
        return if submissions.blank?

        serializer = Decidim::Forms::UserResponsesSerializer
        export_data = Decidim::Exporters::FormPDF.new(with_responses(submissions), serializer).export

        private_export = attach_archive(export_data, file_name, user, export_type)

        ExportMailer.export(user, private_export).deliver_later
      end

      private

      # Loads the submissions again with the responses and the options the PDF shows.
      def with_responses(submissions)
        QuestionnaireUserResponses.for(submissions.first.questionnaire).where(id: submissions.map(&:id))
      end
    end
  end
end

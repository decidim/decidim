# frozen_string_literal: true

module Decidim
  module Surveys
    class SurveyConfirmationMailer < ApplicationMailer
      include TranslatableAttributes

      helper Decidim::SanitizeHelper

      def confirmation(user, questionnaire, submissions)
        return if submissions.blank? || user.nil?

        with_user(user) do
          @user = user
          @questionnaire_title = translated_attribute(questionnaire.title, user.organization)
          @participatory_space_title = translated_attribute(questionnaire.questionnaire_for.component.participatory_space.title, user.organization)
          @organization = user.organization

          add_file_with_responses(Decidim::Forms::QuestionnaireUserResponses.for(questionnaire).where(id: submissions.map(&:id)))

          mail(to: "#{@user.name} <#{@user.email}>", subject: t(".subject", questionnaire_title: @questionnaire_title))
        end
      end

      private

      def add_file_with_responses(submissions)
        export_name = t("decidim.surveys.survey_confirmation_mailer.export_name")
        serializer = Decidim::Forms::UserResponsesSerializer

        export_data = Decidim::Exporters::FormPDF.new(submissions, serializer).export

        filename = export_data.filename(export_name)
        filename_without_extension = export_data.filename(export_name, extension: false)

        attachments["#{filename_without_extension}.zip"] = FileZipper.new(filename, export_data.read).zip
      end
    end
  end
end

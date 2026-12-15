# frozen_string_literal: true

module Decidim
  module Meetings
    class RegistrationSerializer < Decidim::Exporters::Serializer
      include Decidim::TranslationsHelper

      # Serializes a registration
      def serialize
        {
          id: resource.id,
          code: resource.code,
          user: {
            name: resource.user.name,
            email: resource.user.email
          },
          registration_form_responses: serialize_responses
        }
      end

      private

      def serialize_responses
        questionnaire = resource.meeting.questionnaire
        return [] unless questionnaire

        submission = Decidim::Forms::QuestionnaireUserResponses.for(questionnaire).where(user: resource.user).last
        Decidim::Forms::UserResponsesSerializer.new(submission).serialize
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  module Forms
    class DownloadYourDataUserResponsesSerializer < Decidim::Exporters::Serializer
      include Decidim::TranslationsHelper

      delegate :organization, to: :resource

      # Serializes an user response for download your data
      def serialize
        {
          id: resource.id,
          questionnaire: {
            id: resource.question.questionnaire.id,
            title: translated_attribute(resource.question.questionnaire.title),
            description: translated_attribute(resource.question.questionnaire.description),
            tos: translated_attribute(resource.question.questionnaire.tos)
          },
          question: {
            id: resource.question.id,
            body: translated_attribute(resource.question.body),
            description: translated_attribute(resource.question.description)
          },
          response: normalize_body(resource)
        }
      end

      private

      def normalize_body(resource)
        attachments_for(resource) || resource.text_value || resource.selections.map { |selection| resource.selection_label(selection) }
      end

      def attachments_for(resource)
        return if resource.attachments.blank?

        host = resource.organization&.host
        resource.attachments.map { |attachment| attachment.url(host:) }
      end
    end
  end
end

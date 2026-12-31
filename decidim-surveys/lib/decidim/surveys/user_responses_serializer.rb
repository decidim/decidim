# frozen_string_literal: true

module Decidim
  module Surveys
    class UserResponsesSerializer < Decidim::Exporters::Serializer
      include Decidim::TranslationsHelper

      delegate :organization, to: :resource

      # Public: Exports a hash with the serialized data for the user response.
      def serialize
        # Returns a csv export of surveys responses only if they have been published.
        response = resource
        submission = response.submission
        {
          id: submission.session_token,
          created_at: submission.created_at,
          ip_hash: submission.ip_hash,
          user_status: I18n.t(submission.decidim_user_id.present? ? "registered" : "unregistered", scope: "decidim.open_data.help.published_survey_user_responses"),
          question: question_text(response),
          body: normalize_body(response)
        }
      end

      private

      def question_text(response)
        if response.question.present?
          "#{response.question.position}. #{translated_attribute(response.question.body)}"
        else
          ""
        end
      end

      def normalize_body(response)
        response.text_value.presence || response.selections.map { |selection| response.selection_label(selection) }.join(", ")
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  module Forms
    # This class serializes the responses given by a User for questionnaire so can be
    # exported to CSV, JSON or other formats.
    class UserResponsesSerializer < Decidim::Exporters::Serializer
      include Decidim::TranslationsHelper

      # Public: Initializes the serializer with the Submission of a participant.
      def initialize(submission)
        @submission = submission
      end

      # i18n-tasks-use t('decidim.forms.user_responses_serializer.body')
      # i18n-tasks-use t('decidim.forms.user_responses_serializer.id')
      # i18n-tasks-use t('decidim.forms.user_responses_serializer.question')
      # i18n-tasks-use t('decidim.forms.user_responses_serializer.registered')
      # i18n-tasks-use t('decidim.forms.user_responses_serializer.unregistered')
      # Public: Exports a hash with the serialized data for the user responses.
      def serialize
        submission_hash.merge(questions_hash)
      end

      # Public: used by translated_attribute.
      def organization
        @organization ||= submission.questionnaire.questionnaire_for.try(:organization)
      end

      private

      attr_reader :submission
      alias resource submission

      def submission_hash
        {
          response_translated_attribute_name(:id) => submission&.session_token,
          response_translated_attribute_name(:created_at) => submission&.created_at,
          response_translated_attribute_name(:ip_hash) => submission&.ip_hash,
          response_translated_attribute_name(:user_status) => response_translated_attribute_name(submission&.decidim_user_id.present? ? "registered" : "unregistered")
        }
      end

      def questions_hash
        return {} unless submission

        responses = submission.responses.sort_by(&:id).index_by(&:decidim_question_id)

        submission.questionnaire.questions.to_h do |question|
          response = responses[question.id]
          [translated_question_key(question.position, question.body), response ? normalize_body(response) : empty_body_for(question)]
        end
      end

      def translated_question_key(idx, body)
        "#{idx + 1}. #{translated_attribute(body)}"
      end

      def normalize_body(response)
        response.text_value.presence ||
          response.attachments.map { |attachment| attachment.url(host: organization&.host) }.presence ||
          normalize_selections(response).presence ||
          empty_body_for(response.question)
      end

      def normalize_selections(response)
        return normalize_matrix_selections(response) if response.question.matrix?

        response.selections.map { |selection| selection_text(response, selection) }
      end

      # The deleted options go after the current ones.
      def normalize_matrix_selections(response)
        option_ids = response.question.response_options.map(&:id)
        selections = response.selections.group_by { |selection| selection["row"] }

        response.question.matrix_rows.to_h do |row|
          current, deleted = selections.fetch(row.id, []).partition { |selection| option_ids.include?(selection["option"]) }
          cells = option_ids.map { |id| current.find { |selection| selection["option"] == id } } + deleted

          [translated_attribute(row.body), cells.map { |selection| matrix_cell(response, selection) }]
        end
      end

      def matrix_cell(response, selection)
        selection && (selection["text"].presence || response.selection_label(selection))
      end

      def selection_text(response, selection)
        label = response.selection_label(selection)
        return label if selection["text"].blank?

        "#{label} (#{selection["text"]})"
      end

      def empty_body_for(question)
        if question.matrix?
          question.matrix_rows.to_h { |row| [translated_attribute(row.body), Array.new(question.response_options.size)] }
        elsif question.multiple_choice? || question.has_attachments?
          []
        else
          ""
        end
      end

      def response_translated_attribute_name(attribute)
        I18n.t(attribute.to_sym, scope: "decidim.forms.user_responses_serializer")
      end
    end
  end
end

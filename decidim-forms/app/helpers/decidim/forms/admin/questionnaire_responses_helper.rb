# frozen_string_literal: true

module Decidim
  module Forms
    module Admin
      # Custom helpers for questionnaire responses
      #
      module QuestionnaireResponsesHelper
        def first_table_th(participant)
          return if participant.nil?

          question = participant.first_short_question
          return translated_attribute(question.body) if question

          t("session_token", scope: "decidim.forms.user_responses_serializer")
        end

        def first_table_td(participant)
          participant.first_short_response&.text_value.presence || participant.session_token
        end

        def display_percentage(number)
          number_to_percentage(number, precision: 0, strip_insignificant_zeros: true, locale: I18n.locale)
        end
      end
    end
  end
end

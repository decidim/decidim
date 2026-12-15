# frozen_string_literal: true

module Decidim
  module Forms
    # A class used to collect the submissions of a questionnaire with their responses
    class QuestionnaireUserResponses < Decidim::Query
      # Syntactic sugar to initialize the class and return the queried objects.
      #
      # questionnaire - a Questionnaire object
      def self.for(questionnaire)
        new(questionnaire).query
      end

      # Initializes the class.
      #
      # questionnaire = a Questionnaire object
      def initialize(questionnaire)
        @questionnaire = questionnaire
      end

      # Finds the submissions of the questionnaire, oldest first, with the responses,
      # the options and the files needed to show them.
      def query
        @questionnaire.submissions
                      .preload(
                        questionnaire: { questions: :matrix_rows },
                        responses: { question: [:response_options, :matrix_rows, :questionnaire], attachments: { file_attachment: :blob } }
                      )
                      .order(:created_at, :id)
      end
    end
  end
end

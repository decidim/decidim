# frozen_string_literal: true

module Decidim
  module Forms
    # A class used to collect the participants of a questionnaire, one per submission
    class QuestionnaireParticipants < Decidim::Query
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

      # Finds all the submissions of the questionnaire, oldest first.
      def query
        @questionnaire.submissions.preload(responses: :question).order(:created_at, :id)
      end
      alias participants query

      # Finds the participant by the id of its submission, with the responses and the options needed to show them.
      def participant(id)
        QuestionnaireUserResponses.for(@questionnaire).find(id)
      end

      def count_participants
        @questionnaire.submissions.size
      end
    end
  end
end

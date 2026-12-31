# frozen_string_literal: true

module Decidim
  module Forms
    module Admin
      #
      # Presenter for a questionnaire participant, that is, a submission
      #
      class QuestionnaireParticipantPresenter < SimpleDelegator
        def participant
          __getobj__.fetch(:participant)
        end

        delegate :id, :questionnaire, to: :participant

        def session_token
          participant.session_token || "-"
        end

        def ip_hash
          participant.ip_hash || "-"
        end

        def responded_at
          participant.created_at
        end

        def registered?
          participant.decidim_user_id.present?
        end

        def status
          I18n.t(registered? ? "registered" : "unregistered", scope: "decidim.forms.user_responses_serializer")
        end

        def responses
          questions.map { |question| present(stored_responses[question.id] || Response.new(question:)) }
        end

        def first_short_question
          questions.find { |question| question.question_type == "short_response" }
        end

        def first_short_response
          stored_responses[first_short_question.id] if first_short_question
        end

        def completion
          return 0 if questions.empty?

          questions.count { |question| stored_responses[question.id]&.value }.to_f / questions.size * 100
        end

        private

        def present(response)
          QuestionnaireResponsePresenter.new(response:)
        end

        def questions
          @questions ||= questionnaire.questions.reject { |question| question.separator? || question.title_and_description? }
        end

        def stored_responses
          @stored_responses ||= participant.responses.sort_by(&:id).index_by(&:decidim_question_id)
        end
      end
    end
  end
end

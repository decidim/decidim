# frozen_string_literal: true

module Decidim
  module Forms
    # The data store for an Response in the Decidim::Forms
    class Response < Forms::ApplicationRecord
      include Decidim::DownloadYourData
      include Decidim::NewsletterParticipant
      include Decidim::HasAttachments

      belongs_to :user, class_name: "Decidim::User", foreign_key: "decidim_user_id", optional: true
      belongs_to :questionnaire, class_name: "Questionnaire", foreign_key: "decidim_questionnaire_id", counter_cache: :responses_count, inverse_of: :responses
      belongs_to :question, class_name: "Question", foreign_key: "decidim_question_id", inverse_of: :responses
      belongs_to :submission, class_name: "Submission", foreign_key: "decidim_submission_id", inverse_of: :responses

      has_many :choices,
               class_name: "ResponseChoice",
               foreign_key: "decidim_response_id",
               dependent: :destroy,
               inverse_of: :response

      validate :user_questionnaire_same_organization
      validate :question_belongs_to_questionnaire

      scope :not_separator, -> { joins(:question).where.not(decidim_forms_questions: { question_type: Decidim::Forms::Question::SEPARATOR_TYPE }) }
      scope :not_title_and_description, -> { joins(:question).where.not(decidim_forms_questions: { question_type: Decidim::Forms::Question::TITLE_AND_DESCRIPTION_TYPE }) }

      def self.user_collection(user)
        where(decidim_user_id: user.id)
      end

      def self.export_serializer
        Decidim::Forms::DownloadYourDataUserResponsesSerializer
      end

      def self.newsletter_participant_ids(component)
        surveys = Decidim::Surveys::Survey.joins(:component, :questionnaire).where(component:)
        questionnaires = Decidim::Forms::Questionnaire.includes(:questionnaire_for)
                                                      .where(questionnaire_for_type: Decidim::Surveys::Survey.name, questionnaire_for_id: surveys.pluck(:id))

        responses = Decidim::Forms::Response.joins(:questionnaire)
                                            .where(questionnaire: questionnaires)

        responses.pluck(:decidim_user_id).flatten.compact.uniq
      end

      # Public: the text of a short or long response, nil for the other question types.
      def text_value
        value if value.is_a?(String) && question.question_type.in?(%w(short_response long_response))
      end

      # Public: the chosen options as Hashes with "option", "text" (free text), "label" (only for a deleted option) and,
      # for matrix questions, "row". A sorting keeps its rank order.
      def selections
        return [] unless question.multiple_choice?
        return Array.wrap(value).grep(Hash) unless question.matrix?
        return [] unless value.is_a?(Hash)

        value.flat_map { |row_id, choices| Array.wrap(choices).grep(Hash).map { |choice| choice.merge("row" => row_id.to_i) } }
      end

      def organization
        user.presence&.organization
        questionnaire&.questionnaire_for.try(:organization)
      end

      def private_download_authorized?(user, requested_attachment_name)
        return false unless requested_attachment_name.to_s == "file"
        return false if user.blank?
        return true if response_owner?(user)
        return true if organization_admin?(user)

        space_authorized?(user)
      end

      def private_download_required?
        true
      end

      private

      def response_owner?(user)
        self.user.present? && self.user == user
      end

      def organization_admin?(user)
        user.admin? && user.organization == organization
      end

      def space_authorized?(user)
        questionnaire_for = questionnaire&.questionnaire_for
        return false unless questionnaire_for.respond_to?(:component)

        component = questionnaire_for.component
        return false unless component

        space = component.participatory_space
        return false unless space.respond_to?(:admins)

        space.admins.exists?(id: user.id) ||
          (space.respond_to?(:user_roles) && space.user_roles.exists?(user:, role: [:collaborator, :evaluator]))
      end

      def user_questionnaire_same_organization
        return if user.nil? || user&.organization == questionnaire.questionnaire_for&.organization

        errors.add(:user, :invalid)
      end

      def question_belongs_to_questionnaire
        errors.add(:questionnaire, :invalid) if question&.questionnaire != questionnaire
      end
    end
  end
end

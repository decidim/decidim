# frozen_string_literal: true

module Decidim
  module Forms
    # The data store for an Response in the Decidim::Forms
    class Response < Forms::ApplicationRecord
      include Decidim::DownloadYourData
      include Decidim::NewsletterParticipant
      include Decidim::HasAttachments
      include Decidim::TranslatableAttributes

      belongs_to :user, class_name: "Decidim::User", foreign_key: "decidim_user_id", optional: true
      belongs_to :questionnaire, class_name: "Questionnaire", foreign_key: "decidim_questionnaire_id", counter_cache: :responses_count
      belongs_to :question, class_name: "Question", foreign_key: "decidim_question_id"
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
        joins(:submission)
          .where(decidim_forms_submissions: { decidim_user_id: user.id }).not_separator.not_title_and_description.where.not(value: nil)
          .preload(question: [:response_options, :matrix_rows, :questionnaire], attachments: { file_attachment: :blob })
      end

      def self.export_serializer
        Decidim::Forms::DownloadYourDataUserResponsesSerializer
      end

      def self.newsletter_participant_ids(component)
        surveys = Decidim::Surveys::Survey.joins(:component, :questionnaire).where(component:)
        questionnaires = Decidim::Forms::Questionnaire.includes(:questionnaire_for)
                                                      .where(questionnaire_for_type: Decidim::Surveys::Survey.name, questionnaire_for_id: surveys.pluck(:id))

        Decidim::Forms::Submission.where(questionnaire: questionnaires).where.not(decidim_user_id: nil).distinct.pluck(:decidim_user_id)
      end

      # Public: the text of a short or long response.
      def text_value
        value if value.is_a?(String)
      end

      # Public: the chosen options, as Hashes with "option", "text", "label" (deleted option) and "row" (matrix).
      def selections
        case value
        when Array then value.grep(Hash)
        when Hash then value.keys.intersect?(%w(option text label)) ? [value] : matrix_selections
        else []
        end
      end

      # Public: the label of the chosen option, also when it was deleted.
      def selection_label(selection)
        option = question.response_options.find { |response_option| response_option.id == selection["option"] }
        translated_attribute(option ? option.body : selection["label"])
      end

      # Public: the label of the matrix row, "" when it was deleted.
      def matrix_row_label(selection)
        return "" unless question.matrix?

        translated_attribute(question.matrix_rows.find { |row| row.id == selection["row"] }&.body)
      end

      def organization
        @organization ||= question&.questionnaire&.questionnaire_for.try(:organization)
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

      def matrix_selections
        rows = question.matrix_rows.map(&:id)
        selections = value.flat_map { |row_id, choices| Array.wrap(choices).grep(Hash).map { |choice| choice.merge("row" => row_id.to_i) } }
        selections.sort_by.with_index { |selection, index| [rows.index(selection["row"]) || rows.size, index] }
      end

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

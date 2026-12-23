# frozen_string_literal: true

module Decidim
  module Elections
    module Admin
      class QuestionForm < Decidim::Form
        mimic :question

        include TranslatableAttributes

        attribute :question_type, String, default: "multiple_option"
        attribute :response_options, Array[Decidim::Elections::Admin::ResponseOptionForm]
        attribute :deleted, Boolean, default: false
        attribute :taxonomy_ids, Array[Integer], default: []

        translatable_attribute :body, String
        translatable_attribute :description, String

        validates :body, translatable_presence: true
        validates :question_type, inclusion: { in: Decidim::Elections::Question.question_types }, if: :editable?
        validates :response_options, presence: true, if: :editable?

        def election
          @election ||= context[:election]
        end

        def to_param
          return id if id.present?

          "questionnaire-question-id"
        end

        def editable?
          @editable ||= id.blank? || Decidim::Elections::Question.exists?(id:)
        end

        def map_model(model)
          super
          self.taxonomy_ids = model.taxonomy_ids
        end
      end
    end
  end
end

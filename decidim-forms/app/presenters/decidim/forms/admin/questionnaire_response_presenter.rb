# frozen_string_literal: true

module Decidim
  module Forms
    module Admin
      #
      # Presenter for questionnaire response
      #
      class QuestionnaireResponsePresenter < SimpleDelegator
        delegate :content_tag, :safe_join, :link_to, :number_to_human_size, to: :view_context

        include Decidim::TranslatableAttributes

        delegate :organization, to: :response

        def response
          __getobj__.fetch(:response)
        end

        def view_context
          @view_context ||= __getobj__.fetch(:view_context) { ActionController::Base.new.view_context }
        end

        def question
          translated_attribute(response.question.body)
        end

        def body
          return response.text_value if response.text_value.present?
          return attachments if response.attachments.any?
          return "-" if response.selections.empty?

          render_choices_list(response.selections)
        end

        private

        def render_choices_list(selections)
          content_tag(:ul) do
            if response.question.question_type == "single_option"
              choice(selections.first)
            else
              safe_join(selections.map { |selection| choice(selection) })
            end
          end
        end

        def attachments
          content_tag(:ul) do
            safe_join(response.attachments.map { |a| pretty_attachment(a) })
          end
        end

        def pretty_attachment(attachment)
          # rubocop:disable Style/StringConcatenation
          # Interpolating strings that are `html_safe` is problematic with Rails.
          content_tag :li do
            link_to(attachment.url, target: "_blank", rel: "noopener noreferrer") do
              content_tag(:span) do
                translated_attribute(attachment.title).presence ||
                  I18n.t("download_attachment", scope: "decidim.forms.questionnaire_response_presenter")
              end + " " + content_tag(:small) do
                "#{attachment.file_type} #{number_to_human_size(attachment.file_size)}"
              end
            end
          end
          # rubocop:enable Style/StringConcatenation
        end

        def choice(selection)
          content_tag :li do
            row_label = response.matrix_row_label(selection)
            if row_label.present?
              content_tag(:strong, row_label) + ": " + render_body_for(selection) # rubocop:disable Style/StringConcatenation
            else
              render_body_for selection
            end
          end
        end

        def render_body_for(selection)
          label = response.selection_label(selection)
          return label if selection["text"].blank?

          "#{label} (#{selection["text"]})"
        end
      end
    end
  end
end

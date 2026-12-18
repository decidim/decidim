# frozen_string_literal: true

module Decidim
  module Exporters
    # Inherits from abstract PDF exporter. This class is used to set
    # the parameters used to create a PDF when exporting Survey Responses.
    #
    class FormPDF < PDF
      # i18n-tasks-use t('decidim.admin.exports.formats.FormPDF')
      include ActionView::Helpers::NumberHelper
      include Decidim::Forms::Admin::QuestionnaireResponsesHelper

      class QuestionnaireResponsePresenter < Decidim::Forms::Admin::QuestionnaireResponsePresenter
        delegate :attachments, to: :response

        def body
          return { string: response.text_value } if response.text_value.present?
          return { attachments: response.attachments } if response.attachments.any?

          selections = response.selections
          return { string: "-" } if selections.empty?
          return { single_option: choice(selections.first) } if response.question.question_type == "single_option"

          { multiple_option: selections.map { |selection| choice(selection) } }
        end

        private

        def choice(selection)
          row_label = response.matrix_row_label(selection)
          return render_body_for(selection) if row_label.blank?

          "#{row_label}: #{render_body_for(selection)}"
        end
      end

      class ParticipantPresenter < Decidim::Forms::Admin::QuestionnaireParticipantPresenter
        private

        def present(response)
          QuestionnaireResponsePresenter.new(response:)
        end
      end

      protected

      def add_data!
        composer.text(decidim_sanitize(translated_attribute(questionnaire.title, organization), strip_tags: true), style: :h1)
        composer.text(decidim_sanitize(translated_attribute(questionnaire.description, organization), strip_tags: true), style: :description)
        composer.text(I18n.t("title", scope: "decidim.forms.admin.questionnaires.responses.index", total: participants.size), style: :section_title)

        participants.each_with_index do |record, index|
          add_response_box(record, index)
        end
      end

      def participants
        @participants ||= collection.map { |submission| ParticipantPresenter.new(participant: submission) }
      end

      def questionnaire = participants.first.questionnaire

      def organization = questionnaire.questionnaire_for.try(:organization)

      def styles
        {
          h1: { font: bold_font, font_size: 18, margin: [0, 0, 10, 0] },
          th: { font: bold_font, font_size: 10, margin: [0, 0, 10, 0] },
          td: { font:, font_size: 10, margin: [0, 0, 10, 0] },
          description: { font:, margin: [0, 0, 10, 0], font_size: 10 },
          section_title: { font: bold_font, margin: [15, 0, 15, 0], font_size: 16 },
          question_title: { font: bold_font, margin: [10, 0, 10, 0], font_size: 12 },
          question_response: { font:, margin: [10, 0, 10, 0], font_size: 10 },
          file_info: { font:, margin: [10, 0, 10, 0], font_size: 8 },
          link: { font:, margin: [10, 0, 10, 0], font_size: 10, underline: true }
        }
      end

      def header
        [
          layout.text(I18n.t("session_token", scope: "decidim.forms.user_responses_serializer"), style: :th),
          layout.text(I18n.t("user_status", scope: "decidim.forms.user_responses_serializer"), style: :th),
          layout.text(I18n.t("ip_hash", scope: "decidim.forms.user_responses_serializer"), style: :th),
          layout.text(I18n.t("completion", scope: "decidim.forms.user_responses_serializer"), style: :th),
          layout.text(I18n.t("created_at", scope: "decidim.forms.user_responses_serializer"), style: :th)
        ]
      end

      def add_user_data(record)
        cells = [
          layout.text(record.session_token, style: :td),
          layout.text(record.status, style: :td),
          layout.text(record.ip_hash, style: :td),
          layout.text(display_percentage(record.completion), style: :td),
          layout.text(I18n.l(record.responded_at, format: :short), style: :td)
        ]
        composer.table([cells], header: ->(_table) { [header] }, cell_style: { border: { width: 0 } })
      end

      def add_response_box(record, index)
        composer.text(I18n.t("title", number: index + 1, scope: "decidim.forms.admin.questionnaires.responses.export.response"), style: :section_title)
        add_user_data(record)

        record.responses.each do |response|
          composer.text(response.question, style: :question_title)
          add_response_body(response)
        end
      end

      def add_response_body(response)
        body = response.body
        return composer.text(body[:string], style: :question_response) if body.has_key?(:string)

        if response.attachments.any?
          composer.list(marker_type: :disc) do |sub_list|
            response.attachments.each do |attachment|
              sub_list.formatted_text(
                [{ link: attachment.url(host: response.response.organization&.host),
                   text: translated_attribute(attachment.title).presence ||
                    I18n.t("download_attachment", scope: "decidim.forms.questionnaire_response_presenter"),
                   style: :link },
                 " (#{attachment.file_type} #{number_to_human_size(attachment.file_size)})"],
                style: :file_info
              )
            end
          end
          return
        end

        if body.has_key?(:single_option)
          composer.list(marker_type: :disc) do |sub_list|
            sub_list.text(body[:single_option], style: :question_response)
          end
        else
          composer.list(marker_type: :disc) do |sub_list|
            body[:multiple_option].map { |choice| sub_list.text(choice, style: :question_response) }
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  module Demographics
    module PublishResponsesHelper
      def question_response_is_publicable(question_type)
        ignored_question_types = %w(short_response long_response separator files).freeze

        ignored_question_types.exclude?(question_type)
      end

      # Renders the chart for the given question.
      # Uses chartkick to render the chart.
      #
      # @param question_id [Integer] the question id for Decidim:
      def chart_for_question(question_id)
        question = Decidim::Forms::Question.includes(:response_options, :matrix_rows, :responses).find(question_id)

        Chartkick.options = {
          library: { animation: { easing: "easeOutQuart" } },
          colors: colors_list
        }

        case question.question_type
        when "single_option", "multiple_option"
          options_column_chart_wrapper(question)
        when "matrix_single", "matrix_multiple"
          matrix_stack_chart_wrapper(question)
        when "sorting"
          sorting_stack_chart_wrapper(question)
        else
          "Unknown question type"
        end
      end

      def options_column_chart_wrapper(question)
        tally = question.responses.flat_map { |response| response.selections.map { |selection| response.selection_label(selection) } }.tally

        column_chart(tally, download: true)
      end

      def colors_list
        %w(
          #3366CC
          #DC3912
          #FF9900
          #109618
          #3B3EAC
          #0099C6
          #DD4477
          #66AA00
          #B82E2E
          #316395
        )
      end

      private

      def matrix_stack_chart_wrapper(question)
        counts = Hash.new { |hash, key| hash[key] = Hash.new(0) }

        question.responses.each do |response|
          response.selections.each do |selection|
            counts[response.selection_label(selection)][response.matrix_row_label(selection)] += 1
          end
        end

        tally = counts.map do |name, row_data|
          {
            name:,
            data: row_data.map { |row, count| [row, count] }
          }
        end

        column_chart(tally, stacked: true, legend: :right, download: true)
      end

      def sorting_stack_chart_wrapper(question)
        counts = Hash.new { |hash, key| hash[key] = Hash.new(0) }

        question.responses.each do |response|
          response.selections.each_with_index do |selection, index|
            counts[index + 1][response.selection_label(selection)] += 1
          end
        end

        tally = counts.map do |name, row_data|
          {
            name:,
            data: row_data.map { |row, count| [row, count] }
          }
        end

        bar_chart(tally.sort_by { |data| data[:name] }, stacked: true, download: true)
      end
    end
  end
end

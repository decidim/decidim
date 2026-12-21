# frozen_string_literal: true

require "decidim/components/namer"

module Decidim
  module Surveys
    class Seeds < Decidim::Seeds
      attr_reader :participatory_space

      def initialize(participatory_space:)
        @participatory_space = participatory_space
      end

      def call
        component = create_component!

        config_value(:surveys_count).times do
          questionnaire = create_questionnaire!(component:)
          create_questions!(questionnaire:)

          next if questionnaire.questionnaire_for.allow_responses

          create_responses!(questionnaire:, amount: config_value(:surveys_responses_count))
        end
      end

      def create_component!
        params = {
          name: Decidim::Components::Namer.new(participatory_space.organization.available_locales, :surveys).i18n_name,
          manifest_name: :surveys,
          published_at: Time.current,
          participatory_space:
        }

        Decidim.traceability.perform_action!(
          "publish",
          Decidim::Component,
          admin_user,
          visibility: "all"
        ) do
          Decidim::Component.create!(params)
        end
      end

      def create_questionnaire!(component:)
        questionnaire = Decidim::Forms::Questionnaire.new(
          title: Decidim::Faker::Localized.paragraph,
          description: Decidim::Faker::Localized.wrapped("<p>", "</p>") do
            Decidim::Faker::Localized.paragraph(sentence_count: 3)
          end,
          tos: Decidim::Faker::Localized.wrapped("<p>", "</p>") do
            Decidim::Faker::Localized.paragraph(sentence_count: 2)
          end
        )

        params = {
          component:,
          questionnaire:,
          allow_responses: [true, false].sample,
          published_at: Time.current
        }

        Decidim.traceability.create!(
          Decidim::Surveys::Survey,
          admin_user,
          params,
          visibility: "all"
        )

        questionnaire
      end

      def create_questions!(questionnaire:)
        %w(short_response long_response files).each_with_index do |text_question_type, index|
          Decidim::Forms::Question.create!(
            mandatory: text_question_type == "short_response",
            questionnaire:,
            body: Decidim::Faker::Localized.paragraph,
            question_type: text_question_type,
            position: index
          )
          next if text_question_type == "files"
        end

        %w(single_option multiple_option sorting).each_with_index do |multiple_choice_question_type, index|
          question = Decidim::Forms::Question.create!(
            questionnaire:,
            body: Decidim::Faker::Localized.paragraph,
            question_type: multiple_choice_question_type,
            position: index + 2
          )

          config_value(:surveys_response_options_count).times do
            question.response_options.create!(body: Decidim::Faker::Localized.sentence)
          end

          # Files type questions do not support being conditionals for another questions
          files_question = questionnaire.questions.where(question_type: "files")
          possible_condition_questions = questionnaire.questions.excluding(question, files_question)

          question.display_conditions.create!(
            condition_question: possible_condition_questions.sample,
            question:,
            condition_type: :responded,
            mandatory: true
          )
        end

        %w(matrix_single matrix_multiple).each_with_index do |matrix_question_type, index|
          question = Decidim::Forms::Question.create!(
            questionnaire:,
            body: Decidim::Faker::Localized.paragraph,
            question_type: matrix_question_type,
            position: index
          )

          config_value(:surveys_matrix_rows_count).times do |position|
            question.response_options.create!(body: Decidim::Faker::Localized.sentence)
            question.matrix_rows.create!(body: Decidim::Faker::Localized.sentence, position:)
          end
        end

        Decidim::Forms::Question.create!(
          questionnaire:,
          body: nil,
          question_type: "separator",
          position: 3
        )
      end

      def create_responses!(questionnaire:, amount:)
        emails = amount.times.map do |n|
          "survey-#{questionnaire.id}-#{n}@example.org"
        end

        bulk_find_or_create_users(emails:).each do |user|
          session_token = Digest::SHA256.hexdigest("#{user.id}-#{Rails.application.secret_key_base}")
          ip_hash = Faker::Internet.device_token.slice(0, 24)
          submission = Decidim::Forms::Submission.create!(questionnaire:, user:, session_token:, ip_hash:)
          response_options = { user:, questionnaire:, submission:, session_token:, ip_hash: }

          # The response builders read the options and matrix rows per question, so they are loaded with the collection.
          questionnaire.questions.includes(:response_options, :matrix_rows).each do |question|
            case question.question_type
            when "short_response", "long_response"
              create_response_for_text_question_type!(response_options.merge({ question: }))
            when "single_option", "multiple_option"
              create_response_for_multiple_choice_question_type(response_options.merge({ question: }))
            when "sorting"
              create_response_for_sorting_question_type(response_options.merge({ question: }))
            when "matrix_single", "matrix_multiple"
              create_response_for_matrix_question_type(response_options.merge({ question: }))
            end
          end
        end
      rescue ActiveRecord::RecordInvalid
        # Silently ignore the error as we do not care if the user already exists
      end

      def create_response_for_text_question_type!(options)
        body = ::Faker::Lorem.paragraph(sentence_count: 1)
        response = Decidim::Forms::Response.new(**options, body:, value: body)
        response.save!(validate: false)
      end

      def create_response_for_sorting_question_type(options)
        response_options = options[:question].response_options.shuffle
        response = Decidim::Forms::Response.new(**options, value: response_options.map { |option| { "option" => option.id } })
        response.save!(validate: false)

        response_options.each_with_index do |response_option, position|
          choice = Decidim::Forms::ResponseChoice.new(response:, response_option:, body: response_option.translated_body, position:)
          choice.save!(validate: false)
        end
      end

      def create_response_for_multiple_choice_question_type(options)
        response_option = options[:question].response_options.sample
        choice_value = { "option" => response_option.id }
        value = options[:question].question_type == "single_option" ? choice_value : [choice_value]
        response = Decidim::Forms::Response.new(**options, value:)
        response.save!(validate: false)

        choice = Decidim::Forms::ResponseChoice.new(response:, response_option:, body: response_option.translated_body)
        choice.save!(validate: false)
      end

      def create_response_for_matrix_question_type(options)
        response_option = options[:question].response_options.sample
        matrix_row = options[:question].matrix_rows.sample
        choice_value = { "option" => response_option.id }
        value = { matrix_row.id.to_s => (options[:question].question_type == "matrix_single" ? choice_value : [choice_value]) }
        response = Decidim::Forms::Response.new(**options, value:)
        response.save!(validate: false)

        choice = Decidim::Forms::ResponseChoice.new(response:, response_option:, matrix_row:, body: response_option.translated_body)
        choice.save!(validate: false)
      end
    end
  end
end

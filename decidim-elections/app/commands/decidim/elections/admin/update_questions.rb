# frozen_string_literal: true

module Decidim
  module Elections
    module Admin
      class UpdateQuestions < Decidim::Command
        def initialize(form, election)
          @form = form
          @election = election
        end

        def call
          return broadcast(:invalid) if @form.invalid?

          current_position = @election.questions.count || 0
          @form.questions.each_with_index do |question_form, index|
            if question_form.deleted?
              delete_question(question_form)
            else
              update_question(question_form, index + current_position)
            end
          end

          broadcast(:ok)
        end

        private

        def delete_question(question_form)
          question = @election.questions.find_by(id: question_form.id)
          return unless question

          Decidim.traceability.perform_action!(
            "delete",
            question,
            @form.current_user,
            election: @election
          ) do
            question.destroy!
          end
        end

        def update_question(question_form, index)
          question = find_or_build_question(question_form)

          question.assign_attributes(
            body: question_form.body,
            description: question_form.description,
            question_type: question_form.question_type,
            position: index
          )
          question.taxonomies = Decidim::Taxonomy.where(id: question_form.taxonomy_ids)

          Decidim.traceability.perform_action!(
            "update",
            question,
            @form.current_user,
            election: @election
          ) do
            question.save!
            update_response_options(question, question_form.response_options)
          end
        end

        def find_or_build_question(question_form)
          @election.questions.find_by(id: question_form.id) || @election.questions.build
        end

        def update_response_options(question, option_forms)
          option_forms.each do |option_form|
            if option_form.deleted?
              delete_response_option(question, option_form)
            else
              save_response_option(question, option_form)
            end
          end
        end

        def delete_response_option(question, option_form)
          option = question.response_options.find_by(id: option_form.id)
          option&.destroy!
        end

        def save_response_option(question, option_form)
          option = question.response_options.find_by(id: option_form.id) || question.response_options.build
          option.body = option_form.body
          option.save!

          update_candidate_proposal_link(option, option_form.proposal)
        end

        def update_candidate_proposal_link(option, proposal)
          option.resource_links_from
                .where(name: Decidim::Elections::ResponseOption::CANDIDATE_PROPOSAL_LINK)
                .delete_all

          return if proposal.blank?

          option.link_resources([proposal], Decidim::Elections::ResponseOption::CANDIDATE_PROPOSAL_LINK)
        end
      end
    end
  end
end

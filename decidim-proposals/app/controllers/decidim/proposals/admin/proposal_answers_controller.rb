# frozen_string_literal: true

module Decidim
  module Proposals
    module Admin
      # This controller allows admins to answer proposals in a participatory process.
      class ProposalAnswersController < Admin::ApplicationController
        include ActionView::Helpers::SanitizeHelper
        include Decidim::Proposals::Admin::NeedsInterpolations
        include Decidim::Proposals::Admin::Filterable

        helper_method :proposal

        helper Proposals::ApplicationHelper
        helper Decidim::Proposals::Admin::ProposalsHelper
        helper Decidim::Proposals::Admin::ProposalRankingsHelper
        helper Decidim::Messaging::ConversationHelper

        def edit
          enforce_permission_to(:create, :proposal_answer, proposal:)
          @form = form(ProposalAnswerForm).from_model(proposal)
        end

        def update
          enforce_permission_to(:create, :proposal_answer, proposal:)
          @notes_form = form(ProposalNoteForm).instance
          @answer_form = form(ProposalAnswerForm).from_params(params)

          Admin::AnswerProposal.call(@answer_form, proposal) do
            on(:ok) do
              flash[:notice] = I18n.t("proposals.answer.success", scope: "decidim.proposals.admin")
              redirect_to proposals_path
            end

            on(:invalid) do
              flash.keep[:alert] = I18n.t("proposals.answer.invalid", scope: "decidim.proposals.admin")
              render template: "decidim/proposals/admin/proposals/show", status: :unprocessable_content
            end
          end
        end

        def update_multiple_answers
          enforce_permission_to(:read, :component, component: current_component)
          valid_proposals = []
          failed_proposals = []
          proposals.each do |proposal|
            proposal_answer_form = answer_form(proposal)
            if allowed_to?(:create, :proposal_answer, proposal:) && proposal_answer_form.valid? && !proposal.emendation?
              valid_proposals << proposal.id
              ProposalAnswerJob.perform_later(proposal, proposal_answer_form.attributes, { current_organization:, current_component:, current_user: })
            else
              failed_proposals << proposal.id
            end
          end

          if failed_proposals.any?
            flash[:alert] =
              t("proposals.answer.bulk_answer_error", scope: "decidim.proposals.admin", template: strip_tags(translated_attribute(template&.name)),
                                                      proposals: failed_proposals.join(", "))
          end
          if valid_proposals.any?
            flash[:notice] =
              I18n.t("proposals.answer.bulk_answer_success", scope: "decidim.proposals.admin", template: strip_tags(translated_attribute(template&.name)),
                                                             count: valid_proposals.count)
          end

          redirect_to EngineRouter.admin_proxy(current_component).root_path
        end

        private

        def skip_manage_component_permission
          true
        end

        def proposal
          @proposal ||= Proposal.where(component: current_component).find(params.expect(:id))
        end

        def proposals
          # The answer form for every proposal reads its organization through the component, so the
          # association is loaded with the collection instead of once per proposal.
          @proposals ||= Proposal.where(component: current_component).where(id: params[:proposal_ids]).includes(:component)
        end

        def collection
          @collection ||= Proposal.where(component: current_component).not_hidden.published
        end

        def template
          return unless Decidim.module_installed?(:templates)

          @template ||= Decidim::Templates::Template.where(organization: current_organization).find_by(id: params[:template][:template_id])
        end

        def answer_form(proposal)
          form(ProposalAnswerForm).from_params(answer: populate_interpolations(template&.description, proposal), internal_status: proposal_status&.token)
        end

        def proposal_status
          @proposal_status ||= Decidim::Proposals::ProposalStatus.where(component: current_component).find_by(id: template&.field_values&.dig("proposal_status_id"))
        end
      end
    end
  end
end

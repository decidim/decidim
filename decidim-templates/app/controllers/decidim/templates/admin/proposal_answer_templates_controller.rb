# frozen_string_literal: true

module Decidim
  module Templates
    module Admin
      class ProposalAnswerTemplatesController < Decidim::Templates::Admin::ApplicationController
        include Decidim::TranslatableAttributes
        include Decidim::Paginable
        include Decidim::Proposals::Admin::NeedsInterpolations

        helper_method :availability_option_as_text, :availability_options_for_select, :available_statuses, :proposal_status

        add_breadcrumb_item_from_menu :admin_template_types_menu

        def new
          enforce_permission_to :create, :template

          @form = form(ProposalAnswerTemplateForm).instance
        end

        def edit
          enforce_permission_to(:update, :template, template:)

          @form = form(ProposalAnswerTemplateForm).from_model(template)
        end

        def create
          enforce_permission_to :create, :template

          @form = form(ProposalAnswerTemplateForm).from_params(params)

          CreateProposalAnswerTemplate.call(@form) do
            on(:ok) do |_template|
              flash[:notice] = I18n.t("templates.create.success", scope: "decidim.admin")
              redirect_to proposal_answer_templates_path
            end

            on(:component_selected) do
              render :new
            end

            on(:invalid) do
              flash.now[:alert] = I18n.t("templates.create.error", scope: "decidim.admin")
              render :new, status: :unprocessable_content
            end
          end
        end

        def destroy
          enforce_permission_to(:destroy, :template, template:)

          DestroyTemplate.call(template, current_user) do
            on(:ok) do
              flash[:notice] = I18n.t("templates.destroy.success", scope: "decidim.admin")
              redirect_to action: :index
            end
          end
        end

        def fetch
          enforce_permission_to(:read, :template, template:, proposal:)

          return render json: { msg: I18n.t("templates.fetch.error", scope: "decidim.admin") }, status: :unprocessable_content if template.blank? || proposal.blank?

          status = fetch_proposal_status(template)

          response_object = {
            status: status&.token,
            template: populate_interpolations(template.description, proposal)
          }

          respond_to do |format|
            format.json do
              render json: response_object.to_json
            end
          end
        end

        def update
          enforce_permission_to(:update, :template, template:)

          @form = form(ProposalAnswerTemplateForm).from_params(params)
          UpdateProposalAnswerTemplate.call(template, @form, current_user) do
            on(:ok) do |_questionnaire_template|
              flash[:notice] = I18n.t("templates.update.success", scope: "decidim.admin")
              redirect_to proposal_answer_templates_path
            end

            on(:invalid) do |template|
              @template = template
              flash.now[:error] = I18n.t("templates.update.error", scope: "decidim.admin")
              render action: :edit, status: :unprocessable_content
            end
          end
        end

        def copy
          enforce_permission_to :copy, :template

          CopyProposalAnswerTemplate.call(template, current_user) do
            on(:ok) do
              flash[:notice] = I18n.t("templates.copy.success", scope: "decidim.admin")
              redirect_to action: :index
            end

            on(:invalid) do
              flash[:alert] = I18n.t("templates.copy.error", scope: "decidim.admin")
              redirect_to action: :index
            end
          end
        end

        def index
          enforce_permission_to :index, :templates

          @templates = collection

          respond_to do |format|
            format.html { render :index }
            format.json do
              term = params[:term]

              @templates = search(term)

              render json: @templates.map { |t| { value: t.id, label: translated_attribute(t.name) } }
            end
          end
        end

        private

        def fetch_proposal_status(template)
          available_statuses(template.templatable_id).find_by(id: template.field_values["proposal_status_id"])
        end

        def proposal_status(template)
          status = fetch_proposal_status(template)

          status ? translated_attribute(status&.title) : I18n.t("decidim.templates.admin.proposal_answer_templates.index.missing_status")
        end

        def available_statuses(component_id = nil)
          Decidim::Proposals::ProposalStatus.where(decidim_component_id: component_id) # rubocop:disable Decidim/OrganizationScopedFinder -- component_id comes from template.templatable_id, templates are scoped to current_organization
        end

        def proposal
          @proposal ||= begin
            component_ids = current_organization.participatory_spaces
                                                .flat_map { |s| s.components.where(manifest_name: :proposals).pluck(:id) }
            Decidim::Proposals::Proposal.where(decidim_component_id: component_ids) # rubocop:disable Decidim/OrganizationScopedFinder -- scoped via component_ids derived from current_organization.participatory_spaces
                                        .find_by(id: params[:proposalId].to_i)
          end
        end

        def availability_option_as_text(template)
          return unless template.templatable_type

          availability_options.select { |a| a.last == template.templatable_id }.flatten.first || t("templates.missing_resource", scope: "decidim.admin")
        end

        def availability_options_for_select
          availability_options
        end

        def availability_options
          @availability_options = []
          Decidim::Component.includes(:participatory_space).where(manifest_name: [:proposals]) # rubocop:disable Decidim/OrganizationScopedFinder -- result is filtered in-memory below by current_organization
                            .select { |a| a.participatory_space.decidim_organization_id == current_organization.id }.each do |component|
            @availability_options.push [formatted_name(component), component.id]
          end

          @availability_options
        end

        def formatted_name(component)
          space_type = t(component.participatory_space.class.name.underscore, scope: "activerecord.models", count: 1)
          "#{space_type}: #{translated_attribute(component.participatory_space.title)} > #{translated_attribute(component.name)}"
        end

        def template
          @template ||= current_organization.templates.find_by(id: params[:id])
        end

        def collection
          @collection ||= paginate(current_organization.templates.where(target: :proposal_answer).order(:id))
        end
      end
    end
  end
end

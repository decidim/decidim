# frozen_string_literal: true

module Decidim
  module Templates
    module Admin
      # Controller that allows managing templates.
      #
      class QuestionnaireTemplatesController < Decidim::Templates::Admin::ApplicationController
        include Decidim::TranslatableAttributes
        include Decidim::Forms::Admin::Concerns::HasQuestionnaire

        helper Decidim::Forms::Admin::ApplicationHelper

        helper_method :template, :questionnaire

        add_breadcrumb_item_from_menu :admin_template_types_menu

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

        def new
          enforce_permission_to :create, :template
          @form = form(TemplateForm).instance
        end

        def create
          enforce_permission_to :create, :template

          @form = form(TemplateForm).from_params(params)

          CreateQuestionnaireTemplate.call(@form) do
            on(:ok) do |questionnaire_template|
              flash[:notice] = I18n.t("templates.create.success", scope: "decidim.admin")
              redirect_to edit_questionnaire_template_path(questionnaire_template)
            end

            on(:invalid) do
              flash.now[:alert] = I18n.t("templates.create.error", scope: "decidim.admin")
              render :new, status: :unprocessable_content
            end
          end
        end

        def copy
          enforce_permission_to :copy, :template

          CopyQuestionnaireTemplate.call(template, current_user) do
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

        def edit
          enforce_permission_to(:update, :template, template:)
          @form = form(TemplateForm).from_model(template)
          @preview_form = form(Decidim::Forms::QuestionnaireForm).from_model(template.templatable)
        end

        def update
          enforce_permission_to(:update, :template, template:)
          @form = form(TemplateForm).from_params(params)
          UpdateTemplate.call(template, @form, current_user) do
            on(:ok) do |questionnaire_template|
              flash[:notice] = I18n.t("templates.update.success", scope: "decidim.admin")
              redirect_to edit_questionnaire_template_path(questionnaire_template)
            end

            on(:invalid) do |template|
              @template = template
              flash.now[:error] = I18n.t("templates.update.error", scope: "decidim.admin")
              render action: :edit, status: :unprocessable_content
            end
          end
        end

        def destroy
          enforce_permission_to(:destroy, :template, template:)

          DestroyQuestionnaireTemplate.call(template, current_user) do
            on(:ok) do
              flash[:notice] = I18n.t("templates.destroy.success", scope: "decidim.admin")
              redirect_to action: :index
            end
          end
        end

        def apply
          questionnaire = find_questionnaire(params[:questionnaire_id])
          enforce_permission_to :apply, :questionnaire_template, questionnaire:, component: questionnaire_component(questionnaire)
          template = collection.find_by(id: params.dig(:questionnaire, :questionnaire_template_id))

          if questionnaire.blank?
            flash[:alert] = I18n.t("templates.apply.error", scope: "decidim.admin")
            return redirect_to(internal_redirect_path || { action: :index })
          end

          if template.blank?
            flash[:alert] = I18n.t("templates.apply.select_template", scope: "decidim.admin")
            return redirect_to(internal_redirect_path || { action: :index })
          end

          ApplyQuestionnaireTemplate.call(questionnaire, template) do
            on(:ok) do
              flash[:notice] = I18n.t("templates.apply.success", scope: "decidim.admin")
              redirect_to(internal_redirect_path || { action: :index })
            end
            on(:invalid) do
              flash[:error] = I18n.t("templates.apply.error", scope: "decidim.admin")
              redirect_to(internal_redirect_path || { action: :index })
            end
          end
        end

        def preview
          enforce_permission_to :preview, :questionnaire_template
          respond_to do |format|
            format.js do
              @template = template
              @questionnaire = @template.templatable
              @preview_form = form(Decidim::Forms::QuestionnaireForm).from_model(@questionnaire)
            end
          end
        end

        def skip
          questionnaire = find_questionnaire(params[:questionnaire_id])
          enforce_permission_to :skip, :questionnaire_template, questionnaire:, component: questionnaire_component(questionnaire)

          return redirect_to(internal_redirect_path || { action: :index }) unless questionnaire

          # rubocop:disable-next Rails/SkipsModelValidations
          questionnaire.touch
          redirect_to(internal_redirect_path || { action: :index })
        end

        protected

        def edit_questions_template
          "decidim/templates/admin/questionnaire_templates/edit_questions"
        end

        def response_options_url(params)
          url_for(
            decidim_url_params(
              params,
              controller: "decidim/templates/admin/questionnaire_templates/questionnaires",
              action: "response_options",
              format: :json,
              template_id: template.id
            )
          )
        end

        def after_update_url
          edit_questionnaire_template_path(template)
        end

        private

        def find_questionnaire(id)
          questionnaire = Decidim::Forms::Questionnaire.find_by(id:) # rubocop:disable Decidim/OrganizationScopedFinder -- scoping requires polymorphic questionnaire_for chain; org ownership validated via questionnaire_for_in_organization?
          return unless questionnaire
          return unless questionnaire_for_in_organization?(questionnaire)

          questionnaire
        end

        def questionnaire_component(questionnaire)
          questionnaire&.questionnaire_for.try(:component)
        end

        def questionnaire_for_in_organization?(questionnaire)
          questionnaire_for = questionnaire.questionnaire_for
          return false unless questionnaire_for
          return false unless questionnaire_for.respond_to?(:organization)

          questionnaire_for.organization == current_organization
        end

        # Returns the path of the `url` param only when it points to the same
        # origin. Absolute same-origin URLs and root-relative paths are
        # accepted; protocol-relative, external and malformed URLs are rejected
        # so they can never be used to redirect the user to another site.
        def internal_redirect_path
          url = params[:url].to_s
          return if url.blank?

          uri = URI.parse(url)
          return if uri.host.present? && !same_origin?(uri)

          safe_path(uri.path)
        rescue URI::Error
          nil
        end

        def same_origin?(uri)
          uri.host == request.host && (uri.scheme.nil? || uri.scheme == request.scheme)
        end

        def safe_path(path)
          return if path.blank? || !path.start_with?("/")
          return if path.start_with?("//", "/\\") || path.include?("\\")
          return if path.match?(/[\u0000-\u001f\u007f]/)

          path
        end

        def questionnaire
          template.templatable
        end

        def i18n_flashes_scope
          "decidim.forms.admin.questionnaires"
        end

        def collection
          @collection ||= current_organization.templates.where(templatable_type: "Decidim::Forms::Questionnaire")
        end

        def template
          @template ||= collection.includes(templatable: { questions: [:response_options, :display_conditions, :matrix_rows] }).find(params.expect(:id))
        end

        def search(term)
          locales = current_organization.available_locales
          # rubocop:disable-next Decidim/OrganizationScopedFinder -- @templates is assigned from collection, which is scoped to current_organization
          @templates
            .where(locales.map { |l| "name ->> '#{l}' ILIKE :text" }.join(" OR "), text: "%#{term}%")
            .or(@templates.where(locales.map { |l| "description ->> '#{l}' ILIKE :text" }.join(" OR "), text: "%#{term}%"))
        end
      end
    end
  end
end

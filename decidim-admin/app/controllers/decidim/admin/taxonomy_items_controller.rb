# frozen_string_literal: true

module Decidim
  module Admin
    class TaxonomyItemsController < Decidim::Admin::ApplicationController
      layout false

      helper_method :taxonomy, :taxonomy_item, :parent_options, :selected_parent_id
      before_action :taxonomy
      before_action do
        if taxonomy_item && taxonomy_item.parent_ids.exclude?(taxonomy.id)
          flash[:alert] = I18n.t("update.invalid", scope: "decidim.admin.taxonomies")
          render plain: I18n.t("update.invalid", scope: "decidim.admin.taxonomies"), status: :unprocessable_content
        end
      end

      def new
        enforce_permission_to :create, :taxonomy_item

        @form = form(Decidim::Admin::TaxonomyItemForm).instance
      end

      def create
        enforce_permission_to :create, :taxonomy_item

        @form = form(Decidim::Admin::TaxonomyItemForm).from_params(params)
        CreateTaxonomy.call(@form) do
          on(:ok) do
            flash[:notice] = I18n.t("create.success", scope: "decidim.admin.taxonomies")
            redirect_to edit_taxonomy_path(taxonomy)
          end

          on(:invalid) do
            flash.now[:alert] = I18n.t("create.invalid", scope: "decidim.admin.taxonomies")
            render action: "new", status: :unprocessable_content
          end
        end
      end

      def edit
        enforce_permission_to :update, :taxonomy_item, taxonomy: taxonomy_item

        @form = form(Decidim::Admin::TaxonomyItemForm).from_model(taxonomy_item)
      end

      def update
        enforce_permission_to :update, :taxonomy_item, taxonomy: taxonomy_item

        @form = form(Decidim::Admin::TaxonomyItemForm).from_params(params)
        UpdateTaxonomy.call(@form, taxonomy_item) do
          on(:ok) do
            flash[:notice] = I18n.t("update.success", scope: "decidim.admin.taxonomies")
            redirect_to edit_taxonomy_path(taxonomy)
          end

          on(:invalid) do
            flash.now[:alert] = I18n.t("update.invalid", scope: "decidim.admin.taxonomies")
            render action: "edit", status: :unprocessable_content
          end
        end
      end

      private

      def taxonomy
        @taxonomy ||= current_organization.taxonomies.find(params.expect(:taxonomy_id))
      end

      def taxonomy_item
        return if params[:id].blank?

        @taxonomy_item ||= current_organization.taxonomies.find(params.expect(:id))
      end

      def selected_parent_id
        @selected_parent_id ||= taxonomy_item&.parent_id || taxonomy.id
      end

      def parent_options
        @parent_options ||= begin
          options = [[I18n.t("new.none", scope: "decidim.admin.taxonomy_items"), taxonomy.id]]
          taxonomy.children.each do |child|
            next if child.id == taxonomy_item&.id

            options << [translated_attribute(child.name).to_s, child.id]
            # add children to the list with indentation
            child.children.each do |grandchild|
              next if grandchild.id == taxonomy_item&.id

              options << ["&nbsp;&nbsp;&nbsp;#{translated_attribute(grandchild.name)}".html_safe, grandchild.id]
            end
          end
          options
        end
      end
    end
  end
end

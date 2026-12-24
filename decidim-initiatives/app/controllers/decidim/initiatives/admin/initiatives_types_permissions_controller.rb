# frozen_string_literal: true

module Decidim
  module Initiatives
    module Admin
      # Controller that allows managing initiatives types
      # permissions in the admin panel.
      class InitiativesTypesPermissionsController < Decidim::Admin::ResourcePermissionsController
        include Decidim::TranslatableAttributes

        before_action :set_controller_breadcrumb
        add_breadcrumb_item_from_menu :admin_initiatives_menu

        layout "decidim/admin/initiatives"

        register_permissions(::Decidim::Initiatives::Admin::InitiativesTypesPermissionsController,
                             ::Decidim::Initiatives::Permissions,
                             ::Decidim::Admin::Permissions)

        def edit
          enforce_permission_to :update, :initiatives_type, initiatives_type: resource

          super
        end

        def update
          enforce_permission_to :update, :initiatives_type, initiatives_type: resource

          super
        end

        private

        def resource
          @resource ||= ::Decidim::InitiativesType
                        .where(organization: current_organization)
                        .find(params.expect(:initiatives_type_id))
          @resource if @resource.allow_resource_permissions?
        end

        def permission_class_chain
          ::Decidim.permissions_registry.chain_for(::Decidim::Initiatives::Admin::InitiativesTypesPermissionsController)
        end

        def set_controller_breadcrumb
          controller_breadcrumb_items.append(
            {
              label: translated_attribute(resource.title),
              url: edit_initiatives_type_path(resource),
              active: false
            },
            {
              label: t("permissions", scope: "decidim.admin.actions"),
              active: true
            }
          )
        end
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  module Accountability
    # Exposes result versions so users can see how a result
    # has been updated through time.
    class VersionsController < Decidim::Accountability::ApplicationController
      helper Decidim::Accountability::BreadcrumbHelper
      include Decidim::ResourceVersionsConcern

      private

      def versioned_resource
        @versioned_resource ||= Result.where(component: current_component).find(params.expect(:result_id))
      end

      def add_breadcrumb_item
        return {} if versioned_resource.blank?

        {
          label: translated_attribute(versioned_resource.title),
          url: Decidim::EngineRouter.main_proxy(current_component).result_path(versioned_resource),
          active: false
        }
      end
    end
  end
end

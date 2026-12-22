# frozen_string_literal: true

module Decidim
  module ParticipatoryProcesses
    module Admin
      # A command with all the business logic when creating a new participatory
      # process in the system.
      class CreateParticipatoryProcess < Decidim::Commands::CreateResource
        fetch_file_attributes :hero_image

        fetch_form_attributes :organization, :title, :subtitle, :weight, :slug, :description,
                              :short_description, :promoted, :taxonomizations,
                              :has_members, :access_mode, :developer_group, :local_area, :target,
                              :participatory_scope, :participatory_structure, :meta_scope, :start_date, :end_date,
                              :participatory_process_group

        protected

        def run_after_hooks
          create_phases
          add_admins_as_followers
          link_related_processes
          Decidim::ContentBlocksCreator.new(resource).create_default!
        end

        def resource_class = Decidim::ParticipatoryProcess

        def create_phases
          resource.phases.create!(
            title: TranslationsHelper.multi_translation(
              "decidim.admin.participatory_process_phases.default_title",
              form.current_organization.available_locales
            ),
            active: true
          )
        end

        def add_admins_as_followers
          resource.organization.admins.each do |admin|
            form = Decidim::FollowForm
                   .from_params(followable_gid: resource.to_signed_global_id.to_s)
                   .with_context(
                     current_organization: resource.organization,
                     current_user: admin
                   )

            Decidim::CreateFollow.new(form).call
          end
        end

        def related_processes
          # Each link is validated with `same_organization`, which reads the organization of both
          # sides, so it is loaded with the collection instead of once per related process.
          @related_processes ||= resource.participatory_space_sibling_scope(:participatory_processes).where(id: form.related_process_ids).includes(:organization)
        end

        def link_related_processes
          resource.link_participatory_space_resources(related_processes, "related_processes")
        end
      end
    end
  end
end

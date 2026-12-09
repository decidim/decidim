# frozen_string_literal: true

require "active_support/concern"

module Decidim
  module Moderations
    module Admin
      module Filterable
        extend ActiveSupport::Concern

        included do
          include Decidim::Admin::Filterable

          private

          # Private: the base query used by `Ransack`. The `reportable` association is
          #          eagerly loaded because the index view renders it for every moderation,
          #          which otherwise causes N+1 queries. `reports` is not eagerly loaded here
          #          because the view only reads it for the rows it renders; it is batch-loaded
          #          for those rows in `preload_reportables`.
          def base_query
            collection.includes(:reportable)
          end

          # Private: batch-loads the associations the index view needs for the rows it renders.
          #          Rows whose `reportable` cannot be resolved, such as a reported meeting moved
          #          to the trash, are discarded by the view, so `reports` is only loaded for the
          #          records with a present `reportable`; loading it for the discarded rows would
          #          be an unused eager loading. `reportable` is polymorphic, so Rails cannot
          #          eager load the associations behind it together with it, and the view uses
          #          them for every row: `moderation` to know whether the reported content is
          #          hidden and, for comments, `root_commentable` (and its own `moderation`) to
          #          build the link to the reported content. Grouping the loaded reportables by
          #          type keeps the loading to one query per type instead of one per moderation,
          #          as `DashboardController#preload_resource_components` already does for the
          #          polymorphic `resource`.
          def preload_reportables(records)
            rendered_records = records.select(&:reportable)
            ActiveRecord::Associations::Preloader.new(records: rendered_records, associations: :reports).call
            rendered_records.map(&:reportable).group_by(&:class).each do |klass, reportables|
              next unless klass.respond_to?(:reflect_on_association) && klass.reflect_on_association(:moderation)

              ActiveRecord::Associations::Preloader.new(records: reportables, associations: reportable_associations(klass)).call
            end
          end

          # Private: the associations to preload for a given reportable type. For comments the
          #          view also needs the parent comment, but only in the list of hidden
          #          moderations, where it checks whether the parent is hidden; loading it in the
          #          other list would be an unused eager loading.
          def reportable_associations(klass)
            return [:moderation] unless klass.reflect_on_association(:root_commentable)

            associations = [:moderation, { root_commentable: :moderation }]
            associations << { commentable: :moderation } if params[:hidden]
            associations
          end

          def filters
            [
              :reportable_type_string_eq
            ]
          end

          def filters_with_values
            {
              reportable_type_string_eq: reportable_types
            }
          end

          def dynamically_translated_filters
            [:reportable_type_string_eq]
          end

          def translated_reportable_type_string_eq(value)
            value.constantize.name.demodulize
          end

          # Private: the predicate used by `Ransack` to perform a search. We used `reported` instead
          #          of `reportable` because otherwise `Ransack` try to traverse the polymorphic
          #          association automatically and it fails.
          def search_field_predicate
            :reported_id_string_or_reported_content_cont
          end

          def reportable_types
            collection.pluck(:decidim_reportable_type).uniq.sort
          end

          def extra_allowed_params
            [:hidden]
          end
        end
      end
    end
  end
end

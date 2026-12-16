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

          # Private: the base query used by `Ransack`. `reportable` is eager loaded because every
          #          rendered row shows it; `reports` is only read for the rows the view renders, so
          #          it is batch-loaded in `preload_reportables` instead.
          def base_query
            collection.includes(:reportable)
          end

          # Private: batch-loads the associations the index view reads for the rows it renders. Rows
          #          without a `reportable`, such as a trashed meeting, are discarded, so loading their
          #          reports would be an unused eager loading; grouping the polymorphic reportables by
          #          type keeps it to one query per type instead of one per row.
          def preload_reportables(records)
            rendered_records = records.select(&:reportable)
            ActiveRecord::Associations::Preloader.new(records: rendered_records, associations: :reports).call
            rendered_records.map(&:reportable).group_by(&:class).each do |klass, reportables|
              next unless klass.respond_to?(:reflect_on_association) && klass.reflect_on_association(:moderation)

              ActiveRecord::Associations::Preloader.new(records: reportables, associations: reportable_associations(klass)).call
            end
          end

          # Private: the associations to preload for a reportable type, limited to the columns the view
          #          renders, as anything else is an unused eager loading: the participatory space is
          #          only shown in the global list and the parent comment only in the hidden list.
          def reportable_associations(klass)
            associations = [:moderation]
            associations << :participatory_space if global_moderations? && klass.reflect_on_association(:participatory_space)
            associations << { component: :participatory_space } if klass.reflect_on_association(:component)

            if klass.reflect_on_association(:root_commentable)
              associations << { root_commentable: [:moderation, { component: :participatory_space }] }
              associations << { commentable: :moderation } if params[:hidden]
            end

            associations
          end

          # Private: whether the view is the global list, the only one that shows the participatory space.
          def global_moderations?
            authorization_scope == :global_moderation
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

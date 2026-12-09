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

          # Private: the base query used by `Ransack`. The `reportable` and `reports`
          #          associations are eagerly loaded because the index view renders
          #          them for every moderation, which otherwise causes N+1 queries.
          def base_query
            collection.includes(:reportable, :reports)
          end

          # Private: the associations behind `reportable` that the index view needs on top
          #          of the ones eagerly loaded by `base_query`. `reportable` is polymorphic,
          #          so Rails cannot eager load `root_commentable` together with it, and the
          #          link to a reported comment goes through it. Grouping the loaded
          #          reportables by type keeps the loading to one query per type instead of
          #          one per moderation.
          def preload_reportable_root_commentables(records)
            records.map(&:reportable).compact.group_by(&:class).each do |klass, reportables|
              next unless klass.respond_to?(:reflect_on_association) && klass.reflect_on_association(:root_commentable)

              ActiveRecord::Associations::Preloader.new(records: reportables, associations: :root_commentable).call
            end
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

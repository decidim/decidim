# frozen_string_literal: true

module Decidim
  module Proposals
    # Options shared by the initial form and the proposal picker search.
    class ProposalPicker
      LIMIT = 50

      def initialize(component)
        @component = component
        @scope = Decidim.find_resource_manifest(:proposals).resource_scope(component)
                        .published.not_hidden.where.not(decidim_components: { published_at: nil })
                        .preload(:component).order(id: :asc)
      end

      def initial(selected_ids)
        ids = @scope.limit(LIMIT).pluck(:id)
        options(@scope.where(id: ids | Array(selected_ids)))
      end

      def search(query)
        term = query.to_s.strip
        return [] if term.blank?

        matches = if term.match?(/\A#\d+\z/)
                    @scope.where(id: term.delete_prefix("#"))
                  else
                    matching_proposals(term)
                  end
        options(matches.limit(LIMIT))
      end

      private

      def matching_proposals(term)
        @scope.where(<<~SQL.squish, locale: I18n.locale.to_s, fallback: @component.organization.default_locale, pattern: "%#{Proposal.sanitize_sql_like(term)}%")
          COALESCE(NULLIF(decidim_proposals_proposals.title ->> :locale, ''), decidim_proposals_proposals.title ->> :fallback) ILIKE :pattern
          OR decidim_proposals_proposals.reference ILIKE :pattern
          OR decidim_proposals_proposals.id::text ILIKE :pattern
        SQL
      end

      def options(proposals)
        proposals.map do |proposal|
          presenter = ProposalPresenter.new(proposal)
          { value: proposal.id, text: "#{presenter.id_and_title} (#{proposal.reference})" }
        end
      end
    end
  end
end

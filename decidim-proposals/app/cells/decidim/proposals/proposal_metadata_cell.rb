# frozen_string_literal: true

module Decidim
  module Proposals
    # This cell renders metadata for an instance of a Proposal
    class ProposalMetadataCell < Decidim::CardMetadataCell
      include Decidim::Proposals::ApplicationHelper

      delegate :status, to: :model

      def initialize(*)
        super

        @items.prepend(*proposal_items)
      end

      def status_item
        item = status_item_for_map
        return if item.blank?

        { text: content_tag(:span, item[:text], item[:label]) }
      end

      def status_class
        return "alert" if model.withdrawn?

        case status
        when "accepted"
          "success"
        when "rejected"
          "alert"
        when "evaluating"
          "warning"
        else
          "muted"
        end
      end

      private

      def proposal_items
        [coauthors_item] + taxonomy_items + [comments_count_item, likes_count_item, status_item, emendation_item]
      end

      def items_for_map
        [coauthors_item_for_map, comments_count_item, likes_count_item, status_item_for_map, emendation_item].compact_blank.map do |item|
          {
            text: item[:text],
            icon: item[:icon].present? ? icon(item[:icon]).html_safe : nil,
            label: item[:label]
          }
        end
      end

      def status_item_for_map
        return if status.blank? || @options.fetch(:skip_status, false)

        if model.withdrawn?
          { text: humanize_proposal_status(:withdrawn), label: { class: "label alert" } }
        elsif model.emendation?
          { text: humanize_proposal_status(status), label: { class: "label #{status_class}" } }
        else
          { text: translated_attribute(model.proposal_status&.title), label: { class: "label", style: model.proposal_status.css_style } }
        end
      end

      def coauthors_item_for_map
        presented_author = official? ? Decidim::Proposals::OfficialAuthorPresenter.new : present(resource.identities.first)

        # The popup shows plain text, but the names of the participants come with HTML entities.
        {
          text: CGI.unescapeHTML(presented_author.name),
          icon: "account-circle-line"
        }
      end
    end
  end
end

# frozen_string_literal: true

module Decidim
  class MapCell < Decidim::ViewModel
    include Decidim::MapHelper

    def show
      return unless Decidim::Map.available?(:geocoding, :dynamic)

      render
    end

    def geocoded_data
      @geocoded_data ||= data_for_map
    end

    private

    def data_for_map
      data = model.select(&:geocoded_and_valid?)
      data.map do |map|
        map.slice(:latitude, :longitude, :address)
           .merge(
             title: map.presenter.title,
             link: resource_locator(map).path,
             items: popup_items(map).to_json
           )
      end
    end

    # The popup renders the text of the items as HTML, so it is escaped here
    # unless the metadata cell has marked it as HTML safe.
    def popup_items(resource)
      cell(options[:metadata_card], resource).send(:items_for_map).map do |item|
        item.merge(text: ERB::Util.html_escape(item[:text]))
      end
    end

    def metadata_card
      "decidim/meetings/meeting_card_metadata"
    end

    def cache_hash
      nil
    end
  end
end

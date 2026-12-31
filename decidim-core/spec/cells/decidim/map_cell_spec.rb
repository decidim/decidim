# frozen_string_literal: true

require "spec_helper"

describe Decidim::MapCell, type: :cell do
  controller Decidim::PagesController

  subject { my_cell.call }

  let(:my_cell) { cell("decidim/map", [resource, resource_without_location], metadata_card: "decidim/map_test_metadata") }
  let(:organization) { create(:organization) }
  let(:component) { create(:dummy_component, organization:) }
  let(:title) { "Dummy <b>resource</b>" }
  let(:resource) { create(:dummy_resource, :published, component:, title: { en: title }, address: "Carrer del Pare Llaurador, 113", latitude: 40.1234, longitude: 2.1234) }
  let(:resource_without_location) { create(:dummy_resource, :published, component:) }
  let(:items) { [{ text: "<script>alert('XSS')</script>", icon: "<svg></svg>" }] }
  let(:metadata_cell) do
    map_items = items
    Class.new(Decidim::CardMetadataCell) { define_method(:items_for_map) { map_items } }
  end

  before do
    stub_const("Decidim::MapTestMetadataCell", metadata_cell)
    allow(controller).to receive(:current_organization).and_return(organization)
    allow(resource).to receive(:geocoded_and_valid?).and_return(true)
    allow(resource_without_location).to receive(:geocoded_and_valid?).and_return(false)
  end

  describe "#geocoded_data" do
    it "returns the data of the markers only for the resources with a location" do
      expect(my_cell.geocoded_data).to contain_exactly(
        a_hash_including(
          latitude: 40.1234,
          longitude: 2.1234,
          address: "Carrer del Pare Llaurador, 113",
          title:,
          link: Decidim::ResourceLocatorPresenter.new(resource).path,
          items: items.to_json
        )
      )
    end
  end

  context "when the maps are configured", :configures_map do
    it "renders the map and the template of the marker popup" do
      expect(subject).to have_css("[data-decidim-map]")
      expect(subject).to have_css("template#marker-popup", visible: :all)
    end

    it "does not render the text of the items as HTML" do
      expect(subject.to_s).to include("alert(")
      expect(subject).to have_no_css("script", visible: :all)
    end
  end

  context "when the maps are not configured" do
    before { allow(Decidim::Map).to receive(:available?).with(:geocoding, :dynamic).and_return(false) }

    it "does not render the map" do
      expect(subject).to have_no_css("[data-decidim-map]")
      expect(subject).to have_no_css("template#marker-popup", visible: :all)
    end
  end
end

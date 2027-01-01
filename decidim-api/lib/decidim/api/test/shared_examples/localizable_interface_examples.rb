# frozen_string_literal: true

require "spec_helper"

shared_examples_for "localizable interface" do
  describe "address" do
    let(:query) { "{ address }" }

    it "returns the address of this proposal" do
      expect(response["address"]).to eq(model.address)
    end
  end

  describe "coordinates" do
    let(:query) { "{ coordinates { latitude longitude } }" }

    it "returns both coordinates even when one is zero" do
      model.update!(latitude: 0, longitude: 40)

      expect(response["coordinates"]).to eq("latitude" => 0, "longitude" => 40)
    end

    [[nil, nil], [nil, 40], [2, nil]].each do |latitude, longitude|
      it "returns null for incomplete coordinates (#{latitude.inspect}, #{longitude.inspect})" do
        model.update!(latitude:, longitude:)

        expect(response).to include("coordinates" => nil)
      end
    end
  end
end

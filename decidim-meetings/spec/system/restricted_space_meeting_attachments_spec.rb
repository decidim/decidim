# frozen_string_literal: true

require "spec_helper"

describe "Restricted space meeting attachments" do
  include_context "with a component"
  let(:manifest_name) { "meetings" }

  let(:participatory_process) { create(:participatory_process, :restricted, :published, organization:) }
  let!(:member) { create(:member, participatory_space: participatory_process, user:) }
  let!(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: true) }
  let!(:photo) { create(:attachment, :with_image, attached_to: meeting) }

  before do
    stub_geocoding_coordinates([meeting.latitude, meeting.longitude])
    switch_to_host(organization.host)
    login_as user, scope: :user
    visit resource_locator(meeting).path

    images_tab = find("li [data-controls='panel-images']")
    images_tab.click unless images_tab["data-open"] == "true"
  end

  it "serves the photo through the private downloads controller" do
    within "#panel-images" do
      image = find("img")
      link = find("a")

      expect(image[:src]).to include("/private_downloads/")
      expect(image[:src]).not_to include("/rails/active_storage/")
      expect(link[:href]).to include("/private_downloads/")
      expect(link[:href]).not_to include("/rails/active_storage/")
    end

    page.document.synchronize do
      natural_width = page.evaluate_script("document.querySelector('#panel-images img').naturalWidth")

      raise Capybara::ExpectationNotMet, "The photo was not loaded from the private downloads controller" unless natural_width.to_i.positive?
    end
  end
end

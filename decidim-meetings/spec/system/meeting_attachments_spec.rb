# frozen_string_literal: true

require "spec_helper"

describe "Meeting attachments" do
  include_context "with a component"
  let(:manifest_name) { "meetings" }

  let(:access_mode) { :open }
  let(:participatory_process) { create(:participatory_process, access_mode, :published, organization:) }
  let(:private_meeting) { false }
  let(:transparent) { false }
  let!(:meeting) { create(:meeting, :published, component:, private_meeting:, transparent:) }
  let!(:photo) { create(:attachment, :with_image, attached_to: meeting) }
  let!(:document) { create(:attachment, :with_pdf, attached_to: meeting) }

  let(:expected_url_prefix) { "/rails/active_storage/" }
  let(:unexpected_url_prefix) { "/private_downloads/" }

  before do
    if access_mode == :open
      create(:registration, meeting:, user:) if private_meeting && !transparent
    else
      create(:member, participatory_space: participatory_process, user:)
    end

    stub_geocoding_coordinates([meeting.latitude, meeting.longitude])
    switch_to_host(organization.host)
    login_as user, scope: :user
    visit resource_locator(meeting).path
  end

  def open_tab(name)
    tab = find("li [data-controls='panel-#{name}']")
    tab.click unless tab["data-open"] == "true"
  end

  shared_examples "meeting attachments" do
    it "serves the photo and document through the expected endpoint" do
      open_tab("images")

      within "#panel-images" do
        image = find("img")
        link = find("a")

        expect(image[:src]).to include(expected_url_prefix)
        expect(image[:src]).not_to include(unexpected_url_prefix)
        expect(link[:href]).to include(expected_url_prefix)
        expect(link[:href]).not_to include(unexpected_url_prefix)

        page.document.synchronize do
          natural_width = page.evaluate_script("document.querySelector('#panel-images img').naturalWidth")

          raise Capybara::ExpectationNotMet, "The photo was not loaded from #{expected_url_prefix}" unless natural_width.to_i.positive?
        end
      end

      open_tab("documents")

      within "#panel-documents" do
        document_link = find(".documents__container a")

        expect(document_link[:href]).to include(expected_url_prefix)
        expect(document_link[:href]).not_to include(unexpected_url_prefix)
      end
    end
  end

  context "when the space is open" do
    let(:access_mode) { :open }

    context "with a public meeting" do
      it_behaves_like "meeting attachments"
    end

    context "with a private meeting" do
      let(:private_meeting) { true }
      let(:expected_url_prefix) { "/private_downloads/" }
      let(:unexpected_url_prefix) { "/rails/active_storage/" }

      it_behaves_like "meeting attachments"
    end

    context "with a transparent meeting" do
      let(:private_meeting) { true }
      let(:transparent) { true }

      it_behaves_like "meeting attachments"
    end
  end

  context "when the space is restricted" do
    let(:access_mode) { :restricted }
    let(:expected_url_prefix) { "/private_downloads/" }
    let(:unexpected_url_prefix) { "/rails/active_storage/" }

    context "with a public meeting" do
      it_behaves_like "meeting attachments"
    end

    context "with a private meeting" do
      let(:private_meeting) { true }

      it_behaves_like "meeting attachments"
    end

    context "with a transparent meeting" do
      let(:private_meeting) { true }
      let(:transparent) { true }

      it_behaves_like "meeting attachments"
    end
  end

  context "when the space is transparent" do
    let(:access_mode) { :transparent }

    context "with a public meeting" do
      it_behaves_like "meeting attachments"
    end

    context "with a private meeting" do
      let(:private_meeting) { true }
      let(:expected_url_prefix) { "/private_downloads/" }
      let(:unexpected_url_prefix) { "/rails/active_storage/" }

      it_behaves_like "meeting attachments"
    end

    context "with a transparent meeting" do
      let(:private_meeting) { true }
      let(:transparent) { true }

      it_behaves_like "meeting attachments"
    end
  end
end

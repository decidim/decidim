# frozen_string_literal: true

require "spec_helper"

describe "Search" do
  let(:organization) { create(:organization) }
  let(:term) { "dolorem" }

  before do
    switch_to_host(organization.host)
    visit decidim.root_path
  end

  it "has a topbar search form" do
    expect(page).to have_css(".main-bar__search")
  end

  context "when searching from the top bar" do
    before do
      within ".main-bar__search" do
        fill_in "term", with: term
        find("input#input-search").native.send_keys :enter
      end
    end

    it "is not indexable by crawlers" do
      expect(page.find('meta[name="robots"]', visible: :all)[:content]).to eq("noindex")
    end

    it "displays the results page" do
      expect(page).to have_current_path decidim.search_path, ignore_query: true
      expect(page).to have_text(/results for the search: "#{term}"/i)
      expect(page).to have_css(".filter-search.filter-container")
    end

    it "has all the resources to search" do
      within "#dropdown-menu-search" do
        expect(page).to have_text("All").once
        expect(page).to have_text("Participants").once
        expect(page).to have_text("Participatory processes").once
        expect(page).to have_text("Assemblies").once
        expect(page).to have_text("Conferences").once
        expect(page).to have_text("Initiatives").once
        expect(page).to have_text("Meetings").once
        expect(page).to have_text("Proposals").once
        expect(page).to have_text("Budgets").once
        expect(page).to have_text("Projects").once
        expect(page).to have_text("Debates").once
        expect(page).to have_text("Posts").once
        expect(page).to have_text("Comments").once
      end
    end
  end

  context "when the device is a mobile" do
    before do
      driven_by(:iphone)
      switch_to_host(organization.host)
      visit decidim.root_path
      click_on(id: "dc-dialog-accept")
      click_on(id: "main-dropdown-summary-mobile")
    end

    it "shows the mobile version of the search form" do
      expect(page).to have_css("#input-search-mobile")
    end
  end

  context "when filtering the results on a mobile" do
    before do
      driven_by(:iphone)
      switch_to_host(organization.host)
      visit decidim.search_path(term:)
      click_on(id: "dc-dialog-accept")
    end

    it "toggles the filters list" do
      expect(page).to have_css("#dropdown-menu-search", visible: :hidden)

      find_by_id("dropdown-trigger-search").click

      expect(page).to have_css("#dropdown-menu-search", visible: :visible)

      find_by_id("dropdown-trigger-search").click

      expect(page).to have_css("#dropdown-menu-search", visible: :hidden)
    end
  end

  context "when there is a malformed URL" do
    let(:participatory_space) { create(:participatory_process, :published, :with_phases, organization:) }
    let!(:proposal_component) { create(:proposal_component, participatory_space:) }
    let!(:proposals) { create_list(:proposal, 50, component: proposal_component) }

    before do
      proposals.each { |s| s.update(published_at: Time.current) }
    end

    it "displays the results page" do
      visit %{/search?filter[with_resource_type]=Decidim::Proposals::Proposal&page=2&per_page=#{Decidim::Paginable::OPTIONS.first}'"()%26%25<zzz><ScRiPt >alert("XSS")</ScRiPt>}

      expect(page).to have_text("100 results for the search")
      expect(page).to have_text("Results per page")
    end
  end

  context "when searching for users" do
    let!(:confirmed) { create_list(:user, 10, :confirmed, organization:) }
    let!(:unconfirmed) { create_list(:user, 5, organization:) }

    it "finds only the confirmed accounts" do
      visit "/search?filter[with_resource_type]=Decidim::User"

      expect(page).to have_text("10 results for the search")
      confirmed.each { |record| expect(page).to have_text(record.name) }
    end
  end
end

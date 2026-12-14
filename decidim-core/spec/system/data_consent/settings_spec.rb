# frozen_string_literal: true

require "spec_helper"

describe "Data consent" do
  let(:orga) { create(:organization) }
  let(:cookies_description) { "We use cookies on our website to improve the performance and content of the site" }

  before do
    switch_to_host(orga.host)
    visit decidim.root_path
  end

  context "when cookie dialog is shown" do
    it "user see the cookie policy" do
      within "#dc-dialog-wrapper" do
        expect(page).to have_text "Information about the cookies used on the website"
      end
    end

    it "user accepts the cookies and dialog is not shown anymore'" do
      expect(page).to have_text(cookies_description)

      within "#dc-dialog-wrapper" do
        click_on "Accept all"
      end

      expect(page).to have_no_text(cookies_description)

      visit decidim.root_path
      expect(page).to have_no_text(cookies_description)
    end

    it "keeps the focused element from being hidden behind the dialog" do
      dialog_height = page.evaluate_script("document.getElementById('dc-dialog-wrapper').offsetHeight")
      expect(dialog_height).to be_positive
      expect(page.evaluate_script("getComputedStyle(document.documentElement).scrollPaddingBottom")).to eq("#{dialog_height}px")
      expect(page.evaluate_script("getComputedStyle(document.body).paddingBottom")).to eq("#{dialog_height}px")

      within "#dc-dialog-wrapper" do
        click_on "Accept all"
      end

      expect(page).to have_no_text(cookies_description)
      expect(page.evaluate_script("getComputedStyle(document.documentElement).scrollPaddingBottom")).to eq("auto")
      expect(page.evaluate_script("getComputedStyle(document.body).paddingBottom")).not_to eq("#{dialog_height}px")
    end

    [[1280, 900], [390, 844]].each do |width, height|
      it "keeps the last link of the page above the dialog when it gets keyboard focus at #{width}x#{height}" do
        page.current_window.resize_to(width, height)
        footer_links = all("footer a")
        footer_links[-2].send_keys(:tab)

        expect(page.evaluate_script("document.activeElement === arguments[0]", footer_links.last)).to be(true)
        focused_bottom, dialog_top = page.evaluate_script(<<~JS)
          [document.activeElement.getBoundingClientRect().bottom, document.getElementById("dc-dialog-wrapper").getBoundingClientRect().top]
        JS
        expect(focused_bottom).to be <= dialog_top
      end
    end

    it "user rejects the cookies and dialog is not shown anymore'" do
      expect(page).to have_text(cookies_description)

      within "#dc-dialog-wrapper" do
        click_on "Accept only essential"
      end

      expect(page).to have_no_text(cookies_description)

      visit decidim.root_path
      expect(page).to have_no_text(cookies_description)
    end
  end

  context "when cookie modal is open" do
    before do
      within "#dc-dialog-wrapper" do
        click_on "Settings"
      end
    end

    it "shows cookie" do
      expect(page).to have_no_text("decidim-consent")
      expect(page).to have_no_text("Stores information about the cookies allowed by the user on this website")
      find("[data-id='essential'] [id^='accordion-trigger']").click
      expect(page).to have_text("decidim-consent")
      expect(page).to have_text("Stores information about the cookies allowed by the user on this website")
    end

    it "modal remembers users selection" do
      within "[data-id='analytics']" do
        find("label").click
      end
      click_on "Save settings"

      within "footer" do
        click_on "Cookie settings"
      end

      within "[data-id='analytics']" do
        expect(find("input", visible: :all).checked?).to be(true)
      end
      within "[data-id='marketing']" do
        expect(find("input", visible: :all).checked?).to be(false)
      end
      within "[data-id='preferences']" do
        expect(find("input", visible: :all).checked?).to be(false)
      end
    end
  end
end

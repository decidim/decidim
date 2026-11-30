# frozen_string_literal: true

shared_examples "a paginated collection" do |options|
  before do
    # Current path strips out the request parameters, use current_url when needed
    # Be aware that current_url can lead to flaky, use with caution
    if options&.dig(:url)
      visit current_url
    else
      visit current_path
    end
  end

  describe "Number of results per page" do
    it "lists #{Decidim::Paginable::OPTIONS.first} resources per page by default" do
      expect(page).to have_css(".table-list tbody tr", count: Decidim::Paginable::OPTIONS.first)
    end

    it "changes the number of results per page" do
      within "[data-pagination]" do
        page.find("details", text: Decidim::Paginable::OPTIONS.first.to_s).click
        click_on "50"
      end

      expect(page).to have_css(".table-list tbody tr", count: 50)
    end
  end
end

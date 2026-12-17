# frozen_string_literal: true

shared_examples "a paginated resource" do
  let(:collection_size) { 50 }

  before do
    visit_component
  end

  it "lists #{Decidim::Paginable::OPTIONS.first} resources per page by default" do
    expect(page).to have_css(resource_selector, count: Decidim::Paginable::OPTIONS.first)
    expect(page).to have_css("[data-pages] [data-page]", count: (collection_size.to_f / Decidim::Paginable::OPTIONS.first).ceil)
  end

  it "results per page can be changed from the selector" do
    expect(page).to have_css("[data-pagination]")

    within "[data-pagination]" do
      page.find("summary", text: Decidim::Paginable::OPTIONS.first.to_s).click
      click_on "50"
    end

    sleep 2
    expect(page).to have_css(resource_selector, count: collection_size)
    expect(page).to have_no_css("[data-pagination]")
  end
end

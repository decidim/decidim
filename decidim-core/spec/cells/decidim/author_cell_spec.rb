# frozen_string_literal: true

require "spec_helper"

describe Decidim::AuthorCell, type: :cell do
  subject { my_cell.call }

  controller Decidim::PagesController

  let(:my_cell) { cell("decidim/author", model) }
  let!(:organization) { build(:organization, tos_version: Time.current) }
  let(:user) { create(:user, :confirmed, organization:) }
  let(:model) { Decidim::UserPresenter.new(user) }

  context "when rendering a user" do
    it "renders a User author card" do
      expect(subject).to have_css("[data-author]")
    end

    context "when the user profile is not published" do
      let(:user) { create(:user, organization:) }

      it "does not render the author card" do
        expect(subject).to have_no_css("[data-author]")
      end
    end

    context "when the author is a dummy user (the anonymised author created by Decidim::Authorable)" do
      let(:organization) { create(:organization, tos_version: Time.current) }
      let(:resource) { create(:dummy_resource, organization:, author: create(:user, organization:)) }
      let(:model) { Decidim::UserPresenter.new(resource.author) }

      it "renders the author card without a profile link, as the dummy author does not have a profile" do
        expect(subject).to have_css("[data-author]")
        expect(subject).to have_no_css("a[href*='profiles']")
      end
    end

    context "and when this user is officialized" do
      let(:user) { create(:user, :confirmed, :officialized, organization:) }

      it "shows the officialization badge" do
        expect(subject).to have_xpath("//svg/use[contains(@href, 'ri-star-s-fill')]")
      end
    end
  end

  context "when rendering an official author card" do
    let(:model) { Decidim::Proposals::OfficialAuthorPresenter.new }

    it "renders a Official author card" do
      expect(subject).to have_css("[data-author]")
    end
  end
end

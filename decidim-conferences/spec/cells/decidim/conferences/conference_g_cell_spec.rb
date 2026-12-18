# frozen_string_literal: true

require "spec_helper"

module Decidim::Conferences
  describe ConferenceGCell, type: :cell do
    controller Decidim::Conferences::ConferencesController

    subject { cell("decidim/conferences/conference_g", model).call }

    let(:model) { create(:conference) }

    context "when rendering" do
      it "renders the card" do
        expect(subject).to have_text(translated_attribute(model.title))
      end

      it "renders the metadata" do
        expect(subject).to have_text(I18n.l(model.start_date.to_date, format: :decidim_with_month_name_short).to_s)
        expect(subject).to have_text(I18n.l(model.end_date.to_date, format: :decidim_with_month_name_short).to_s)
      end
    end

    context "when the conference has no dates" do
      let(:model) { create(:conference, start_date: nil, end_date: nil) }

      it "renders the card" do
        expect(subject).to have_text(translated_attribute(model.title))
        expect(subject).to have_no_css(".card__grid-metadata div")
      end
    end

    context "when the conference only has start_date" do
      let(:model) { create(:conference, end_date: nil) }

      it "renders the card" do
        expect(subject).to have_text(translated_attribute(model.title))
        expect(subject).to have_no_css(".card__grid-metadata div")
      end
    end

    context "when the conference only has end_date" do
      let(:model) { create(:conference, start_date: nil) }

      it "renders the card" do
        expect(subject).to have_text(translated_attribute(model.title))
        expect(subject).to have_no_css(".card__grid-metadata div")
      end
    end
  end
end

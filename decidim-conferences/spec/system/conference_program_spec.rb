# frozen_string_literal: true

require "spec_helper"

describe "Conference program" do
  include Decidim::TranslationsHelper

  let(:organization) { create(:organization) }
  let(:conference) { create(:conference, organization:) }
  let!(:component) do
    create(:component, manifest_name: :meetings, participatory_space: conference)
  end

  before do
    switch_to_host(organization.host)
  end

  context "when there are no meetings and directly accessing from URL" do
    it_behaves_like "a 404 page" do
      let(:target_path) { decidim_conferences.conference_conference_program_path(conference, component) }
    end
  end

  context "when there are no meeting and accessing from the conference homepage" do
    it "the menu link is not shown" do
      visit decidim_conferences.conference_path(conference)

      within "aside .conference__nav-container" do
        expect(page).to have_no_text(translated_attribute(component.name))
      end
    end
  end

  context "when the conference does not exist" do
    it_behaves_like "a 404 page" do
      let(:target_path) { decidim_conferences.conference_conference_program_path(conference_slug: 999_999_999, id: component.id) }
    end
  end

  context "when there are some conference meetings" do
    let!(:conference_speakers) { create_list(:conference_speaker, 3, :with_meeting, conference:, meetings_component: component) }
    let(:meetings) { Decidim::ConferenceMeeting.includes(:taxonomies, :scope, :category, :component).where(component:) }
    let(:taxonomy) { create(:taxonomy, parent: create(:taxonomy, organization:), organization:) }

    before do
      # Each meeting is updated one by one, so the validations read its associations
      # per record. The ones loaded with the collection are preloaded above; `author`
      # and `categorization` are polymorphic and cannot be eager loaded, so they are
      # read one by one by design.
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::ConferenceMeeting", :association => :author
      Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::ConferenceMeeting", :association => :categorization

      meetings.each { |meeting| meeting.update(taxonomies: [taxonomy]) }
      visit decidim_conferences.conference_conference_program_path(conference, component)
    end

    context "and accessing from the conference homepage" do
      context "when rendering" do
        it "the menu link is shown" do
          visit decidim_conferences.conference_path(conference)

          within "aside .conference__nav-container" do
            expect(page).to have_text(translated_attribute(component.name))
            click_on translated_attribute(component.name)
          end

          expect(page).to have_current_path decidim_conferences.conference_conference_program_path(conference, component)
        end
      end

      context "with enriched content" do
        before do
          meetings.last.update!(title: { en: "Meeting <strong>title</strong>" })
          visit current_path
        end

        it "displays the correct title" do
          expect(page).to have_text("Meeting title")
        end
      end
    end

    it "lists all conference meetings" do
      within "[data-conference-program-day]" do
        expect(page).to have_css("[data-conference-program-title]", count: 3)

        meetings.each do |meeting|
          expect(page).to have_text(ActionView::Base.full_sanitizer.sanitize(Decidim::ConferenceMeetingPresenter.new(meeting).title))
        end
      end
    end

    it "has the taxonomy name" do
      within "[data-conference-program-day]" do
        expect(page).to have_text(translated_attribute(taxonomy.name))
      end
    end
  end
end

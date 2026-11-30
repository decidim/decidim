# frozen_string_literal: true

require "spec_helper"

describe "Explore versions", versioning: true do
  include_context "with a component"
  let(:manifest_name) { "meetings" }

  let(:meeting_path) do
    decidim_participatory_process_meetings.meeting_path(
      participatory_process_slug: participatory_process.slug,
      component_id: component.id,
      id: meeting.id
    )
  end
  let!(:scope) { create(:scope, organization:) }
  let!(:meeting) do
    create(
      :meeting,
      :published,
      title: { I18n.locale => "My title" },
      component:,
      # PaperTrail can create an extra version if there is a questionnaire
      questionnaire: nil
    )
  end

  before do
    stub_geocoding_coordinates([meeting.latitude, meeting.longitude])
    Decidim.traceability.update!(
      meeting,
      "test suite",
      title: { en: "My updated title" }
    )
    visit meeting_path
  end

  context "when showing a version of a meeting that is hidden" do
    include_examples "a version of a hidden object" do
      let(:resource_path) { meeting_path }
      let(:hidden_object) { meeting }
    end
  end

  context "when visiting versions index" do
    before do
      click_on "see other versions"
    end

    it "lists all versions" do
      expect(page).to have_link("Version 1 of 2")
      expect(page).to have_link("Version 2 of 2")
    end
  end

  context "when showing version" do
    before do
      click_on "see other versions"
      click_on("Version 2 of 2")
    end

    it_behaves_like "accessible page"

    it "shows the version author and creation date" do
      within ".version__author" do
        expect(page).to have_text("test suite")
        expect(page).to have_text(Time.zone.today.strftime("%d/%m/%Y"))
      end
    end

    it "shows the changed attributes" do
      expect(page).to have_text("Changes at")

      within "#diff-for-title-english" do
        expect(page).to have_text("Title (English)")

        within ".diff > ul > .del" do
          expect(page).to have_text("My title")
        end

        within ".diff > ul > .ins" do
          expect(page).to have_text("My updated title")
        end
      end
    end
  end

  context "when showing a version while the versions list is loaded" do
    before do
      click_on "see other versions"
    end

    it "eager loads the version's item instead of lazy loading it" do
      queries = []
      callback = lambda do |_name, _start, _finish, _id, payload|
        queries << payload unless payload[:name] == "SCHEMA"
      end

      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
        click_on("Version 2 of 2")
      end

      expect(page).to have_text("Changes at")

      # Bullet reports `PaperTrail::Version => [:item]` because the versions are loaded as a
      # collection and the `item` association of the displayed version is then fetched with its
      # own query, when the diff cell asks for it. Eager loading keeps that query together with
      # the collection load, so the item query must follow the versions query directly instead of
      # happening during the rendering.
      names = queries.map { |payload| payload[:name] }
      versions_query_index = names.index("PaperTrail::Version Load")

      expect(versions_query_index).not_to be_nil
      expect(names[versions_query_index + 1]).to eq("Decidim::Meetings::Meeting Load")
    end
  end
end

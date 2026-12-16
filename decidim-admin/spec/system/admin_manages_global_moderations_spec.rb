# frozen_string_literal: true

require "spec_helper"

describe "Admin manages global moderations" do
  let!(:user) do
    create(
      :user,
      :confirmed,
      :admin,
      organization:
    )
  end
  let(:organization) { current_component.organization }
  let(:current_component) { create(:component) }
  let!(:reportables) { create_list(:dummy_resource, 2, component: current_component) }
  let(:participatory_space_path) do
    decidim_admin.moderations_path
  end
  let(:resource_controller) { Decidim::Admin::GlobalModerationsController }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  include_context "with filterable context"

  context "when displaying the counter" do
    let!(:reportables) { create_list(:dummy_resource, 4, component: current_component) }
    let!(:moderations) do
      reportables.first(3).map do |reportable|
        moderation = create(:moderation, reportable:, report_count: 1, reported_content: reportable.reported_searchable_content_text)
        create(:report, moderation:)
        moderation
      end
    end
    let!(:moderation) { moderations.first }
    let!(:hidden_moderations) do
      moderation = create(:moderation, reportable: reportables.last, report_count: 3, reported_content: reportables.last.reported_searchable_content_text, hidden_at: Time.current)
      create_list(:report, 3, moderation:, reason: :spam)
      [moderation]
    end

    it "displays the right count" do
      visit decidim_admin.moderations_path

      within_admin_sidebar_menu do
        expect(page).to have_css("span.component-counter", visible: :visible)
        expect(page).to have_css("span", text: (reportables.size - hidden_moderations.size))
      end
    end
  end

  context "when displaying the user counter" do
    let!(:reported_user) { create(:user, :confirmed, organization:) }
    let!(:moderation) { create(:user_moderation, user: reported_user, report_count: 1) }
    let!(:reportables) { create(:user_report, moderation:, user:, reason: "spam") }

    context "when displaying the user counter" do
      it "cannot see user menu counter for resources" do
        visit decidim_admin.moderations_path

        within_admin_sidebar_menu do
          expect(page).to have_css("span.component-counter", visible: :visible)
          expect(page).to have_css("span", text: "0")
        end
      end

      it "can see user menu counter" do
        visit decidim_admin.moderations_path

        within_admin_sidebar_menu do
          expect(page).to have_css("span.component-counter", visible: :visible, count: 2)
          expect(page).to have_css("span", text: "1")
        end
      end
    end
  end

  it "can see menu counter" do
    visit decidim_admin.moderations_path

    within_admin_sidebar_menu do
      expect(page).to have_css("span.component-counter", visible: :visible)
    end
  end

  it_behaves_like "manage moderations" do
    let(:moderations_link_text) { "Global moderations" }
    let(:moderations_link_in_admin_menu) { false }
  end

  it_behaves_like "sorted moderations" do
    let!(:reportables) { create_list(:dummy_resource, 27, component: current_component) }
    let(:moderations_link_text) { "Global moderations" }
    let(:moderations_link_in_admin_menu) { false }
  end

  context "when on hidden moderations path" do
    let!(:hidden_moderations) do
      moderation = create(:moderation, reportable: reportables.last, report_count: 3, reported_content: reportables.last.reported_searchable_content_text, hidden_at: Time.current)
      create_list(:report, 3, moderation:, reason: :spam)
      [moderation]
    end
    let!(:hidden_moderation) { hidden_moderations.first }

    before do
      visit decidim_admin.moderations_path(hidden: true)
    end

    it "can be filtered by id" do
      search_by_text(hidden_moderation.reportable.id)
      expect(page).to have_css("tbody tr", count: 1)
    end
  end

  context "when the hidden list shows commented resources" do
    # Tables the index view reads for every row it renders, with the column a row-by-row read
    # filters by: the reported comment (`reportable`) by its `id`, and its `reports` by the
    # `decidim_moderation_id` foreign key.
    let(:row_read_tables) { { "decidim_comments_comments" => "id", "decidim_reports" => "decidim_moderation_id" } }

    # Two components in two different spaces, so the rows read the component and the
    # participatory space of more than one record.
    let(:participatory_space) { create(:participatory_process, organization:) }
    let(:other_participatory_space) { create(:assembly, organization:) }
    let(:components) { [create(:dummy_component, participatory_space:), create(:dummy_component, participatory_space: other_participatory_space)] }

    let(:reportables) { components.flat_map { |component| create_list(:dummy_resource, 2, component:) } }

    # Two reported comments per resource: the hidden list renders eight rows, and every row
    # reads the polymorphic `reportable`, its `reports`, and the `component` and its
    # `participatory_space` used for the space title and the link to the reported content.
    let(:moderations) do
      reportables.flat_map do |reportable|
        create_list(:comment, 2, commentable: reportable).map do |comment|
          moderation = create(:moderation, reportable: comment, report_count: 1, hidden_at: Time.current)
          create(:report, moderation:)
          moderation
        end
      end
    end

    # A trashed resource is not rendered, so its reports must not be loaded for it.
    let(:trashed_reportable) { create(:dummy_resource, component: components.first) }
    let(:trashed_moderation) do
      moderation = create(:moderation, reportable: trashed_reportable, report_count: 1, hidden_at: Time.current)
      create(:report, moderation:)
      trashed_reportable.destroy
      moderation
    end

    # Private: the queries that read a single record by the `row_read_tables` column, which is
    #            how a row-by-row read looks; a batch load filters the whole set with `IN`.
    def single_record_queries(&)
      queries = []
      callback = lambda do |_name, _started, _finished, _unique_id, payload|
        sql = payload[:sql]
        table = sql[/FROM "([^"]+)"/, 1]
        column = row_read_tables[table]
        queries << table if column && sql.include?("\"#{table}\".\"#{column}\" = ")
      end
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)
      queries
    end

    before do
      moderations
      trashed_moderation
    end

    it "renders one row per reported comment of the commented resources" do
      visit decidim_admin.moderations_path(hidden: true)

      expect(page).to have_css("tbody tr[data-id]", count: moderations.size)
      expect(page).to have_no_css("tbody tr[data-id=\"#{trashed_moderation.id}\"]")
      # The rows show the space each reported comment belongs to.
      within "tbody" do
        expect(page).to have_text(participatory_space.class.model_name.human)
        expect(page).to have_text(other_participatory_space.class.model_name.human)
      end
    end

    it "loads the associations the view reads for every row in a single query" do
      expect(single_record_queries { visit decidim_admin.moderations_path(hidden: true) }).to be_empty
    end

    it "does not report an unoptimized query for the rows the view renders", driver: :rack_test do
      # Bullet registers the objects loaded during a request in the state started by
      # `Bullet.start_request`; with the browser driver the request is served in another
      # thread, where that state is never active, so nothing is detected. Start the
      # tracking after the factories have run, so the objects loaded by the request are
      # evaluated on their own instead of as records created one by one.
      Bullet.start_request

      visit decidim_admin.moderations_path(hidden: true)

      expect(Bullet.text_notifications).to be_empty
    end
  end

  context "when un-reporting reported participant" do
    let!(:reported_user) { create(:user, :confirmed, organization:) }
    let!(:moderation) { create(:user_moderation, user: reported_user, report_count: 1) }
    let!(:report) { create(:user_report, moderation:, user:, reason: "spam") }

    it "unreports a reported participant" do
      visit decidim_admin.moderated_users_path

      within "tr[data-id=\"#{moderation.id}\"]" do
        find("button[data-controller='dropdown']").click
        click_on "Undo the report"
      end

      expect(page).to have_callout("Resource successfully unreported.")
    end
  end

  context "when performing bulk actions" do
    let!(:reportables) { create_list(:dummy_resource, 4, component: current_component) }
    let!(:moderations) do
      reportables.first(3).map do |reportable|
        moderation = create(:moderation, reportable:, report_count: 1, reported_content: reportable.reported_searchable_content_text)
        create(:report, moderation:)
        moderation
      end
    end
    let!(:moderation) { moderations.first }
    let!(:hidden_moderations) do
      moderation = create(:moderation, reportable: reportables.last, report_count: 3, reported_content: reportables.last.reported_searchable_content_text, hidden_at: Time.current)
      create_list(:report, 3, moderation:, reason: :spam)
      [moderation]
    end

    it "hides the selected reported content" do
      visit decidim_admin.moderations_path
      click_on "Not hidden"
      find_by_id("moderations_bulk").set(true)
      expect(page).to have_text("Reported content 3")
      click_on "Actions"
      within "#js-bulk-actions-dropdown" do
        click_on "Hide"
      end
      expect(page).to have_text("Hide selected resources")
      click_on "Hide selected resources"
      expect(page).to have_text("Resources successfully hidden")
    end

    it "unreports the selected reported content" do
      visit decidim_admin.moderations_path
      find_by_id("moderations_bulk").set(true)
      expect(page).to have_text("Reported content 3")
      click_on "Actions"
      within "#js-bulk-actions-dropdown" do
        click_on "Undo the report"
      end
      expect(page).to have_text("Unreport selected resources")
      click_on "Unreport selected resources"
      expect(page).to have_text("Resources successfully unreported")
    end

    it "unhides the selected reported content" do
      visit decidim_admin.moderations_path
      click_on "Hidden"
      find_by_id("moderations_bulk").set(true)
      expect(page).to have_text("Reported content 1")
      click_on "Actions"
      within "#js-bulk-actions-dropdown" do
        click_on "Undo the hide"
      end
      expect(page).to have_text("Unhide selected resources")
      click_on "Unhide selected resources"
      expect(page).to have_text("Resources successfully unhidden")
    end

    context "when unhides the moderation" do
      context "when the resource parent is hidden" do
        let(:comment) { create(:comment, commentable: hidden_moderations.first.reportable, author: user) }
        let!(:comment_moderation) { create(:moderation, reportable: comment, report_count: 1, hidden_at: Time.current) }

        it "redirects hidden moderations path with alert" do
          visit decidim_admin.moderations_path
          click_on "Hidden"

          within "tr", text: "Dummy resource" do
            find("button[data-controller='dropdown']").click
            expect(page).to have_link("Undo the hide")
          end
          within "tr", text: "Comment" do
            find("button[data-controller='dropdown']").click
            expect(page).to have_no_link("Unhide")
          end

          find(".dropdown__button-disabled").hover

          expect(page).to have_css("p", text: "You cannot unhide this resource because its parent is still hidden.", visible: :all)
        end
      end
    end
  end

  context "when a reported comment contains an encoded HTML injection" do
    let!(:comment) { create(:comment, commentable: reportables.first, body: "&lt;img src=x onerror=alert(1)&gt;") }
    let!(:moderation) { create(:moderation, reportable: comment, report_count: 1, reported_content: comment.reported_searchable_content_text) }
    let!(:report) { create(:report, moderation:) }

    it "renders the injection as text" do
      visit decidim_admin.moderations_path

      expect(page).to have_no_css("img[onerror]")
      expect(page.body).to include("&amp;lt;img src=x onerror=alert(1)&amp;gt;")
    end
  end
end

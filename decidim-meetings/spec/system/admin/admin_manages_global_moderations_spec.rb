# frozen_string_literal: true

require "spec_helper"

describe "Admin manages global moderations for commented meetings" do
  # Tables the index view reads for every row it renders, with the column a row-by-row read
  # filters by: the reported comment (`reportable`) by its `id`, and its `reports` by the
  # `decidim_moderation_id` foreign key.
  let(:row_read_tables) { { "decidim_comments_comments" => "id", "decidim_reports" => "decidim_moderation_id" } }

  let(:organization) { create(:organization) }
  let(:admin) { create(:user, :confirmed, :admin, organization:) }
  let(:participatory_space) { create(:participatory_process, organization:) }
  let(:other_participatory_space) { create(:assembly, organization:) }

  # Two components in two different spaces, so the rows read the component and the
  # participatory space of more than one record.
  let(:components) do
    [create(:meeting_component, participatory_space:), create(:meeting_component, participatory_space: other_participatory_space)]
  end

  let(:meetings) { components.flat_map { |component| create_list(:meeting, 2, component:) } }

  # Two reported comments per meeting: the hidden list renders eight rows, and every row
  # reads the polymorphic `reportable`, its `reports`, and the `participatory_space` and
  # `component` used for the space title and the link to the reported content.
  let(:hidden_moderations) do
    meetings.flat_map do |meeting|
      create_list(:comment, 2, commentable: meeting).map do |comment|
        moderation = create(:moderation, reportable: comment, report_count: 1, hidden_at: Time.current)
        create(:report, moderation:)
        moderation
      end
    end
  end

  # A trashed meeting is not rendered, so its reports must not be loaded for it.
  let(:trashed_meeting) { create(:meeting, component: components.first) }
  let(:trashed_meeting_moderation) do
    moderation = create(:moderation, reportable: trashed_meeting, report_count: 1, hidden_at: Time.current)
    create(:report, moderation:)
    trashed_meeting.destroy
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
    hidden_moderations
    trashed_meeting_moderation
    switch_to_host(organization.host)
    login_as admin, scope: :user
  end

  it "renders one row per reported comment of the commented meetings" do
    visit decidim_admin.moderations_path(hidden: true)

    expect(page).to have_css("tbody tr[data-id]", count: hidden_moderations.size)
    expect(page).to have_no_css("tbody tr[data-id=\"#{trashed_meeting_moderation.id}\"]")
    # The rows show the space each reported comment belongs to.
    within "tbody" do
      expect(page).to have_text(participatory_space.class.model_name.human)
      expect(page).to have_text(other_participatory_space.class.model_name.human)
    end
  end

  it "loads the associations the view reads for every row in a single query" do
    expect(single_record_queries { visit decidim_admin.moderations_path(hidden: true) }).to be_empty
  end

  context "when the request runs in the thread that tracks it, so Bullet can report it" do
    # Bullet registers the objects loaded during a request in the state started by
    # `Bullet.start_request`; with the browser driver the request is served in another
    # thread, where that state is never active, so nothing is detected.
    it "does not report an unoptimized query for the rows the view renders", driver: :rack_test do
      # Start the tracking after the factories have run, so the objects loaded by the
      # request are evaluated on their own instead of as records created one by one.
      Bullet.start_request

      visit decidim_admin.moderations_path(hidden: true)

      expect(Bullet.text_notifications).to be_empty
    end
  end
end

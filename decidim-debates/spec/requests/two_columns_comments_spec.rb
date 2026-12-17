# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Debate show with the two columns comments visualization" do
  let(:organization) { create(:organization) }
  let(:component) { create(:debates_component, organization:) }
  let(:debate) { create(:debate, :ongoing_ama, component:, comments_layout: :two_columns) }
  let(:request_path) { Decidim::EngineRouter.main_proxy(component).debate_path(debate) }

  let!(:comments_in_favor) { create_list(:comment, 2, :in_favor, commentable: debate) }
  let!(:comments_against) { create_list(:comment, 2, :against, commentable: debate) }
  let!(:hidden_comment) { create(:comment, :against, :moderated, commentable: debate) }

  # Collect the SQL executed for the block, ignoring cached queries and schema loads.
  def count_queries(&)
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:cached] || payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)

    queries
  end

  # Filter the collected queries to plain selects on the given table.
  def table_queries(queries, table)
    queries.grep(/^SELECT "#{table}"\.\* FROM "#{table}"/)
  end

  # Return the N+1 associations Bullet flags during the block without raising, so the code's own
  # rendering can be checked against the reported comment-moderation N+1.
  def bullet_reports(&)
    previous = Bullet.n_plus_one_query_enable?
    Bullet.n_plus_one_query_enable = true
    Bullet.start_request
    yield
    Bullet.text_notifications.join("\n")
  ensure
    Bullet.end_request
    Bullet.n_plus_one_query_enable = previous
  end

  # Run the block inside a tracked Bullet request and raise the unoptimized-query error when an
  # association is read per record, so the reported N+1 can be caught.
  def bullet_error(&)
    previous = Bullet.n_plus_one_query_enable?
    Bullet.n_plus_one_query_enable = true
    Bullet.profile(&)
  ensure
    Bullet.n_plus_one_query_enable = previous
  end

  # Request the debate show page for its organization.
  def visit_debate_show
    get(request_path, headers: { "HOST" => organization.host })
  end

  it "renders the comments in the two columns" do
    visit_debate_show

    expect(response).to have_http_status(:ok)

    html = response.parsed_body
    expect(html.css(".comments-two-columns")).not_to be_empty

    in_favor = html.css(".comments-section__in-favor").first.text
    against = html.css(".comments-section__against").first.text
    comments_in_favor.each { |comment| expect(in_favor).to include(comment.body["en"]) }
    comments_against.each { |comment| expect(against).to include(comment.body["en"]) }

    # The hidden comment reads its moderation, which is the association the N+1 was reported for
    expect(html.css(".comments-section__against .comment__moderated").size).to eq(1)
  end

  it "renders the page without a bullet N+1 for the associations the comment cells read" do
    # Resolve the route path outside the tracked request, so this measures only the comment cells'
    # reads. With the associations eager loaded, the render must produce no N+1.
    path = request_path
    expect(bullet_reports { get(path, headers: { "HOST" => organization.host }) }).to be_empty
  end

  it "catches the bullet error for the comment moderation N+1 when it is not eager loaded" do
    # Reading the moderation per comment is the reported N+1; the load and reads must be inside the
    # tracked request, otherwise Bullet flags nothing.
    expect do
      bullet_error do
        comments = Decidim::Comments::Comment.where(commentable: debate).to_a
        comments.each(&:moderation)
      end
    end.to raise_error(Bullet::Notification::UnoptimizedQueryError, /Decidim::Comments::Comment => \[:moderation\]/)
  end

  it "eager loads the associations the comment cells read instead of querying them per comment" do
    few_queries = count_queries { visit_debate_show }

    create_list(:comment, 4, :against, commentable: debate)

    many_queries = count_queries { visit_debate_show }

    # Query counts for the tables the comment cells read must not grow with the number of comments:
    # they must be eager loaded, otherwise each comment lazy-loads them (the reported N+1).
    %w(decidim_moderations decidim_debates_debates decidim_users).each do |table|
      expect(table_queries(many_queries, table).size).to eq(table_queries(few_queries, table).size)
    end
  end
end

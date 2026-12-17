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

  def count_queries(&)
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:cached] || payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)

    queries
  end

  def table_queries(queries, table)
    queries.grep(/^SELECT "#{table}"\.\* FROM "#{table}"/)
  end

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

  it "eager loads the associations the comment cells read instead of querying them per comment" do
    few_queries = count_queries { visit_debate_show }

    create_list(:comment, 4, :against, commentable: debate)

    many_queries = count_queries { visit_debate_show }

    # The comment cells read the moderation (the hidden state), the commentable and the root
    # commentable for every comment. Those associations must be part of the eager loaded set, so
    # the number of queries for their tables does not grow with the number of comments rendered.
    # When they are lazy loaded, the number grows with the comments, which is the N+1 reported as
    # `USE eager loading detected: Decidim::Comments::Comment => [:moderation]` on this page.
    %w(decidim_moderations decidim_debates_debates decidim_users).each do |table|
      expect(table_queries(many_queries, table).size).to eq(table_queries(few_queries, table).size)
    end
  end
end

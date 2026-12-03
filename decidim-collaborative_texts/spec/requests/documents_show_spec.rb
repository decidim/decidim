# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Collaborative texts document show" do
  let(:component) { create(:collaborative_text_component) }
  let(:organization) { component.organization }

  def count_queries
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

    queries
  end

  def queries_for(queries, table)
    queries.grep(/FROM "#{table}"/)
  end

  def render_show(document)
    get Decidim::EngineRouter.main_proxy(component).document_path(document), headers: { "HOST" => organization.host }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css(".author").size).to eq(document.coauthorships.size)
  end

  def document_with_authors(count)
    create(
      :collaborative_text_document,
      :published,
      component:,
      users: create_list(:user, count, :confirmed, avatar: nil, organization:)
    )
  end

  it "eager loads the coauthorship authors instead of querying them per coauthor" do
    few = document_with_authors(1)
    many = document_with_authors(3)

    few_queries = count_queries { render_show(few) }
    many_queries = count_queries { render_show(many) }

    expect(queries_for(many_queries, "decidim_users").size).to eq(queries_for(few_queries, "decidim_users").size)
    expect(queries_for(many_queries, "active_storage_attachments").size).to eq(queries_for(few_queries, "active_storage_attachments").size)
  end
end

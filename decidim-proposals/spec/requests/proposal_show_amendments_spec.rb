# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Proposal show with amendments" do
  let(:component) { create(:proposal_component, :with_amendments_enabled) }
  let(:organization) { component.participatory_space.organization }
  let(:user) { create(:user, :confirmed, organization:) }
  let(:proposal) { create(:proposal, component:, skip_injection: true) }

  before do
    login_as user, scope: :user
  end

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

  def render_show(amendments_count)
    get(Decidim::EngineRouter.main_proxy(component).proposal_path(proposal), headers: { "HOST" => organization.host })

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css("#amendment-list .card__list").size).to eq(amendments_count)
  end

  it "eager loads the component and the taxonomies for the emendations instead of querying them per emendation" do
    create_list(:proposal_amendment, 2, amendable: proposal)
    few_queries = count_queries { render_show(2) }

    create_list(:proposal_amendment, 2, amendable: proposal)
    many_queries = count_queries { render_show(4) }

    expect(queries_for(many_queries, "decidim_components").size).to eq(queries_for(few_queries, "decidim_components").size)
    expect(queries_for(many_queries, "decidim_taxonomies").size).to eq(queries_for(few_queries, "decidim_taxonomies").size)
  end
end

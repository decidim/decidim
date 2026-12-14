# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Surveys index" do
  let(:component) { create(:surveys_component) }
  let(:organization) { component.participatory_space.organization }
  let(:request_path) { Decidim::EngineRouter.main_proxy(component).surveys_path(component_id: component.id) }

  # The route constraint eager loads the participatory process and its blobs,
  # which is unrelated to the queries this spec counts.
  before do
    Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::ParticipatoryProcess", association: :attachments
    Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :variant_records
    Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :preview_image_attachment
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

  def render_index(surveys_count)
    get(request_path, headers: { "HOST" => organization.host })

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css(".card__list").size).to eq(surveys_count)
  end

  it "eager loads the surveys associations instead of querying them per survey" do
    create_list(:survey, 2, :published, :allow_responses, component:)
    few_queries = count_queries { render_index(2) }

    create_list(:survey, 2, :published, :allow_responses, component:)
    many_queries = count_queries { render_index(4) }

    expect(queries_for(many_queries, "decidim_components").size).to eq(queries_for(few_queries, "decidim_components").size)
    expect(queries_for(many_queries, "decidim_forms_questionnaires").size).to eq(queries_for(few_queries, "decidim_forms_questionnaires").size)
  end
end

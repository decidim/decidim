# frozen_string_literal: true

require "spec_helper"

shared_examples "a version of a hidden object" do
  before do
    visit resource_path
    click_on "see other versions"
    click_on("Version 1 of #{hidden_object.reload.versions.size}")
  end

  around do |example|
    previous = Capybara.raise_server_errors

    Capybara.raise_server_errors = false
    example.run
    Capybara.raise_server_errors = previous
  end

  it "shows an error page" do
    expect(page).to have_text("Changes at")

    create(:moderation, reportable: hidden_object, hidden_at: 1.day.ago)

    visit current_path

    expect(page).to have_text(ActiveRecord::RecordNotFound)
  end
end

shared_context "versions controller resource" do
  let(:base_params) do
    if resource.is_a?(Decidim::Participable)
      { :"#{resource.model_name.singular_route_key}_slug" => resource.slug, :locale => I18n.locale }
    else
      { :"#{resource.model_name.singular_route_key}_id" => resource.id }
    end
  end

  before do
    request.env["decidim.current_organization"] = resource.organization

    if resource.is_a?(Decidim::HasComponent)
      request.env["decidim.current_participatory_space"] = resource.participatory_space
      request.env["decidim.current_component"] = resource.component
    end
  end
end

# The URL of the version shown by a versions controller, ready to be requested.
#
# Requires a `resource` belonging to a component.
shared_context "versions controller request resource" do
  let(:version_number) { resource.versions.count }

  let(:version_path) do
    route_helper = "#{resource.model_name.element}_version_path"

    Decidim::EngineRouter.main_proxy(resource.component).send(route_helper, resource, version_number)
  end

  before do
    host! resource.organization.host
  end
end

# The `item` association of the displayed version must be eager loaded together with the
# versions collection. Request specs cannot inspect the records the controller loaded, so the
# eager loading is verified through the queries the request issues.
#
# Requires a `resource` that has more than one version.
shared_examples "versions controller eager loading the version's item" do
  include_context "versions controller request resource"

  it "eager loads the version's item instead of lazy loading it" do
    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload unless payload[:name] == "SCHEMA"
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      get version_path
    end

    expect(response).to have_http_status(:ok)

    names = queries.map { |payload| payload[:name] }
    versions_query_index = names.index("PaperTrail::Version Load")

    expect(versions_query_index).not_to be_nil

    # Bullet reports `PaperTrail::Version => [:item]` as an N+1 query when the versions are
    # loaded as a collection and the `item` association of the displayed version is then fetched
    # with its own query, when the diff cell asks for it. Eager loading keeps that query together
    # with the collection load, so the item query must follow the versions query directly instead
    # of happening during the rendering.
    expect(names[versions_query_index + 1]).to eq("#{resource.class.name} Load")
  end
end

shared_examples "versions controller" do
  include_context "versions controller resource"

  describe "GET show" do
    context "with an existing version" do
      it "returns a HTTP 200" do
        get :show, params: base_params.merge(id: 1)

        expect(response).to have_http_status(:ok)
      end
    end

    context "when the resource does not exist" do
      it "raises a routing error" do
        expect do
          get :show, params: base_params.merge(id: 999_999_999)
        end.to raise_error(ActionController::RoutingError)
      end
    end
  end
end

# The versions of a resource must be readable with the same `:read` permission
# as the resource itself. This ensures that a resource that is hidden, private,
# deleted or unpublished cannot be reached through its versions.
#
# Requires a `resource` that is not readable through its public `:read`
# permission.
shared_examples "versions controller denying unreadable resources" do
  include_context "versions controller resource"

  it "does not expose the versions" do
    get :show, params: base_params.merge(id: 1)

    expect(response).not_to have_http_status(:ok)
  rescue ActiveRecord::RecordNotFound
    # The resource is filtered out before the permission is evaluated.
  end
end

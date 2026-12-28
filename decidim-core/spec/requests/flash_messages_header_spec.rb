# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Flash messages header" do
  let(:organization) { create(:organization) }
  let(:routes) { Decidim::Core::Engine.routes.url_helpers }

  before { host! organization.host }

  it "does not mark the pages without flash messages" do
    get routes.root_path

    expect(response).to have_http_status(:ok)
    expect(response.headers["X-Decidim-Flash"]).to be_nil
  end

  it "marks the pages that display flash messages" do
    get routes.account_path
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("You need to log in or create an account before continuing.")
    expect(response.headers["X-Decidim-Flash"]).to eq("true")
  end
end

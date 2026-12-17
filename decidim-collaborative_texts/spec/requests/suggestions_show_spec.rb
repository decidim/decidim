# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Collaborative texts suggestion show" do
  let(:component) { create(:collaborative_text_component) }
  let(:organization) { component.organization }
  let(:user) { create(:user, :confirmed, organization:) }
  let(:document) { create(:collaborative_text_document, :published, component:, body: "<p>Original</p>") }
  let(:version) { create(:collaborative_text_version, document:) }
  let(:router) { Decidim::EngineRouter.main_proxy(component) }

  let!(:addition) do
    create(
      :collaborative_text_suggestion,
      document_version: version,
      changeset: { firstNode: "1", lastNode: "1", replace: ["<p>Added</p>"] }
    )
  end
  let!(:removal) do
    create(
      :collaborative_text_suggestion,
      document_version: version,
      changeset: { firstNode: "1", lastNode: "1", original: ["<p>Original</p>"], replace: [] }
    )
  end
  let!(:replacement) do
    create(
      :collaborative_text_suggestion,
      document_version: version,
      changeset: { firstNode: "1", lastNode: "1", original: ["<p>Original</p>"], replace: ["<p>Replacement</p>"] }
    )
  end

  before { login_as user, scope: :user }

  it "exposes the sanitized changeset only on the selected suggestion" do
    {
      addition => { "replace" => ["<p>Added</p>"] },
      removal => { "original" => ["<p>Original</p>"], "replace" => [] },
      replacement => { "original" => ["<p>Original</p>"], "replace" => ["<p>Replacement</p>"] }
    }.each do |selected, changeset|
      get router.suggestion_path(selected), params: { full: true }, headers: { "HOST" => organization.host }

      expect(response).to have_http_status(:ok)
      selected_card = response.parsed_body.at_css(".collaborative-texts-interaction-suggestion.is-selected")
      expect(JSON.parse(selected_card["data-collaborative-texts-changeset"])).to eq(changeset)
      expect(response.parsed_body.css(".collaborative-texts-interaction-suggestion:not(.is-selected)[data-collaborative-texts-changeset]")).to be_empty
    end
  end
end

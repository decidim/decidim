# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Proposals versions", versioning: true do
  let(:component) { create(:proposal_component) }
  let!(:proposal) { create(:proposal, body: { en: "One liner body" }, component:) }

  before do
    Decidim.traceability.update!(proposal, "test suite", body: { en: "Updated body" })
  end

  it_behaves_like "versions controller eager loading the version's item" do
    let(:resource) { proposal }
  end
end

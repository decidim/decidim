# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Debates versions", versioning: true do
  let(:component) { create(:debates_component) }
  let!(:debate) { create(:debate, component:) }

  before do
    Decidim.traceability.update!(debate, "test suite", title: { en: "New title" })
  end

  it_behaves_like "versions controller eager loading the version's item" do
    let(:resource) { debate }
  end
end

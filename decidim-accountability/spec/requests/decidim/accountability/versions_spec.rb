# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Accountability versions", versioning: true do
  let(:component) { create(:accountability_component) }
  let!(:result) { create(:result, progress: 25.0, component:) }

  before do
    Decidim.traceability.update!(result, "test suite", progress: 50.0)
  end

  it_behaves_like "versions controller eager loading the version's item" do
    let(:resource) { result }
  end
end

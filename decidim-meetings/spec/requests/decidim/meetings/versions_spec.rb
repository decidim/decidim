# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Meetings versions", versioning: true do
  let(:component) { create(:meeting_component) }
  let!(:meeting) do
    create(
      :meeting,
      :published,
      title: { en: "My title" },
      component:,
      # PaperTrail can create an extra version if there is a questionnaire
      questionnaire: nil
    )
  end

  before do
    Decidim.traceability.update!(meeting, "test suite", title: { en: "My updated title" })
  end

  it_behaves_like "versions controller eager loading the version's item" do
    let(:resource) { meeting }
  end
end

# frozen_string_literal: true

require "spec_helper"

describe "Admin manages conferences" do
  include_context "when admin administrating a conference"
  include_context "with taxonomy filters context"

  let(:participatory_space_manifests) { ["conferences"] }
  let!(:another_taxonomy_filter) { create(:taxonomy_filter, root_taxonomy: another_root_taxonomy, participatory_space_manifests:) }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
    visit decidim_admin_conferences.conferences_path
  end

  it_behaves_like "manage conferences"
  it_behaves_like "manage diplomas"

  describe "listing conferences" do
    let(:model_name) { conference.class.model_name }
    let(:resource_controller) { Decidim::Conferences::Admin::ConferencesController }

    it_behaves_like "filtering collection by published/unpublished"
  end

  context "when creating a conference" do
    before { click_on "New conference" }

    it_behaves_like "an admin form with unsaved changes", ".new_conference", "conference_title_en", "Conferences"
  end
end

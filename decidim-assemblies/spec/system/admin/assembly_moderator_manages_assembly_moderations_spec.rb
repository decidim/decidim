# frozen_string_literal: true

require "spec_helper"

describe "Assembly moderator manages assembly moderations" do
  include_context "when assembly moderator administrating an assembly"

  let(:current_component) { create(:component, participatory_space: assembly) }
  let(:author) { create(:user, :malicious, :confirmed, organization: current_component.organization) }
  let!(:reportables) { create_list(:dummy_resource, 2, author:, component: current_component) }
  let(:participatory_space_path) do
    decidim_admin_assemblies.moderations_path(assembly)
  end

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  it_behaves_like "manage moderations"

  it_behaves_like "sorted moderations" do
    let!(:reportables) { create_list(:dummy_resource, Decidim::Paginable::OPTIONS.first + 2, component: current_component) }
  end
end

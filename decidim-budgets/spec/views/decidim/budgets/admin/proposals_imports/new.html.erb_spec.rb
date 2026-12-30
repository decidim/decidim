# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Budgets
    describe "decidim/budgets/admin/proposals_imports/new" do
      let(:component) { create(:budgets_component) }
      let(:budget) { create(:budget, component:) }
      let(:form) do
        Admin::ProjectImportProposalsForm.new.with_context(
          current_component: component,
          current_participatory_space: component.participatory_space
        )
      end

      before do
        create(:proposal_component, participatory_space: component.participatory_space)

        view.extend DecidimFormHelper

        assign(:form, form)
        allow(view).to receive(:append_javascript_pack_tag)
        allow(view).to receive(:add_decidim_page_title)
        allow(view).to receive(:budget).and_return(budget)
        allow(view).to receive(:budget_proposals_import_path).and_return("/import")
        allow(view).to receive(:component_statuses_proposals_import_path).and_return("/statuses")
      end

      it "translates the label of the origin component" do
        I18n.with_locale(:ca) { render }

        label = I18n.t("decidim.budgets.admin.proposals_imports.new.origin_component_id", locale: :ca)
        expect(rendered).to have_field(label, type: "select")
        expect(rendered).to have_no_text("Origin component")
      end
    end
  end
end

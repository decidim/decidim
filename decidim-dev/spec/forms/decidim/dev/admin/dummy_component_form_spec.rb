# frozen_string_literal: true

require "spec_helper"

describe Decidim::Dev::Admin::DummyComponentForm do
  let(:form) { described_class.from_params(params).with_context(context) }
  let(:organization) { build(:organization) }
  let(:participatory_space) { create(:participatory_process, :with_phases, organization:) }
  let(:manifest) { Decidim.find_component_manifest("dummy") }
  let(:params) do
    {
      name: { en: "Dummy" },
      manifest:,
      participatory_space:,
      settings: Decidim::Component.build_settings(manifest, :global, base_global_settings.merge(global_settings), organization),
      phase_settings: participatory_space.phases.to_h do |phase|
        [phase.id.to_s, Decidim::Component.build_settings(manifest, :phase, base_phase_settings.merge(phase_settings), organization)]
      end
    }
  end
  let(:base_global_settings) do
    {
      dummy_global_translatable_text: { en: "Text" }
    }
  end
  let(:global_settings) { {} }
  let(:base_phase_settings) do
    {
      dummy_phase_translatable_text: { en: "Text" }
    }
  end
  let(:phase_settings) { {} }
  let(:context) do
    {
      current_organization: organization
    }
  end

  describe "valid?" do
    subject { form.valid? }

    context "with valid error_honeypot_number" do
      let(:global_settings) { { error_honeypot_number: "0" } }

      it { is_expected.to be(true) }
    end

    context "with invalid error_honeypot_number" do
      let(:global_settings) { { error_honeypot_number: "1" } }

      it { is_expected.to be(false) }
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

RSpec.describe Decidim::Proposals::ProposalPicker do
  subject(:picker) { described_class.new(component) }

  let(:component) { create(:component) }
  let(:proposal_component) { create(:proposal_component, participatory_space: component.participatory_space) }
  let!(:proposal) { create(:proposal, component: proposal_component, title: "Garden tools") }

  it "finds proposals by title, reference or exact ID" do
    expect(picker.search("TOOLS").pluck(:value)).to eq([proposal.id])
    expect(picker.search(proposal.reference).pluck(:value)).to eq([proposal.id])
    expect(picker.search("##{proposal.id}").pluck(:value)).to eq([proposal.id])
    expect(picker.search(" ")).to be_empty
  end

  it "uses the default locale when a title has no translation" do
    I18n.with_locale(:es) do
      expect(picker.search("Garden").pluck(:value)).to eq([proposal.id])
    end
  end

  it "treats wildcards and quotes as literal text" do
    special = create(:proposal, component: proposal_component, title: "Gardener's 10%_share")
    expect(picker.search("%_").pluck(:value)).to eq([special.id])
    expect(picker.search("er's 10%").pluck(:value)).to eq([special.id])
  end

  it "only offers visible published proposals from the same participatory space" do
    unpublished = create(:proposal_component, :unpublished, participatory_space: component.participatory_space)
    other_space = create(:proposal_component, organization: component.organization)
    excluded = [
      create(:proposal, :unpublished, component: proposal_component, title: "Garden draft"),
      create(:proposal, :hidden, component: proposal_component, title: "Garden hidden"),
      create(:proposal, component: unpublished, title: "Garden in an unpublished component"),
      create(:proposal, component: other_space, title: "Garden in another space"),
      create(:proposal, title: "Garden in another organization")
    ]

    expect(picker.initial(excluded.map(&:id)).pluck(:value)).to eq([proposal.id])
    expect(picker.search("Garden").pluck(:value)).to eq([proposal.id])
  end
end

# frozen_string_literal: true

require "spec_helper"

describe Decidim::Elections::CandidateProposalsQuery do
  subject(:query) { described_class.new(organization) }

  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:proposal_component) { create(:proposal_component, organization:, participatory_space: participatory_process) }
  let!(:candidate) { create(:proposal, component: proposal_component, title: { fr: "Candidate Example", en: "Candidate Example" }) }
  let!(:withdrawn_candidate) { create(:proposal, component: proposal_component, title: { fr: "Withdrawn", en: "Withdrawn" }, withdrawn_at: Time.current) }
  let!(:untitled_candidate) { create(:proposal, component: proposal_component, title: {}) }

  it "returns only published, non-withdrawn proposals with usable titles" do
    result = query.call

    expect(result).to include(candidate)
    expect(result).not_to include(withdrawn_candidate)
    expect(result).not_to include(untitled_candidate)
  end

  it "provides a locale-safe title label" do
    expect(query.candidate_proposal_label(candidate)).to eq("Candidate Example")
  end

  it "returns an empty label for a missing title" do
    expect(query.candidate_proposal_label(untitled_candidate)).to eq("")
  end

  it "handles a nil proposal title" do
    untitled_candidate.update_column(:title, nil)

    expect(query.candidate_proposal_label(untitled_candidate)).to eq("")
  end
end

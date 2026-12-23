# frozen_string_literal: true

require "spec_helper"

describe "decidim:elections:backfill_candidate_proposals" do
  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:election_component) { create(:elections_component, participatory_space: participatory_process) }
  let(:proposal_component) { create(:proposal_component, organization:, participatory_space: participatory_process) }
  let(:election) { create(:election, component: election_component) }
  let(:position_root) { create(:taxonomy, organization:, name: { en: "Poste visé", fr: "Poste visé" }) }
  let(:position_taxonomy) { create(:taxonomy, organization:, parent: position_root, name: { en: "Prime Minister", fr: "Premier Ministre" }) }
  let(:candidate_root) { create(:taxonomy, organization:, name: { en: "Type de dossier", fr: "Type de dossier" }) }
  let(:candidate_type) { create(:taxonomy, organization:, parent: candidate_root, name: { en: "Candidature", fr: "Candidature" }) }
  let(:question) do
    create(
      :election_question,
      election:,
      body: { en: "Prime Minister", fr: "Premier Ministre" },
      taxonomies: [position_taxonomy]
    )
  end
  let!(:response_option) do
    create(
      :election_response_option,
      question:,
      body: { en: "Jean Example", fr: "Jean Exemple" }
    )
  end
  let!(:proposal) do
    create(
      :proposal,
      component: proposal_component,
      title: { en: "Jean Example -- Prime Minister", fr: "Jean Exemple -- Premier Ministre" },
      taxonomies: [candidate_type, position_taxonomy]
    )
  end

  before do
    position_root
    candidate_root
    Rake::Task["decidim:elections:backfill_candidate_proposals"].reenable
  end

  it "links an exact candidate response option to the candidate proposal" do
    Rake::Task["decidim:elections:backfill_candidate_proposals"].invoke

    expect(response_option.reload.candidate_proposal).to eq(proposal)
  end
end

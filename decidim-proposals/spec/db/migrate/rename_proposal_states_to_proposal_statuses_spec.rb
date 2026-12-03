# frozen_string_literal: true

require "spec_helper"
require_relative "../../../db/migrate/20261102090000_rename_proposal_states_to_proposal_statuses"

describe RenameProposalStatesToProposalStatuses, type: :migration do
  let(:migration) { described_class.new }

  let!(:version) do
    described_class::Version.create!(
      item_type: "Decidim::Proposals::Proposal",
      item_id: 1,
      event: "update",
      object: {
        "state" => 20,
        "decidim_proposals_proposal_state_id" => 3,
        "state_published_at" => "2026-01-01"
      },
      object_changes: {
        "state" => [10, 20],
        "state_published_at" => [nil, "2026-01-01"]
      }
    )
  end

  let!(:object_only_version) do
    described_class::Version.create!(
      item_type: "Decidim::Proposals::Proposal",
      item_id: 2,
      event: "update",
      object: { "state_published_at" => "2026-01-01" },
      object_changes: {}
    )
  end

  it "renames the keys in both the object and object_changes columns" do
    migration.send(:rename_state_changesets)

    expect(version.reload.object).to eq(
      "status" => "accepted",
      "decidim_proposals_proposal_status_id" => 3,
      "status_published_at" => "2026-01-01"
    )
    expect(version.object_changes).to eq(
      "status" => %w(evaluating accepted),
      "status_published_at" => [nil, "2026-01-01"]
    )
    expect(object_only_version.reload.object).to eq("status_published_at" => "2026-01-01")
  end

  it "renames the keys back in both columns" do
    migration.send(:rename_state_changesets)
    migration.send(:rename_status_changesets)

    expect(version.reload.object.keys).to contain_exactly(
      "state",
      "decidim_proposals_proposal_state_id",
      "state_published_at"
    )
    expect(version.object_changes.keys).to contain_exactly("state", "state_published_at")
  end
end

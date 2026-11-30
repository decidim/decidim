# frozen_string_literal: true

class RenameProposalStatesToProposalStatuses < ActiveRecord::Migration[7.0]
  LEGACY_STATE_INDEXES = { 0 => "not_answered", 10 => "evaluating", 20 => "accepted", -10 => "rejected", -20 => "withdrawn" }.freeze
  STATE_TO_STATUS_CHANGESET_KEYS = {
    "state" => "status",
    "decidim_proposals_proposal_state_id" => "decidim_proposals_proposal_status_id",
    "state_published_at" => "status_published_at"
  }.freeze

  class ActionLog < ApplicationRecord
    self.table_name = :decidim_action_logs
  end

  class Version < ApplicationRecord
    self.table_name = :versions
  end

  def up
    rename_index :decidim_proposals_proposal_states,
                 :index_decidim_proposals_proposal_states_on_decidim_component_id,
                 :index_decidim_proposals_proposal_statuses_on_component_id
    rename_table :decidim_proposals_proposal_states, :decidim_proposals_proposal_statuses
    rename_column :decidim_proposals_proposals, :decidim_proposals_proposal_state_id, :decidim_proposals_proposal_status_id
    rename_column :decidim_proposals_proposals, :state_published_at, :status_published_at

    # rubocop:disable Rails/SkipsModelValidations
    Version.where(item_type: "Decidim::Proposals::ProposalState").update_all(item_type: "Decidim::Proposals::ProposalStatus")
    ActionLog.where(resource_type: "Decidim::Proposals::ProposalState").update_all(resource_type: "Decidim::Proposals::ProposalStatus")
    # rubocop:enable Rails/SkipsModelValidations

    rename_state_changesets
  end

  def down
    # rubocop:disable Rails/SkipsModelValidations
    Version.where(item_type: "Decidim::Proposals::ProposalStatus").update_all(item_type: "Decidim::Proposals::ProposalState")
    ActionLog.where(resource_type: "Decidim::Proposals::ProposalStatus").update_all(resource_type: "Decidim::Proposals::ProposalState")
    # rubocop:enable Rails/SkipsModelValidations

    rename_status_changesets

    rename_column :decidim_proposals_proposals, :status_published_at, :state_published_at
    rename_column :decidim_proposals_proposals, :decidim_proposals_proposal_status_id, :decidim_proposals_proposal_state_id
    rename_index :decidim_proposals_proposal_statuses,
                 :index_decidim_proposals_proposal_statuses_on_component_id,
                 :index_decidim_proposals_proposal_states_on_decidim_component_id
    rename_table :decidim_proposals_proposal_statuses, :decidim_proposals_proposal_states
  end

  private

  def rename_state_changesets
    rename_version_attributes(STATE_TO_STATUS_CHANGESET_KEYS) do |legacy_key, values|
      legacy_key == "state" ? map_legacy_states(values) : values
    end
  end

  def rename_status_changesets
    rename_version_attributes(STATE_TO_STATUS_CHANGESET_KEYS.invert)
  end

  def rename_version_attributes(mapping)
    Version.where(item_type: "Decidim::Proposals::Proposal")
           .where(version_keys_sql(mapping.keys))
           .find_each do |version|
      [:object_changes, :object].each do |attribute|
        attributes = version.public_send(attribute)
        next if attributes.blank?

        renamed = attributes.each_with_object({}) do |(key, value), result|
          new_key = mapping.fetch(key, key)
          result[new_key] = block_given? ? yield(key, value) : value
        end
        next if renamed == attributes

        version.update_column(attribute, renamed) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end

  def map_legacy_states(values)
    return values.map { |value| LEGACY_STATE_INDEXES.fetch(value) { value } } if values.is_a?(Array)

    LEGACY_STATE_INDEXES.fetch(values) { values }
  end

  def version_keys_sql(keys)
    keys.flat_map do |key|
      ["object_changes ->> '#{key}' IS NOT NULL", "object ->> '#{key}' IS NOT NULL"]
    end.join(" OR ")
  end
end

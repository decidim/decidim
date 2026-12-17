# frozen_string_literal: true

require "spec_helper"

describe Decidim::ExportParticipatorySpaceJob do
  subject { described_class }

  let(:organization) { create(:organization) }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:export_manifest) { participatory_process.manifest.export_manifests.find { |m| m.name == :participatory_processes } }

  before do
    # Stub mailer to avoid actually sending emails
    mailer_double = double(deliver_later: true)
    allow(Decidim::ExportMailer).to receive(:export).and_return(mailer_double)
  end

  it "does not change ActiveStorage::Current.url_options" do
    expect { described_class.perform_now(admin, participatory_process, "participatory_processes", "CSV") }.not_to change(ActiveStorage::Current, :url_options)
  end

  it "changes the ActiveStorage::Current.url_options host during the job" do
    allow(Decidim::ExportMailer).to receive(:export) do |*|
      expect(ActiveStorage::Current.url_options).to eq(host: organization.host, port: Capybara.server_port)

      double(deliver_later: true)
    end

    described_class.perform_now(admin, participatory_process, "participatory_processes", "CSV")
  end

  describe "exporting restricted processes" do
    let(:restricted_process) { create(:participatory_process, :restricted, organization:) }

    it "includes restricted processes when user is an admin" do
      collection = export_manifest.collection.call(restricted_process, admin)
      expect(collection).to include(restricted_process)
    end

    it "excludes restricted processes when user is nil (open data)" do
      collection = export_manifest.collection.call(restricted_process, nil)
      expect(collection).not_to include(restricted_process)
    end
  end

  describe "exporting unpublished processes" do
    let(:unpublished_process) { create(:participatory_process, :unpublished, organization:) }

    it "includes unpublished processes when user is an admin" do
      collection = export_manifest.collection.call(unpublished_process, admin)
      expect(collection).to include(unpublished_process)
    end

    it "excludes unpublished processes when user is nil (open data)" do
      collection = export_manifest.collection.call(unpublished_process, nil)
      expect(collection).not_to include(unpublished_process)
    end
  end
end

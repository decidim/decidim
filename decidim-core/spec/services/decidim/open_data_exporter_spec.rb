# frozen_string_literal: true

require "spec_helper"
require "decidim/core/test/shared_examples/open_data_exporter_examples"

describe Decidim::OpenDataExporter do
  subject { described_class.new(organization, path) }

  let(:organization) { create(:organization) }
  let(:path) { "/tmp/test-open-data.zip" }
  let(:zip_contents) { Zip::File.open(path) }

  describe "export" do
    it "generates a zip file at the path" do
      subject.export

      expect(File.exist?(path)).to be(true)
    end

    describe "contents" do
      let(:csv_file) { zip_contents.glob(csv_file_name).first }
      let(:csv_data) { csv_file.get_input_stream.read }

      describe "README.md" do
        let(:csv_file_name) { "README.md" }

        before do
          subject.export
        end

        it "includes a README" do
          expect(csv_file).not_to be_nil
        end

        it "includes the README content" do
          expect(csv_data).to include("# Open Data files for #{organization.name[:en]}")
          expect(csv_data).to include("This ZIP file contains files for studying and researching about this participation platform.")
          expect(csv_data).to include("Generated on #{Time.current.strftime("%d/%m/%Y")}")
        end
      end

      describe "LICENSE.md" do
        let(:csv_file_name) { "LICENSE.md" }

        before do
          subject.export
        end

        it "includes a LICENSE" do
          expect(csv_file).not_to be_nil
        end

        it "includes the LICENSE content" do
          expect(csv_data).to include("License")
          expect(csv_data).to include("is made available under the Open Database License: https://opendatacommons.org/licenses/odbl/1.0/")
          expect(csv_data).to include("Database Contents License: https://opendatacommons.org/licenses/dbcl/1.0/")
        end
      end
    end

    describe "with users" do
      let(:resource_file_name) { "users" }
      let(:resource_title) { "### users" }
      let!(:resource) { create(:user, :confirmed, organization:) }
      let!(:unpublished_resource) { create(:user, :confirmed, :blocked, organization:) }
      let(:help_lines) do
        [
          "* id: The unique identifier of the user",
          "* direct_messages_enabled: Whether the user allows direct messages"
        ]
      end

      it_behaves_like "open users data exporter"

      context "when user is deleted" do
        let!(:resource) { create(:user, :confirmed, :deleted, organization:) }

        it_behaves_like "open users data exporter"
      end
    end

    describe "with taxonomies" do
      let(:resource_file_name) { "taxonomies" }
      let(:resource_title) { "### taxonomies" }
      let!(:resource) { create(:taxonomy, organization:) }
      let(:other_organization) { create(:organization) }
      let!(:other_organization_taxonomy) { create(:taxonomy, organization: other_organization) }
      let(:exported_ids) { CSV.parse(data, headers: true, col_sep: Decidim.default_csv_col_sep).map { |row| row["id"] } }
      let(:help_lines) do
        [
          "* id: The unique identifier of this taxonomy",
          "* name: The name of this taxonomy"
        ]
      end

      include_examples "default open data exporter"

      it "includes the resource data" do
        expect(data).to include(resource.id.to_s)
        expect(data).to include(resource.weight.to_s)
      end

      it "does not include taxonomies from other organizations" do
        expect(exported_ids).to include(resource.id.to_s)
        expect(exported_ids).not_to include(other_organization_taxonomy.id.to_s)
      end
    end

    describe "with moderations" do
      let(:resource_file_name) { "moderations" }
      let(:resource_title) { "### moderations" }
      let!(:target_component) { create(:component, manifest_name: :dummy, organization:) }
      let!(:target_reportable) { create(:dummy_resource, component: target_component) }
      let!(:other_reportable) { create(:dummy_resource, component: target_component) }

      let!(:resource) { create(:moderation, reportable: target_reportable, hidden_at: Time.current) }
      let!(:unpublished_resource) { create(:moderation, reportable: other_reportable) }
      let(:help_lines) do
        [
          "* id: The unique identifier of the moderation",
          "* reported_content: The content that has been reported"
        ]
      end

      it_behaves_like "open moderation data exporter"
    end

    describe "with user moderations" do
      let(:resource_file_name) { "moderated_users" }
      let(:resource_title) { "### moderated_users" }
      let(:admin) { create(:user, :admin, organization:) }

      let(:user) { create(:user, :confirmed, organization:) }
      let!(:moderation) { create(:user_moderation, user:) }
      let(:user_report) { create(:user_report, moderation:, user: admin) }
      let!(:user_block) { create(:user_block, user:, blocking_user: admin) }

      let(:other_user) { create(:user, :confirmed, organization:) }
      let!(:other_moderation) { create(:user_moderation, user: other_user) }
      let(:other_user_report) { create(:user_report, moderation: other_moderation, user: admin) }

      let!(:unpublished_resource) { other_user.reload }
      let!(:resource) { user.reload }

      let(:help_lines) do
        [
          "* id: The unique identifier of the user",
          "* blocking_user: The name of the user that has performed the blocking"
        ]
      end

      it_behaves_like "open moderation data exporter"
    end

    describe "with all the components and spaces" do
      let(:proposal_component) { create(:proposal_component, organization:, published_at: Time.current) }
      let!(:proposals) { create_list(:proposal, 5, :published, component: proposal_component, title: { en: "My super proposal" }) }
      let(:proposal) { proposals.first }
      let!(:proposal_comment) { create(:comment, commentable: proposal) }
      let(:another_proposal_component) { create(:proposal_component, organization:, published_at: Time.current) }
      let!(:more_proposals) { create_list(:proposal, 10, :published, component: another_proposal_component, title: { en: "My super proposal" }) }

      let(:result_component) { create(:accountability_component, organization:, published_at: Time.current) }
      let!(:result) { create(:result, component: result_component) }

      let(:meeting_component) { create(:meeting_component, organization:, published_at: Time.current) }
      let!(:meeting) { create(:meeting, :published, component: meeting_component) }
      let!(:meeting_comment) { create(:comment, commentable: meeting) }

      let!(:participatory_process) { create(:participatory_process, :published, organization:) }
      let!(:assembly) { create(:assembly, :published, organization:) }

      let!(:another_tenant_process) { create(:participatory_process, :published) }

      before do
        subject.export
      end

      it "includes all the data" do
        {
          proposals: proposal,
          results: result,
          meetings: meeting,
          participatory_processes: participatory_process,
          assemblies: assembly
        }.each do |entity_name, entity|
          csv_data = zip_contents.glob("*open-data-#{entity_name}.csv").first.get_input_stream.read
          expect(csv_data).to include(entity.title["en"].gsub(/"/, '""'))
        end
      end

      it "includes only one reference por participatory space" do
        csv_data = zip_contents.glob("*open-data-participatory_processes.csv").first.get_input_stream.read
        expect(csv_data).to include(participatory_process.title["en"].gsub(/"/, '""')).once
        csv_data = zip_contents.glob("*open-data-assemblies.csv").first.get_input_stream.read
        expect(csv_data).to include(assembly.title["en"].gsub(/"/, '""')).once
      end

      it "does not include data from other tenants" do
        csv_data = zip_contents.glob("*open-data-participatory_processes.csv").first.get_input_stream.read
        expect(csv_data).not_to include(another_tenant_process.title["en"].gsub(/"/, '""'))
        expect(csv_data).to include(participatory_process.title["en"].gsub(/"/, '""')).once
      end

      describe "README content" do
        let(:file_data) { zip_contents.glob("README.md").first.get_input_stream.read }

        it "includes the help description for all the entities" do
          expect(file_data).to include("## users (17 resources)")
          expect(file_data).to include("## proposals (15 resources)")
          expect(file_data).to include("## proposal_comments (1 resource)")
          expect(file_data).to include("## results (1 resource)")
          expect(file_data).to include("## meetings (1 resource)")
          expect(file_data).to include("## meeting_comments (1 resource)")
          expect(file_data).to include("## participatory_processes (5 resources)")
          expect(file_data).to include("## assemblies (1 resource)")
        end

        it "does not have any missing translation" do
          expect(file_data).not_to include("Translation missing")
        end
      end
    end

    describe "with a space" do
      subject { described_class.new(organization, path, resource) }

      let!(:assembly) { create(:assembly, :published, organization:) }
      let(:resource) { "assemblies" }
      let(:path) { "/tmp/test-open-data-assembly.csv" }

      it "generates a zip file at the path" do
        subject.export

        expect(File.exist?(path)).to be(true)
      end

      describe "contents" do
        let(:csv_data) { CSV.parse(File.read(path), headers: true, col_sep: ";") }

        describe "test-open-data-assembly.csv" do
          before do
            subject.export
          end

          it "includes a CSV file" do
            expect(csv_data).not_to be_nil
          end

          it "includes the resource's content" do
            expect(csv_data.headers).to include("id")
            expect(csv_data.headers).to include("title/en")
            expect(csv_data.first["id"]).to eq(assembly.id.to_s)
            expect(csv_data.first["title/en"]).to eq(translated_attribute(assembly.title["en"]))
          end
        end
      end
    end

    describe "with a component" do
      subject { described_class.new(organization, path, resource) }

      let(:proposal_component) do
        create(:proposal_component, organization:, published_at: Time.current)
      end
      let!(:proposal) { create(:proposal, :published, component: proposal_component, title: { en: "My super proposal" }) }
      let(:resource) { "proposals" }
      let(:path) { "/tmp/test-open-data-proposals.csv" }

      it "generates a zip file at the path" do
        subject.export

        expect(File.exist?(path)).to be(true)
      end

      describe "contents" do
        let(:csv_data) { CSV.parse(File.read(path), headers: true, col_sep: ";") }

        describe "test-open-data-proposals.csv" do
          before do
            subject.export
          end

          it "includes a CSV file" do
            expect(csv_data).not_to be_nil
          end

          it "includes the resource's content" do
            expect(csv_data.headers).to include("id")
            expect(csv_data.headers).to include("title/en")
            expect(csv_data.first["id"]).to eq(proposal.id.to_s)
            expect(csv_data.first["title/en"]).to eq(translated_attribute(proposal.title["en"]))
          end
        end
      end
    end
  end

  describe "streamed CSV files" do
    subject(:exporter) { described_class.new(organization, path, resource) }

    let(:tmpdir) { Dir.mktmpdir }
    let(:path) { File.join(tmpdir, "open-data.#{resource.nil? ? "zip" : "csv"}") }
    let(:resource) { nil }

    let(:participatory_process) { create(:participatory_process, :published, organization:) }
    let(:proposals_components) { create_list(:proposal_component, 2, :published, participatory_space: participatory_process) }
    let(:proposals_manifest) { Decidim.find_component_manifest(:proposals).export_manifests.find { |manifest| manifest.name == :proposals } }
    let(:users_manifest) { Decidim.open_data_manifests.find { |manifest| manifest.name == :users } }

    # The CSV that Decidim::Exporters::CSV generates for the same records, loading them all in memory.
    def expected_csv(records, serializer)
      Decidim::Exporters::CSV.new(records, serializer).export.read
    end

    def expected_users_csv
      expected_csv(users_manifest.collection.call(organization).order(:id).to_a, users_manifest.serializer)
    end

    def expected_proposals_csv
      records = proposals_components.flat_map { |component| proposals_manifest.collection.call(component).order(:id).to_a }
      expected_csv(records, proposals_manifest.serializer)
    end

    before do
      create_list(:user, 3, :confirmed, organization:)
      create(:user, :confirmed, organization:, about: "=cmd", nickname: "formula_like")
      create(:user, organization:) # not confirmed, not exported
      proposals_components.each { |component| create_list(:proposal, 2, :published, component:) }

      # Several batches per collection
      stub_const("Decidim::Exporters::StreamingCSV::BATCH_SIZE", 2)
    end

    after { FileUtils.rm_rf(tmpdir) }

    context "when exporting a core resource" do
      let(:resource) { "users" }

      it "writes the same CSV as Decidim::Exporters::CSV and returns its size" do
        expect(exporter.export).to eq(File.size(path))
        expect(File.read(path)).to eq(expected_users_csv)
      end
    end

    context "when exporting a component resource from several components" do
      let(:resource) { "proposals" }

      it "writes the same CSV as Decidim::Exporters::CSV" do
        exporter.export

        expect(File.read(path)).to eq(expected_proposals_csv)
      end
    end

    context "when exporting a participatory space resource" do
      let(:resource) { "participatory_processes" }

      it "writes one row per public participatory process" do
        participatory_process
        exporter.export

        rows = CSV.read(path, headers: true, col_sep: Decidim.default_csv_col_sep)
        expect(rows.map { |row| row["id"] }).to eq([participatory_process.id.to_s])
      end
    end

    context "when exporting all the resources" do
      let(:entries) do
        Zip::File.open(path) { |zip| zip.entries.to_h { |entry| [entry.name, entry.get_input_stream.read.force_encoding(Encoding::UTF_8)] } }
      end

      def entry_name(name)
        format(Decidim::OpenDataExporter::FILE_NAME_PATTERN, host: organization.host, entity: name)
      end

      it "writes a ZIP with every open data CSV, README and LICENSE" do
        expect(exporter.export).to eq(File.size(path))

        expect(entries.keys).to include(entry_name(:users), entry_name(:proposals), entry_name(:participatory_processes), "README.md", "LICENSE.md")
        expect(entries[entry_name(:users)]).to eq(expected_users_csv)
        expect(entries[entry_name(:proposals)]).to eq(expected_proposals_csv)
      end

      it "documents the number of exported records in the README" do
        exporter.export

        users_count = users_manifest.collection.call(organization).count
        expect(entries["README.md"]).to include("### users (#{users_count} resources)").and include("### proposals (4 resources)")
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Exporters::StreamingCSV do
    subject(:csv) { described_class.new(serializer) }

    let(:serializer) do
      Class.new(Decidim::Exporters::Serializer) do
        def serialize
          resource
        end
      end
    end

    # The CSV that Decidim::Exporters::CSV generates for the same records, loading them all in memory.
    def expected_csv(records, serializer)
      Decidim::Exporters::CSV.new(records, serializer).export.read
    end

    it "writes the union of the headers of all the rows, keeping the CSV sanitization" do
      csv.add([{ id: 1, title: { ca: "Hola" } }]).add([{ id: 2, title: { ca: "Adeu", es: "-Adios" }, tags: %w(a b) }])
      io = StringIO.new
      csv.write_to(io)

      expect(io.string).to eq(expected_csv([{ id: 1, title: { ca: "Hola" } }, { id: 2, title: { ca: "Adeu", es: "-Adios" }, tags: %w(a b) }], serializer))
      expect(csv.headers_without_locales).to eq([:id, :title])
      expect(csv.count).to eq(2)
    end

    it "writes only the headers for an empty collection" do
      io = StringIO.new
      csv.add([]).write_to(io)

      expect(io.string).to eq("\n")
      expect(csv.count).to eq(0)
    end

    it "removes the spool file when a record cannot be serialized" do
      failing_serializer = Class.new(Decidim::Exporters::Serializer) do
        def serialize
          raise ArgumentError, "invalid record" if resource[:id] == 2

          resource
        end
      end
      csv = described_class.new(failing_serializer)
      spool_path = csv.instance_variable_get(:@spool).path

      expect { csv.add([{ id: 1 }, { id: 2 }]) }.to raise_error(ArgumentError, "invalid record")
      expect(File.exist?(spool_path)).to be(false)
    end

    context "with an ActiveRecord relation" do
      let(:organization) { create(:organization) }
      let(:users_manifest) { Decidim.open_data_manifests.find { |manifest| manifest.name == :users } }

      before do
        create_list(:user, 3, :confirmed, organization:)

        # Several batches per collection
        stub_const("Decidim::Exporters::StreamingCSV::BATCH_SIZE", 2)
      end

      it "loads the records in batches" do
        relation = users_manifest.collection.call(organization)
        allow(relation).to receive(:find_each).and_call_original

        csv = described_class.new(users_manifest.serializer)
        csv.add(relation)

        expect(relation).to have_received(:find_each).with(batch_size: 2)
        expect(csv.count).to eq(relation.count)
      end
    end
  end
end

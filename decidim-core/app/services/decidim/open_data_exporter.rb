# frozen_string_literal: true

require "zip"

module Decidim
  # Public: It generates a ZIP file with Open Data CSV files ready
  # to be uploaded somewhere so users can download an organization
  # data.
  class OpenDataExporter
    FILE_NAME_PATTERN = "%{host}-open-data-%{entity}.csv"

    attr_reader :organization, :path, :resource, :help_definition

    include Decidim::TranslatableAttributes

    # Public: Initializes the class.
    #
    # organization - The Organization to export the data from.
    # path         - The String path where to write the zip file.
    # resource     - The String of the component or participatory space to export. If nil, it will export all.
    def initialize(organization, path, resource = nil)
      @organization = organization
      @path = File.expand_path path
      @resource = resource
      @help_definition = {}
    end

    def export
      dirname = File.dirname(path)
      FileUtils.mkdir_p(dirname) unless File.directory?(dirname)

      if resource.nil?
        write_all_resources
      else
        File.open(path, "wb") { |file| csv_for_resource(resource).write_to(file) }
      end

      File.size(path)
    end

    private

    def write_all_resources
      Zip::OutputStream.open(path) do |zip|
        core_data_manifests.each { |manifest| write_entry(zip, manifest, csv_for_core(manifest)) }
        open_data_component_manifests.each { |manifest| write_entry(zip, manifest, csv_for_component(manifest)) }
        open_data_participatory_space_manifests.each { |manifest| write_entry(zip, manifest, csv_for_participatory_space(manifest)) }

        zip.put_next_entry("README.md")
        zip << readme
        zip.put_next_entry("LICENSE.md")
        zip << license
      end
    end

    def write_entry(zip, manifest, csv)
      zip.put_next_entry(format(Decidim::OpenDataExporter::FILE_NAME_PATTERN, { host: organization.host, entity: manifest.name }))
      csv.write_to(zip)
    end

    def csv_for_resource(resource)
      export_manifest = (core_data_manifests + open_data_component_manifests + open_data_participatory_space_manifests)
                        .find { |manifest| manifest.name == resource.to_sym }

      case export_manifest.respond_to?(:manifest) && export_manifest.manifest
      when Decidim::ComponentManifest
        csv_for_component(export_manifest)
      when Decidim::ParticipatorySpaceManifest
        csv_for_participatory_space(export_manifest)
      else
        csv_for_core(export_manifest)
      end
    end

    def csv_for_core(export_manifest)
      csv = Decidim::Exporters::StreamingCSV.new(export_manifest.serializer)
      ActiveRecord::Base.uncached { csv.add(export_manifest.collection.call(organization)) }

      register_help_definition(:core, csv, export_manifest)
    end

    def csv_for_component(export_manifest)
      csv = Decidim::Exporters::StreamingCSV.new(open_data_serializer_for(export_manifest))
      ActiveRecord::Base.uncached do
        components.where(manifest_name: export_manifest.manifest.name).includes(:participatory_space).unscope(:order).find_each do |component|
          csv.add(export_manifest.collection.call(component))
        end
      end

      register_help_definition(:components, csv, export_manifest)
    end

    def csv_for_participatory_space(export_manifest)
      csv = Decidim::Exporters::StreamingCSV.new(open_data_serializer_for(export_manifest))
      ActiveRecord::Base.uncached do
        participatory_spaces.each do |participatory_space|
          next unless participatory_space.manifest.name == export_manifest.manifest.name

          csv.add(export_manifest.collection.call(participatory_space, nil))
        end
      end

      register_help_definition(:spaces, csv, export_manifest)
    end

    def open_data_serializer_for(export_manifest)
      export_manifest.open_data_serializer.nil? ? export_manifest.serializer : export_manifest.open_data_serializer
    end

    def register_help_definition(manifest_type, csv, export_manifest)
      get_help_definition(manifest_type, csv, export_manifest, csv.count) if csv.count.positive?
      csv
    end

    def get_help_definition(manifest_type, exporter, export_manifest, collection_count)
      help_definition[manifest_type] = {} if help_definition[manifest_type].nil?
      help_definition[manifest_type][export_manifest.name] = {} if help_definition[manifest_type][export_manifest.name].blank?
      help_definition[manifest_type][export_manifest.name][:headers] = {} if help_definition[manifest_type][export_manifest.name][:headers].blank?
      exporter.headers_without_locales.each do |header|
        help_definition[manifest_type][export_manifest.name][:headers][header] = I18n.t("decidim.open_data.help.#{export_manifest.name}.#{header}")
      end
      help_definition[manifest_type][export_manifest.name][:collection_count] = 0 if help_definition[manifest_type][export_manifest.name][:collection_count].nil?
      help_definition[manifest_type][export_manifest.name][:collection_count] += collection_count
    end

    def readme
      "# #{I18n.t("decidim.open_data.help.core.title", organization: translated_attribute(organization.name))}\n\n
#{I18n.t("decidim.open_data.help.core.description")}\n\n
#{I18n.t("decidim.open_data.help.core.generated_on_date", date: I18n.l(Time.current, format: :decidim_short))}\n\n
#{core_readme}
#{space_readme}
#{component_readme}
"
    end

    def core_readme
      return unless help_definition.fetch(:core, false)

      readme_file = "## #{I18n.t("decidim.open_data.help.core.main")}\n\n"
      help_definition.fetch(:core, []).each do |element, metadata|
        headers = metadata[:headers]
        readme_file << "### #{element} (#{I18n.t("decidim.open_data.help.core.resources", count: metadata[:collection_count])})\n\n"

        headers.each do |header, help_value|
          readme_file << "* #{header}: #{help_value}\n"
        end

        readme_file << "\n\n"
      end
      readme_file
    end

    def space_readme
      return unless help_definition.fetch(:spaces, false)

      readme_file = "## #{I18n.t("decidim.open_data.help.core.spaces")}\n\n"

      help_definition.fetch(:spaces, []).each do |space, metadata|
        headers = metadata[:headers]
        readme_file << "### #{space} (#{I18n.t("decidim.open_data.help.core.resources", count: metadata[:collection_count])})\n\n"

        headers.each do |header, help_value|
          readme_file << "* #{header}: #{help_value}\n"
        end

        readme_file << "\n\n"
      end
      readme_file
    end

    def component_readme
      return unless help_definition.fetch(:components, false)

      readme_file = "## #{I18n.t("decidim.open_data.help.core.components")}\n\n"

      help_definition.fetch(:components, []).each do |component, metadata|
        headers = metadata[:headers]
        readme_file << "### #{component} (#{I18n.t("decidim.open_data.help.core.resources", count: metadata[:collection_count])})\n\n"

        headers.each do |header, help_value|
          readme_file << "* #{header}: #{help_value}\n"
        end

        readme_file << "\n\n"
      end

      readme_file
    end

    def license
      link_database = "#{I18n.t("license_database_name", scope: "decidim.open_data.index.license")}: #{I18n.t("license_database_link", scope: "decidim.open_data.index.license")}"
      link_contents = "#{I18n.t("license_contents_name", scope: "decidim.open_data.index.license")}: #{I18n.t("license_contents_link", scope: "decidim.open_data.index.license")}"

      license_file = I18n.t("title", scope: "decidim.open_data.index.license")
      license_file << "\n\n"
      license_file << I18n.t("body_1_html", scope: "decidim.open_data.index.license", organization_name: translated_attribute(organization.name), link_database:, link_contents:)

      license_file
    end

    def core_data_manifests
      @core_data_manifests ||= Decidim.open_data_manifests.select(&:include_in_open_data)
    end

    def open_data_component_manifests
      @open_data_component_manifests ||= Decidim.component_manifests
                                                .flat_map(&:export_manifests)
                                                .select(&:include_in_open_data?)
    end

    def open_data_participatory_space_manifests
      @open_data_participatory_space_manifests ||= Decidim.participatory_space_manifests
                                                          .flat_map(&:export_manifests)
                                                          .select(&:include_in_open_data?)
    end

    def components
      @components ||= organization.published_components
    end

    def participatory_spaces
      @participatory_spaces ||= organization.public_participatory_spaces
    end
  end
end

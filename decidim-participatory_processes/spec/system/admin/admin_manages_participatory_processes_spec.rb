# frozen_string_literal: true

require "spec_helper"

describe "Admin manages participatory processes", versioning: true do
  include_context "when admin administrating a participatory process"
  include_context "with taxonomy filters context"

  let(:participatory_space_manifests) { ["participatory_processes"] }
  let!(:another_taxonomy_filter) { create(:taxonomy_filter, root_taxonomy: another_root_taxonomy, participatory_space_manifests:) }
  let!(:participatory_process_groups) do
    create_list(:participatory_process_group, 3, organization:)
  end

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
    visit decidim_admin_participatory_processes.participatory_processes_path
  end

  context "when conditionally displaying members menu entry" do
    let!(:my_space) { create(:participatory_process, organization:, has_members:) }

    before do
      switch_to_host(organization.host)
      login_as user, scope: :user
      visit decidim_admin_participatory_processes.participatory_processes_path
      click_on translated(my_space.title)
    end

    context "when the participatory process has members" do
      let(:has_members) { true }

      it "shows the member menu entry" do
        within_admin_sidebar_menu do
          expect(page).to have_text("Members")
        end
      end
    end

    context "when the participatory process has no members" do
      let(:has_members) { false }

      it "hides the member menu entry" do
        within_admin_sidebar_menu do
          expect(page).to have_no_text("Members")
        end
      end
    end
  end

  it_behaves_like "manage processes examples"
  it_behaves_like "manage processes announcements"

  context "when creating a participatory process" do
    let(:image1_filename) { "city.jpeg" }
    let(:image1_path) { Decidim::Dev.asset(image1_filename) }

    let(:image2_filename) { "city2.jpeg" }
    let(:image2_path) { Decidim::Dev.asset(image2_filename) }
    let(:attributes) { attributes_for(:participatory_process, organization:) }
    let(:last_participatory_process) { Decidim::ParticipatoryProcess.last }

    before do
      click_on "New process"
    end

    %w(short_description description).each do |field|
      it_behaves_like "having a rich text editor for field", ".tabs-content[data-tabs-content='participatory_process-#{field}-tabs']", "full"
    end
    it_behaves_like "having no taxonomy filters defined"
    it_behaves_like "an admin form with unsaved changes", ".new_participatory_process", "participatory_process_title_en", "Processes"

    it "creates a new participatory process" do
      within ".new_participatory_process" do
        fill_in_i18n(:participatory_process_title, "#participatory_process-title-tabs", **attributes[:title].except("machine_translations"))
        fill_in_i18n(:participatory_process_subtitle, "#participatory_process-subtitle-tabs", **attributes[:subtitle].except("machine_translations"))
        fill_in_i18n_editor(:participatory_process_short_description, "#participatory_process-short_description-tabs", **attributes[:short_description].except("machine_translations"))
        fill_in_i18n_editor(:participatory_process_description, "#participatory_process-description-tabs", **attributes[:description].except("machine_translations"))
        fill_in_i18n(:participatory_process_developer_group, "#participatory_process-developer_group-tabs", **attributes[:developer_group].except("machine_translations"))
        fill_in_i18n(:participatory_process_local_area, "#participatory_process-local_area-tabs", **attributes[:local_area].except("machine_translations"))
        fill_in_i18n(:participatory_process_meta_scope, "#participatory_process-meta_scope-tabs", **attributes[:meta_scope].except("machine_translations"))
        fill_in_i18n(:participatory_process_target, "#participatory_process-target-tabs", **attributes[:target].except("machine_translations"))
        fill_in_i18n(:participatory_process_participatory_scope, "#participatory_process-participatory_scope-tabs", **attributes[:participatory_scope].except("machine_translations"))
        fill_in_i18n(:participatory_process_participatory_structure, "#participatory_process-participatory_structure-tabs", **attributes[:participatory_structure].except("machine_translations"))

        group_title = participatory_process_groups.first.title["en"]
        select group_title, from: :participatory_process_participatory_process_group_id

        select(decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}")

        fill_in :participatory_process_slug, with: "slug"
        fill_in :participatory_process_weight, with: 1
      end

      dynamically_attach_file(:participatory_process_hero_image, image1_path)

      within ".new_participatory_process" do
        find("*[type=submit]").click
      end

      expect(page).to have_callout("Participatory process successfully created. Configure now its phases.")
      expect(last_participatory_process.taxonomies).to contain_exactly(taxonomy)

      within "[data-content]" do
        expect(page).to have_current_path decidim_admin_participatory_processes.participatory_process_phases_path(Decidim::ParticipatoryProcess.last)
        expect(page).to have_text("Phases")
        expect(page).to have_text("Introduction")
      end

      visit decidim_admin.root_path
      expect(page).to have_text("created the #{translated(attributes[:title])} participatory process")
    end
  end

  context "when updating a participatory process" do
    let!(:participatory_process3) { create(:participatory_process, organization:) }

    before do
      visit decidim_admin_participatory_processes.participatory_processes_path
    end

    it "update a participatory process without images does not delete them" do
      within "tr", text: translated(participatory_process3.title) do
        click_on translated(participatory_process3.title)
      end

      within_admin_sidebar_menu do
        click_on "About this process"
      end

      select(decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}")

      click_on "Update"

      expect(page).to have_callout("Participatory process successfully updated.")
      expect(page).to have_select("taxonomies-#{taxonomy_filter.id}", selected: decidim_sanitize_translated(taxonomy.name))
      expect(page).to have_select("taxonomies-#{another_taxonomy_filter.id}", selected: "Please select an option")
      expect(participatory_process3.reload.taxonomies).to contain_exactly(taxonomy)

      hero_blob = participatory_process3.hero_image.blob
      within %([data-active-uploads] [data-filename="#{hero_blob.filename}"]) do
        src = page.find("img")["src"]
        expect(src).to be_blob_url(hero_blob)
      end
    end

    context "and participatory has start date and end date" do
      let!(:participatory_process3) { create(:participatory_process, :past, organization:) }

      before do
        visit decidim_admin_participatory_processes.participatory_processes_path
      end

      it "removes the start and end dates when updating a participatory process" do
        expect(participatory_process3.start_date).to be_present
        expect(participatory_process3.end_date).to be_present

        within "tr", text: translated(participatory_process3.title) do
          click_on translated(participatory_process3.title)
        end

        %w(participatory_process_start_date participatory_process_end_date).each do |field_id|
          date_field = find_by_id("#{field_id}_date")
          date_length = date_field.value.length
          date_field.send_keys(([:arrow_left] * date_length) + ([:delete] * date_length))

          expect(page).to have_field("#{field_id}_date", with: "")
          expect(page).to have_field(field_id, with: "", visible: :all)
        end

        click_on "Update"

        expect(page).to have_callout("Participatory process successfully updated.")

        participatory_process3.reload

        expect(participatory_process3.start_date).to be_nil
        expect(participatory_process3.end_date).to be_nil
      end
    end
  end

  describe "Deleted participatory process restore modal" do
    let(:process_title) { { en: "Deleted process" } }
    let(:space_type_name) { deleted_process.class.model_name.human.downcase }

    let!(:deleted_process) do
      create(
        :participatory_process,
        organization:,
        title: process_title,
        slug: "deleted-process"
      )
    end

    let!(:proposals_component) do
      create(
        :component,
        manifest_name: "proposals",
        participatory_space: deleted_process,
        name: { en: "Process proposals" }
      )
    end

    let!(:meetings_component) do
      create(
        :component,
        manifest_name: "meetings",
        participatory_space: deleted_process,
        name: { en: "Process meetings" }
      )
    end

    let!(:proposals) do
      create_list(:proposal, 2, component: proposals_component)
    end

    let!(:meetings) do
      create_list(:meeting, 3, component: meetings_component)
    end

    let(:trash_path) do
      decidim_admin_participatory_processes.manage_trash_participatory_processes_path
    end

    before do
      deleted_process.destroy!
      visit trash_path

      expect(page).to have_css(
        "#deleted-item-modal",
        count: 1,
        visible: :all
      )

      click_on process_title[:en]

      expect(page).to have_css("#deleted-item-modal", visible: :visible)
    end

    it "displays the correct space information" do
      within "#deleted-item-modal" do
        expect(page).to have_text(
          I18n.t(
            "decidim.admin.manage_trash.modals.restore_title",
            resource_type: space_type_name
          )
        )

        expect(page).to have_text(
          I18n.t("decidim.admin.manage_trash.modals.space.details")
        )

        expect(page).to have_text(process_title[:en])
        expect(page).to have_text(deleted_process.slug)

        expect(page).to have_text(
          I18n.t("decidim.admin.manage_trash.modals.space.restore_info")
        )
      end
    end

    it "displays the components and their resource counts" do
      within "#deleted-item-modal" do
        expect(page).to have_text(
          I18n.t("decidim.admin.manage_trash.modals.space.contents")
        )

        within("tr", text: translated(proposals_component.name)) do
          expect(page).to have_text(
            I18n.t("decidim.components.proposals.name")
          )
          expect(page).to have_text(
            (proposals_component.reload.primary_stat || 0).to_s
          )
        end

        within("tr", text: translated(meetings_component.name)) do
          expect(page).to have_text(
            I18n.t("decidim.components.meetings.name")
          )
          expect(page).to have_text(
            (meetings_component.reload.primary_stat || 0).to_s
          )
        end
      end
    end

    it "links the restore button to the existing restore action" do
      within "#deleted-item-modal" do
        restore_button_text = I18n.t(
          "decidim.admin.manage_trash.modals.space.restore_button"
        )

        expect(page).to have_button(restore_button_text)

        restore_form = find("form.button_to")
        expected_restore_path =
          decidim_admin_participatory_processes.restore_participatory_process_path(
            deleted_process
          )

        expect(URI.parse(restore_form[:action]).path).to eq(expected_restore_path)

        expect(restore_form).to have_css(
          "input[name='_method'][value='patch']",
          visible: :all
        )
      end
    end
  end
end

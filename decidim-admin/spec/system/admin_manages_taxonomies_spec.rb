# frozen_string_literal: true

require "spec_helper"

describe "Admin manages taxonomies" do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:attributes) { attributes_for(:taxonomy) }

  before do
    switch_to_host(organization.host)
    login_as(user, scope: :user)
    visit decidim_admin.taxonomies_path
  end

  it "displays the taxonomies" do
    expect(page).to have_content("Taxonomies")
  end

  context "when creating a new taxonomy" do
    before do
      click_on "New taxonomy"
      fill_in_i18n(
        :taxonomy_name,
        "#taxonomy-name-tabs",
        **attributes[:name].except("machine_translations")
      )
      click_on "Create taxonomy"
    end

    it "displays a success message" do
      expect(page).to have_content("Taxonomy created successfully.")
    end

    it "creates a new taxonomy" do
      expect(page).to have_content(translated(attributes[:name]))
    end
  end

  context "when creating a new taxonomy with invalid data" do
    before do
      click_on "New taxonomy"
      fill_in_i18n(
        :taxonomy_name,
        "#taxonomy-name-tabs",
        en: ""
      )
      click_on "Create taxonomy"
    end

    it "displays an error message" do
      expect(page).to have_content("cannot be blank")
    end
  end

  context "when creating a new taxonomy item" do
    let!(:taxonomy) { create(:taxonomy, organization:) }

    before do
      visit decidim_admin.taxonomies_path
      click_edit_taxonomy
      click_on "New item"
      fill_in_i18n(
        :taxonomy_item_name,
        "#taxonomy-item_name-tabs",
        **attributes[:name].except("machine_translations")
      )
      click_on "Create item"
    end

    it "creates a new taxonomy item" do
      expect(page).to have_content(translated(attributes[:name]))
    end
  end

  context "when creating a new taxonomy item with invalid data" do
    let!(:taxonomy) { create(:taxonomy, organization:) }

    before do
      visit decidim_admin.taxonomies_path
      click_edit_taxonomy
      click_on "New item"
      fill_in_i18n(
        :taxonomy_item_name,
        "#taxonomy-item_name-tabs",
        en: ""
      )
      click_on "Create item"
    end

    it "displays an error message" do
      expect(page).to have_content("cannot be blank")
    end
  end

  context "when creating a new taxonomy item for a parent taxonomy" do
    let!(:taxonomy) { root_taxonomy }
    let!(:root_taxonomy) { create(:taxonomy, organization:) }
    let!(:parent_taxonomy) { create(:taxonomy, organization:, parent: root_taxonomy) }

    before do
      visit decidim_admin.taxonomies_path
      click_edit_taxonomy
      click_on "New item"
      fill_in_i18n(
        :taxonomy_item_name,
        "#taxonomy-item_name-tabs",
        **attributes[:name].except("machine_translations")
      )
      select translated(parent_taxonomy.name), from: "taxonomy_parent_id"
      click_on "Create item"
    end

    it "creates a new taxonomy item" do
      within(".js-sortable tr", text: translated(parent_taxonomy.name)) do
        expect(page).to have_content(translated(attributes[:name]))
      end
    end
  end

  context "when editing a taxonomy" do
    let!(:taxonomy) { create(:taxonomy, organization:) }

    before do
      visit decidim_admin.taxonomies_path
      click_edit_taxonomy
      fill_in_i18n(
        :taxonomy_name,
        "#taxonomy-name-tabs",
        **attributes[:name].except("machine_translations")
      )
      click_on "Update"
    end

    it "displays a success message" do
      expect(page).to have_content("Taxonomy updated successfully.")
    end

    it "updates the taxonomy" do
      expect(page).to have_content(translated(attributes[:name]))
    end

    context "and the organization has multiple languages" do
      before do
        I18n.available_locales = %w(en ca es fr it)
        Decidim.available_locales = %w(en ca es fr it)
        I18n.backend.reload!

        Decidim::Admin.send(:remove_const, :TaxonomyForm)
        Decidim::Admin.send(:remove_const, :TaxonomyItemForm)
        load "#{Decidim::Admin::Engine.root}/app/forms/decidim/admin/taxonomy_form.rb"
        load "#{Decidim::Admin::Engine.root}/app/forms/decidim/admin/taxonomy_item_form.rb"

        organization.update!(available_locales: %w(en ca es fr it))
      end

      after do
        I18n.available_locales = %w(en ca es)
        Decidim.available_locales = %w(en ca es)
        I18n.backend.reload!

        Decidim::Admin.send(:remove_const, :TaxonomyForm)
        Decidim::Admin.send(:remove_const, :TaxonomyItemForm)
        load "#{Decidim::Admin::Engine.root}/app/forms/decidim/admin/taxonomy_form.rb"
        load "#{Decidim::Admin::Engine.root}/app/forms/decidim/admin/taxonomy_item_form.rb"
      end

      it "updates individually the translations" do
        within "tr", text: translated(attributes[:name]) do
          find("button[data-controller='dropdown']").click
          click_on "Edit"
        end

        click_on "New item"

        within "#taxonomy-item-form" do
          select "English", from: "taxonomy-item_name-tabs"
          first('input[type="text"]', visible: true).set("My english value")

          select "Italiano", from: "taxonomy-item_name-tabs"
          first('input[type="text"]', visible: true).set("My italian value")

          click_on "Create item"
        end

        expect(page).to have_content("My english value")

        within "tr", text: "My english value" do
          find("button[data-controller='dropdown']").click
          click_on "Edit"
        end

        expect(page).to have_content("My english value")
        expect(taxonomy.reload.children.last.name["en"]).to eq("My english value")
        expect(taxonomy.reload.children.last.name["it"]).to eq("My italian value")

        within "#taxonomy-item-form" do
          select "English", from: "taxonomy-item_name-tabs"
          first('input[type="text"]', visible: true).set("My modified english value")

          select "Italiano", from: "taxonomy-item_name-tabs"
          first('input[type="text"]', visible: true).set("My modified italian value")

          click_on "Update item"
        end

        expect(page).to have_content("My modified english value")
        expect(taxonomy.reload.children.last.name["en"]).to eq("My modified english value")
        expect(taxonomy.reload.children.last.name["it"]).to eq("My modified italian value")
      end
    end
  end

  context "when deleting a taxonomy" do
    let!(:taxonomy) { create(:taxonomy, organization:) }

    before do
      visit decidim_admin.taxonomies_path
    end

    it "displays a success message" do
      click_delete_taxonomy
      expect(page).to have_content("Taxonomy successfully destroyed.")
      expect(page).to have_no_content(taxonomy.name)
    end
  end

  context "when reordering root taxonomies" do
    let!(:taxonomy1) { create(:taxonomy, :with_children, children_count: 1, organization:) }
    let!(:taxonomy2) { create(:taxonomy, :with_children, children_count: 2, organization:) }
    let!(:taxonomy3) { create(:taxonomy, :with_children, children_count: 3, organization:) }

    before do
      visit decidim_admin.taxonomies_path
    end

    it "reorders the taxonomies", :js do
      expect(page).to have_css(".js-sortable")

      within ".js-sortable" do
        expect(page).to have_content(translated(taxonomy1.name))
        expect(page).to have_content(translated(taxonomy2.name))
        expect(page).to have_content(translated(taxonomy3.name))
      end

      page.execute_script(<<~JS)
        var first = document.querySelector('.js-sortable tr:first-child');
        var last = document.querySelector('.js-sortable tr:last-child');
        last.parentNode.insertBefore(first, last.nextSibling);
        var event = new Event('sortupdate', {bubbles: true});
        document.querySelector('.js-sortable').dispatchEvent(event);
      JS

      within ".js-sortable tr:first-child td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy2.name))
      end
      within ".js-sortable tr:nth-child(2) td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy3.name))
      end
      within ".js-sortable tr:last-child td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy1.name))
      end

      # Refresh the page to ensure the order is persisted
      visit current_path

      within ".js-sortable tr:first-child td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy2.name))
      end
      within ".js-sortable tr:nth-child(2) td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy3.name))
      end
      within ".js-sortable tr:last-child td:nth-child(2)" do
        expect(page).to have_content(translated(taxonomy1.name))
      end
    end
  end

  context "when multiple pages" do
    let!(:taxonomies) { create_list(:taxonomy, 51, organization:) }

    before do
      visit decidim_admin.taxonomies_path(page: 2)
    end

    it "displays the pagination" do
      expect(page).to have_content(translated(taxonomies[Decidim::Paginable::OPTIONS.first].name))
      expect(page).to have_content("Drag over for previous page")
      expect(page).to have_link("Prev")

      all(".js-sortable tr").last.drag_to(all(".js-sortable tr").first)

      expect(page).to have_content("Drag over for next page")
      expect(page).to have_content(translated(taxonomies[Decidim::Paginable::OPTIONS.first].name))
      expect(page).to have_no_content(translated(taxonomies[Decidim::Paginable::OPTIONS.first - 1].name))
    end
  end

  def click_delete_taxonomy
    within "tr", text: translated(taxonomy.name) do
      find("button[data-controller='dropdown']").click
      accept_confirm { click_on "Delete" }
    end
  end

  def click_edit_taxonomy
    within "tr", text: translated(taxonomy.name) do
      find("button[data-controller='dropdown']").click
      click_on "Edit"
    end
  end
end

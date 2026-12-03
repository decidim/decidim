# frozen_string_literal: true

shared_examples "manage proposals" do
  let(:address) { "Some address" }
  let(:latitude) { 40.1234 }
  let(:longitude) { 2.1234 }
  let(:participatory_process) { create(:participatory_process, :with_phases, organization:, scope: participatory_process_scope) }
  let(:participatory_process_scope) { nil }
  let(:proposal_title) { translated(proposal.title) }
  let(:attached_image_filename) { "city.jpeg" }
  let(:attached_image_path) { Decidim::Dev.asset(attached_image_filename) }

  before do
    stub_geocoding(address, [latitude, longitude])
  end

  context "when previewing proposals" do
    it "allows the user to preview the proposal" do
      within "tr", text: proposal_title do
        find("button[data-controller='dropdown']").click
        preview_window = window_opened_by { click_on "Preview" }

        within_window preview_window do
          expect(page).to have_current_path(resource_locator(proposal).path)
        end
      end
    end
  end

  describe "listing" do
    it "names the proposal selection checkboxes and allows selecting or clearing all proposals" do
      select_all = find_by_id("proposals_bulk")
      expect(select_all["aria-label"]).to eq("Select all proposals")

      within "tr[data-id='#{proposal.id}']" do
        expect(find(".js-proposal-list-check")["aria-label"]).to eq("Select proposal: #{proposal_title}")
      end

      select_all.set(true)
      expect(page).to have_css(".js-proposal-list-check:checked", count: reportables.size + 1)

      select_all.set(false)
      expect(page).to have_no_css(".js-proposal-list-check:checked")

      within "tr[data-id='#{proposal.id}']" do
        find(".js-proposal-list-check").set(true)
      end

      expect(page).to have_css(".js-proposal-list-check:checked", count: 1)
      expect(select_all).not_to be_checked
    end

    context "with enriched content" do
      before do
        proposal.update!(title: { en: "Proposal <strong>title</strong>" })
        visit current_path
      end

      it "displays the correct title" do
        expect(page.html).to include("Proposal &lt;strong&gt;title&lt;/strong&gt;")
      end

      it "renders the checkbox name as plain text" do
        within "tr[data-id='#{proposal.id}']" do
          expect(find(".js-proposal-list-check")["aria-label"]).to eq("Select proposal: Proposal <strong>title</strong>")
        end
      end
    end
  end

  describe "creation" do
    context "when official_proposals setting is enabled" do
      before do
        current_component.update!(settings: { official_proposals_enabled: true })
      end

      context "when creation is enabled" do
        before do
          current_component.update!(
            phase_settings: {
              current_component.participatory_space.active_phase.id => {
                creation_enabled: true
              }
            }
          )

          visit_component_admin
        end

        describe "admin form" do
          before { click_on "New proposal" }

          it_behaves_like "having a rich text editor", "new_proposal", "full"
        end

        context "when not taxonomy filters are defined" do
          let(:attributes) { attributes_for(:proposal, component: current_component) }

          it "creates a new proposal", versioning: true do
            click_on "New proposal"

            within ".new_proposal" do
              fill_in_i18n :proposal_title, "#proposal-title-tabs", **attributes[:title].except("machine_translations")
              fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", **attributes[:body].except("machine_translations")
              expect(page).to have_no_text(decidim_sanitize_translated(root_taxonomy.name))
              find("*[type=submit]").click
            end

            expect(page).to have_callout("Proposal successfully created.")

            within "table" do
              proposal = Decidim::Proposals::Proposal.last

              expect(page).to have_text(translated(attributes[:title]))
              expect(translated(proposal.body)).to eq("<p>#{strip_tags(translated(attributes[:body]))}</p>")
              expect(proposal.taxonomies).to eq([])
            end
            visit decidim_admin.root_path
            expect(page).to have_text("created the proposal #{translated(attributes[:title])} from the merging of")

            visit decidim.last_activities_path
            expect(page).to have_text("New proposal: #{translated(attributes[:title])}")

            within "#filters" do
              find("a", class: "filter", text: "Proposal", match: :first).click
            end
            expect(page).to have_text("New proposal: #{translated(attributes[:title])}")
          end
        end

        context "when filters are defined" do
          before do
            component.update!(settings: { taxonomy_filters: [taxonomy_filter.id] })
          end

          it "cannot be related to a scope, because it has no children" do
            click_on "New proposal"

            within "form" do
              expect(page).to have_no_text(/Scope/i)
            end
          end

          it "creates a new proposal related to the process scope" do
            click_on "New proposal"

            within ".new_proposal" do
              fill_in_i18n :proposal_title, "#proposal-title-tabs", en: "Make decidim great again"
              fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", en: "Decidim is great but it can be better"
              select decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}"
              find("*[type=submit]").click
            end

            expect(page).to have_callout("Proposal successfully created.")

            within "table" do
              proposal = Decidim::Proposals::Proposal.last

              expect(page).to have_text("Make decidim great again")
              expect(translated(proposal.body)).to eq("<p>Decidim is great but it can be better</p>")
              expect(proposal.taxonomies).to eq([taxonomy])
            end
          end

          context "when geocoding is enabled" do
            let(:geocoded_success_message) { "Proposal successfully created." }

            before do
              current_component.update!(settings: { geocoding_enabled: true, taxonomy_filters: [taxonomy_filter.id] })
            end

            it "creates a new proposal related to the taxonomy" do
              click_on "New proposal"

              within ".new_proposal" do
                fill_in_i18n :proposal_title, "#proposal-title-tabs", en: "Make decidim great again"
                fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", en: "Decidim is great but it can be better"
                fill_in :proposal_address, with: address
                select decidim_sanitize_translated(taxonomy.name), from: "taxonomies-#{taxonomy_filter.id}"
                find("*[type=submit]").click
              end

              expect(page).to have_callout("Proposal successfully created.")

              within "table" do
                proposal = Decidim::Proposals::Proposal.last

                expect(page).to have_text("Make decidim great again")
                expect(translated(proposal.body)).to eq("<p>Decidim is great but it can be better</p>")
                expect(proposal.taxonomies).to eq([taxonomy])
              end
            end

            it_behaves_like(
              "a record with front-end geocoding address field",
              Decidim::Proposals::Proposal,
              within_selector: ".new_proposal",
              address_field: :proposal_address
            ) do
              let(:geocoded_address_value) { address }
              let(:geocoded_address_coordinates) { [latitude, longitude] }

              before do
                click_on "New proposal"

                within ".new_proposal" do
                  fill_in_i18n :proposal_title, "#proposal-title-tabs", en: "Make decidim great again"
                  fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", en: "Decidim is great but it can be better"
                end
              end
            end
          end
        end

        context "when attachments are allowed" do
          before do
            current_component.update!(settings: { attachments_allowed: true })
          end

          it "creates a new proposal with attachments" do
            click_on "New proposal"

            within ".new_proposal" do
              fill_in_i18n :proposal_title, "#proposal-title-tabs", en: "Proposal with attachments"
              fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", en: "This is my proposal and I want to upload attachments."
            end

            dynamically_attach_file(:proposal_attachments, attached_image_path)

            within ".new_proposal" do
              find("*[type=submit]").click
            end

            expect(page).to have_callout("Proposal successfully created.")

            visit resource_locator(Decidim::Proposals::Proposal.last).path
            expect(page).to have_text("Images")
            expect(page).to have_css("img[src*=\"city.jpeg\"]", count: 1)
          end
        end

        context "when proposals comes from a meeting" do
          let!(:meeting_component) { create(:meeting_component, participatory_space: participatory_process) }
          let!(:meetings) { create_list(:meeting, 3, :published, component: meeting_component) }

          it "creates a new proposal with meeting as author" do
            click_on "New proposal"

            within ".new_proposal" do
              fill_in_i18n :proposal_title, "#proposal-title-tabs", en: "Proposal with meeting as author"
              fill_in_i18n_editor :proposal_body, "#proposal-body-tabs", en: "Proposal body of meeting as author"
              execute_script("$('#proposal_created_in_meeting').change()")
              find_by_id("proposal_created_in_meeting").set(true)
              select translated(meetings.first.title), from: :proposal_meeting_id
              find("*[type=submit]").click
            end

            expect(page).to have_callout("Proposal successfully created.")

            within "table" do
              proposal = Decidim::Proposals::Proposal.last

              expect(page).to have_text("Proposal with meeting as author")
              expect(translated(proposal.body)).to eq("<p>Proposal body of meeting as author</p>")
            end
          end
        end
      end

      context "when creation is not enabled" do
        before do
          current_component.update!(
            settings: { official_proposals_enabled: false },
            phase_settings: {
              current_component.participatory_space.active_phase.id => {
                creation_enabled: false
              }
            }
          )
        end

        it "cannot create a new proposal from the main site" do
          visit_component
          expect(page).to have_no_button("New Proposal")
        end

        it "cannot create a new proposal from the admin site" do
          visit_component_admin
          expect(page).to have_no_link("New proposal")
        end
      end
    end

    context "when official_proposals setting is disabled" do
      before do
        current_component.update!(settings: { official_proposals_enabled: false })
      end

      it "cannot create a new proposal from the main site" do
        visit_component
        expect(page).to have_no_button("New Proposal")
      end

      it "cannot create a new proposal from the admin site" do
        visit_component_admin
        expect(page).to have_no_link("New proposal")
      end
    end
  end

  context "when the proposal_answering component setting is enabled" do
    before do
      current_component.update!(settings: { proposal_answering_enabled: true })
    end

    context "when the proposal_answering phase setting is enabled" do
      before do
        current_component.update!(
          phase_settings: {
            current_component.participatory_space.active_phase.id => {
              proposal_answering_enabled: true
            }
          }
        )
      end

      it "can reject a proposal" do
        go_to_admin_proposal_page_answer_section(proposal)

        within ".edit_proposal_answer" do
          fill_in_i18n_editor(
            :proposal_answer_answer,
            "#proposal_answer-answer-tabs",
            en: "The proposal does not make any sense",
            es: "La propuesta no tiene sentido",
            ca: "La proposta no te sentit"
          )
          choose "Rejected"
          click_on "Answer"
        end

        expect(page).to have_callout("Proposal successfully answered")

        within "tr", text: proposal_title do
          expect(page).to have_text("Rejected")
        end

        proposal.reload
        expect(proposal.answered_at).to be_within(5.seconds).of Time.zone.now
        expect(proposal.status_published_at).to be_within(5.seconds).of Time.zone.now
      end

      it "can accept a proposal" do
        go_to_admin_proposal_page_answer_section(proposal)

        within ".edit_proposal_answer" do
          choose "Accepted"
          click_on "Answer"
        end

        expect(page).to have_callout("Proposal successfully answered")

        within "tr", text: proposal_title do
          expect(page).to have_text("Accepted")
        end

        proposal.reload
        expect(proposal.answered_at).to be_within(5.seconds).of Time.zone.now
        expect(proposal.status_published_at).to be_within(5.seconds).of Time.zone.now
      end

      it "can mark a proposal as evaluating" do
        go_to_admin_proposal_page_answer_section(proposal)

        within ".edit_proposal_answer" do
          choose "Evaluating"
          click_on "Answer"
        end

        expect(page).to have_callout("Proposal successfully answered")

        within "tr", text: proposal_title do
          expect(page).to have_text("Evaluating")
        end

        proposal.reload
        expect(proposal.answered_at).to be_within(5.seconds).of Time.zone.now
        expect(proposal.status_published_at).to be_within(5.seconds).of Time.zone.now
      end

      it "can mark a proposal as 'not answered'" do
        proposal.assign_status("rejected")
        proposal.update!(
          answer: {
            "en" => "I do not like it"
          },
          answered_at: Time.current
        )

        go_to_admin_proposal_page_answer_section(proposal)

        within ".edit_proposal_answer" do
          choose "Not answered"
          click_on "Answer"
        end

        expect(page).to have_callout("Proposal successfully answered")

        within "tr", text: proposal_title do
          expect(page).to have_text("Not answered")
        end

        proposal.reload
        expect(proposal.answered_at).to be_nil
        expect(proposal.status_published_at).to be_nil
      end

      it "can edit a proposal answer" do
        proposal.assign_status("rejected")
        proposal.update!(
          answer: {
            "en" => "I do not like it"
          },
          answered_at: Time.current
        )

        visit_component_admin

        within "tr", text: proposal_title do
          expect(page).to have_text("Rejected")
        end

        go_to_admin_proposal_page_answer_section(proposal)

        within ".edit_proposal_answer" do
          choose "Accepted"
          click_on "Answer"
        end

        expect(page).to have_callout("Proposal successfully answered")

        within "tr", text: proposal_title do
          expect(page).to have_text("Accepted")
        end

        proposal.reload
        expect(proposal.answered_at).to be_within(5.seconds).of Time.zone.now
      end
    end

    context "when the proposal_answering phase setting is disabled" do
      before do
        current_component.update!(
          phase_settings: {
            current_component.participatory_space.active_phase.id => {
              proposal_answering_enabled: false
            }
          }
        )
      end

      it "cannot answer a proposal" do
        visit current_path

        within "tr", text: proposal_title do
          expect(page).to have_no_link("Answer")
        end
      end
    end

    context "when the proposal is an emendation" do
      let!(:amendable) { create(:proposal, component: current_component) }
      let!(:emendation) { create(:proposal, component: current_component) }
      let!(:amendment) { create(:amendment, amendable:, emendation:, state: "evaluating") }

      it "cannot answer a proposal" do
        visit_component_admin
        within "tr", text: I18n.t("decidim/amendment", scope: "activerecord.models", count: 1) do
          expect(page).to have_no_link("Answer")
        end
      end
    end
  end

  context "when the proposal_answering component setting is disabled" do
    before do
      current_component.update!(settings: { proposal_answering_enabled: false })
    end

    it "cannot answer a proposal" do
      go_to_admin_proposal_page(proposal)

      expect(page).to have_no_css(".edit_proposal_answer")
    end
  end

  context "when the votes_enabled component setting is disabled" do
    before do
      current_component.update!(
        phase_settings: {
          component.participatory_space.active_phase.id => {
            votes_enabled: false
          }
        }
      )
    end

    it "does not show the votes column" do
      visit current_path

      within "thead" do
        expect(page).to have_no_text("VOTES")
      end
    end
  end

  context "when the votes_enabled component setting is enabled" do
    before do
      current_component.update!(
        phase_settings: {
          component.participatory_space.active_phase.id => {
            votes_enabled: true
          }
        }
      )
    end

    it "shows the votes column" do
      visit current_path

      within "thead" do
        expect(page).to have_text("Votes")
      end
    end
  end

  def go_to_admin_proposal_page(proposal)
    proposal_title = translated(proposal.title)
    within "tr", text: proposal_title do
      find("button[data-controller='dropdown']").click
      click_on "Answer proposal"
    end
  end

  def go_to_admin_proposal_page_answer_section(proposal)
    go_to_admin_proposal_page(proposal)

    expect(page).to have_css(".edit_proposal_answer")
  end
end

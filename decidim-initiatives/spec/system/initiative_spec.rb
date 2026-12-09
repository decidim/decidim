# frozen_string_literal: true

require "spec_helper"

describe "Initiative" do
  let(:organization) { create(:organization) }
  let(:state) { :open }
  let(:base_initiative) do
    create(:initiative, organization:, state:)
  end

  before do
    switch_to_host(organization.host)
  end

  context "when the initiative does not exist" do
    it_behaves_like "a 404 page" do
      let(:target_path) { decidim_initiatives.initiative_path(99_999_999, locale: I18n.locale) }
    end
  end

  describe "initiative page" do
    let!(:initiative) { base_initiative }
    let(:attached_to) { initiative }

    before do
      allow(Decidim::Initiatives).to receive(:print_enabled).and_return(true)
    end

    it_behaves_like "editable content for admins" do
      let(:target_path) { decidim_initiatives.initiative_path(initiative, locale: I18n.locale) }
    end

    context "when requesting the initiative path" do
      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      shared_examples_for "initiative shows signatures" do
        it "shows signatures for the state" do
          within ".progress-bar__number" do
            expect(page).to have_css("span", count: 2)
          end
        end
      end

      shared_examples_for "initiative does not show signatures" do
        it "does not show signatures for the state" do
          expect(page).to have_no_css(".progress-bar__container")
        end
      end

      it "shows the details of the given initiative" do
        within "[data-content]" do
          expect(page).to have_text(translated(initiative.title, locale: :en))
          expect(page).to have_text(ActionView::Base.full_sanitizer.sanitize(translated(initiative.description, locale: :en), tags: []))
          expect(page).to have_text(translated(initiative.type.title, locale: :en))
          expect(page).to have_text(translated(initiative.scope.name, locale: :en))
          expect(page).to have_text(initiative.reference)
        end
      end

      context "when signature interval is defined" do
        let(:base_initiative) do
          create(:initiative,
                 organization:,
                 signature_start_date: 1.day.ago,
                 signature_end_date: 1.day.from_now,
                 state:)
        end

        it "displays collection period" do
          within ".initiatives__card__grid-metadata-dates" do
            expect(page).to have_text(1.day.ago.strftime("%d %b"))
            expect(page).to have_text(1.day.from_now.strftime("%d %b"))
          end
        end
      end

      it_behaves_like "initiative shows signatures"

      context "when initiative state is rejected" do
        let(:state) { :rejected }

        it_behaves_like "initiative shows signatures"
      end

      context "when initiative state is accepted" do
        let(:state) { :accepted }

        it_behaves_like "initiative shows signatures"
      end

      context "when initiative state is created" do
        let(:state) { :created }

        it_behaves_like "initiative does not show signatures"
      end

      context "when initiative state is validating" do
        let(:state) { :validating }

        it_behaves_like "initiative does not show signatures"
      end

      context "when initiative state is discarded" do
        let(:state) { :discarded }

        it_behaves_like "initiative does not show signatures"
      end

      it_behaves_like "has attachments tabs"

      context "when the initiative is not published" do
        let(:state) { :created }

        before do
          initiative.update!(published_at: nil)
        end

        it "does not display comments section" do
          expect(page).to have_no_css(".comments")
          expect(page).to have_no_text("0 comments")
        end
      end

      context "when the initiative is published" do
        it "displays comments section" do
          expect(page).to have_css(".comments")
          expect(page).to have_text("0 comments")
        end
      end

      context "when comments are disabled" do
        let(:base_initiative) do
          create(:initiative, organization:, state:, scoped_type:)
        end

        let(:scoped_type) do
          create(:initiatives_type_scope,
                 type: create(:initiatives_type,
                              :with_comments_disabled,
                              organization:,
                              signature_type: "online"))
        end

        it "does not have comments" do
          expect(page).to have_no_css(".comments")
          expect(page).to have_no_text("0 comments")
        end
      end

      context "when the description contains an embedded video" do
        let(:base_initiative) do
          create(:initiative, organization:, state:, description:)
        end

        it_behaves_like "has embedded video in description", :description
      end
    end

    context "when I am the author of the initiative" do
      before do
        sign_in initiative.author
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      shared_examples_for "initiative does not show send to technical validation" do
        it { expect(page).to have_no_link("Send to technical validation") }
      end

      context "when initiative state is created" do
        let(:state) { :created }

        context "when the user cannot send the initiative to technical validation" do
          before do
            initiative.update!(published_at: nil)
            initiative.committee_members.destroy_all
            visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
          end

          it_behaves_like "initiative does not show send to technical validation"

          it { expect(page).to have_text("Before sending your initiative for technical validation") }
          it { expect(page).to have_link("Edit") }
        end

        context "when the user can send the initiative to technical validation" do
          before do
            initiative.update!(published_at: nil)
            visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
          end

          it { expect(page).to have_link("Send to technical validation", href: decidim_initiatives.send_to_technical_validation_initiative_path(initiative, locale: I18n.locale)) }
          it { expect(page).to have_text('If everything looks ok, click on "Send to technical validation" for an administrator to review and publish your initiative') }
        end
      end

      context "when initiative state is validating" do
        let(:state) { :validating }

        it { expect(page).to have_no_link("Edit") }

        it_behaves_like "initiative does not show send to technical validation"
      end

      context "when initiative state is discarded" do
        let(:state) { :discarded }

        it_behaves_like "initiative does not show send to technical validation"
      end

      context "when initiative state is open" do
        let(:state) { :open }

        it_behaves_like "initiative does not show send to technical validation"
      end

      context "when initiative state is rejected" do
        let(:state) { :rejected }

        it_behaves_like "initiative does not show send to technical validation"
      end

      context "when initiative state is accepted" do
        let(:state) { :accepted }

        it_behaves_like "initiative does not show send to technical validation"
      end
    end
  end

  it_behaves_like "followable space content for users" do
    let(:initiative) { base_initiative }
    let!(:user) { create(:user, :confirmed, organization:) }
    let(:followable) { initiative }
    let(:followable_path) { decidim_initiatives.initiative_path(initiative, locale: I18n.locale) }
  end

  describe "initiative components" do
    let!(:initiative) { base_initiative }
    let!(:meetings_component) { create(:component, :published, participatory_space: initiative, manifest_name: :meetings) }
    let!(:published_proposals_component) { create(:component, :published, participatory_space: initiative, manifest_name: :proposals) }
    let!(:unpublished_proposals_component) { create(:component, :unpublished, participatory_space: initiative, manifest_name: :proposals) }
    let!(:blogs_component) { create(:component, :published, participatory_space: initiative, manifest_name: :blogs) }
    let!(:debates_component) { create(:component, participatory_space: initiative, manifest_name: :debates) }
    let!(:elections_component) { create(:component, :published, participatory_space: initiative, manifest_name: :elections) }

    before do
      create_list(:meeting, 3, :published, component: meetings_component)
      allow(Decidim).to receive(:component_manifests).and_return([meetings_component.manifest, debates_component.manifest, published_proposals_component.manifest, unpublished_proposals_component.manifest, blogs_component.manifest, elections_component.manifest])
    end

    context "when requesting the initiative path" do
      before { visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale) }

      it "shows the components" do
        within ".participatory-space__nav-container" do
          expect(page).to have_text(translated(meetings_component.name))
          expect(page.html).to include(decidim_escape_translated(meetings_component.name).gsub("&quot;", "\""))
          expect(page).to have_no_text(translated(unpublished_proposals_component.name))
          expect(page).to have_text(translated(blogs_component.name))
          expect(page.html).to include(decidim_escape_translated(blogs_component.name).gsub("&quot;", "\""))
        end
      end

      it "allows visiting the components" do
        within ".participatory-space__nav-container" do
          click_on translated(meetings_component.name)
        end

        expect(page).to have_css('[id^="meetings__meeting"]', count: 3)
      end

      context "when visiting proposals component" do
        let!(:proposal) { create(:proposal, :published, component: published_proposals_component) }
        let(:user) { create(:user, :confirmed, organization:) }

        before do
          sign_in user, scope: :user
          visit main_component_path(published_proposals_component)
        end

        it "displays the proposals index without errors" do
          expect(page).to have_css('[id^="proposals__proposal"]', count: 1)
          expect(page).to have_text(translated(proposal.title))
        end
      end

      context "when visiting the debates component" do
        let!(:debate) { create(:debate, component: debates_component) }
        let!(:another_debate) { create(:debate, component: debates_component) }
        let(:user) { create(:user, :confirmed, organization:) }

        before do
          sign_in user, scope: :user
          visit main_component_path(debates_component)
        end

        it "displays the debates index without errors" do
          expect(page).to have_css('[id^="debates__debate"]', count: 2)
          expect(page).to have_text(translated(debate.title))
        end
      end

      context "when visiting the elections component" do
        let!(:election) { create(:election, :published, component: elections_component) }
        let!(:another_election) { create(:election, :published, component: elections_component) }
        let(:user) { create(:user, :confirmed, organization:) }

        before do
          sign_in user, scope: :user
          visit main_component_path(elections_component)
        end

        it "displays the elections index without errors" do
          expect(page).to have_css('[id^="elections__election"]', count: 2)
          expect(page).to have_text(translated(election.title))
        end
      end
    end

    context "when initiative state is created" do
      let(:state) { :created }

      before do
        initiative.update!(published_at: nil)
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "does not show the components menu" do
        expect(page).to have_no_css(".participatory-space__nav-container")
      end
    end

    context "when initiative state is validating" do
      let(:state) { :validating }

      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "does not show the components menu" do
        expect(page).to have_no_css(".participatory-space__nav-container")
      end
    end

    context "when initiative state is discarded" do
      let(:state) { :discarded }

      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "does not show the components menu" do
        expect(page).to have_no_css(".participatory-space__nav-container")
      end
    end

    context "when initiative state is rejected" do
      let(:state) { :rejected }

      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "does not show the components menu" do
        expect(page).to have_no_css(".participatory-space__nav-container")
      end
    end

    context "when initiative state is open" do
      let(:state) { :open }

      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "shows the components menu" do
        expect(page).to have_css(".participatory-space__nav-container")
      end
    end

    context "when initiative state is accepted" do
      let(:state) { :accepted }

      before do
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "shows the components menu" do
        expect(page).to have_css(".participatory-space__nav-container")
      end
    end

    context "when signed in as the author of the initiative" do
      before do
        sign_in initiative.author
        visit decidim_initiatives.initiative_path(initiative, locale: I18n.locale)
      end

      it "has special permissions to create posts" do
        within ".participatory-space__nav-container" do
          click_on translated(blogs_component.name)
        end

        expect(page).to have_text("New post")
      end

      it "has special permissions to create meetings" do
        within ".participatory-space__nav-container" do
          click_on translated(meetings_component.name)
        end

        expect(page).to have_text("New meeting")
      end
    end
  end
end

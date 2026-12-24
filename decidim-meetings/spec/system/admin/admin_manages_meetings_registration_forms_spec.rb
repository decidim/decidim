# frozen_string_literal: true

require "spec_helper"

require "decidim/forms/test/shared_examples/questionnaire_admin_access"

describe "Admin manages meetings registration forms" do
  let(:manifest_name) { "meetings" }
  let(:callout_success) { "Form successfully saved." }
  let(:callout_failure) { "There was a problem saving" }

  let!(:questionnaire) { create(:questionnaire) }
  let!(:meeting) { create(:meeting, scope:, component: current_component, questionnaire:, registrations_enabled: true, registration_form_enabled: true) }

  include_context "when managing a component as an admin"

  it_behaves_like "questionnaire admin access", denied_error: 404

  it_behaves_like "manage questionnaires"

  def registrations_edit_path
    Decidim::EngineRouter.admin_proxy(component).edit_meeting_registrations_path(meeting_id: meeting.id)
  end

  def questionnaire_edit_path
    Decidim::EngineRouter.admin_proxy(component).edit_meeting_registrations_form_path(meeting_id: meeting.id)
  end

  def manage_questions_path
    Decidim::EngineRouter.admin_proxy(component).edit_questions_meeting_registrations_form_path(meeting_id: meeting.id)
  end

  def questionnaire_public_path
    Decidim::EngineRouter.main_proxy(component).join_meeting_registration_path(meeting_id: meeting.id)
  end

  def update_component_settings_or_attributes
    component.update!(
      phase_settings: {
        component.participatory_space.active_phase.id => {
          allow_responses: true
        }
      }
    )
  end

  def see_questionnaire_questions; end

  describe "manages registration form" do
    it "allows to change the custom content in registration email" do
      visit registrations_edit_path
      find_by_id("meeting_customize_registration_email").click

      expect(page).to have_text "This text will appear in the middle of the registration confirmation email"
      fill_in_i18n_editor(
        :meeting_registration_email_custom_content,
        "#meeting-registration_email_custom_content-tabs",
        en: "We are very happy you registered for this event!"
      )
    end
  end

  context "when managing the registration form questions" do
    before { visit manage_questions_path }

    it_behaves_like "uses questionnaire templates", :meeting

    context "with a newly created registration form" do
      let!(:templates) { create_list(:questionnaire_template, 2, :with_questions, skip_injection: true, organization:) }

      before do
        time = Time.zone.now
        questionnaire.update!(created_at: time, updated_at: time, title: {}, description: {}, tos: {})
        visit questionnaire_edit_path
      end

      it "shows only one Continue button" do
        expect(page).to have_css(".main-tabs-menu__cta-button", text: "Continue", count: 1)
        expect(page).to have_css("[data-disabled-button]")

        choose("Select template")

        expect(page).to have_field(name: "select-template")
        expect(page).to have_css(".main-tabs-menu__cta-button", text: "Continue", count: 1)
        expect(page).to have_css("[data-disabled-button]")
      end
    end
  end
end

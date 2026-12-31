# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Meetings
    describe "Apply a questionnaire template to a meeting registration form" do
      let(:organization) { create(:organization) }
      let(:user) { create(:user, :admin, :confirmed, organization:) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:component) { create(:meeting_component, participatory_space: participatory_process) }
      let(:questionnaire) { create(:questionnaire) }
      let!(:meeting) { create(:meeting, component:, questionnaire:, registrations_enabled: true, registration_form_enabled: true) }
      let(:headers) { { "HOST" => organization.host } }
      let(:path) { "/en/admin/templates/questionnaire_templates/apply" }
      let(:chooser_path) { Decidim::EngineRouter.admin_proxy(component).edit_meeting_registrations_form_path(meeting_id: meeting.id) }
      let(:params) do
        {
          questionnaire_id: questionnaire.id,
          questionnaire: { questionnaire_template_id: "" },
          url: "http://#{organization.host}#{chooser_path}"
        }
      end

      before { login_as user, scope: :user }

      it "redirects back to the chooser asking to select a template" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.title })

        expect(response).to redirect_to(chooser_path)
        expect(flash[:alert]).to eq("Please select a template before continuing.")
      end
    end
  end
end

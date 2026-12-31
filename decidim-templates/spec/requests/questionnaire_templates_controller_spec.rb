# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Questionnaire templates cross-organization protection" do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:other_org) { create(:organization) }

  let(:participatory_process) { create(:participatory_process, :with_phases, organization:) }
  let(:component) { create(:surveys_component, participatory_space: participatory_process) }
  let(:survey) { create(:survey, component:) }
  let(:questionnaire) { survey.questionnaire }
  let!(:template) { create(:questionnaire_template, organization:) }

  let(:headers) { { "HOST" => organization.host } }

  before do
    questionnaire.update!(questionnaire_for: survey)
    login_as user, scope: :user
  end

  describe "POST /questionnaire_templates/apply" do
    let(:path) { "/en/admin/templates/questionnaire_templates/apply" }
    let(:params) do
      {
        questionnaire_id: questionnaire.id,
        questionnaire: { questionnaire_template_id: template.id },
        url: "/en/admin/"
      }
    end

    context "with a cross-organization questionnaire" do
      let(:other_process) { create(:participatory_process, :with_phases, organization: other_org) }
      let(:other_component) { create(:surveys_component, participatory_space: other_process) }
      let(:other_survey) { create(:survey, component: other_component) }
      let(:other_questionnaire) { other_survey.questionnaire }

      it "rejects the request without mutating the questionnaire" do
        other_questionnaire.update!(questionnaire_for: other_survey)
        previous_title = other_questionnaire.title

        post(path, params: params.merge(questionnaire_id: other_questionnaire.id), headers:)

        expect(other_questionnaire.reload.title).to eq(previous_title)
        expect(response).to have_http_status(:found)
        expect(response).to redirect_to("/en/admin/")
      end
    end

    context "with own questionnaire and template" do
      it "applies the template" do
        expect { post(path, params:, headers:) }
          .to(change { questionnaire.reload.title })

        expect(response).to have_http_status(:found)
      end
    end

    context "without selecting a template" do
      let(:chooser_path) { "/en/admin/participatory_processes/#{participatory_process.slug}/components/#{component.id}/manage/surveys/#{survey.id}/questions/edit_questions" }
      let(:params) do
        {
          questionnaire_id: questionnaire.id,
          questionnaire: { questionnaire_template_id: "" },
          url: "http://#{organization.host}#{chooser_path}"
        }
      end

      it "redirects back to the chooser asking to select a template" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.title })

        expect(response).to redirect_to(chooser_path)
        expect(flash[:alert]).to eq("Please select a template before continuing.")
      end

      context "when the template is invalid" do
        let(:params) do
          {
            questionnaire_id: questionnaire.id,
            questionnaire: { questionnaire_template_id: template.id },
            url: "http://#{organization.host}#{chooser_path}"
          }
        end

        before { template.update_column(:name, {}) } # rubocop:disable Rails/SkipsModelValidations

        it "redirects back to the chooser with an error" do
          expect { post(path, params:, headers:) }
            .not_to(change { questionnaire.reload.title })

          expect(response).to redirect_to(chooser_path)
          expect(flash[:error]).to eq("There was a problem applying this template.")
        end
      end
    end

    context "when the user is a process admin" do
      let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization:) }
      let!(:process_admin_role) { create(:participatory_process_user_role, role: :admin, user:, participatory_process:) }

      it "applies the template" do
        expect { post(path, params:, headers:) }
          .to(change { questionnaire.reload.title })

        expect(response).to have_http_status(:found)
      end
    end

    context "when the user is a user manager" do
      let(:user) { create(:user, :user_manager, :confirmed, organization:) }

      it "does not apply the template" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.title })

        expect(response).to have_http_status(:found)
      end
    end

    context "when a user manager targets a cross-organization questionnaire" do
      let(:user) { create(:user, :user_manager, :confirmed, organization:) }
      let(:other_process) { create(:participatory_process, :with_phases, organization: other_org) }
      let(:other_component) { create(:surveys_component, participatory_space: other_process) }
      let(:other_survey) { create(:survey, component: other_component) }
      let(:other_questionnaire) { other_survey.questionnaire }

      it "rejects the request without mutating the questionnaire" do
        other_questionnaire.update!(questionnaire_for: other_survey)
        previous_title = other_questionnaire.title

        post(path, params: params.merge(questionnaire_id: other_questionnaire.id), headers:)

        expect(other_questionnaire.reload.title).to eq(previous_title)
        expect(response).to have_http_status(:found)
      end
    end

    context "when the user is a process admin of an unmanaged space" do
      let(:unmanaged_process) { create(:participatory_process, organization:) }
      let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization:) }
      let!(:process_admin_role) { create(:participatory_process_user_role, role: :admin, user:, participatory_process: unmanaged_process) }

      it "does not apply the template" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.title })

        expect(response).to have_http_status(:found)
      end
    end

    context "with a protocol-relative url" do
      let(:params) do
        {
          questionnaire_id: questionnaire.id,
          questionnaire: { questionnaire_template_id: template.id },
          url: "//evil.example.org/phishing"
        }
      end

      it "does not redirect to the external host" do
        post(path, params:, headers:)

        expect(response.location).not_to include("evil.example.org")
      end
    end

    context "with an absolute external url" do
      let(:params) do
        {
          questionnaire_id: questionnaire.id,
          questionnaire: { questionnaire_template_id: template.id },
          url: "http://evil.example.org/phishing"
        }
      end

      it "does not redirect to the external host" do
        post(path, params:, headers:)

        expect(response.location).not_to include("evil.example.org")
      end
    end

    context "with an absolute same-origin url" do
      let(:params) do
        {
          questionnaire_id: questionnaire.id,
          questionnaire: { questionnaire_template_id: template.id },
          url: "http://#{organization.host}/en/admin/dashboard"
        }
      end

      it "redirects to the path" do
        post(path, params:, headers:)

        expect(response).to redirect_to("/en/admin/dashboard")
      end
    end
  end

  describe "POST /questionnaire_templates/skip" do
    let(:path) { "/en/admin/templates/questionnaire_templates/skip" }
    let(:params) { { questionnaire_id: questionnaire.id, url: "/en/admin/" } }

    context "with a cross-organization questionnaire" do
      let(:other_process) { create(:participatory_process, :with_phases, organization: other_org) }
      let(:other_component) { create(:surveys_component, participatory_space: other_process) }
      let(:other_survey) { create(:survey, component: other_component) }
      let(:other_questionnaire) { other_survey.questionnaire }

      it "rejects the request without touching the questionnaire" do
        other_questionnaire.update!(questionnaire_for: other_survey)
        previous_updated_at = other_questionnaire.reload.updated_at

        post(path, params: params.merge(questionnaire_id: other_questionnaire.id), headers:)

        expect(other_questionnaire.reload.updated_at).to eq(previous_updated_at)
        expect(response).to have_http_status(:found)
        expect(response).to redirect_to("/en/admin/")
      end
    end

    context "with own questionnaire" do
      it "touches the questionnaire" do
        expect { post(path, params:, headers:) }
          .to(change { questionnaire.reload.updated_at })

        expect(response).to have_http_status(:found)
      end
    end

    context "when the user is a process admin" do
      let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization:) }
      let!(:process_admin_role) { create(:participatory_process_user_role, role: :admin, user:, participatory_process:) }

      it "touches the questionnaire" do
        expect { post(path, params:, headers:) }
          .to(change { questionnaire.reload.updated_at })

        expect(response).to have_http_status(:found)
      end
    end

    context "when the user is a user manager" do
      let(:user) { create(:user, :user_manager, :confirmed, organization:) }

      it "does not touch the questionnaire" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.updated_at })

        expect(response).to have_http_status(:found)
      end
    end

    context "when the user is a process admin of an unmanaged space" do
      let(:unmanaged_process) { create(:participatory_process, organization:) }
      let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization:) }
      let!(:process_admin_role) { create(:participatory_process_user_role, role: :admin, user:, participatory_process: unmanaged_process) }

      it "does not touch the questionnaire" do
        expect { post(path, params:, headers:) }
          .not_to(change { questionnaire.reload.updated_at })

        expect(response).to have_http_status(:found)
      end
    end

    context "with a protocol-relative url" do
      let(:params) { { questionnaire_id: questionnaire.id, url: "//evil.example.org/phishing" } }

      it "does not redirect to the external host" do
        post(path, params:, headers:)

        expect(response.location).not_to include("evil.example.org")
      end
    end

    context "with an absolute external url" do
      let(:params) { { questionnaire_id: questionnaire.id, url: "http://evil.example.org/phishing" } }

      it "does not redirect to the external host" do
        post(path, params:, headers:)

        expect(response.location).not_to include("evil.example.org")
      end
    end

    context "with an absolute same-origin url" do
      let(:params) { { questionnaire_id: questionnaire.id, url: "http://#{organization.host}/en/admin/dashboard" } }

      it "redirects to the path" do
        post(path, params:, headers:)

        expect(response).to redirect_to("/en/admin/dashboard")
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"
require "decidim/core/test/shared_examples/softdeleteable_components_examples"

module Decidim
  module ParticipatoryProcesses
    module Admin
      describe ComponentsController do
        routes { Decidim::ParticipatoryProcesses::AdminEngine.routes }

        let(:organization) { create(:organization) }
        let(:current_user) { create(:user, :confirmed, :admin, organization:) }
        let!(:participatory_process) do
          create(
            :participatory_process,
            :published,
            organization:
          )
        end
        let(:component) do
          create(
            :component,
            manifest_name: :dummy,
            participatory_space: participatory_process
          )
        end

        let(:space) { participatory_process }

        before do
          request.env["decidim.current_organization"] = organization
          request.env["decidim.current_participatory_process"] = participatory_process
          sign_in current_user
        end

        describe "GET manage_trash_modal" do
          let(:params) do
            {
              participatory_process_slug: participatory_process.slug,
              id: component.id
            }
          end

          before do
            component.destroy!
            allow(controller).to receive(:component_resources).and_return([])
          end

          it "allows an admin to access the modal" do
            get(:manage_trash_modal, params:)

            expect(response).to(have_http_status(:ok))
          end

          context "when the user is not authenticated" do
            before { sign_out current_user }

            it "denies access" do
              get(:manage_trash_modal, params:)

              expect(response).to(be_redirect)
            end
          end

          context "when the user is not an admin" do
            let(:current_user) { create(:user, :confirmed, organization:) }

            it "denies access" do
              get(:manage_trash_modal, params:)

              expect(response).not_to(have_http_status(:ok))
            end
          end
        end

        it_behaves_like "a reorder components controller", slug_attribute: :participatory_process_slug
        it_behaves_like "a components controller to hide", slug_attribute: :participatory_process_slug

        describe "POST create" do
          let(:component_params) do
            {
              name_en: "Dummy component",
              settings: {
                comments_enabled: true,
                dummy_global_translatable_text_en: "Dummy text",
                error_honeypot_number: "1"
              },
              default_phase_settings: {
                comments_blocked: true,
                dummy_phase_translatable_text_en: "Dummy text"
              }
            }
          end

          it "rebuilds the component variable" do
            expect(Decidim::Component).to receive(:new).and_call_original

            post :create, params: { participatory_process_slug: participatory_process.slug, type: "dummy", component: component_params }

            expect(response).to render_template(:new)
          end
        end

        describe "PATCH update" do
          let(:component_params) do
            {
              name_en: "Dummy component",
              settings: {
                comments_enabled: true,
                dummy_global_translatable_text_en: "Dummy text"
              },
              default_phase_settings: {
                comments_blocked: true,
                dummy_phase_translatable_text_en: "Dummy text"
              }
            }
          end

          it "does not publish the default phase settings change" do
            expect(Decidim::SettingsChange).not_to receive(:publish)

            patch :update, params: { participatory_process_slug: participatory_process.slug, id: component.id, component: component_params }

            expect(response).to redirect_to components_path
          end
        end

        it_behaves_like "a soft-deletable component",
                        component_name: :component,
                        space_name: :participatory_process,
                        component_path: :components_path,
                        trash_path: :manage_trash_components_path
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"
require "decidim/templates/test/factories"

module Decidim
  module Proposals
    module Admin
      describe ProposalAnswersController do
        include Decidim::ApplicationHelper

        let(:user) { create(:user, :confirmed, :admin, organization: component.organization) }
        let(:component) { create(:proposal_component, :with_creation_enabled, :with_attachments_allowed) }
        let!(:emendation) { create(:proposal, component:) }
        let!(:amendment) { create(:amendment, amendable: proposal2, emendation:) }
        let(:proposal1) { create(:proposal, cost: nil, component:, proposal_status: nil) }
        let(:proposal2) { create(:proposal, cost: nil, component:, proposal_status: nil) }
        let(:proposal_status) { create(:proposal_status, component:) }
        let(:template) { create(:template, skip_injection: true, target: :proposal_answer, templatable: component, organization: component.organization, field_values: { "proposal_status_id" => proposal_status.id }) }
        let(:proposal_ids) { [proposal1.id, proposal2.id] }
        let(:params) do
          {
            proposal_ids:, template: { template_id: template.id }
          }
        end
        let(:context) do
          {
            current_organization: component.organization,
            current_participatory_space: component.participatory_space,
            current_component: component,
            current_user: user
          }
        end

        before do
          # The emendation is a polymorphic `has_one` and `amendable` goes through it, so neither
          # can be eager loaded; both are read once per proposal when `emendation?` is checked.
          ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :amended
          ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Proposals::Proposal", :association => :amendable

          sign_in user
          request.env["decidim.current_organization"] = component.organization
          request.env["decidim.current_participatory_space"] = component.participatory_space
          request.env["decidim.current_component"] = component
        end

        describe "PUT update" do
          let(:proposals_path) { "/decidim/proposals/admin/proposals/index" }
          let(:params) do
            {
              id: proposal1.id,
              internal_status: "accepted",
              component_id: component.id,
              participatory_process_slug: component.participatory_space.slug
            }
          end

          context "when costs are enabled" do
            before do
              component.update!(
                phase_settings: {
                  component.participatory_space.active_phase.id => {
                    answers_with_costs: true
                  }
                }
              )
              allow(controller).to receive(:proposals_path).and_return(proposals_path)
            end

            context "when the update is successful." do
              it "renders ProposalsAdmin#index view" do
                post(:update, params:)
                expect(response).to have_http_status(:found)
                expect(subject).to redirect_to(proposals_path)
              end
            end
          end
        end

        describe "POST update_multiple_answers" do
          it "enqueues ProposalAnswerJob for each proposal and redirects" do
            expect { post :update_multiple_answers, params: }.to have_enqueued_job(ProposalAnswerJob).exactly(2).times

            expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
            expect(flash[:notice]).to include("2 proposals will be answered using the template \"#{template.name["en"]}\".")
            expect(flash[:alert]).to be_nil
          end

          context "when some proposal fails" do
            before do
              valid = false
              # rubocop:disable-next RSpec/AnyInstance
              allow_any_instance_of(Decidim::Proposals::Admin::ProposalAnswerForm).to receive(:valid?) do |_arg|
                valid = !valid
              end
            end

            it "enqueues ProposalAnswerJob once and redirects" do
              expect { post :update_multiple_answers, params: }.to have_enqueued_job(ProposalAnswerJob).exactly(1).times

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
              expect(flash[:notice]).to include("1 proposals will be answered using the template \"#{template.name["en"]}\".")
              expect(flash[:alert]).to include("could not be answered due errors applying the template \"#{template.name["en"]}\".")
            end
          end

          context "when proposal is an emendation" do
            let(:proposal1) { emendation }

            it "enqueues ProposalAnswerJob once and redirects" do
              expect { post :update_multiple_answers, params: }.to have_enqueued_job(ProposalAnswerJob).exactly(1).times

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
              expect(flash[:notice]).to include("1 proposals will be answered using the template \"#{template.name["en"]}\".")
              expect(flash[:alert]).to include("Proposals with IDs [#{proposal1.id}] could not be answered due errors applying the template \"#{template.name["en"]}\".")
            end
          end

          context "when cost is not required" do
            before do
              component.update!(
                phase_settings: {
                  component.participatory_space.active_phase.id => {
                    answers_with_costs: true
                  }
                }
              )
            end

            it "redirects without an alert" do
              expect { post :update_multiple_answers, params: }.to have_enqueued_job(ProposalAnswerJob).exactly(2).times

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
              expect(flash[:notice]).to include("proposals will be answered using the template \"#{template.name["en"]}\".")
              expect(flash[:alert]).to be_nil
            end
          end

          context "when templates is not installed" do
            before do
              allow(Decidim).to receive(:module_installed?).and_call_original
              allow(Decidim).to receive(:module_installed?).with(:templates).and_return(false)
            end

            it "redirects with an alert" do
              expect { post :update_multiple_answers, params: }.not_to have_enqueued_job(ProposalAnswerJob)

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
              expect(flash[:alert]).to include("could not be answered due errors")
              expect(flash[:notice]).to be_nil
            end
          end

          context "when user is an evaluator" do
            let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization: component.organization) }
            let!(:evaluator_role) { create(:participatory_process_user_role, role: :evaluator, user:, participatory_process: component.participatory_space) }

            before do
              create(:evaluation_assignment, proposal: proposal1, evaluator_role:)
            end

            it "enqueues ProposalAnswerJob only for the assigned proposals" do
              expect { post :update_multiple_answers, params: }.to have_enqueued_job(ProposalAnswerJob).exactly(1).times

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
              expect(flash[:notice]).to include("1 proposals will be answered using the template \"#{template.name["en"]}\".")
              expect(flash[:alert]).to include("Proposals with IDs [#{proposal2.id}] could not be answered due errors applying the template \"#{template.name["en"]}\".")
            end
          end

          context "when user is an evaluator of another participatory space" do
            let(:user) { create(:user, :confirmed, :admin_terms_accepted, organization: component.organization) }
            let!(:evaluator_role) { create(:participatory_process_user_role, role: :evaluator, user:, participatory_process: create(:participatory_process, organization: component.organization)) }

            it "does not enqueue any job and redirects with an unauthorized message" do
              expect { post :update_multiple_answers, params: }.not_to have_enqueued_job(ProposalAnswerJob)

              expect(response).to have_http_status(:found)
              expect(flash[:alert]).to eq("You are not authorized to perform this action.")
              expect(flash[:notice]).to be_nil
            end
          end

          context "with cross-organization template" do
            let(:other_org) { create(:organization) }
            let(:other_component) { create(:proposal_component, organization: other_org) }
            let(:other_template) do
              create(:template, skip_injection: true, target: :proposal_answer, templatable: other_component, organization: other_org,
                                field_values: { "proposal_status_id" => proposal_status.id })
            end
            let(:params) do
              {
                proposal_ids:, template: { template_id: other_template.id }
              }
            end

            it "does not load templates from other organizations" do
              expect { post :update_multiple_answers, params: }.not_to have_enqueued_job(ProposalAnswerJob)

              expect(response).to redirect_to(Decidim::EngineRouter.admin_proxy(component).root_path)
            end
          end
        end
      end
    end
  end
end

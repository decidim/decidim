# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Proposals
    describe ProposalsController do
      include Decidim::Core::Engine.routes.url_helpers

      let(:user) { create(:user, :confirmed, organization: component.organization) }

      let(:proposal_params) do
        {
          component_id: component.id
        }
      end
      let(:params) { { proposal: proposal_params } }

      before do
        request.env["decidim.current_organization"] = component.organization
        request.env["decidim.current_participatory_space"] = component.participatory_space
        request.env["decidim.current_component"] = component
        stub_const("Decidim::Paginable::OPTIONS", [100])
      end

      describe "GET index" do
        context "when participatory texts are disabled" do
          let(:component) { create(:proposal_component, :with_geocoding_enabled) }

          it "sorts proposals by search defaults" do
            get :index
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:index)
            expect(assigns(:proposals).order_values).to eq(
              [
                Decidim::Proposals::Proposal.arel_table[
                  Decidim::Proposals::Proposal.primary_key
                ] * Arel.sql("RANDOM()")
              ]
            )
            expect(assigns(:proposals).order_values.map(&:to_sql)).to eq(
              ["\"decidim_proposals_proposals\".\"id\" * RANDOM()"]
            )
          end

          it "sets two different collections" do
            geocoded_proposals = create_list(:proposal, 10, component:, latitude: 1.1, longitude: 2.2)
            non_geocoded_proposals = create_list(:proposal, 2, component:, latitude: nil, longitude: nil)

            get :index
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:index)

            expect(assigns(:proposals).count).to eq 12
            expect(assigns(:proposals)).to match_array(geocoded_proposals + non_geocoded_proposals)
          end
        end

        context "when participatory texts are enabled" do
          let(:component) { create(:proposal_component, :with_participatory_texts_enabled) }

          it "sorts proposals by position" do
            get :index
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:participatory_text)
            expect(assigns(:proposals).order_values.first.expr.name).to eq("position")
          end

          context "when emendations exist" do
            let!(:amendable) { create(:proposal, component:) }
            let!(:emendation) { create(:proposal, component:) }
            let!(:amendment) { create(:amendment, amendable:, emendation:, state: "accepted") }

            it "does not include emendations" do
              get :index
              expect(response).to have_http_status(:ok)
              emendations = assigns(:proposals).select(&:emendation?)
              expect(emendations).to be_empty
            end
          end
        end
      end

      describe "GET new" do
        let(:component) { create(:proposal_component, :with_creation_enabled) }

        before { sign_in user }

        context "when NO draft proposals exist" do
          it "renders the empty form" do
            get(:new, params:)
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:new)
          end
        end

        context "when draft proposals exist from other users" do
          let!(:others_draft) { create(:proposal, :draft, component:) }

          it "renders the empty form" do
            get(:new, params:)
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:new)
          end
        end
      end

      context "when user is not logged in" do
        let(:component) { create(:proposal_component, :with_creation_enabled) }

        it "redirects to the login page" do
          get(:new)
          expect(response).to have_http_status(:found)
          expect(response).to redirect_to(new_user_session_path)
        end
      end

      describe "POST create" do
        before { sign_in user }

        context "when creation is not enabled" do
          let(:component) { create(:proposal_component) }

          it "raises an error" do
            post(:create, params:)

            expect(flash[:alert]).not_to be_empty
          end
        end

        context "when creation is enabled" do
          let(:component) { create(:proposal_component, :with_creation_enabled) }
          let(:proposal_params) do
            {
              component_id: component.id,
              title: "Lorem ipsum dolor sit amet, consectetur adipiscing elit",
              body: "Ut sed dolor vitae purus volutpat venenatis. Donec sit amet sagittis sapien. Curabitur rhoncus ullamcorper feugiat. Aliquam et magna metus."
            }
          end

          it "creates a proposal" do
            post(:create, params:)

            expect(flash[:notice]).not_to be_empty
            expect(response).to have_http_status(:found)
          end
        end
      end

      describe "PATCH update" do
        let(:component) { create(:proposal_component, :with_creation_enabled, :with_attachments_allowed) }
        let(:proposal) { create(:proposal, component:, users: [user]) }
        let(:proposal_params) do
          {
            title: "Lorem ipsum dolor sit amet, consectetur adipiscing elit",
            body: "Ut sed dolor vitae purus volutpat venenatis. Donec sit amet sagittis sapien. Curabitur rhoncus ullamcorper feugiat. Aliquam et magna metus."
          }
        end
        let(:params) do
          {
            id: proposal.id,
            proposal: proposal_params
          }
        end

        before { sign_in user }

        it "updates the proposal" do
          patch(:update, params:)

          expect(flash[:notice]).not_to be_empty
          expect(response).to have_http_status(:found)
        end

        context "when the existing proposal has attachments and there are other errors on the form" do
          include_context "with controller rendering the view" do
            let(:proposal_params) do
              {
                title: "Short",
                # When the proposal has existing photos or documents, their IDs
                # will be sent as Strings in the form payload.
                photos: proposal.photos.map { |a| a.id.to_s },
                documents: proposal.documents.map { |a| a.id.to_s }
              }
            end
            let(:proposal) { create(:proposal, :with_photo, :with_document, component:, users: [user]) }

            it "displays the editing form with errors" do
              patch(:update, params:)

              expect(flash[:alert]).not_to be_empty
              expect(response).to have_http_status(:unprocessable_content)
              expect(subject).to render_template(:edit)
              expect(response.body).to include("There was a problem saving")
            end
          end
        end
      end

      describe "access links from creating proposal steps" do
        let!(:component) { create(:proposal_component, :with_creation_enabled) }
        let!(:current_user) { create(:user, :confirmed, organization: component.organization) }
        let!(:proposal_extra) { create(:proposal, :draft, component:, users: [current_user]) }
        let!(:params) do
          {
            id: proposal_extra.id,
            proposal: proposal_params
          }
        end

        before { sign_in user }

        context "when you try to preview a proposal created by another user" do
          it "will not render the preview page" do
            get(:preview, params:)
            expect(subject).not_to render_template(:preview)
          end
        end

        context "when you try to publish a proposal created by another user" do
          it "will not render the publish page" do
            post(:publish, params:)
            expect(subject).not_to render_template(:publish)
          end
        end
      end

      describe "withdraw a proposal" do
        let(:component) { create(:proposal_component, :with_creation_enabled) }

        before { sign_in user }

        context "when an authorized user is withdrawing a proposal" do
          let(:proposal) { create(:proposal, component:, users: [user]) }

          it "withdraws the proposal" do
            put :withdraw, params: params.merge(id: proposal.id)

            expect(flash[:notice]).to eq("Proposal successfully updated.")
            expect(response).to have_http_status(:found)
            proposal.reload
            expect(proposal).to be_withdrawn
          end

          context "and the proposal already has votes" do
            let(:proposal) { create(:proposal, :with_votes, component:, users: [user]) }

            it "is not able to withdraw the proposal" do
              put :withdraw, params: params.merge(id: proposal.id)

              expect(flash[:alert]).to eq("This proposal cannot be withdrawn because it already has votes.")
              expect(response).to have_http_status(:found)
              proposal.reload
              expect(proposal).not_to be_withdrawn
            end
          end
        end

        describe "when current user is NOT the author of the proposal" do
          let(:current_user) { create(:user, :confirmed, organization: component.organization) }
          let(:proposal) { create(:proposal, component:, users: [current_user]) }

          context "and the proposal has no votes" do
            it "is not able to withdraw the proposal" do
              expect(WithdrawProposal).not_to receive(:call)

              put :withdraw, params: params.merge(id: proposal.id)

              expect(flash[:alert]).to eq("You are not authorized to perform this action.")
              expect(response).to have_http_status(:found)
              proposal.reload
              expect(proposal).not_to be_withdrawn
            end
          end
        end
      end

      describe "GET show" do
        let!(:component) { create(:proposal_component, :with_amendments_enabled) }
        let!(:amendable) { create(:proposal, component:) }
        let!(:emendation) { create(:proposal, component:) }
        let!(:amendment) { create(:amendment, amendable:, emendation:) }
        let(:active_phase_id) { component.participatory_space.active_phase.id }

        context "when the proposal is an amendable" do
          it "shows the proposal" do
            get :show, params: params.merge(id: amendable.id)
            expect(response).to have_http_status(:ok)
            expect(subject).to render_template(:show)
          end

          context "and the user is not logged in" do
            it "shows the proposal" do
              get :show, params: params.merge(id: amendable.id)
              expect(response).to have_http_status(:ok)
              expect(subject).to render_template(:show)
            end
          end
        end

        context "when the proposal is an emendation" do
          context "and amendments VISIBILITY is set to 'participants'" do
            before do
              component.update!(phase_settings: { active_phase_id => { amendments_visibility: "participants" } })
            end

            context "when the user is not logged in" do
              it "redirects to 404" do
                expect do
                  get :show, params: params.merge(id: emendation.id)
                end.to raise_error(ActionController::RoutingError)
              end
            end

            context "when the user is logged in" do
              before { sign_in user }

              context "and the user is the author of the emendation" do
                let(:user) { amendment.amender }

                it "shows the proposal" do
                  get :show, params: params.merge(id: emendation.id)
                  expect(response).to have_http_status(:ok)
                  expect(subject).to render_template(:show)
                end
              end

              context "and is NOT the author of the emendation" do
                it "redirects to 404" do
                  expect do
                    get :show, params: params.merge(id: emendation.id)
                  end.to raise_error(ActionController::RoutingError)
                end

                context "when the user is an admin" do
                  let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

                  it "shows the proposal" do
                    get :show, params: params.merge(id: emendation.id)
                    expect(response).to have_http_status(:ok)
                    expect(subject).to render_template(:show)
                  end
                end
              end
            end
          end

          context "and amendments VISIBILITY is set to 'all'" do
            before do
              component.update!(phase_settings: { active_phase_id => { amendments_visibility: "all" } })
            end

            context "when the user is not logged in" do
              it "shows the proposal" do
                get :show, params: params.merge(id: emendation.id)
                expect(response).to have_http_status(:ok)
                expect(subject).to render_template(:show)
              end
            end

            context "when the user is logged in" do
              before { sign_in user }

              context "and is NOT the author of the emendation" do
                it "shows the proposal" do
                  get :show, params: params.merge(id: emendation.id)
                  expect(response).to have_http_status(:ok)
                  expect(subject).to render_template(:show)
                end
              end
            end
          end
        end
      end

      describe "GET show history tab" do
        let(:component) { create(:proposal_component) }
        let(:proposal) { create(:proposal, component:) }
        let(:meeting_component) { create(:component, manifest_name: :meetings, participatory_space: component.participatory_space) }
        let(:meeting) { create(:meeting, component: meeting_component, published_at:) }
        let(:published_at) { nil }

        before do
          meeting.link_resources([proposal], "proposals_from_meeting")
          sign_in user if user
          get :show, params: params.merge(id: proposal.id)
        end

        it "disables the history tab when the only linked meeting is unpublished" do
          history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

          expect(history_tab[:enabled]).to be(false)
        end

        context "when the user is an admin" do
          let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

          it "disables the history tab" do
            history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

            expect(history_tab[:enabled]).to be(false)
          end
        end

        context "when the linked meeting is published" do
          let(:published_at) { 1.day.ago }

          it "enables the history tab" do
            history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

            expect(history_tab[:enabled]).to be(true)
          end

          context "when the user is an admin" do
            let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

            it "enables the history tab" do
              history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

              expect(history_tab[:enabled]).to be(true)
            end
          end
        end

        context "when the only linked meeting is private and published" do
          let(:meeting) { create(:meeting, component: meeting_component, private_meeting: true, transparent: false, published_at: 1.day.ago) }

          it "disables the history tab" do
            history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

            expect(history_tab[:enabled]).to be(false)
          end

          context "when the user is not logged in" do
            let(:user) { nil }

            it "disables the history tab" do
              history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

              expect(history_tab[:enabled]).to be(false)
            end
          end

          context "when the user is an admin" do
            let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

            it "enables the history tab" do
              history_tab = controller.send(:tab_panel_items).find { |item| item[:id] == "included_history" }

              expect(history_tab[:enabled]).to be(true)
            end
          end
        end
      end

      describe "GET show permissions" do
        let(:component) { create(:proposal_component) }
        let(:proposal) { create(:proposal, component:) }

        it "allows reading a visible proposal" do
          expect(controller.send(:allowed_to?, :read, :proposal, proposal:)).to be(true)
        end

        it "does not allow reading a hidden proposal" do
          hidden_proposal = create(:proposal, component:)
          create(:moderation, hidden_at: Time.current, reportable: hidden_proposal)

          expect(controller.send(:allowed_to?, :read, :proposal, proposal: hidden_proposal.reload)).to be(false)
        end
      end
    end
  end
end

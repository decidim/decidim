# frozen_string_literal: true

require "spec_helper"

describe Decidim::Meetings::MeetingsController do
  include Decidim::Core::Engine.routes.url_helpers

  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:meeting_component) { create(:meeting_component, :with_creation_enabled, participatory_space: participatory_process) }
  let(:meeting) { create(:meeting, :published, component: meeting_component) }

  before do
    request.env["decidim.current_organization"] = organization
    request.env["decidim.current_participatory_space"] = participatory_process
    request.env["decidim.current_component"] = meeting_component
  end

  shared_examples "having meeting access visibility applied" do
    it "can access non private meetings" do
      get :show, params: { id: meeting.id }

      expect(subject).to render_template(:show)
      expect(flash[:alert]).to be_blank
    end

    it "can access private but transparent meetings" do
      meeting.update(private_meeting: true, transparent: true)

      get :show, params: { id: meeting.id }

      expect(subject).to render_template(:show)
      expect(flash[:alert]).to be_blank
    end

    it "can access private and non transparent meetings" do
      meeting.update(private_meeting: true, transparent: false)

      get :show, params: { id: meeting.id }

      expect(subject).to render_template(:show)
      expect(flash[:alert]).to be_blank
    end
  end

  describe "withdraw a meeting" do
    let(:user) { create(:user, :confirmed, organization: meeting_component.organization) }

    let(:meeting_params) do
      {
        component_id: meeting_component.id
      }
    end
    let(:params) { { meeting: meeting_params, id: meeting.id } }

    context "when an authorized user is withdrawing a meeting" do
      let(:meeting) { create(:meeting, component: meeting_component, author: user) }

      before { sign_in user }

      it "withdraws the meeting" do
        put(:withdraw, params:)

        expect(flash[:notice]).to eq("The meeting has been withdrawn successfully.")
        expect(response).to have_http_status(:found)
        meeting.reload
        expect(meeting.withdrawn?).to be true
      end
    end

    context "when current user is NOT the author of the meeting" do
      let(:current_user) { create(:user, organization: meeting_component.organization) }
      let(:meeting) { create(:meeting, component: meeting_component, author: current_user) }

      before { sign_in user }

      it "is not able to withdraw the meeting" do
        put(:withdraw, params:)

        expect(flash[:alert]).to eq("You are not authorized to perform this action.")
        expect(response).to have_http_status(:found)
        meeting.reload
        expect(meeting.withdrawn?).to be false
      end
    end

    context "when user is not authenticated" do
      let(:user) { nil }

      it "redirects to login page" do
        put(:withdraw, params:)
        expect(flash[:alert]).to eq("You need to log in or create an account before continuing.")
        expect(response).to redirect_to(new_user_session_path)
        meeting.reload
        expect(meeting.withdrawn?).to be false
      end
    end
  end

  describe "#show" do
    context "when the meeting is online and its host is an embeddable service" do
      let(:meeting) do
        create(
          :meeting,
          :published,
          :online,
          component: meeting_component,
          online_meeting_url: "https://stream.example.org/meeting"
        )
      end
      let(:frame_src) { response.headers["Content-Security-Policy"][/frame-src [^;]+/] }

      before do
        allow(Decidim::Meetings).to receive(:embeddable_services).and_return(["stream.example.org"])
      end

      it "does not add the embeddable service host to the frame-src directive" do
        get :show, params: { id: meeting.id }

        expect(frame_src).not_to include("stream.example.org")
      end

      context "when the host is allowed in the organization's content security policy" do
        before do
          organization.update!(
            content_security_policy: organization.content_security_policy.merge(
              "frame-src" => "#{organization.content_security_policy["frame-src"]} https://stream.example.org"
            )
          )
        end

        it "keeps the host in the frame-src directive" do
          get :show, params: { id: meeting.id }

          expect(frame_src).to include("https://stream.example.org")
        end
      end
    end

    context "when the meeting uses the default embeddable services" do
      let(:meeting) do
        create(
          :meeting,
          :published,
          :online,
          component: meeting_component,
          online_meeting_url:
        )
      end
      let(:online_meeting_url) { "https://meet.jit.si/decidim-meeting" }
      let(:frame_src) { response.headers["Content-Security-Policy"][/frame-src [^;]+/] }

      context "with a YouTube watch URL" do
        let(:online_meeting_url) { "https://www.youtube.com/watch?v=aiyHi9MzW30" }

        it "does not add the transformed YouTube embed URL to the frame-src directive" do
          get :show, params: { id: meeting.id }

          expect(frame_src).not_to include("https://www.youtube-nocookie.com/embed/aiyHi9MzW30")
        end
      end

      context "with a YouTube embed URL" do
        let(:online_meeting_url) { "https://www.youtube.com/embed/aiyHi9MzW30" }

        it "does not add the YouTube embed host to the frame-src directive" do
          get :show, params: { id: meeting.id }

          expect(frame_src).not_to include("www.youtube.com")
        end
      end

      it "keeps the default frame-src hosts allowed" do
        get :show, params: { id: meeting.id }

        expect(frame_src).to include(
          "www.youtube-nocookie.com",
          "player.vimeo.com",
          "player.twitch.tv",
          "meet.jit.si"
        )
      end
    end

    context "when user is not logged in" do
      it "can access non private meetings" do
        get :show, params: { id: meeting.id }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
      end

      it "can access private but transparent meetings" do
        meeting.update(private_meeting: true, transparent: true)

        get :show, params: { id: meeting.id }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
      end

      it "cannot access private and non transparent meetings" do
        meeting.update(private_meeting: true, transparent: false)

        get :show, params: { id: meeting.id }

        expect(flash[:alert]).to include("You are not authorized to perform this action.")
      end
    end

    context "with previous_space parameter" do
      let(:other_process) { create(:participatory_process, organization:) }

      it "accepts valid participatory space class names" do
        get :show, params: { id: meeting.id, previous_space: "Decidim::ParticipatoryProcess##{other_process.id}" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to eq(
          I18n.t(
            "meetings.show.redirect_notice",
            scope: "decidim.meetings",
            previous_space_url: request.referer,
            previous_space_name: decidim_escape_translated(other_process.title),
            current_space_name: decidim_escape_translated(participatory_process.title)
          )
        )
      end

      it "rejects participatory spaces from another organization" do
        other_organization = create(:organization)
        other_process = create(:participatory_process, organization: other_organization)

        get :show, params: { id: meeting.id, previous_space: "Decidim::ParticipatoryProcess##{other_process.id}" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end

      it "rejects non-participatory space class names" do
        get :show, params: { id: meeting.id, previous_space: "Decidim::User#1" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end

      it "rejects arbitrary class names" do
        get :show, params: { id: meeting.id, previous_space: "Decidim::System::Admin#1" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end

      it "rejects non-existent class names" do
        get :show, params: { id: meeting.id, previous_space: "NonExistent::Class#1" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end

      it "rejects blank class names" do
        get :show, params: { id: meeting.id, previous_space: "#1" }

        expect(subject).to render_template(:show)
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end
    end

    context "with signed in user" do
      before { sign_in user }

      context "when user is admin" do
        let!(:user) { create(:user, :admin, :confirmed, organization:) }

        it_behaves_like "having meeting access visibility applied"
      end

      context "when user is process admin" do
        let!(:user) { create(:user, :confirmed, organization:) }
        let!(:participatory_process_user_role) { create(:participatory_process_user_role, user:, participatory_process:) }

        it_behaves_like "having meeting access visibility applied"

        context "when meeting is unpublished" do
          let(:meeting) { create(:meeting, component: meeting_component) }

          it "process admin successfully sees the meeting" do
            get :show, params: { id: meeting.id }

            expect(subject).to render_template(:show)
            expect(flash[:alert]).to be_blank
          end
        end
      end

      context "when user is private user" do
        let!(:user) { create(:user, :confirmed, organization:) }
        let!(:participatory_space_private_user) { create(:participatory_space_private_user, user:, privatable_to: participatory_process) }

        it_behaves_like "having meeting access visibility applied"
      end

      context "when user has registered to the meeting" do
        let!(:user) { create(:user, :confirmed, organization:) }
        let!(:registration) { create(:registration, user:, meeting:) }

        it_behaves_like "having meeting access visibility applied"
      end
    end
  end

  describe "#new" do
    context "when user is not logged in" do
      it "redirects to the login page" do
        get(:new)
        expect(response).to have_http_status(:found)
        expect(response).to redirect_to("/users/sign_in")
      end
    end
  end

  describe "#create" do
    let(:meeting_params) do
      {
        component_id: meeting_component.id
      }
    end
    let(:params) { { meeting: meeting_params } }

    context "when user is not authenticated" do
      it "redirects to login page" do
        post(:create, params:)
        expect(flash[:alert]).to eq("You need to log in or create an account before continuing.")
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "#edit" do
    let(:meeting_params) do
      {
        component_id: meeting_component.id
      }
    end
    let(:params) { { meeting: meeting_params, id: meeting.id } }

    context "when user is not authenticated" do
      it "redirects to login page" do
        get(:edit, params:)
        expect(flash[:alert]).to eq("You need to log in or create an account before continuing.")
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "#update" do
    let(:meeting_params) do
      {
        component_id: meeting_component.id
      }
    end
    let(:params) { { meeting: meeting_params, id: meeting.id } }

    context "when user is not authenticated" do
      it "redirects to login page" do
        put(:update, params:)
        expect(flash[:alert]).to eq("You need to log in or create an account before continuing.")
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end

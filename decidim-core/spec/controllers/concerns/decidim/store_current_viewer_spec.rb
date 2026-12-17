# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe StoreCurrentViewer do
    controller(ActionController::Base) do
      include Decidim::StoreCurrentViewer

      def index
        render plain: RequestStore.store[:current_user].to_s
      end
    end

    let(:organization) { create(:organization) }
    let(:user) { create(:user, :confirmed, organization:) }

    it "stores the user of the request for the content renderers" do
      allow(controller).to receive(:current_user).and_return(user)

      get :index

      expect(response.body).to eq(user.to_s)
    end

    context "when the controller overrides current_viewer" do
      it "stores the overridden viewer" do
        allow(controller).to receive(:current_user).and_return(nil)
        allow(controller).to receive(:current_viewer).and_return(user)

        get :index

        expect(response.body).to eq(user.to_s)
      end
    end

    context "when there is no user" do
      it "stores a nil viewer" do
        allow(controller).to receive(:current_user).and_return(nil)

        get :index

        expect(response.body).to eq("")
      end
    end

    it "clears the viewer after the action" do
      allow(controller).to receive(:current_user).and_return(user)

      get :index

      expect(RequestStore.store[:current_user]).to be_nil
    end
  end
end

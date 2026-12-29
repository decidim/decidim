# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Api
    describe ApplicationController do
      routes { Decidim::Api::Engine.routes }

      let(:organization) { create(:organization) }

      # The base controller has no action of its own, so the checks are exercised through an anonymous one.
      controller do
        def index
          render json: { ok: true }
        end
      end

      before do
        request.env["decidim.current_organization"] = organization
      end

      context "when the participant is blocked and authenticated with the session cookie" do
        let(:current_user) { create(:user, :confirmed, :blocked, organization:) }

        before do
          request.env["devise.mapping"] = ::Devise.mappings[:user]
          sign_in current_user
        end

        it "refuses the request before the action runs" do
          get :index, format: :json

          expect(response).to have_http_status(:forbidden)
          expect(response.parsed_body).to eq("error" => I18n.t("decidim.account.blocked"))
        end
      end

      context "when the machine account is blocked and authenticated with the JWT" do
        let(:api_user) { create(:api_user, organization:, blocked: true) }

        before do
          request.env["devise.mapping"] = ::Devise.mappings[:api_user]
          sign_in api_user
        end

        it "refuses the request before the action runs" do
          get :index, format: :json

          expect(response).to have_http_status(:forbidden)
          expect(response.parsed_body).to eq("error" => I18n.t("decidim.account.blocked"))
        end
      end

      context "when the account is not blocked" do
        let(:api_user) { create(:api_user, organization:) }

        before do
          request.env["devise.mapping"] = ::Devise.mappings[:api_user]
          sign_in api_user
        end

        it "runs the action" do
          get :index, format: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body).to eq("ok" => true)
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe "Suggestions" do
      let(:component) { create(:collaborative_text_component) }
      let(:organization) { component.organization }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:document) { create(:collaborative_text_document, component:) }
      let!(:version) { create(:collaborative_text_version, document:) }
      let!(:suggestion) { create(:collaborative_text_suggestion, document_version: version) }
      let(:path) { Decidim::EngineRouter.main_proxy(component).document_suggestions_path(document_id: document.id) }

      before { login_as user, scope: :user }

      it "returns a 404 not found for an unpublished document" do
        get path, headers: { "HOST" => organization.host }

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe "Suggestion votes" do
      let(:component) { create(:collaborative_text_component) }
      let(:organization) { component.organization }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:document) { create(:collaborative_text_document, component:) }
      let!(:version) { create(:collaborative_text_version, document:) }
      let!(:suggestion) { create(:collaborative_text_suggestion, document_version: version) }
      let(:path) { Decidim::EngineRouter.main_proxy(component).document_suggestion_votes_path(document_id: document.id, suggestion_id: suggestion.id) }

      before { login_as user, scope: :user }

      it "returns a 404 not found for an unpublished document without registering a vote" do
        expect do
          post path, params: { weight: 1 }, headers: { "HOST" => organization.host }
        end.not_to change(SuggestionVote, :count)

        expect(response).to have_http_status(:not_found)
      end

      context "when the document is published but not accepting suggestions" do
        let(:document) { create(:collaborative_text_document, :published, :not_accepting_suggestions, component:) }

        it "rejects the vote without registering it" do
          expect do
            post path,
                 params: { weight: 1 },
                 headers: { "HOST" => organization.host, "X-Requested-With" => "XMLHttpRequest" }
          end.not_to change(SuggestionVote, :count)

          expect(response).to have_http_status(:unprocessable_content)
        end
      end
    end
  end
end

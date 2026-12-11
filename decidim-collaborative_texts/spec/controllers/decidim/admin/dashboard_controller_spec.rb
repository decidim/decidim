# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe Decidim::Admin::DashboardController do
      routes { Decidim::Admin::Engine.routes }

      let(:organization) { create(:organization) }
      let(:current_user) { create(:user, :admin, :confirmed, organization:) }
      let(:component) { create(:component, :published, manifest_name: "collaborative_texts", organization:) }
      let(:document) { create(:collaborative_text_document, :published, :with_body, component:) }
      let(:version) { create(:collaborative_text_version, document:) }

      before do
        request.env["decidim.current_organization"] = organization
        sign_in current_user, scope: :user

        create_list(:collaborative_text_suggestion, 3, document_version: version).each do |suggestion|
          create(
            :action_log,
            action: "create",
            visibility: "admin-only",
            resource: suggestion,
            organization:,
            participatory_space: component.participatory_space,
            component:
          )
        end
      end

      def sql_queries
        queries = []
        callback = lambda do |_name, _start, _finish, _id, payload|
          sql = payload[:sql]
          queries << sql if sql&.match?(/^SELECT .* FROM "[^"]+"/)
        end

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
          yield
        end

        queries
      end

      it "eager loads the associations the resource presenter uses for the path" do
        logs = controller.send(:latest_action_logs)

        expect(logs.map(&:resource_type).uniq).to contain_exactly("Decidim::CollaborativeTexts::Suggestion")

        logs.each do |log|
          expect(log.resource.association(:document_version).loaded?).to be(true)
          expect(log.resource.association(:document).loaded?).to be(true)
          expect(log.resource.document.association(:component).loaded?).to be(true)
          expect(log.resource.document.component.association(:participatory_space).loaded?).to be(true)
          expect(log.resource.document.component.participatory_space.association(:organization).loaded?).to be(true)
        end
      end

      it "loads them with one query for the resource type instead of one per log" do
        queries = sql_queries do
          logs = controller.send(:latest_action_logs)
          logs.each { |log| log.resource.document }
        end

        tables = queries.filter_map { |sql| sql[/FROM "([^"]+)"/, 1] }.tally

        # Three suggestions of the same document: the version and the document
        # are loaded once for the resource type, and presenting the log does not
        # query any of them again.
        expect(tables["decidim_collaborative_texts_versions"]).to eq(1)
        expect(tables["decidim_collaborative_texts_documents"]).to eq(1)
        expect(tables["decidim_collaborative_texts_suggestions"]).to eq(1)
      end
    end
  end
end

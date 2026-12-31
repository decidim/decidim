# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Api
    describe GraphiQLController do
      routes { Decidim::Api::Engine.routes }

      describe "#root_relative_pack_path" do
        let(:asset_host) { nil }

        before do
          allow(ActionController::Base.helpers.config).to receive(:asset_host).and_return(asset_host)
        end

        shared_examples "correct worker paths" do
          it "returns the correct paths for the worker assets" do
            expect(controller.root_relative_pack_path("monaco_worker_editor.js")).to eq("/packs-test/js/monaco_worker_editor.js")
            expect(controller.root_relative_pack_path("monaco_worker_json.js")).to eq("/packs-test/js/monaco_worker_json.js")
            expect(controller.root_relative_pack_path("monaco_worker_graphql.js")).to eq("/packs-test/js/monaco_worker_graphql.js")
          end
        end

        it_behaves_like "correct worker paths"

        context "with configured asset host" do
          let(:asset_host) { "http://cdn.example.org" }

          it_behaves_like "correct worker paths"
        end
      end
    end
  end
end

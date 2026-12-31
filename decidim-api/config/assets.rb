# frozen_string_literal: true

base_path = File.expand_path("..", __dir__)

Decidim::Shakapacker.register_path("#{base_path}/app/packs")
Decidim::Shakapacker.register_entrypoints(
  decidim_api_docs: "#{base_path}/app/packs/entrypoints/decidim_api_docs.js",
  decidim_api_graphiql: "#{base_path}/app/packs/entrypoints/decidim_api_graphiql.js",
  monaco_worker_editor: "#{base_path}/app/packs/entrypoints/monaco_worker_editor.js",
  monaco_worker_graphql: "#{base_path}/app/packs/entrypoints/monaco_worker_graphql.js",
  monaco_worker_json: "#{base_path}/app/packs/entrypoints/monaco_worker_json.js"
)

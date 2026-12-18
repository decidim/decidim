# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe SuggestionsController do
      let(:user) { create(:user, :confirmed, organization: component.organization) }
      let(:component) { create(:collaborative_text_component) }
      let(:document) { build(:collaborative_text_document, :published, :accepting_suggestions, component:) }
      let!(:first_version) { create(:collaborative_text_version, document:) }
      let!(:second_version) { create(:collaborative_text_version, document:) }
      let(:suggestion_authors) { create_list(:user, 2, :confirmed, organization: component.organization) }
      let!(:old_suggestion) { create(:collaborative_text_suggestion, document_version: first_version) }
      let!(:suggestion1) { create(:collaborative_text_suggestion, document_version: document.current_version, author: suggestion_authors.first) }
      let!(:suggestion2) { create(:collaborative_text_suggestion, document_version: document.current_version, author: suggestion_authors.last) }

      let(:params) do
        {
          component_id: component.id,
          document_id: document.id
        }
      end

      before do
        request.env["decidim.current_organization"] = component.organization
        request.env["decidim.current_participatory_space"] = component.participatory_space
        request.env["decidim.current_component"] = component
        request.headers["X-Requested-With"] = "XMLHttpRequest"
      end

      describe "GET #index" do
        it "returns a success response" do
          get(:index, params:)
          expect(response).to have_http_status(:ok)
          body = response.parsed_body["suggestions"]
          suggestion1_json = body.find { |item| item["id"] == suggestion1.id }
          expect(body.first.keys).to contain_exactly("applicable", "changeset", "commentableGid", "commentsCount", "commentsUrl", "createdAt", "createdAtLabel", "downVotesCount", "error", "id", "profileHtml", "status", "suggestionUrl", "summary", "type", "upVotesCount", "voteWeight", "votesUrl")
          expect(body.pluck("id")).to contain_exactly(suggestion1.id, suggestion2.id)
          expect(suggestion1_json["changeset"].keys).to contain_exactly("replace", "original", "firstNode", "lastNode")
          expect(suggestion1_json["changeset"]).not_to have_key("render_format")
          expect(suggestion1_json).not_to have_key("renderFormat")
          expect(response.body).not_to include("render_format")
          expect(suggestion1_json["summary"]).to include("Replace:")
          expect(suggestion1_json["profileHtml"]).to include(suggestion1.author.name)
          expect(suggestion1_json["status"]).to eq(suggestion1.status)
          expect(suggestion1_json["type"]).to eq("replace")
          expect(suggestion1_json["applicable"]).to be(true)
          expect(suggestion1_json["error"]).to be_nil
          expect(suggestion1_json["createdAt"]).to be_present
          expect(suggestion1_json["commentsCount"]).to eq(0)
          expect(suggestion1_json["commentableGid"]).to be_present
          expect(suggestion1_json["upVotesCount"]).to eq(0)
          expect(suggestion1_json["downVotesCount"]).to eq(0)
          expect(suggestion1_json["voteWeight"]).to eq(0)
          expect(suggestion1_json["votesUrl"]).to include("/suggestions/#{suggestion1.id}/votes")
        end

        it "loads the votes in a fixed number of queries" do
          create(:collaborative_text_suggestion_vote, suggestion: suggestion1, author: user, weight: 1)
          sign_in user
          queries = []
          subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
            queries << payload[:sql] if payload[:sql].include?("decidim_collaborative_texts_suggestion_votes")
          end

          get(:index, params:)

          expect(queries.size).to eq(2)
        ensure
          ActiveSupport::Notifications.unsubscribe(subscriber)
        end

        context "when the document has a comment-only thread" do
          let!(:comment_thread) do
            create(
              :collaborative_text_suggestion,
              document_version: document.current_version,
              author: suggestion_authors.first,
              changeset: {
                firstNode: "1",
                lastNode: "1",
                original: ["<p>First paragraph</p>"],
                replace: ["<p>First paragraph</p>"],
                comment_only: true
              }
            )
          end

          it "exposes it as comment navigation data without including it as a suggestion" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            body = response.parsed_body
            expect(body["suggestions"].pluck("id")).not_to include(comment_thread.id)
            expect(body["commentThreads"]).to contain_exactly(
              hash_including(
                "id" => comment_thread.id,
                "suggestionUrl" => include("/suggestions/#{comment_thread.id}"),
                "commentsUrl" => include("/suggestions/#{comment_thread.id}/comments")
              )
            )
          end
        end

        context "when the document is not accepting suggestions" do
          let(:document) { build(:collaborative_text_document, :published, :not_accepting_suggestions, component:) }

          it "returns the vote counts without a votes URL" do
            create(:collaborative_text_suggestion_vote, suggestion: suggestion1, weight: 1)

            get(:index, params:)

            expect(response).to have_http_status(:ok)
            suggestion1_json = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }
            expect(suggestion1_json["upVotesCount"]).to eq(1)
            expect(suggestion1_json).not_to have_key("votesUrl")
          end
        end

        context "when the document is not published" do
          let(:document) { build(:collaborative_text_document, component:) }
          let(:user) { create(:user, :admin, :confirmed, organization: component.organization) }

          before { sign_in user }

          it "does not return vote URLs" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            response.parsed_body["suggestions"].each do |item|
              expect(item).not_to have_key("votesUrl")
            end
          end
        end

        it "eager loads the authors of the suggestions and their avatars" do
          queries = []
          callback = lambda do |_name, _start, _finish, _id, payload|
            queries << payload unless payload[:name] == "SCHEMA"
          end

          ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
            get(:index, params:)
          end

          uncached_queries = queries.reject { |query| query[:cached] }.map { |query| query[:sql] }
          # Cached queries are counted for the organizations check because all the
          # suggestions share the same organization, so a missing preload would be
          # served from the query cache for every author after the first one.
          all_queries = queries.map { |query| query[:sql] }

          expect(response).to have_http_status(:ok)
          expect(uncached_queries.grep(/FROM "decidim_users".*"id" IN \(/).size).to eq(1)
          expect(all_queries.grep(/FROM "decidim_organizations"/).size).to eq(1)
          expect(uncached_queries.grep(/FROM "active_storage_attachments".*"record_id" IN \(/).size).to eq(1)
          expect(uncached_queries.grep(/FROM "active_storage_blobs".*"id" IN \(/).size).to eq(1)
        end

        context "when a suggestion is authored by the organization" do
          let!(:suggestion1) do
            create(
              :collaborative_text_suggestion,
              document_version: document.current_version,
              author: component.organization
            )
          end

          it "renders the official author" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            official_suggestion = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }
            expect(official_suggestion["profileHtml"]).to include(I18n.t("decidim.author.official_author"))
          end
        end

        context "when a suggestion contains executable HTML" do
          let!(:suggestion1) do
            create(
              :collaborative_text_suggestion,
              document_version: document.current_version,
              author: suggestion_authors.first,
              changeset: {
                firstNode: "1",
                lastNode: "1",
                original: ["<p>Original</p><script>alert('xss')</script>"],
                replace: [
                  "<p>Replacement</p>" \
                  "<img src=x onerror=\"alert('xss')\">" \
                  "<iframe src=\"https://example.org\"></iframe>" \
                  "<video controls><source src=x></video>"
                ]
              }
            )
          end

          it "sanitizes the changeset before returning it" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            changeset = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }["changeset"]
            sanitized_original = changeset["original"].join
            sanitized_replace = changeset["replace"].join

            expect(sanitized_original).not_to include("<script")
            expect(sanitized_replace).not_to include("onerror")
            expect(sanitized_replace).not_to include("<img")
            expect(sanitized_replace).not_to include("<iframe")
            expect(sanitized_replace).not_to include("<video")
            expect(sanitized_replace).to include("<p>Replacement</p>")
          end
        end

        context "when a legacy suggestion only replaces text with media" do
          let!(:suggestion1) do
            create(
              :collaborative_text_suggestion,
              document_version: document.current_version,
              author: suggestion_authors.first,
              changeset: {
                firstNode: "1",
                lastNode: "1",
                original: ["<p>Hello</p>"],
                replace: ["<img src=\"x\">"]
              }
            )
          end

          it "returns it as not applicable with the unsupported content error" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            legacy_suggestion = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }

            expect(legacy_suggestion["applicable"]).to be(false)
            expect(legacy_suggestion["error"]).to eq(I18n.t("decidim.collaborative_texts.suggestion.unsupported_content"))
            expect(legacy_suggestion["changeset"]["replace"]).to eq([""])
          end
        end

        context "when a legacy suggestion exceeds the changeset limits" do
          let!(:suggestion1) do
            create(
              :collaborative_text_suggestion,
              document_version: document.current_version,
              author: suggestion_authors.first,
              changeset: {
                firstNode: "1",
                lastNode: "1",
                original: ["Original text"],
                replace: ["a" * (Suggestion::MAX_CHANGESET_BYTES + 1)]
              }
            )
          end

          it "returns it as not applicable without raising an error" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            legacy_suggestion = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }

            expect(legacy_suggestion["applicable"]).to be(false)
            expect(legacy_suggestion["error"]).to eq(I18n.t("decidim.collaborative_texts.suggestion.not_applicable"))
            expect(legacy_suggestion["changeset"]["replace"].join.bytesize).to be <= Suggestion::MAX_CHANGESET_BYTES
          end
        end

        context "when media removal shifts the stored node anchors" do
          let!(:second_version) do
            create(
              :collaborative_text_version,
              document:,
              body: "<img src=\"x\"><p>Target paragraph</p><p>Other paragraph</p>"
            )
          end
          let!(:suggestion1) do
            create(
              :collaborative_text_suggestion,
              document_version: second_version,
              author: suggestion_authors.first,
              changeset: {
                firstNode: "2",
                lastNode: "2",
                original: ["<p>Target paragraph</p>"],
                replace: ["<p>Replacement paragraph</p>"]
              }
            )
          end

          it "returns it as not applicable with the document changed error" do
            get(:index, params:)

            expect(response).to have_http_status(:ok)
            shifted_suggestion = response.parsed_body["suggestions"].find { |item| item["id"] == suggestion1.id }

            expect(shifted_suggestion["applicable"]).to be(false)
            expect(shifted_suggestion["error"]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end
      end

      describe "GET #show" do
        it "redirects to the document with the target suggestion and comment" do
          get(:show, params: { id: suggestion1.id, commentId: "123" })

          expect(response).to redirect_to(
            Decidim::ResourceLocatorPresenter.new(document).path(
              suggestionId: suggestion1.id,
              commentId: "123"
            )
          )
        end

        context "when the suggestion belongs to another component" do
          let(:other_component) { create(:collaborative_text_component) }
          let(:other_document) { create(:collaborative_text_document, :published, component: other_component) }
          let!(:other_version) { create(:collaborative_text_version, document: other_document) }
          let!(:other_suggestion) { create(:collaborative_text_suggestion, document_version: other_version) }

          it "does not find the suggestion" do
            expect { get(:show, params: { id: other_suggestion.id }) }.to raise_error(ActiveRecord::RecordNotFound)
          end
        end
      end

      describe "GET #comments" do
        it "renders the comments cell for the suggestion" do
          get(:comments, params: { id: suggestion1.id })

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("comments-for-Suggestion-#{suggestion1.id}")
          expect(response.body).to include("data-decidim-comments")
        end

        context "when the suggestion belongs to another component" do
          let(:other_component) { create(:collaborative_text_component) }
          let(:other_document) { create(:collaborative_text_document, :published, component: other_component) }
          let!(:other_version) { create(:collaborative_text_version, document: other_document) }
          let!(:other_suggestion) { create(:collaborative_text_suggestion, document_version: other_version) }

          it "does not find the suggestion" do
            expect { get(:comments, params: { id: other_suggestion.id }) }.to raise_error(ActiveRecord::RecordNotFound)
          end
        end
      end

      describe "POST #create" do
        let(:params) do
          {
            component_id: component.id,
            document_id: document.id,
            render_format: RenderedBody::FORMAT,
            changeset: {
              firstNode: first_node,
              lastNode: "2",
              original: ["Original text"],
              replace: ["Replaced text"]
            }
          }
        end
        let(:first_node) { "9" }

        it "returns an error when user is not signed in" do
          post(:create, params:)
          expect(response).to have_http_status(:unprocessable_content)
          body = response.parsed_body
          expect(body["message"]).to eq("You are not authorized to perform this action.")
        end

        context "when user is signed in" do
          before do
            sign_in user
          end

          it "creates a new suggestion" do
            expect do
              post :create, params:
            end.to change(Suggestion, :count).by(1)
            expect(response).to have_http_status(:ok)
            body = response.parsed_body
            expect(body["message"]).to eq("Suggestion successfully created.")
            expect(Suggestion.last.render_format).to eq(RenderedBody::FORMAT)
          end

          context "when the params use the top-level payload sent by the client" do
            let(:params) do
              {
                component_id: component.id,
                document_id: document.id,
                render_format: RenderedBody::FORMAT,
                firstNode: first_node,
                lastNode: "2",
                original: ["Original text"],
                replace: ["Replaced text"]
              }
            end
            let(:first_node) { "9" }

            it "creates a new suggestion" do
              expect { post(:create, params:) }.to change(Suggestion, :count).by(1)
              expect(response).to have_http_status(:ok)
              expect(Suggestion.last.changeset).to include("firstNode" => "9", "lastNode" => "2")
            end

            context "when firstNode has trailing characters" do
              let(:first_node) { "1abc" }

              it "returns an error and does not create a suggestion" do
                expect { post(:create, params:) }.not_to change(Suggestion, :count)
                expect(response).to have_http_status(:unprocessable_content)
                body = response.parsed_body
                expect(body["message"]).to eq("There was a problem creating the suggestion. Invalid selected nodes.")
              end
            end
          end

          context "when the document is not accepting suggestions" do
            let(:document) { build(:collaborative_text_document, :published, component:) }

            it "returns an error" do
              post(:create, params:)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to eq("You are not authorized to perform this action.")
            end
          end

          context "when the document has a draft version" do
            let!(:draft_version) { create(:collaborative_text_version, :draft, document:, created_at: 1.minute.from_now) }

            it "returns an error and does not create a suggestion" do
              expect(document.reload.current_version).to eq(draft_version)

              expect { post(:create, params:) }.not_to change(Suggestion, :count)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to eq("You are not authorized to perform this action.")
            end
          end

          context "when the params attempt to target another document" do
            let(:other_document) { build(:collaborative_text_document, :published, component:) }
            let!(:other_version) { create(:collaborative_text_version, document: other_document) }
            let(:params) do
              {
                component_id: component.id,
                document_id: document.id,
                render_format: RenderedBody::FORMAT,
                document: { document_id: other_document.id },
                changeset: {
                  firstNode: "9",
                  lastNode: "2",
                  original: ["Original text"],
                  replace: ["Replaced text"]
                }
              }
            end

            it "creates the suggestion for the authorized document" do
              expect { post(:create, params:) }.to change(Suggestion, :count).by(1)
              expect(response).to have_http_status(:ok)
              expect(Suggestion.last.document).to eq(document)
              expect(other_document.reload.suggestions).to be_empty
            end
          end

          context "when the changeset is too large" do
            let(:params) do
              {
                component_id: component.id,
                document_id: document.id,
                render_format: RenderedBody::FORMAT,
                changeset: {
                  firstNode: "1",
                  lastNode: "2",
                  original: ["a" * (Suggestion::MAX_CHANGESET_BYTES + 1)],
                  replace: ["Replaced text"]
                }
              }
            end

            it "returns an error" do
              post(:create, params:)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to include("The suggestion is too large.")
            end
          end

          context "when the changeset is not a hash" do
            let(:params) do
              {
                component_id: component.id,
                document_id: document.id,
                render_format: RenderedBody::FORMAT,
                changeset: "invalid"
              }
            end

            it "returns an error" do
              post(:create, params:)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to include("Changeset is invalid.")
            end
          end

          context "when the changeset has unknown keys and an oversized firstNode" do
            let(:params) do
              {
                component_id: component.id,
                document_id: document.id,
                render_format: RenderedBody::FORMAT,
                changeset: {
                  firstNode: "1#{"z" * 20_000}",
                  lastNode: "2",
                  original: ["Original text"],
                  replace: ["Replaced text"],
                  junk: "x" * 20_000
                }
              }
            end

            it "returns an error and does not create a suggestion" do
              expect { post(:create, params:) }.not_to change(Suggestion, :count)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to include("Changeset is invalid.")
            end
          end

          context "when the render format is missing" do
            let(:params) { super().except(:render_format) }

            it "returns an error and does not create a suggestion" do
              expect { post(:create, params:) }.not_to change(Suggestion, :count)
              expect(response).to have_http_status(:unprocessable_content)
              expect(response.parsed_body["message"]).to eq("There was a problem creating the suggestion. This page is outdated. Reload the page and try again.")
            end
          end

          context "when the render format is outdated" do
            let(:params) { super().merge(render_format: 0) }

            it "returns an error and does not create a suggestion" do
              expect { post(:create, params:) }.not_to change(Suggestion, :count)
              expect(response).to have_http_status(:unprocessable_content)
              expect(response.parsed_body["message"]).to eq("There was a problem creating the suggestion. This page is outdated. Reload the page and try again.")
            end
          end

          context "when params are invalid" do
            let(:first_node) { "" }

            it "returns an error" do
              post(:create, params:)
              expect(response).to have_http_status(:unprocessable_content)
              body = response.parsed_body
              expect(body["message"]).to eq("There was a problem creating the suggestion. Invalid selected nodes.")
            end
          end
        end
      end
    end
  end
end

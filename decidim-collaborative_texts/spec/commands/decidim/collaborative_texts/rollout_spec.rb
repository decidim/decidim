# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe Rollout do
      subject { described_class.new(form) }

      let!(:document) { create(:collaborative_text_document, :with_body) }
      let(:document_version) { document.current_version }
      let(:organization) { document.component.organization }
      let(:user) { create(:user, :confirmed, organization:) }
      let!(:accepted_suggestion) { create(:collaborative_text_suggestion, :pending, document_version:) }
      let!(:pending_suggestion) { create(:collaborative_text_suggestion, :pending, document_version:) }
      let(:form) do
        double(
          invalid?: invalid,
          body:,
          document:,
          draft:,
          draft?: draft,
          current_user: user,
          current_organization: organization,
          current_component: document.component,
          accepted_suggestions: document.suggestions.where(id: accepted_suggestion.id),
          pending_suggestions: document.suggestions.where(id: pending_suggestion.id)
        )
      end
      let(:draft) { false }
      let(:body) { ::Faker::HTML.paragraph }
      let(:invalid) { false }

      context "when the form is not valid" do
        let(:invalid) { true }

        it "is not valid" do
          expect { subject.call }.to broadcast(:invalid)
        end
      end

      context "when an accepted suggestion is not applicable" do
        let(:non_applicable_suggestion) do
          create(
            :collaborative_text_suggestion,
            :pending,
            document_version:,
            changeset: {
              "original" => ["Original"],
              "replace" => ["x" * (Suggestion::MAX_CHANGESET_BYTES + 1)]
            }
          )
        end
        let(:form) do
          RolloutForm.from_params(
            body:,
            draft: false,
            accepted: [non_applicable_suggestion.id],
            pending: [pending_suggestion.id]
          ).with_context(
            document:,
            current_user: user,
            current_organization: organization,
            current_component: document.component
          )
        end

        it "does not create a version or accept the suggestion" do
          expect { subject.call }.to broadcast(:invalid)

          expect(document.document_versions.count).to eq(1)
          expect(non_applicable_suggestion.reload).to be_pending
          expect(document.authors).not_to include(non_applicable_suggestion.author)
        end
      end

      shared_examples "a valid form" do
        it "is valid" do
          expect { subject.call }.to broadcast(:ok)
        end

        it "adds the accepted suggestion authors as co-authors" do
          expect { subject.call }.to change { document.authors.count }.by(1)
          expect(document.authors).to include(accepted_suggestion.author)
          expect(document.authors).not_to include(pending_suggestion.author)
        end

        it "publishes the event" do
          expect(Decidim::EventsManager).to receive(:publish).with(
            event: "decidim.events.collaborative_texts.suggestion_accepted",
            event_class: Decidim::CollaborativeTexts::SuggestionAcceptedEvent,
            resource: document,
            affected_users: [accepted_suggestion.author]
          )

          subject.call
        end
      end

      context "when everything is ok" do
        let(:draft) { false }

        it_behaves_like "a valid form"

        it "creates a new version and updates accepted" do
          expect(document.suggestions.accepted.count).to eq(0)
          expect(document.suggestions.pending.count).to eq(2)
          expect { subject.call }.to change { document.document_versions.count }.by(1)

          expect(document.suggestions.accepted.count).to eq(1)
          expect(document.suggestions.pending.count).to eq(1)
          expect(document.document_versions.last.draft).to be(false)
          expect(accepted_suggestion.reload.document_version).not_to eq(pending_suggestion.reload.document_version)
          expect(accepted_suggestion.document_version).to eq(document.document_versions.first)
          expect(pending_suggestion.document_version).to eq(document.document_versions.last)
        end

        it "updates the suggestions counters of the affected versions" do
          expect(document.document_versions.first.suggestions_count).to eq(2)

          subject.call

          expect(document.document_versions.first.reload.suggestions_count).to eq(1)
          expect(document.document_versions.last.reload.suggestions_count).to eq(1)
          expect(document.reload.suggestions_count).to eq(2)
        end

        context "when the form is a draft" do
          let(:draft) { true }

          it_behaves_like "a valid form"

          it "creates a new version and updates accepted" do
            expect(document.suggestions.accepted.count).to eq(0)
            expect(document.suggestions.pending.count).to eq(2)
            expect { subject.call }.to change { document.document_versions.count }.by(1)
            expect(document.suggestions.accepted.count).to eq(1)
            expect(document.suggestions.pending.count).to eq(1)
            expect(document.document_versions.last.draft).to be(true)
            expect(accepted_suggestion.reload.document_version).to eq(pending_suggestion.reload.document_version)
            expect(accepted_suggestion.document_version).to eq(document.document_versions.first)
          end

          it "does not change the suggestions counters" do
            subject.call

            expect(document.document_versions.first.reload.suggestions_count).to eq(2)
            expect(document.document_versions.last.reload.suggestions_count).to eq(0)
          end
        end

        context "with concurrent calls" do
          include_context "with concurrency"

          let(:changeset) do
            {
              "firstNode" => "1",
              "lastNode" => "2",
              "original" => ["Original line"],
              "replace" => ["Replacement line"]
            }
          end

          let(:suggestion_form) do
            double(
              invalid?: false,
              author: user,
              document_version:,
              changeset:,
              render_format: RenderedBody::FORMAT,
              document:,
              current_user: user,
              current_organization: organization,
              current_component: document.component,
              duplicate_section_suggestion?: false
            )
          end

          it "does not deadlock when a suggestion is created while pending suggestions are moved" do
            errors = []
            gate = Queue.new
            threads = Array.new(4) do |index|
              Thread.new do
                gate.pop
                if index.zero?
                  subject.call
                else
                  CreateSuggestion.new(suggestion_form).call
                end
              rescue ActiveRecord::Deadlocked => e
                errors << e
              end
            end
            4.times { gate << true }
            threads.each(&:join)

            expect(errors).to be_empty
          end
        end
      end

      context "when moving pending legacy suggestions" do
        let!(:document) { create(:collaborative_text_document, :with_body, body: source_body) }
        let(:source_body) { "<p>Target paragraph</p><p>Other paragraph</p>" }
        let(:body) { rollout_body }
        let(:rollout_body) { source_body }
        let(:changeset) do
          {
            "firstNode" => "1",
            "lastNode" => "1",
            "original" => ["<p>Target paragraph</p>"],
            "replace" => ["<p>Replacement paragraph</p>"]
          }
        end
        let!(:pending_suggestion) do
          create(:collaborative_text_suggestion, :pending, document_version:, changeset:)
        end

        it "stamps the current render format" do
          expect { subject.call }.to broadcast(:ok)

          expect(pending_suggestion.reload.render_format).to eq(RenderedBody::FORMAT)
          expect(pending_suggestion.presenter.safe_json[:applicable]).to be(true)
        end

        context "when the source version has a first-level media element" do
          let(:source_body) { "<img src=\"x\"><p>Same</p><p>Same</p>" }
          let(:rollout_body) { "<p>Same</p><p>Same</p>" }
          let(:changeset) do
            {
              "firstNode" => "2",
              "lastNode" => "2",
              "original" => ["<p>Same</p>"],
              "replace" => ["<p>Replacement paragraph</p>"]
            }
          end

          it "freezes the suggestion as unverifiable and keeps it non-applicable" do
            expect { subject.call }.to broadcast(:ok)

            expect(pending_suggestion.reload.render_format).to eq(RenderedBody::UNVERIFIABLE_FORMAT)

            json = pending_suggestion.presenter.safe_json
            expect(json[:applicable]).to be(false)
            expect(json[:error]).to eq(I18n.t("decidim.collaborative_texts.suggestion.document_changed"))
          end
        end
      end

      context "when the document belongs to the organization the user is acting in" do
        it "locks the document through the current component and the versions through the document" do
          queries = capture_queries { subject.call }

          document_lock = queries.find { |sql| sql.include?("FOR UPDATE") && sql.include?("decidim_collaborative_texts_documents") }
          version_lock = queries.find { |sql| sql.include?("FOR UPDATE") && sql.include?("decidim_collaborative_texts_versions") }

          expect(document_lock).to include("decidim_component_id")
          expect(version_lock).to include("document_id")
        end
      end

      context "when the document belongs to another organization" do
        let(:other_organization) { create(:organization) }
        let(:other_component) { create(:collaborative_text_component, organization: other_organization) }
        let(:other_document) { create(:collaborative_text_document, :with_body, component: other_component) }
        let!(:other_suggestion) { create(:collaborative_text_suggestion, :pending, document_version: other_document.current_version) }

        let(:form) do
          double(
            invalid?: false,
            body:,
            document: other_document,
            draft: false,
            draft?: false,
            current_user: user,
            current_organization: organization,
            current_component: document.component,
            accepted_suggestions: [],
            pending_suggestions: other_document.suggestions.where(id: other_suggestion.id)
          )
        end

        it "does not lock a document from another organization" do
          expect { subject.call }.to raise_error(ActiveRecord::RecordNotFound)
        end
      end

      def capture_queries
        queries = []
        subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") { |_, _, _, _, data| queries << data[:sql] }
        yield
        queries
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe CreateSuggestion do
      subject { described_class.new(form) }

      let!(:document) { create(:collaborative_text_document, :with_body) }
      let(:organization) { document.component.organization }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:document_version) { document.current_version }
      let(:changeset) do
        {
          "firstNode" => "1",
          "lastNode" => "2",
          "original" => ["Original line"],
          "replace" => ["Replacement line"]
        }
      end
      let(:form) do
        double(
          invalid?: invalid,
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
      let(:invalid) { false }

      context "when the form is not valid" do
        let(:invalid) { true }

        it "is not valid" do
          expect { subject.call }.to broadcast(:invalid)
        end
      end

      context "when everything is ok" do
        let(:suggestion) { Decidim::CollaborativeTexts::Suggestion.last }

        it "creates a new suggestion" do
          expect { subject.call }.to change(Decidim::CollaborativeTexts::Suggestion, :count).by(1)
          expect(suggestion.document_version).to eq document_version
          expect(suggestion.changeset).to eq changeset
          expect(suggestion.author).to eq user
          expect(suggestion.render_format).to eq RenderedBody::FORMAT
        end

        it "traces the action", versioning: true do
          expect(Decidim.traceability)
            .to receive(:create!)
            .with(
              Decidim::CollaborativeTexts::Suggestion,
              user,
              {
                author: user,
                changeset:,
                document_version:,
                render_format: RenderedBody::FORMAT
              },
              hash_including(extra: hash_including(:participatory_space, :resource))
            )
            .and_call_original

          subject.call
        end
      end

      context "when the document belongs to the organization the user is acting in" do
        it "locks the document through the current component and the version through the document" do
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

        let(:form) do
          double(
            invalid?: false,
            author: user,
            document_version: other_document.current_version,
            changeset:,
            render_format: RenderedBody::FORMAT,
            document: other_document,
            current_user: user,
            current_organization: organization,
            current_component: document.component,
            duplicate_section_suggestion?: false
          )
        end

        it "does not lock a document from another organization" do
          expect { subject.call }.to raise_error(ActiveRecord::RecordNotFound)
        end
      end

      context "when the section already has a suggestion after the lock is acquired" do
        let(:form) do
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
            duplicate_section_suggestion?: true,
            errors: double(add: nil)
          )
        end

        it "broadcasts invalid without creating a suggestion" do
          expect { subject.call }.to broadcast(:invalid)
          expect(Decidim::CollaborativeTexts::Suggestion.count).to eq(0)
        end
      end

      context "when two suggestions for the same section are created concurrently" do
        include_context "with concurrency"

        let!(:version) { create(:collaborative_text_version, document:) }
        let(:users) { create_list(:user, 2, :confirmed, organization:) }
        let(:forms) do
          users.map do |user|
            SuggestionForm.from_params(
              changeset: {
                firstNode: "1",
                lastNode: "2",
                original: ["Original line"],
                replace: ["Replacement line"]
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            ).with_context(
              current_user: user,
              current_component: document.component,
              current_organization: organization
            )
          end
        end

        it "saves only one suggestion" do
          gate = Queue.new
          threads = forms.map do |form|
            Thread.new do
              ActiveRecord::Base.connection_pool.with_connection do
                gate.pop
                described_class.new(form).call
              end
            end
          end

          2.times { gate << true }
          threads.each(&:join)

          expect(Decidim::CollaborativeTexts::Suggestion.where(document_version:).count).to eq(1)
        end
      end

      context "when the section validation was cached before a competing suggestion was created" do
        include_context "with concurrency"

        let!(:version) { create(:collaborative_text_version, document:) }
        let(:other_user) { create(:user, :confirmed, organization:) }
        let(:build_form) do
          lambda do |form_user|
            SuggestionForm.from_params(
              changeset: {
                firstNode: "1",
                lastNode: "2",
                original: ["Original line"],
                replace: ["Replacement line"]
              },
              document_id: document.id,
              render_format: RenderedBody::FORMAT
            ).with_context(
              current_user: form_user,
              current_component: document.component,
              current_organization: organization
            )
          end
        end

        it "rechecks the section after the lock without using the cached result" do
          form_a = build_form.call(user)
          form_b = build_form.call(other_user)
          primed = Queue.new
          proceed = Queue.new

          thread = Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do
              ActiveRecord::Base.cache do
                primed << form_b.duplicate_section_suggestion?
                proceed.pop
                described_class.new(form_b).call
              end
            end
          end

          expect(primed.pop).to be(false)
          described_class.new(form_a).call
          proceed << true
          thread.value

          expect(Decidim::CollaborativeTexts::Suggestion.where(document_version: version).count).to eq(1)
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

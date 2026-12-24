# frozen_string_literal: true

require "spec_helper"

module Decidim
  module CollaborativeTexts
    describe Document do
      subject { document }

      let!(:document) { build(:collaborative_text_document, :with_versions) }
      let(:organization) { document.component.organization }

      it { is_expected.to be_valid }
      it { is_expected.to act_as_paranoid }

      it "does not expose any associations to Ransack" do
        expect(described_class.ransackable_associations).to eq([])
      end

      describe ".with_any_state" do
        let(:component) { create(:collaborative_text_component) }
        let!(:accepting) { create(:collaborative_text_document, :published, :accepting_suggestions, component:) }
        let!(:not_accepting) { create(:collaborative_text_document, :published, :not_accepting_suggestions, component:) }
        let!(:in_review) { create(:collaborative_text_document, :published, :accepting_suggestions, :draft, component:) }
        let!(:older_draft) do
          document = create(:collaborative_text_document, :published, :accepting_suggestions, :with_body, component:)
          create(:collaborative_text_version, :draft, document:, created_at: 1.minute.ago)
          document.reload
        end
        let!(:unpublished) { create(:collaborative_text_document, :accepting_suggestions, component:) }

        it "returns the published documents accepting suggestions" do
          expect(described_class.published.with_any_state("accepting_suggestions")).to contain_exactly(accepting, older_draft)
        end

        it "returns the published documents not accepting suggestions" do
          expect(described_class.published.with_any_state("not_accepting_suggestions")).to contain_exactly(not_accepting, in_review)
        end

        it "does not return unpublished documents" do
          expect(described_class.published.with_any_state(*%w(accepting_suggestions not_accepting_suggestions))).not_to include(unpublished)
        end
      end

      describe "#contributor_count" do
        let(:component) { create(:collaborative_text_component) }
        let(:document) { create(:collaborative_text_document, component:) }
        let(:contributor) { create(:user, :confirmed, organization: component.organization) }

        it "does not count the organization as a contributor" do
          expect(document.coauthorships_count).to eq(1)
          expect(document.contributor_count).to eq(0)
        end

        it "counts coauthors other than the organization" do
          document.add_coauthor(contributor)

          expect(document.contributor_count).to eq(1)
        end

        it "counts multiple contributors" do
          document.add_coauthor(contributor)
          document.add_coauthor(create(:user, :confirmed, organization: component.organization))

          expect(document.contributor_count).to eq(2)
        end
      end

      include_examples "resourceable"
      include_examples "has reference"

      context "without a title" do
        let(:document) { build(:collaborative_text_document, title: nil) }

        it { is_expected.not_to be_valid }
      end

      context "without a body" do
        let(:document) { build(:collaborative_text_document, body: nil) }

        it { is_expected.not_to be_valid }
      end

      it "has a versions" do
        expect(document.document_versions).to all(be_a(Decidim::CollaborativeTexts::Version))
      end

      it "current version points to last created" do
        document.save!
        version = create(:collaborative_text_version, created_at: 1.second.from_now, document:)
        expect(document.reload.document_versions.count).to eq(4)
        expect(document.document_versions_count).to eq(4)
        expect(document.current_version).to eq(version)
      end

      context "without a version" do
        let(:document) { build(:collaborative_text_document, body: "A body test") }

        it "creates a version" do
          expect { document.save! }.to change { document.document_versions.count }.by(1)
          expect(document.body).to eq("A body test")
        end
      end

      context "when document any author" do
        let(:component) { create(:collaborative_text_component) }
        let(:user) { create(:user, :confirmed, organization: component.organization) }
        let(:document) { create(:collaborative_text_document, users: [user], component:) }
        let(:coauthorable) { document }

        include_examples "coauthorable"
      end

      context "when document exists" do
        let(:document) { create(:collaborative_text_document, :with_body) }
        let!(:suggestions) { create_list(:collaborative_text_suggestion, 3, document_version: document.current_version) }

        include_examples "has component"

        it "returns the body of the current version" do
          expect(document.body).to eq(document.current_version.body)
          expect(document.document_versions.count).to eq(1)
          expect(document.document_versions_count).to eq(1)
        end

        context "when destroying" do
          let(:contributor) { create(:user, :confirmed, organization: document.organization) }

          before { document.add_coauthor(contributor) }

          it "keeps the coauthors when soft deleted and restores them" do
            document.destroy!
            document.restore

            expect(document.reload.authors).to contain_exactly(organization, contributor)
          end

          it "removes the coauthors when permanently destroyed" do
            document.really_destroy!

            expect(Decidim::Coauthorship.where(coauthorable: document)).to be_empty
          end
        end

        it "updates the body of the current version" do
          document.body = "New body"
          document.save!
          expect(document.body).to eq("New body")
          expect(document.current_version.body).to eq("New body")
          expect(document.document_versions.reload.count).to eq(1)
          expect(document.reload.document_versions_count).to eq(1)
        end

        context "when versions exists" do
          let(:document) { create(:collaborative_text_document, document_versions:) }
          let(:version1) { build(:collaborative_text_version, body: "Version 1", document: nil, created_at: 3.minutes.ago) }
          let(:version2) { build(:collaborative_text_version, body: "Version 2", document: nil, created_at: 2.minutes.ago) }
          let(:version3) { build(:collaborative_text_version, :draft, body: "Version 3", document: nil, created_at: 1.minute.ago) }
          let(:document_versions) { [version1, version2, version3] }

          it "returns the body of the current version" do
            expect(document.body).to eq(version3.body)
            expect(document.document_versions.count).to eq(3)
            expect(document.document_versions.consolidated.count).to eq(2)
            expect(document.consolidated_version).to eq(version2)
          end

          context "when destroying" do
            it "is soft-deleted and restored with the versions" do
              document.destroy
              expect(Decidim::CollaborativeTexts::Document.all).to be_empty
              expect(Decidim::CollaborativeTexts::Document.only_deleted.first).to eq(document)
              expect(Decidim::CollaborativeTexts::Version.all).to be_empty
              expect(Decidim::CollaborativeTexts::Version.only_deleted.count).to eq(3)
              document.restore
              expect(Decidim::CollaborativeTexts::Document.all).to eq([document])
              expect(Decidim::CollaborativeTexts::Document.only_deleted).to be_empty
              expect(Decidim::CollaborativeTexts::Version.all).to eq(document_versions)
              expect(Decidim::CollaborativeTexts::Version.only_deleted).to be_empty
            end
          end
        end

        it "returns the current suggestions" do
          expect(document.suggestions).to all(be_a(Decidim::CollaborativeTexts::Suggestion))
          expect(document.suggestions.count).to eq(3)
          expect(document.document_versions.count).to eq(1)
          expect(document.document_versions_count).to eq(1)
        end
      end

      context "when creating a new version" do
        let(:document) { create(:collaborative_text_document, body: "My first version") }

        it "creates a new version" do
          expect(document.document_versions.count).to eq(1)
          expect(document.document_versions_count).to eq(1)
          expect(document.body).to eq("My first version")

          expect { document.document_versions.create(body: "My first amended version", draft: true) }.to change { document.document_versions.count }.by(1)
          expect(document.body).to eq("My first amended version")
          expect(document.consolidated_body).to eq("My first version")
          expect(document.document_versions.count).to eq(2)
          expect(document.document_versions_count).to eq(2)

          expect { document.document_versions.last.update(body: "My second version") }.not_to(change { document.document_versions.count })
          expect(document.body).to eq("My second version")
          expect(document.consolidated_body).to eq("My first version")
          expect(document.document_versions.count).to eq(2)
          expect(document.document_versions_count).to eq(2)

          expect { document.document_versions.last.update(draft: false) }.not_to(change { document.document_versions.count })
          expect(document.body).to eq("My second version")
          expect(document.consolidated_body).to eq("My second version")
          expect(document.document_versions.count).to eq(2)
          expect(document.document_versions_count).to eq(2)
        end
      end
    end
  end
end

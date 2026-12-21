# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Forms
    describe Response do
      subject { response }

      let(:organization) { create(:organization) }
      let(:user) { create(:user, organization:) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:questionnaire) { create(:questionnaire, questionnaire_for: participatory_process) }
      let(:question) { create(:questionnaire_question, questionnaire:) }
      let(:response) { create(:response, questionnaire:, question:, user:) }

      it { is_expected.to be_valid }

      it "has an association of questionnaire" do
        expect(subject.questionnaire).to eq(questionnaire)
      end

      it "has an association of question" do
        expect(subject.question).to eq(question)
      end

      it "has an association of user" do
        expect(subject.user).to eq(user)
      end

      context "when the user does not belong to the same organization" do
        it "is not valid" do
          subject.user = create(:user)
          expect(subject).not_to be_valid
        end
      end

      context "when question does not belong to the questionnaire" do
        it "is not valid" do
          subject.question = create(:questionnaire_question)
          expect(subject).not_to be_valid
        end
      end

      describe "#private_download_required?" do
        it "returns true" do
          expect(response.private_download_required?).to be(true)
        end
      end

      describe "#private_download_authorized?" do
        let(:other_user) { create(:user, organization:) }
        let(:admin) { create(:user, :admin, organization:) }
        let(:other_organization) { create(:organization) }
        let(:other_organization_admin) { create(:user, :admin, organization: other_organization) }

        it "returns false when the requested attachment is not the file" do
          expect(response.private_download_authorized?(user, "attachments")).to be(false)
        end

        it "returns false without a user" do
          expect(response.private_download_authorized?(nil, "file")).to be(false)
        end

        it "returns true for the response owner" do
          expect(response.private_download_authorized?(user, "file")).to be(true)
        end

        it "returns false for another user" do
          expect(response.private_download_authorized?(other_user, "file")).to be(false)
        end

        it "returns true for an organization admin" do
          expect(response.private_download_authorized?(admin, "file")).to be(true)
        end

        it "returns false for an admin from another organization" do
          expect(response.private_download_authorized?(other_organization_admin, "file")).to be(false)
        end

        context "when the questionnaire belongs to a participatory space" do
          let(:component) { create(:component, manifest_name: "surveys", participatory_space: participatory_process) }
          let(:survey) { create(:survey, component:) }
          let(:questionnaire) { create(:questionnaire, questionnaire_for: survey) }
          let(:space_admin) { create(:process_admin, participatory_process:) }
          let(:collaborator) { create(:process_collaborator, participatory_process:) }
          let(:evaluator) { create(:process_evaluator, participatory_process:) }
          let(:moderator) { create(:process_moderator, participatory_process:) }

          it "returns true for an admin of the participatory space" do
            expect(response.private_download_authorized?(space_admin, "file")).to be(true)
          end

          it "returns true for a collaborator of the participatory space" do
            expect(response.private_download_authorized?(collaborator, "file")).to be(true)
          end

          it "returns true for an evaluator of the participatory space" do
            expect(response.private_download_authorized?(evaluator, "file")).to be(true)
          end

          it "returns false for a moderator of the participatory space" do
            expect(response.private_download_authorized?(moderator, "file")).to be(false)
          end

          it "returns false for a regular participant" do
            expect(response.private_download_authorized?(other_user, "file")).to be(false)
          end
        end
      end

      describe "attachments" do
        let(:response) { create(:response, :with_attachments, questionnaire:, question:, user:) }
        let(:attachment) { response.attachments.first }

        it "requires private downloads" do
          expect(attachment.private_download_required?).to be(true)
        end

        it "returns a private download URL" do
          expect(attachment.url).to include("/private_downloads/")
          expect(attachment.url).not_to include("/rails/active_storage/")
        end

        it "authorizes the owner through the attachment" do
          expect(attachment.private_download_authorized?(user, "file")).to be(true)
        end

        it "does not authorize other users through the attachment" do
          expect(attachment.private_download_authorized?(create(:user, organization:), "file")).to be(false)
        end

        describe "rendering through the blob renderer" do
          let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }
          let(:rendered) { Decidim::ContentRenderers::BlobRenderer.new(content).render(organization:) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(rendered).to include("/private_downloads/")
            expect(rendered).not_to include("/rails/active_storage/")
          end
        end
      end
    end
  end
end

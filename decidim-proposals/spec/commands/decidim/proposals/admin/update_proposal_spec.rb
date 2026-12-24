# frozen_string_literal: true

require "spec_helper"

describe Decidim::Proposals::Admin::UpdateProposal do
  let(:form_klass) { Decidim::Proposals::Admin::ProposalForm }

  let(:component) { create(:proposal_component) }
  let(:organization) { component.organization }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:form) do
    form_klass.from_params(
      form_params
    ).with_context(
      current_organization: organization,
      current_participatory_space: component.participatory_space,
      current_user: user,
      current_component: component
    )
  end

  let!(:proposal) { create(:proposal, :official, component:) }

  let(:has_address) { false }
  let(:address) { nil }
  let(:attachment_params) { nil }
  let(:uploaded_files) { [] }
  let(:photos) { [] }
  let(:latitude) { 40.1234 }
  let(:longitude) { 2.1234 }
  let!(:file) { create(:attachment, :with_pdf, attached_to: proposal) }
  let(:current_files) { [file] }

  describe "call" do
    let(:title) { { en: "A reasonable proposal title" } }
    let(:body) { { en: "A reasonable proposal body" } }

    let(:form_params) do
      {
        title:,
        body:,
        address:,
        has_address:,
        attachment: attachment_params,
        attachments: current_files,
        add_attachments: uploaded_files
      }
    end

    let(:command) do
      described_class.new(form, proposal)
    end

    describe "when the form is not valid" do
      before do
        allow(form).to receive(:invalid?).and_return(true)
      end

      it "broadcasts invalid" do
        expect { command.call }.to broadcast(:invalid)
      end

      it "does not update the proposal" do
        expect do
          command.call
        end.not_to change(proposal, :title)
      end
    end

    describe "when the form is valid" do
      it "broadcasts ok" do
        expect { command.call }.to broadcast(:ok)
      end

      it "updates the proposal" do
        expect do
          command.call
        end.to change(proposal, :title)
      end

      it "does not leave orphaned coauthorships" do
        expect { command.call }.not_to change(Decidim::Coauthorship, :count)
      end

      it "traces the update", versioning: true do
        expect(Decidim.traceability)
          .to receive(:update!)
          .with(proposal, user, a_kind_of(Hash))
          .and_call_original

        expect { command.call }.to change(Decidim::ActionLog, :count)

        action_log = Decidim::ActionLog.last
        expect(action_log.version).to be_present
        expect(action_log.version.event).to eq "update"
      end

      context "when body has a user mention" do
        let(:mentioned_user) { create(:user, :confirmed, organization:) }
        let(:body) { { en: "A reasonable proposal body mentioning @#{mentioned_user.nickname}" } }

        it "rewrites the mention to the mentioned user GID" do
          command.call
          proposal.reload

          expect(proposal.body["en"]).to include(mentioned_user.to_global_id.to_s)
        end
      end

      context "when body has a user mention with a hyphen in the nickname" do
        let(:mentioned_user) { create(:user, :confirmed, organization:, nickname: "test-user-hyphen") }
        let(:body) { { en: "A reasonable proposal body mentioning @#{mentioned_user.nickname}" } }

        it "rewrites the mention to the mentioned user GID" do
          command.call
          proposal.reload

          expect(proposal.body["en"]).to include(mentioned_user.to_global_id.to_s)
        end
      end

      context "when title has a user mention" do
        let(:mentioned_user) { create(:user, :confirmed, organization:) }
        let(:title) { { en: "A reasonable proposal title mentioning @#{mentioned_user.nickname}" } }

        it "does not rewrite the mention to the mentioned user GID" do
          command.call
          proposal.reload

          expect(translated(proposal.title)).not_to include(mentioned_user.to_global_id.to_s)
          expect(translated(proposal.title)).to include("@#{mentioned_user.nickname}")
        end
      end

      context "when geocoding is enabled" do
        let(:component) { create(:proposal_component, :with_geocoding_enabled) }

        context "when the has address checkbox is checked" do
          let(:has_address) { true }

          context "when the address is present" do
            let(:address) { "Some address" }

            before do
              stub_geocoding(address, [latitude, longitude])
            end

            it "sets the latitude and longitude" do
              command.call
              proposal = Decidim::Proposals::Proposal.last

              expect(proposal.latitude).to eq(latitude)
              expect(proposal.longitude).to eq(longitude)
            end
          end
        end
      end

      context "when attachments are allowed" do
        let(:component) { create(:proposal_component, :with_attachments_allowed) }
        let(:uploaded_files) do
          [
            { file: upload_test_file(Decidim::Dev.asset("Exampledocument.pdf"), content_type: "application/pdf") }
          ]
        end

        let!(:file) { create(:attachment, :with_pdf) }
        let(:current_files) { [file] }

        it "creates an attachment for the proposal" do
          expect { command.call }.to change(Decidim::Attachment, :count).by(1)

          last_proposal = Decidim::Proposals::Proposal.last
          expect(last_proposal.attachments.count).to eq(1)
          expect(last_proposal.attachments.first.file).to be_attached
        end

        context "when attachment is left blank" do
          let(:attachment_params) do
            {
              title: ""
            }
          end

          it "broadcasts ok" do
            expect { command.call }.to broadcast(:ok)
          end
        end
      end

      context "when galleries are allowed" do
        it_behaves_like "admin manages resource gallery for resources" do
          let(:component) { create(:proposal_component, :with_attachments_allowed) }
          let!(:resource) { proposal }
          let(:command) { described_class.new(form, resource) }
          let(:resource_class) { Decidim::Proposals::Proposal }
          let(:attachment_params) { { title: "" } }
        end
      end

      context "when deleting an attachment" do
        let(:attachment_params) { { id: file.id, delete_file: true } }

        it "deletes the attachment" do
          expect { command.call }.to change(Decidim::Attachment, :count).by(-1)
        end
      end

      context "when deleting an attachment from another organization" do
        let(:other_component) { create(:proposal_component) }
        let!(:other_proposal) { create(:proposal, component: other_component) }
        let!(:other_file) { create(:attachment, :with_pdf, attached_to: other_proposal) }
        let(:attachment_params) { { id: other_file.id, delete_file: true } }

        it "does not delete the other attachment" do
          expect { command.call }.not_to(change(Decidim::Attachment, :count))
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim::Verifications
  describe AuthorizeUser do
    subject { described_class.new(handler, organization) }

    let(:organization) { create(:organization) }
    let(:user) { create(:user, :confirmed, organization:) }
    let(:document_number) { "12345678X" }
    let(:handler) do
      DummyAuthorizationHandler.new(
        document_number:,
        user:
      )
    end

    let(:authorizations) { Authorizations.new(organization: user.organization, user:, granted: true) }

    context "when the form is not authorized" do
      before do
        allow(handler).to receive(:valid?).and_return(false)
      end

      it "is not valid" do
        expect { subject.call }.to broadcast(:invalid)
      end
    end

    context "when everything is ok" do
      it "creates an authorization for the user" do
        expect { subject.call }.to change(authorizations, :count).by(1)
      end

      it "stores the metadata" do
        subject.call

        expect(authorizations.first.metadata["document_number"]).to eq("12345678X")
      end

      it "sets the authorization as granted" do
        subject.call

        expect(authorizations.first).to be_granted
      end
    end

    describe "uniqueness" do
      let(:unique_id) { "foo" }

      context "when there is no other authorizations" do
        it "is valid if there is no authorization with the same id" do
          expect { subject.call }.to change(authorizations, :count).by(1)
        end
      end

      context "when there is other authorizations" do
        let!(:other_user) { create(:user, organization: user.organization) }

        before do
          create(:authorization,
                 user: other_user,
                 unique_id: document_number,
                 name: handler.handler_name)
        end

        it "is invalid if there is another authorization with the same id" do
          expect { subject.call }.not_to change(authorizations, :count)
        end
      end
    end

    describe "conflicts" do
      shared_examples "an invalid authorization without a conflict" do
        it "is not valid" do
          expect { subject.call }.to broadcast(:invalid)
        end

        it "does not create a conflict" do
          expect { subject.call }.not_to change(Decidim::Verifications::Conflict, :count)
        end

        it "does not notify the admins" do
          expect(Decidim::EventsManager).not_to receive(:publish)

          subject.call
        end
      end

      context "when the handler is invalid for another reason" do
        # The dummy handler requires a document number ending with an "X"
        let(:document_number) { "12345678" }
        let(:other_user) { create(:user, organization:) }

        context "and the user already has the same authorization" do
          before do
            create(:authorization, :granted, user:, unique_id: document_number, name: handler.handler_name)
          end

          it_behaves_like "an invalid authorization without a conflict"
        end

        context "and another user has the same unique id in another verification method" do
          before do
            create(:authorization, :granted, user: other_user, unique_id: document_number, name: "another_dummy_authorization_handler")
          end

          it_behaves_like "an invalid authorization without a conflict"
        end

        context "and the verification method does not have unique ids" do
          before do
            allow(handler).to receive(:unique_id).and_return(nil)
            create(:authorization, :granted, user: other_user, unique_id: nil, name: handler.handler_name)
          end

          it_behaves_like "an invalid authorization without a conflict"
        end

        context "and another user has the same authorization" do
          before do
            create(:authorization, :granted, user: other_user, unique_id: document_number, name: handler.handler_name)
          end

          it "creates a conflict with the other user" do
            expect { subject.call }.to change(Decidim::Verifications::Conflict, :count).by(1)
            expect(Decidim::Verifications::Conflict.last).to have_attributes(current_user: user, managed_user: other_user)
          end
        end
      end

      context "when the authorization belongs to another organization" do
        let(:foreign_organization) { create(:organization) }
        let(:foreign_user) { create(:user, organization: foreign_organization) }
        let!(:foreign_authorization) do
          create(:authorization, :granted, user: foreign_user, unique_id: document_number, name: handler.handler_name)
        end

        before do
          allow(handler).to receive(:invalid?).and_return(true)
        end

        it "does not create a conflict with the foreign authorization" do
          expect { subject.call }.not_to change(Decidim::Verifications::Conflict, :count)
        end
      end
    end

    describe "transfer" do
      let!(:duplicate_authorization) { create(:authorization, :granted, user: other_user, unique_id: document_number, name: handler.handler_name) }
      let!(:other_user) { create(:user, organization: user.organization) }

      context "when there is other authorization for an existing user" do
        it "is not valid" do
          expect { subject.call }.to broadcast(:invalid)
        end

        it "does not transfer the authorization" do
          expect { subject.call }.not_to change(Decidim::Authorization, :count)

          duplicate_authorization.reload
          expect(duplicate_authorization.user).to eq(other_user)
        end

        it "saves conflicts" do
          expect { subject.call }.to change(Decidim::Verifications::Conflict, :count).by(1)
        end
      end

      context "when there is other authorization for a deleted user" do
        let!(:other_user) { create(:user, :deleted, organization: user.organization) }

        it "broadcasts :transferred" do
          expect { subject.call }.to broadcast(:transferred, an_instance_of(Decidim::AuthorizationTransfer))
        end

        it "transfers the original authorization to the user being authorized" do
          expect { subject.call }.not_to change(Decidim::Authorization, :count)

          duplicate_authorization.reload
          expect(duplicate_authorization.user).to eq(user)
        end

        context "and the authorization transfers are disabled" do
          before { Decidim::AuthorizationTransfer.disable! }

          after { Decidim::AuthorizationTransfer.enable! }

          it "broadcasts invalid" do
            expect { subject.call }.to broadcast(:invalid)
          end

          it "does not transfer the authorization" do
            expect { subject.call }.not_to change(Decidim::Authorization, :count)

            duplicate_authorization.reload
            expect(duplicate_authorization.user).to eq(other_user)
          end

          it "saves conflicts" do
            expect { subject.call }.to change(Decidim::Verifications::Conflict, :count).by(1)
          end
        end
      end
    end

    describe "managed user" do
      context "when document_id was used by a managed user" do
        let!(:other_user) { create(:user, managed: true, organization: user.organization) }

        before do
          create(:authorization,
                 user: other_user,
                 unique_id: document_number,
                 name: handler.handler_name)
        end

        it "saves conflicts" do
          expect { subject.call }.to change(Decidim::Verifications::Conflict, :count).by(1)
        end

        it "increases conflicts times" do
          subject.call

          conflict = Decidim::Verifications::Conflict.last

          expect(conflict.times).to eq(1)

          subject.call

          expect(conflict.reload.times).to eq(2)
        end

        it "sends notification to admins" do
          allow(Decidim::EventsManager).to receive(:publish).and_call_original
          subject.call

          conflict = Decidim::Verifications::Conflict.last

          expect(Decidim::EventsManager).to have_received(:publish).with(
            event: "decidim.events.verifications.managed_user_error_event",
            event_class: Decidim::Verifications::ManagedUserErrorEvent,
            resource: conflict,
            affected_users: Decidim::User.where(admin: true, organization:)
          )
        end
      end
    end
  end
end

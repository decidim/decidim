# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe DestroyAccount, :versioning => true do
    let(:command) { described_class.new(form) }
    let(:user) { create(:user, :confirmed) }
    let(:valid) { true }
    let(:data) do
      {
        delete_reason: "I want to delete my account"
      }
    end

    let(:form) do
      form = double(
        delete_reason: data[:delete_reason],
        valid?: valid,
        current_user: user
      )

      form
    end

    context "when invalid" do
      let(:valid) { false }

      it "broadcasts invalid" do
        expect { command.call }.to broadcast(:invalid)
      end
    end

    it_behaves_like "fires an ActiveSupport::Notification event", "decidim.destroy_account:before"
    it_behaves_like "fires an ActiveSupport::Notification event", "decidim.destroy_account:after"

    context "when valid" do
      let(:valid) { true }

      it "broadcasts ok" do
        expect { command.call }.to broadcast(:ok)
      end

      it "changes the auth salt to invalidate all other sessions" do
        old_salt = user.authenticatable_salt
        command.call
        expect(user.reload.authenticatable_salt).not_to eq(old_salt)
      end

      it "sends the email" do
        original_name = user.name
        command.call
        perform_enqueued_jobs
        email = last_email
        expect(email.subject).to eq("Your account has been deleted")
        expect(last_email_body).to include("Dear #{original_name}")
        expect(last_email_body).to include("Your account has been deactivated and is no longer accessible.")
      end

      it "stores the deleted_at and delete_reason to the user" do
        command.call
        expect(user.reload.delete_reason).to eq(data[:delete_reason])
        expect(user.reload.deleted_at).not_to be_nil
      end

      it "set name, nickname, personal_url, about and email to blank string" do
        command.call
        user.reload
        expect(user.name).to eq("")
        expect(user.nickname).to eq("")
        expect(user.email).to eq("")
        expect(user.personal_url).to eq("")
        expect(user.about).to eq("")
        expect(user.notifications_sending_frequency).to eq("none")
      end

      context "when user is admin" do
        let(:user) { create(:user, :confirmed, :admin) }

        it "removes admin role" do
          command.call
          expect(user.reload.admin).to be_falsey
        end
      end

      it "destroys the current user avatar" do
        command.call
        expect(user.reload.avatar).not_to be_present
      end

      context "when removing associated records" do
        it "deletes user's access tokens" do
          create(:oauth_access_token, resource_owner_id: user.id)

          expect { command.call }.to change(::Doorkeeper::AccessToken, :count).by(-1)
        end

        it "deletes user's access grants" do
          create(:oauth_access_grant, organization: user.organization, resource_owner_id: user.id)

          expect { command.call }.to change(::Doorkeeper::AccessGrant, :count).by(-1)
        end

        it "deletes user's notifications" do
          create(:notification, user:)

          expect { command.call }.to change(Decidim::Notification, :count).by(-1)
        end

        it "deletes user's reminders" do
          create(:reminder, user:)

          expect { command.call }.to change(Decidim::Reminder, :count).by(-1)
        end

        it "deletes user's private exports" do
          create(:private_export, attached_to: user)

          expect { command.call }.to change(Decidim::PrivateExport, :count).by(-1)
        end

        it "deletes user's identities" do
          create(:identity, user:)

          expect { command.call }.to change(Decidim::Identity, :count).by(-1)
        end

        it "deletes user's versions" do
          expect(user.reload.versions.count).to eq(1)
          command.call
          expect(user.reload.versions.count).to eq(0)
        end

        it "deletes the follows" do
          other_user = create(:user)
          create(:follow, followable: user, user: other_user)
          create(:follow, followable: other_user, user:)

          expect { command.call }.to change(Follow, :count).by(-2)
        end

        it "resynchronizes the followers badge score of the followed users" do
          followed_user = create(:user, organization: user.organization)
          create(:follow, user:, followable: followed_user)
          Decidim::Gamification.set_score(followed_user, :followers, 1)
          score = Decidim::Gamification::BadgeScore.find_by!(user: followed_user, badge_name: "followers")

          expect { command.call }.to change { score.reload.value }.from(1).to(0)
        end

        it "preserves the authorizations" do
          create(:authorization, :granted, user:, unique_id: "12345678X")
          create(:authorization, :granted, user:, unique_id: "A12345678")

          expect { command.call }.not_to change(Decidim::Authorization, :count)
        end

        it "deletes member" do
          create(:member, user:)

          expect { command.call }.to change(Decidim::ParticipatorySpace::Member, :count).by(-1)
        end

        it "deletes user likes" do
          component = create(:dummy_component, organization: user.organization)
          resource = create(:dummy_resource, component:)
          create(:like, author: user, resource:)

          expect(resource.likes.count).to eq(1)
          expect { command.call }.to change(Like, :count).by(-1)
          expect(resource.likes.count).to eq(0)
        end

        it "deletes user's badges" do
          Decidim::Gamification::BadgeScore.find_or_create_by(user:, badge_name: :followers)

          expect { command.call }.to change(Decidim::Gamification::BadgeScore, :count).by(-1)
        end

        it "deletes user's reports status" do
          form_params = {
            reason: "spam",
            details: "some details about the report"
          }
          form = ReportForm.from_params(form_params).with_context(current_user: user)
          Decidim::CreateUserReport.call(form, user)

          expect { command.call }.to change(Decidim::UserModeration, :count).by(-1)
        end
      end
    end
  end
end

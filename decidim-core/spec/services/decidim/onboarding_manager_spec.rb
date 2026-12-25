# frozen_string_literal: true

require "spec_helper"

describe Decidim::OnboardingManager do
  subject { described_class.new(user) }

  let(:organization) { create(:organization) }
  let(:user) { create(:user, :ephemeral, organization:, **user_attributes) }
  let(:user_attributes) { {} }
  let(:expire_after) { Decidim.config.expire_session_after }

  describe "#session_duration" do
    before { freeze_time }

    context "when the user has signed in" do
      let(:user_attributes) do
        {
          current_sign_in_at: 5.minutes.ago,
          last_sign_in_at: expire_after.ago - 1.hour
        }
      end

      it "measures the duration from current_sign_in_at" do
        expect(subject.session_duration).to eq(5.minutes.to_i)
      end
    end

    context "when the user has never signed in" do
      let(:user_attributes) do
        {
          created_at: 10.minutes.ago,
          current_sign_in_at: nil,
          last_sign_in_at: nil
        }
      end

      it "falls back to created_at" do
        expect(subject.session_duration).to eq(10.minutes.to_i)
      end
    end
  end

  describe "#expired?" do
    before { freeze_time }

    context "when the user is not ephemeral" do
      let(:user) { create(:user, :confirmed, organization:, current_sign_in_at: expire_after.ago - 1.hour) }

      it { is_expected.not_to be_expired }
    end

    context "when the ephemeral user's current session is within the expiration limit" do
      let(:user_attributes) do
        {
          current_sign_in_at: 5.minutes.ago,
          last_sign_in_at: expire_after.ago - 1.hour
        }
      end

      it { is_expected.not_to be_expired }
    end

    context "when the ephemeral user's current session has exceeded the expiration limit" do
      let(:user_attributes) do
        {
          current_sign_in_at: expire_after.ago - 1.minute,
          last_sign_in_at: expire_after.ago - 1.minute
        }
      end

      it { is_expected.to be_expired }
    end

    context "when the ephemeral user has never signed in" do
      context "and was created within the expiration limit" do
        let(:user_attributes) do
          {
            created_at: 5.minutes.ago,
            current_sign_in_at: nil,
            last_sign_in_at: nil
          }
        end

        it { is_expected.not_to be_expired }
      end

      context "and was created before the expiration limit" do
        let(:user_attributes) do
          {
            created_at: expire_after.ago - 1.minute,
            current_sign_in_at: nil,
            last_sign_in_at: nil
          }
        end

        it { is_expected.to be_expired }
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim::Verifications::Admin
  describe RevocationsForm do
    subject { described_class.from_params(params).with_context(current_organization: organization) }

    let(:organization) { create(:organization, available_authorizations: ["some_method"]) }
    let(:name) { "some_method" }
    let(:impersonated_only) { false }
    let(:before_date) { nil }
    let(:params) { { name:, impersonated_only:, before_date: } }

    it { is_expected.to be_valid }

    context "when name is blank" do
      let(:name) { "" }

      it { is_expected.to be_invalid }
    end

    context "when name is not an available authorization for the organization" do
      let(:name) { "unavailable_method" }

      it { is_expected.to be_invalid }
    end

    context "when protected fields are passed in the params" do
      subject { described_class.from_params(params.merge(protected_params)).with_context(current_organization: organization) }

      let(:other_organization) { create(:organization, available_authorizations: ["other_method"]) }
      let(:protected_params) do
        {
          organization: other_organization,
          organization_id: other_organization.id,
          user_id: create(:user, organization: other_organization).id,
          role: "admin",
          admin: true,
          state: "granted"
        }
      end

      it "does not assign them" do
        expect(subject.to_h.keys).to contain_exactly(:name, :impersonated_only, :before_date)
        expect(subject.organization).to eq(organization)
      end

      context "when the method is only available in the other organization" do
        let(:name) { "other_method" }

        it { is_expected.to be_invalid }
      end
    end

    context "when impersonated_only is true" do
      let(:impersonated_only) { true }

      it { is_expected.to be_valid }
    end

    context "when before_date is present" do
      let(:before_date) { Time.zone.today.prev_week }

      it { is_expected.to be_valid }
    end

    context "when before_date cannot be parsed" do
      let(:before_date) { "99/99/9999" }

      it { is_expected.to be_invalid }
    end

    context "when before_date is not a date-like value" do
      let(:before_date) { ["15/03/2022"] }

      it { is_expected.to be_invalid }
    end

    context "when impersonated_only is not given" do
      subject { described_class.from_params(name:).with_context(current_organization: organization) }

      it { is_expected.to be_invalid }
    end

    context "when impersonated_only is an empty string" do
      let(:impersonated_only) { "" }

      it { is_expected.to be_invalid }
    end
  end
end

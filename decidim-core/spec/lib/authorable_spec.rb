# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Authorable, type: :model do
    subject { create(:coauthorship, coauthorable:, author:) }

    let(:coauthorable) { create(:dummy_resource) }
    let(:component) { coauthorable.component }
    let(:organization) { component.participatory_space.organization }

    describe "#author" do
      context "when the author is a user with a published profile" do
        let(:author) { create(:user, :confirmed, organization:) }

        it "returns the user" do
          expect(subject.author).to eq(author)
        end
      end

      context "when the author is a user with a non-published profile" do
        let(:author) { create(:user, organization:) }

        it "returns a dummy user" do
          expect(subject.author).to be_a(Decidim::User)
          expect(subject.author.id).to eq(0)
          expect(subject.author.decidim_organization_id).to eq(author.decidim_organization_id)
        end
      end

      context "when the author is an organization" do
        let(:author) { organization }

        it "returns the organization" do
          expect(subject.author).to eq(organization)
        end
      end
    end
  end
end

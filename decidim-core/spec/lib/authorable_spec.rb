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

      context "when the author is a resource in a private participatory space" do
        let(:organization) { create(:organization) }
        let(:participatory_space) { create(:participatory_process, :restricted, organization:) }
        let(:component) { create(:component, manifest_name: :dummy, participatory_space:) }
        let(:coauthorable) { create(:dummy_resource, :published, component:, organization:) }
        let(:author) { create(:dummy_resource, :published, component:, organization:) }

        it "returns the resource, as only the users able to access the space see the record" do
          expect(subject.author).to eq(author)
        end
      end

      context "when the author is a resource that is confidential by itself" do
        let(:author) { create(:dummy_resource, component:) }

        it "returns a dummy user" do
          expect(subject.author).to be_a(Decidim::User)
          expect(subject.author.id).to eq(0)
          expect(subject.author.decidim_organization_id).to eq(organization.id)
        end
      end

      context "when the author is a resource in an unpublished component" do
        let(:organization) { create(:organization) }
        let(:participatory_space) { create(:participatory_process, organization:) }
        let(:component) { create(:component, manifest_name: :dummy, participatory_space:, published_at: nil) }
        let(:coauthorable) { create(:dummy_resource, :published, component:, organization:) }
        let(:author) { create(:dummy_resource, :published, component:, organization:) }

        it "returns a dummy user, as the hierarchy of the resource is not published" do
          expect(subject.author).to be_a(Decidim::User)
          expect(subject.author.id).to eq(0)
        end
      end
    end
  end
end

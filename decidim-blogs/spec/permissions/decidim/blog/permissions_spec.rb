# frozen_string_literal: true

require "spec_helper"

describe Decidim::Blog::Permissions do
  subject { described_class.new(user, permission_action, context).permissions.allowed? }

  let(:user) { create(:user, organization: blog_component.organization) }
  let(:context) do
    {
      current_component: blog_component
    }
  end
  let(:blog_component) { create(:post_component) }
  let(:permission_action) { Decidim::PermissionAction.new(**action) }

  context "when scope is public" do
    let(:action) do
      { scope: :public, action: :foo, subject: :blogpost }
    end

    it { is_expected.to be true }
  end

  context "when scope is admin" do
    let(:action) do
      { scope: :admin, action: :foo, subject: :blogpost }
    end

    it { is_expected.to be true }
  end

  context "when scope is a random one" do
    let(:action) do
      { scope: :foo, action: :foo, subject: :blogpost }
    end

    it_behaves_like "permission is not set"
  end

  context "when subject is a random one" do
    let(:action) do
      { scope: :admin, action: :foo, subject: :foo }
    end

    it_behaves_like "permission is not set"
  end

  describe "#space_admins" do
    let(:participatory_space) { blog_component.participatory_space }
    let(:action) { { scope: :admin, action: :update, subject: :blogpost } }

    def count_queries
      queries = []
      callback = lambda do |_name, _start, _finish, _id, payload|
        queries << payload[:sql] unless payload[:name] == "SCHEMA"
      end

      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

      queries
    end

    # Only the users loaded for the user roles, so the organization admins query
    # does not interfere with the count.
    def user_queries(queries)
      queries.grep(/FROM "decidim_users" WHERE .*"decidim_users"\."id"/)
    end

    def create_admin_roles(count)
      count.times.collect do
        create(
          :participatory_process_user_role,
          participatory_process: participatory_space,
          role: "admin",
          user: create(:user, organization: participatory_space.organization)
        )
      end
    end

    def space_admin_queries
      permission = described_class.new(user, permission_action, context)

      count_queries { permission.space_admins }
    end

    it "eager loads the users instead of querying them per user role" do
      create_admin_roles(1)
      few = space_admin_queries

      create_admin_roles(3)
      many = space_admin_queries

      expect(user_queries(many).size).to eq(user_queries(few).size)
    end
  end
end

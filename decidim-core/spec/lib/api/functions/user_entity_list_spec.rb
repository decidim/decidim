# frozen_string_literal: true

require "spec_helper"

module Decidim::Core
  describe UserEntityList do
    subject { described_class.new.call(nil, arguments, context) }

    let(:organization) { create(:organization) }
    let(:context) { { current_organization: organization, current_user: nil } }
    let(:arguments) { { filter: {}, order: {} } }
    let!(:users) { create_list(:user, 3, :confirmed, organization:) }
    let!(:foreign_user) { create(:user, :confirmed, organization: create(:organization)) }

    it "returns the visible user entities of the current organization" do
      expect(subject).to match_array(users)
      expect(subject).not_to include(foreign_user)
    end

    it "eager loads the avatar associations used to build the avatar url" do
      users = subject
      attachments = users.filter_map(&:avatar_attachment)
      blobs = attachments.filter_map(&:blob)

      expect(users).to all(satisfy { |user| user.association(:organization).loaded? })
      expect(users).to all(satisfy { |user| user.association(:avatar_attachment).loaded? })
      expect(attachments).to all(satisfy { |attachment| attachment.association(:blob).loaded? })
      expect(blobs).to all(satisfy { |blob| blob.association(:attachments).loaded? })
    end
  end
end

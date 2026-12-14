# frozen_string_literal: true

require "spec_helper"

module Decidim::Core
  describe UserEntityList do
    subject { described_class.new.call(nil, arguments, context, lookahead:) }

    let(:organization) { create(:organization) }
    let(:context) { { current_organization: organization, current_user: nil } }
    let(:arguments) { { filter: {}, order: {} } }
    let(:lookahead) { instance_double(GraphQL::Execution::Lookahead) }
    let!(:users) { create_list(:user, 3, :confirmed, organization:) }
    let!(:foreign_user) { create(:user, :confirmed, organization: create(:organization)) }

    before do
      allow(lookahead).to receive(:selects?).and_return(false)
      # Avatar selection depends on the asset host being blank, so stub it instead of relying on the
      # ambient app configuration
      allow(Rails.configuration.action_controller).to receive(:asset_host).and_return(nil)
    end

    it "returns the visible user entities of the current organization" do
      expect(subject).to match_array(users)
      expect(subject).not_to include(foreign_user)
    end

    it "does not eager load associations which the selection does not use" do
      expect(subject.to_a).to all(satisfy { |user| !user.association(:avatar_attachment).loaded? })
    end

    # Bullet reports the eager loaded associations that no field reads, so the examples read them the
    # same way the fields do.
    context "when the selection requests the avatar url" do
      before { allow(lookahead).to receive(:selects?).with(:avatar_url).and_return(true) }

      it "eager loads the avatar chain used to build the url" do
        users = subject.to_a
        expect(users).to all(satisfy { |user| user.association(:avatar_attachment).loaded? })

        attachments = users.map(&:avatar_attachment)
        expect(attachments).to all(satisfy { |attachment| attachment.association(:blob).loaded? })

        blobs = attachments.map(&:blob)
        expect(blobs).to all(satisfy { |blob| blob.association(:attachments).loaded? })

        blob_attachments = blobs.flat_map(&:attachments)
        expect(blob_attachments).to all(satisfy { |attachment| attachment.association(:record).loaded? })
        expect(blob_attachments.map(&:record)).to match_array(users)

        # The organization provides the host for the asset url
        expect(users).to all(satisfy { |user| user.association(:organization).loaded? })
        expect(users.map(&:organization)).to eq([organization] * users.size)
      end

      context "when the users do not have an avatar" do
        let!(:users) { create_list(:user, 3, :confirmed, organization:, avatar: nil) }

        it "eager loads the organization used for the default avatar url" do
          users = subject.to_a
          expect(users).to all(satisfy { |user| user.association(:organization).loaded? })

          # Reading it uses the preloaded organization instead of querying it for each user
          expect(users.map(&:organization)).to eq([organization] * users.size)
          expect(users.map(&:avatar_attachment)).to all(be_blank)
        end

        context "when an asset host is configured" do
          before { allow(Rails.configuration.action_controller).to receive(:asset_host).and_return("https://cdn.example.com") }

          it "does not eager load the organization the avatar url does not read" do
            users = subject.to_a

            # The url is built from the configured asset host, so no field reads the organization and
            # eager loading it would be reported as an unused eager loading
            expect(users).to all(satisfy { |user| !user.association(:organization).loaded? })

            # The avatar chain is still loaded and read the way the field uses it
            expect(users).to all(satisfy { |user| user.association(:avatar_attachment).loaded? })
            expect(users.map(&:avatar_attachment)).to all(be_blank)
          end
        end
      end
    end

    context "when the selection requests the profile path" do
      before { allow(lookahead).to receive(:selects?).with(:profile_path).and_return(true) }

      it "eager loads the organization used to build the profile path host" do
        users = subject.to_a
        expect(users).to all(satisfy { |user| user.association(:organization).loaded? })

        expect(users.map(&:organization)).to eq([organization] * users.size)
      end
    end

    context "when the selection requests the badges" do
      before { allow(lookahead).to receive(:selects?).with(:badges).and_return(true) }

      it "eager loads the organization used to check whether badges are enabled" do
        users = subject.to_a
        expect(users).to all(satisfy { |user| user.association(:organization).loaded? })

        expect(users.map(&:organization)).to eq([organization] * users.size)
      end
    end

    context "when the selection requests the organization name" do
      before { allow(lookahead).to receive(:selects?).with(:organization_name).and_return(true) }

      it "eager loads the organization" do
        users = subject.to_a
        expect(users).to all(satisfy { |user| user.association(:organization).loaded? })

        expect(users.map(&:organization)).to eq([organization] * users.size)
      end
    end
  end
end

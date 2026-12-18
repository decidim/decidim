# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe PrivateDownload do
    let(:organization) { create(:organization) }
    let(:user) { create(:user, :confirmed, organization:) }
    let(:export) { create(:private_export, attached_to: user, organization:) }
    let(:download) { described_class.for(export, attachment_name: :file) }

    describe ".token_ttl" do
      it "uses the default when the environment does not override it" do
        expect(described_class.token_ttl).to eq(described_class::DEFAULT_TOKEN_TTL)
      end

      it "reads the override, in seconds" do
        allow(ENV).to receive(:fetch).with("DECIDIM_PRIVATE_DOWNLOAD_TOKEN_TTL", described_class::DEFAULT_TOKEN_TTL).and_return("120")

        expect(described_class.token_ttl).to eq(120.seconds)
      end

      it "keeps the default when the override is not a positive number of seconds" do
        allow(ENV).to receive(:fetch).with("DECIDIM_PRIVATE_DOWNLOAD_TOKEN_TTL", described_class::DEFAULT_TOKEN_TTL).and_return("0")

        expect(described_class.token_ttl).to eq(described_class::DEFAULT_TOKEN_TTL)
      end
    end

    describe "#token" do
      it "writes the expiry in the token, so the capability stops being valid" do
        envelope = JSON.parse(Base64.decode64(download.token.split("--").first))
        expiry = Time.iso8601(envelope.fetch("_rails").fetch("exp"))

        expect(expiry).to be_within(5.seconds).of(described_class.token_ttl.from_now)
      end
    end

    describe ".from_token" do
      it "reads the record and the attachment name back" do
        token = download.token
        from_token = described_class.from_token(token)

        expect(from_token.attached?).to be(true)
        expect(from_token.attachment.blob.id).to eq(export.file.blob.id)
      end

      it "refuses an expired token" do
        allow(described_class).to receive(:token_ttl).and_return(-1.second)
        token = download.token

        expect { described_class.from_token(token) }.to raise_error(described_class::InvalidTokenError)
      end
    end

    describe "#authorized_for?" do
      it "is still checked for the record, the token is not an identity" do
        expect(download.authorized_for?(user)).to be(true)
        expect(download.authorized_for?(create(:user, :confirmed, organization:))).to be(false)
      end
    end
  end
end

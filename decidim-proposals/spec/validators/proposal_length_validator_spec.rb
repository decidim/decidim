# frozen_string_literal: true

require "spec_helper"

describe ProposalLengthValidator do
  subject { validatable.new(body:) }

  let(:validatable) do
    Class.new do
      def self.model_name
        ActiveModel::Name.new(self, nil, "Validatable")
      end

      include Decidim::AttributeObject::Model
      include ActiveModel::Validations

      attribute :body

      validates :body, proposal_length: {
        minimum: 15,
        maximum: ->(_record) { 100 }
      }
    end
  end

  context "when the text is too short" do
    let(:body) { "Lorem ipsum d" }

    it { is_expected.to be_invalid }
  end

  context "when the text is too long" do
    let(:body) { "a" * 101 }

    it { is_expected.to be_invalid }
  end

  context "when the text contains a Global ID reference" do
    let(:body) { "#{"a" * 80} gid://decidim/Decidim::User/123" }

    it { is_expected.to be_valid }
  end

  context "when the text contains a blob Global ID reference with a variation" do
    let(:body) { "#{"a" * 80} gid://decidim/ActiveStorage::Blob/123/abc+def=" }

    it { is_expected.to be_valid }
  end

  context "when the text contains a blob Global ID reference without a variation" do
    let(:body) { "#{"a" * 80} gid://decidim/ActiveStorage::Blob/123" }

    it { is_expected.to be_valid }
  end

  context "when the text contains a proposal Global ID reference" do
    let(:body) { "#{"a" * 80} gid://decidim/Decidim::Proposals::Proposal/123" }

    it { is_expected.to be_valid }
  end

  context "when the text contains a meeting Global ID reference" do
    let(:body) { "#{"a" * 80} gid://decidim/Decidim::Meetings::Meeting/123" }

    it { is_expected.to be_valid }
  end

  context "when the text contains a Global ID reference for an unsupported class" do
    let(:body) { "#{"a" * 80} gid://decidim/Decidim::Unknown/123" }

    it { is_expected.to be_invalid }
  end

  context "when only an unsupported Global ID literal meets the minimum length" do
    let(:body) { "Hello gid://decidim/Decidim::Unknown/123" }

    it { is_expected.to be_valid }
  end

  context "when a Global ID reference is followed by a slash and visible text" do
    let(:body) { "gid://decidim/Decidim::User/123/#{"b" * 200}" }

    it { is_expected.to be_invalid }
  end

  context "when a Global ID reference is followed by a slash and short visible text" do
    let(:body) { "gid://decidim/Decidim::User/123/#{"b" * 10}" }

    it { is_expected.to be_invalid }
  end

  context "when a Global ID reference is followed by a slash and visible text within the length limits" do
    let(:body) { "gid://decidim/Decidim::User/123/#{"b" * 50}" }

    it { is_expected.to be_valid }
  end

  context "when the text without Global ID references is too long" do
    let(:body) { "#{"a" * 101} gid://decidim/Decidim::User/123" }

    it { is_expected.to be_invalid }
  end

  context "when the text is written in HTML" do
    let(:body) do
      data = File.read(Decidim::Dev.asset("avatar.jpg"))
      encoded = Base64.encode64(data)

      <<~HTML
        <p>Text before the image.</p>
        <p><img src="data:image/jpeg;base64,#{encoded.strip}"></p>
        <p>Some other text after the image.</p>
      HTML
    end

    it { is_expected.to be_valid }
  end
end

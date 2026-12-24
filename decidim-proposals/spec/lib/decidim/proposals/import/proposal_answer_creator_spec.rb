# frozen_string_literal: true

require "spec_helper"

describe Decidim::Proposals::Import::ProposalAnswerCreator do
  subject { described_class.new(data, context) }

  let(:proposal) { create(:proposal, status, component:) }
  let!(:moment) { Time.current }
  let(:data) do
    {
      id: proposal.id,
      status:,
      "answer/en": Faker::Lorem.paragraph
    }
  end
  let(:organization) { create(:organization, available_locales: [:en]) }
  let(:user) { create(:user, organization:) }
  let(:context) do
    {
      current_organization: organization,
      current_user: user,
      current_component: component,
      current_participatory_space: participatory_process
    }
  end
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:component) { create(:component, manifest_name: :proposals, participatory_space: participatory_process) }
  let(:status) { %w(evaluating accepted rejected).sample }

  describe "#resource_klass" do
    it "returns the correct class" do
      expect(described_class.resource_klass).to be(Decidim::Proposals::Proposal)
    end
  end

  describe ".batch_notifier_klass" do
    it "returns the batch notifier class" do
      expect(described_class.batch_notifier_klass).to eq(Decidim::Proposals::Import::BatchNotifier)
    end
  end

  describe "#resource_attributes" do
    it "returns the attributes hash" do
      expect(subject.resource_attributes).to eq(
        id: data[:id],
        "answer/en": data[:"answer/en"],
        status: data[:status]
      )
    end
  end

  describe "#produce" do
    it "adds answer to proposal" do
      record = subject.produce

      expect(record).to be_a(Decidim::Proposals::Proposal)
      expect(record.id).to eq(data[:id])
      expect(record.answer["en"]).to eq(data[:"answer/en"])
      expect(record.status).to eq(data[:status])
      expect(record.answered_at).to be >= (moment)
    end

    context "with the legacy state key" do
      let(:data) do
        {
          id: proposal.id,
          state: status,
          "answer/en": Faker::Lorem.paragraph
        }
      end

      it "adds answer to proposal" do
        record = subject.produce

        expect(record.status).to eq(status)
      end
    end

    context "with an emendation" do
      let!(:amendable) { create(:proposal, component:) }
      let!(:amendment) { create(:amendment, amendable:, emendation: proposal, state: "evaluating") }

      it "does not produce a record" do
        record = subject.produce

        expect(record).to be_nil
      end
    end

    context "when import data comes from flattened JSON" do
      it "finds the proposal when ID is an array" do
        data[:id] = [proposal.id]

        record = subject.produce

        expect(record).to be_a(Decidim::Proposals::Proposal)
        expect(record.id).to eq(proposal.id)
      end

      it "finds the proposal when ID is a string" do
        data[:id] = proposal.id.to_s

        record = subject.produce

        expect(record).to be_a(Decidim::Proposals::Proposal)
        expect(record.id).to eq(proposal.id)
      end
    end
  end

  describe "#finish!" do
    it "saves the proposal" do
      record = subject.produce
      subject.finish!
      expect(record.new_record?).to be(false)
    end

    it "creates an admin log record" do
      record = subject.produce
      subject.finish!

      log = Decidim::ActionLog.last
      expect(log.resource).to eq(record)
      expect(log.action).to eq("answer")
    end

    context "when proposal status changes" do
      let!(:proposal) { create(:proposal, :evaluating, component:) }
      let(:status) { "accepted" }

      it "returns broadcast :ok" do
        expect(subject.finish!).to eq({ ok: [] })
      end

      context "and notifies followers" do
        before do
          allow(Decidim::Proposals::Admin::NotifyProposalAnswer).to receive(:call).with(proposal, proposal.state)
        end

        it "notifies followers" do
          subject.finish!
          expect(Decidim::Proposals::Admin::NotifyProposalAnswer).to have_received(:call)
        end
      end

      context "when the proposal had no previous published state" do
        let!(:proposal) { create(:proposal, component:) }
        let(:state) { "accepted" }

        it "passes the actual previous state to the notification command" do
          allow(Decidim::Proposals::Admin::NotifyProposalAnswer).to receive(:call)

          subject.finish!

          expect(Decidim::Proposals::Admin::NotifyProposalAnswer).to have_received(:call).with(proposal, nil)
        end
      end
    end

    context "when proposal does not exists" do
      let(:data) do
        {
          id: 99_999_999,
          status:,
          "answer/en": Faker::Lorem.paragraph
        }
      end

      it "broadcasts invalid message" do
        expect(subject.finish!).to eq({ invalid: [] })
      end
    end
  end

  describe "#finish_without_notify!" do
    it "saves answer and notifies proposal answer side effects" do
      record = subject.produce
      allow(Decidim::Proposals::Admin::NotifyProposalAnswer).to receive(:call)

      subject.finish_without_notify!

      expect(proposal.reload.answer["en"]).to eq(data[:"answer/en"])
      expect(Decidim::Proposals::Admin::NotifyProposalAnswer).to have_received(:call).with(record, proposal.state, notify_followers: false)
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

describe Decidim::Proposals::ProposalMentionedEvent do
  include_context "when a simple event"

  let(:event_name) { "decidim.events.proposals.proposal_mentioned" }
  let(:organization) { create(:organization) }
  let(:author) { create(:user, organization:) }

  let(:source_proposal) { create(:proposal, component: create(:proposal_component, organization:), title: "Proposal A") }
  let(:mentioned_proposal) { create(:proposal, component: create(:proposal_component, organization:), title: "It is proposal B") }
  let(:resource) { source_proposal }
  let(:extra) do
    {
      mentioned_proposal_id: mentioned_proposal.id
    }
  end

  it_behaves_like "a simple event"

  describe "types" do
    subject { described_class }

    it "supports notifications" do
      expect(subject.types).to include :notification
    end

    it "supports emails" do
      expect(subject.types).to include :email
    end
  end

  describe "email_subject" do
    it "is generated correctly" do
      expect(subject.email_subject).to eq("Your proposal \"#{decidim_sanitize_translated(mentioned_proposal.title)}\" has been mentioned")
    end

    context "when the mentioned proposal title contains special characters" do
      let(:mentioned_proposal) { create(:proposal, component: create(:proposal_component, organization:), title: "Parks & gardens") }

      it "does not HTML-escape the title" do
        expect(subject.email_subject).to eq('Your proposal "Parks & gardens" has been mentioned')
      end
    end
  end

  context "with content" do
    let(:content) do
      "Your proposal \"#{decidim_escape_translated(mentioned_proposal.title)}\" has been mentioned " \
        "<a href=\"#{resource_url}\">in this space</a> in the comments."
    end

    describe "email_intro" do
      let(:resource_url) { resource_locator(source_proposal).url }

      it "is generated correctly" do
        expect(subject.email_intro).to eq(content)
      end
    end

    describe "notification_title" do
      let(:resource_url) { resource_locator(source_proposal).path }

      it "is generated correctly" do
        expect(subject.notification_title).to include(content)
      end
    end
  end

  context "when the mentioned proposal title contains HTML" do
    let(:payload) { %(Check this proposal"><img src=x onerror=alert("XSS")>) }
    let(:mentioned_proposal) { create(:proposal, component: create(:proposal_component, organization:), title: { en: payload }) }

    it "escapes the title in notifications and emails" do
      expect(subject.notification_title).to include("&lt;img")
      expect(subject.notification_title).not_to include("<img")
      expect(subject.email_intro).to include("&lt;img")
      expect(subject.email_intro).not_to include("<img")
    end

    it "keeps the email subject as plain text" do
      expect(subject.email_subject).to include("<img")
      expect(subject.email_subject).not_to be_html_safe
    end
  end
end

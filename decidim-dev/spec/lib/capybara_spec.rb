# frozen_string_literal: true

require "spec_helper"

describe Capybara do
  before do
    described_class.clear_utilized_app_hosts
  end

  describe ".app_host" do
    it "stores app hosts correctly" do
      described_class.app_host = "http://1.lvh.me"
      described_class.app_host = "https://2.lvh.me"
      described_class.app_host = "http://3.lvh.me:5000"
      described_class.app_host = "http://4.lvh.me:80"
      described_class.app_host = "https://5.lvh.me:443"
      described_class.app_host = "http://6.lvh.me:80/"

      expect(described_class.utilized_app_hosts).to eq(
        %w(
          http://1.lvh.me
          https://2.lvh.me
          http://3.lvh.me:5000
          http://4.lvh.me:80
          https://5.lvh.me:443
          http://6.lvh.me:80
        )
      )
      expect(described_class.app_host).to eq("http://6.lvh.me:80/")
    end
  end

  describe ".clear_utilized_app_hosts" do
    it "clears the app hosts" do
      described_class.app_host = "http://1.lvh.me"
      described_class.app_host = "https://2.lvh.me"
      described_class.clear_utilized_app_hosts
      expect(described_class.utilized_app_hosts).to be_empty
    end
  end

  describe ".reset_sessions!" do
    let(:session_pool) { { a: session1, b: session2 } }
    let(:session1) { double }
    let(:session2) { double }

    it "calls session.reset! for all sessions in the pool" do
      allow(described_class).to receive(:session_pool).and_return(session_pool)
      expect(session1).to receive(:reset!)
      expect(session2).to receive(:reset!)
      described_class.reset_sessions!
    end

    it "clears the utilized app hosts" do
      described_class.app_host = "http://1.lvh.me"
      described_class.app_host = "https://2.lvh.me"
      described_class.app_host = nil
      described_class.reset_sessions!
      expect(described_class.utilized_app_hosts).to be_empty
    end

    it "stores the currently used app host after reset" do
      described_class.app_host = "http://1.lvh.me"
      described_class.app_host = "https://2.lvh.me"
      described_class.app_host = "http://3.lvh.me:80"
      described_class.reset_sessions!
      expect(described_class.utilized_app_hosts).to eq(%w(http://3.lvh.me:80))
    end

    context "with two resets" do
      it "stores the host correctly" do
        described_class.app_host = "http://1.lvh.me"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me))
        expect(described_class.app_host).to eq("http://1.lvh.me")
      end

      it "stores the host correctly with a port" do
        described_class.app_host = "http://1.lvh.me:5000"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me:5000))
        expect(described_class.app_host).to eq("http://1.lvh.me:5000")
      end

      it "stores the host correctly with a default port" do
        described_class.app_host = "http://1.lvh.me:80"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me:80))
        expect(described_class.app_host).to eq("http://1.lvh.me:80")
        described_class.app_host = "https://1.lvh.me:443"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(https://1.lvh.me:443))
        expect(described_class.app_host).to eq("https://1.lvh.me:443")
      end

      it "stores the host correctly with an ending slash" do
        described_class.app_host = "http://1.lvh.me/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me))
        expect(described_class.app_host).to eq("http://1.lvh.me/")
      end

      it "stores the host correctly with an ending slash and port" do
        described_class.app_host = "http://1.lvh.me:5000/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me:5000))
        expect(described_class.app_host).to eq("http://1.lvh.me:5000/")
      end

      it "stores the host correctly with an ending slash and default port" do
        described_class.app_host = "http://1.lvh.me:80/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(http://1.lvh.me:80))
        expect(described_class.app_host).to eq("http://1.lvh.me:80/")
        described_class.app_host = "https://1.lvh.me:443/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to eq(%w(https://1.lvh.me:443))
        expect(described_class.app_host).to eq("https://1.lvh.me:443/")
      end
    end
  end
end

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

      expect(described_class.utilized_app_hosts).to match_array(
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
      expect(described_class.utilized_app_hosts).to match_array(%w(http://3.lvh.me:80))
    end

    it "calls the correct CDP commands" do
      protocol = ENV["TEST_SSL"] ? "https" : "http"
      described_class.app_host = "#{protocol}://0.lvh.me"

      described_class.using_driver(:headless_chrome) do
        described_class.using_session(:capybara_extensions) do |session|
          visit_root(session)

          driver = session.driver
          driver.browser

          Capybara.clear_utilized_app_hosts

          described_class.app_host = "http://1.lvh.me/"
          described_class.app_host = "http://2.lvh.me/"
          described_class.app_host = "http://3.lvh.me"
          described_class.app_host = "http://4.lvh.me:80"
          described_class.app_host = "http://5.lvh.me:80/"
          described_class.app_host = "https://6.lvh.me"
          described_class.app_host = "https://7.lvh.me:443"
          described_class.app_host = "https://8.lvh.me:443/"
          described_class.app_host = "http://9.lvh.me:123"
          described_class.app_host = "http://10.lvh.me:123/"

          calls = []
          parent_method = driver.method(:execute_cdp).super_method
          parent_method.owner.define_method(:execute_cdp) do |*args|
            calls << args
          end
          parent_method.owner.send(:private, :execute_cdp)

          begin
            described_class.reset_sessions!

            expect(calls).to eq(
              [
                ["Network.clearBrowserCookies"],
                ["Storage.clearDataForOrigin", { origin: "#{protocol}://127.0.0.1:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "#{protocol}://localhost:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://1.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://2.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://3.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://4.lvh.me", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://5.lvh.me", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "https://6.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "https://7.lvh.me", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "https://8.lvh.me", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://9.lvh.me:123", storageTypes: "local_storage" }],
                ["Storage.clearDataForOrigin", { origin: "http://10.lvh.me:123", storageTypes: "local_storage" }]
              ]
            )
          ensure
            # Reload the chromedriver to revert the method to original
            load "capybara/selenium/driver_specializations/chrome_driver.rb"
            Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcard)
          end
        end
      end
    end

    context "with two resets" do
      it "stores the host correctly" do
        described_class.app_host = "http://1.lvh.me"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me))
        expect(described_class.app_host).to eq("http://1.lvh.me")
      end

      it "stores the host correctly with a port" do
        described_class.app_host = "http://1.lvh.me:5000"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me:5000))
        expect(described_class.app_host).to eq("http://1.lvh.me:5000")
      end

      it "stores the host correctly with a default port" do
        described_class.app_host = "http://1.lvh.me:80"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me:80))
        expect(described_class.app_host).to eq("http://1.lvh.me:80")
        described_class.app_host = "https://1.lvh.me:443"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(https://1.lvh.me:443))
        expect(described_class.app_host).to eq("https://1.lvh.me:443")
      end

      it "stores the host correctly with an ending slash" do
        described_class.app_host = "http://1.lvh.me/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me))
        expect(described_class.app_host).to eq("http://1.lvh.me/")
      end

      it "stores the host correctly with an ending slash and port" do
        described_class.app_host = "http://1.lvh.me:5000/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me:5000))
        expect(described_class.app_host).to eq("http://1.lvh.me:5000/")
      end

      it "stores the host correctly with an ending slash and default port" do
        described_class.app_host = "http://1.lvh.me:80/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(http://1.lvh.me:80))
        expect(described_class.app_host).to eq("http://1.lvh.me:80/")
        described_class.app_host = "https://1.lvh.me:443/"
        described_class.reset_sessions!
        described_class.reset_sessions!
        expect(described_class.utilized_app_hosts).to match_array(%w(https://1.lvh.me:443))
        expect(described_class.app_host).to eq("https://1.lvh.me:443/")
      end

      it "calls the correct CDP commands" do
        protocol = ENV["TEST_SSL"] ? "https" : "http"
        described_class.app_host = "#{protocol}://0.lvh.me"

        described_class.using_driver(:headless_chrome) do
          described_class.using_session(:capybara_extensions) do |session|
            visit_root(session)

            driver = session.driver
            driver.browser

            Capybara.clear_utilized_app_hosts

            described_class.app_host = "http://1.lvh.me/"
            described_class.app_host = "http://2.lvh.me:80/"

            calls = []
            parent_method = driver.method(:execute_cdp).super_method
            parent_method.owner.define_method(:execute_cdp) do |*args|
              calls << args
            end
            parent_method.owner.send(:private, :execute_cdp)

            begin
              described_class.reset_sessions!

              expect(calls).to eq(
                [
                  ["Network.clearBrowserCookies"],
                  ["Storage.clearDataForOrigin", { origin: "#{protocol}://127.0.0.1:#{Capybara.server_port}", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "#{protocol}://localhost:#{Capybara.server_port}", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "http://1.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "http://2.lvh.me", storageTypes: "local_storage" }]
                ]
              )

              calls = []
              described_class.app_host = "#{protocol}://0.lvh.me"
              visit_root(session)

              described_class.reset_sessions!

              expect(calls).to eq(
                [
                  ["Network.clearBrowserCookies"],
                  ["Storage.clearDataForOrigin", { origin: "#{protocol}://127.0.0.1:#{Capybara.server_port}", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "#{protocol}://localhost:#{Capybara.server_port}", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "http://2.lvh.me", storageTypes: "local_storage" }],
                  ["Storage.clearDataForOrigin", { origin: "#{protocol}://0.lvh.me:#{Capybara.server_port}", storageTypes: "local_storage" }]
                ]
              )
            ensure
              # Reload the chromedriver to revert the method to original
              load "capybara/selenium/driver_specializations/chrome_driver.rb"
              Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcard)
            end
          end
        end
      end
    end

    def visit_root(session)
      session.visit("/")
      num = rand
      session.execute_script(
        <<~JS
          var p = document.createElement("p");
          p.innerText = "Hello #{num}";
          document.querySelector("body").appendChild(p);
        JS
      )
      expect(session.find("p")["innerText"]).to eq("Hello #{num}")
    end
  end
end

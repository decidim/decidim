# frozen_string_literal: true

require "parallel_tests"
require "selenium-webdriver"

module Decidim
  # Helpers meant to be used only during capybara test runs.
  module CapybaraTestHelpers
    def switch_to_host(host = "lvh.me")
      raise "Cannot switch to a custom host unless it really exists. Use `whatever.lvh.me` as a workaround." unless /lvh\.me$/.match?(host)

      app_host = (host ? "#{protocol}://#{host}" : nil)
      Capybara.app_host = app_host
      Rails.application.config.action_controller.asset_host = host
    end

    def switch_to_default_host
      Capybara.app_host = nil
    end

    def switch_to_secure_context_host
      Capybara.app_host = "#{protocol}://localhost"
    end

    def protocol
      return "https" if ENV["TEST_SSL"]

      "http"
    end

    # Advances the clock past the configured session expiry. Note that the session
    # store only uses `expire_session_after` for the cookie expiry, so this does not
    # remove the stored session data; tests that need the session data to be gone
    # server-side must use `delete_server_side_session`.
    def expire_browser_session(wait: Capybara.default_max_wait_time)
      wait_pending_requests(wait)

      travel(Decidim.config.expire_session_after + 1.second) do
        yield
      end
    end

    # Removes the stored session data from the session store. Use this when a test
    # needs to simulate the session being gone server-side, as the session store
    # does not expire its records by itself.
    def delete_server_side_session(wait: Capybara.default_max_wait_time)
      wait_pending_requests(wait)

      ActiveRecord::SessionStore::Session.delete_all
    end

    # Clear the buffers and background connections by taking the browser to
    # offline state for a tiny moment. If a block is given, any further commands
    # can be run during the offline state.
    def force_browser_offline_state
      page.driver.browser.execute_cdp(
        "Network.emulateNetworkConditions",
        offline: true,
        latency: 0,
        downloadThroughput: 0,
        uploadThroughput: 0
      )
      sleep 0.05

      yield if block_given?
    ensure
      page.driver.browser.execute_cdp(
        "Network.emulateNetworkConditions",
        offline: false,
        latency: 0,
        downloadThroughput: -1,
        uploadThroughput: -1
      )
    end

    # Waits for any pending requests to finish and clears any active browser
    # background connections after that.
    def wait_pending_requests(max_wait_time = Capybara.default_max_wait_time, idle_time: 1)
      wait_time = 0
      loop do
        time_since_last_asset = page.evaluate_script(
          <<~JS
            performance.now() - Math.max(...window.performance.getEntriesByType("resource").map((r) => r.responseEnd), 0)
          JS
        )
        break if time_since_last_asset > (idle_time * 1000)

        remaining_wait_time = max_wait_time - wait_time
        raise StandardError, "Requests still pending." if remaining_wait_time <= 0

        sleep_time = [idle_time, remaining_wait_time].min
        sleep sleep_time
        wait_time += sleep_time
      end
      force_browser_offline_state
    end
  end
end

# Store the Capybara configured hosts to use for clearing the data through the
# ChromeResetWithoutWildcard module.
module Capybara
  class << self
    def app_host=(url)
      host = normalized_host(url)
      utilized_app_hosts << host if host && utilized_app_hosts.exclude?(host)
      config.app_host = url
    end

    def utilized_app_hosts
      @utilized_app_hosts ||= []
    end

    def clear_utilized_app_hosts
      return unless instance_variable_defined?(:@utilized_app_hosts)

      remove_instance_variable(:@utilized_app_hosts)
    end

    def reset_sessions!
      # reset in reverse so sessions that started servers are reset last
      session_pool.reverse_each { |_mode, session| session.reset! }
      Capybara.clear_utilized_app_hosts

      # In case `Capybara.app_host=` is not called, the current app host might
      # be left untracked.
      host = normalized_host(config.app_host)
      utilized_app_hosts << host if host
    end

    private

    def normalized_host(url)
      return unless url

      uri = URI.parse(url)
      return "#{uri.scheme}://#{uri.host}:#{uri.port}" if url.match?(%r{\A[a-z][a-z0-9+\-.]*://(?:[^/@]+@)?(?:\[[^\]]+\]|[^/:?#]+):\d+}i)

      "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
    rescue URI::InvalidURIError
      nil
    end
  end
end

# See:
# https://github.com/teamcapybara/capybara/issues/2865
# https://github.com/teamcapybara/capybara/pull/2867
module ChromeResetWithoutWildcard
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    types = params[:storageTypes].to_s.split(",")
    super("Network.clearBrowserCookies") if types.delete("cookies")
    return unless types.any?

    visited_origins.each do |origin|
      super(cmd, params.merge(origin:, storageTypes: types.join(",")))
    end
  end

  def visited_origins
    protocol = ENV["TEST_SSL"] ? "https" : "http"
    ["#{protocol}://127.0.0.1", "#{protocol}://localhost", *Capybara.utilized_app_hosts].filter_map do |host|
      if host&.match?(/:[0-9]+\z/)
        origin_of(host)
      elsif host
        origin_of("#{host}:#{Capybara.server_port}")
      end
    end.uniq
  end

  def origin_of(url)
    uri = URI.parse(url.to_s)
    return unless %w(http https).include?(uri.scheme) && uri.host

    "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
  rescue URI::InvalidURIError
    nil
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcard)

# Expected values: "", "2", "3", etc. (see parallel_tests documentation)
parallel_run_idx = ENV.fetch("TEST_ENV_NUMBER", "").to_i
parallel_run_idx -= 1 if parallel_run_idx.positive?
Capybara.server_port = 1.step do |num|
  port = 4999 + num + (100 * parallel_run_idx)
  next if port == 5432 # Reserved for PostgreSQL
  next if port == 6379 # Reserved for Redis

  # Make sure the port is not reserved by any other application.
  begin
    Socket.tcp("127.0.0.1", port, connect_timeout: 5).close
    warn "Port #{port} is already in use, trying another one."
  rescue Errno::ECONNREFUSED
    break port
  end
end

Capybara.register_driver :headless_chrome do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.args << "--explicitly-allowed-ports=#{Capybara.server_port}"
  options.args << "--headless=new"
  options.args << "--disable-search-engine-choice-screen" # Prevents closing the window normally
  # Do not limit browser resources
  options.args << "--disable-dev-shm-usage"
  options.args << "--no-sandbox"
  options.args << if ENV["BIG_SCREEN_SIZE"].present?
                    "--window-size=1920,3000"
                  else
                    "--window-size=1920,1080"
                  end
  options.args << "--ignore-certificate-errors" if ENV["TEST_SSL"]

  options.add_preference(:download,
                         directory_upgrade: true,
                         prompt_for_download: false,
                         default_directory: DownloadHelper::PATH.to_s)
  options.add_preference(:browser, set_download_behavior: { behavior: "allow" })

  Capybara::Selenium::Driver.new(
    app,
    browser: :chrome,
    options:
  )
end

# In order to work with PWA apps, Chrome cannot be run in headless mode, and requires
# setting up special prefs and flags
Capybara.register_driver :pwa_chrome do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.args << "--explicitly-allowed-ports=#{Capybara.server_port}"
  # If we have a headless browser things like the offline navigation feature stop working,
  # so we need to have a headful/recapitated (aka not headless) browser for these specs
  # options.args << "--headless"
  options.args << "--no-sandbox"
  # Do not limit browser resources
  options.args << "--disable-dev-shm-usage"
  # Add pwa.lvh.me host as a secure origin
  options.args << "--unsafely-treat-insecure-origin-as-secure=http://pwa.lvh.me:#{Capybara.server_port}"
  # User data flag is mandatory when preferences and locale state is set
  options.args << "--user-data-dir=/tmp/decidim_tests_user_data_#{rand(1000)}"
  options.args << if ENV["BIG_SCREEN_SIZE"].present?
                    "--window-size=1920,3000"
                  else
                    "--window-size=1920,1080"
                  end
  # Set notifications allowed in http protocol
  options.local_state["browser.enabled_labs_experiments"] = ["enable-system-notifications@1", "unsafely-treat-insecure-origin-as-secure"]
  # Mark notification permission as enabled
  options.prefs["profile.default_content_setting_values.notifications"] = 1

  Capybara::Selenium::Driver.new(
    app,
    browser: :chrome,
    options:
  )
end

Capybara.register_driver :iphone do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.args << "--headless=new"
  options.args << "--no-sandbox"
  # Do not limit browser resources
  options.args << "--disable-dev-shm-usage"
  options.add_emulation(device_name: "iPhone XR")

  Capybara::Selenium::Driver.new(
    app,
    browser: :chrome,
    options:
  )
end

server_options = { Silent: true, queue_requests: false }
if ENV["TEST_SSL"]
  dev_gem = Bundler.load.specs.find { |spec| spec.name == "decidim-dev" }
  cert_dir = "#{dev_gem.full_gem_path}/lib/decidim/dev/assets"
  server_options.merge!(
    Host: "ssl://#{Capybara.server_host}:#{Capybara.server_port}?key=#{cert_dir}/ssl-key.pem&cert=#{cert_dir}/ssl-cert.pem"
  )
  Capybara.asset_host = "https://localhost:3000"
else
  Capybara.asset_host = "http://localhost:3000"
end
Capybara.server = :puma, server_options

Capybara.server_errors = [SyntaxError, StandardError]
Capybara.save_path = Rails.root.join("tmp/screenshots")

Capybara.default_max_wait_time = 10

RSpec.configure do |config|
  config.before :each, type: :system do
    driven_by(:headless_chrome)

    switch_to_default_host
    domain = (try(:organization) || try(:current_organization))&.host
    if domain
      # JavaScript sets the cookie also for all subdomains but localhost is a
      # special case.
      domain = ".#{domain}" unless domain == "localhost"
      page.driver.browser.execute_cdp(
        "Network.setCookie",
        domain:,
        name: Decidim.consent_cookie_name,
        value: { essential: true }.to_json,
        path: "/",
        expires: 1.day.from_now.to_i,
        same_site: "Lax"
      )
    end
  end

  config.before :each, driver: :rack_test do
    driven_by(:rack_test)
  end

  config.around :each, :slow do |example|
    max_wait_time_for_slow_specs = 30

    using_wait_time(max_wait_time_for_slow_specs) do
      example.run
    end
  end

  config.after(type: :system) do |example|
    warn page.driver.browser.logs.get(:browser) unless example.metadata[:driver].eql?(:rack_test)
  end

  config.include Decidim::CapybaraTestHelpers, type: :system
  config.include Devise::Test::IntegrationHelpers, type: :system
end

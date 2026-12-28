# frozen_string_literal: true

require "spec_helper"

describe "Meeting registrations with the service worker" do
  include_context "with a component"

  let(:manifest_name) { "meetings" }
  # Service workers are only available in secure contexts, and localhost is one
  let(:organization_traits) { [:secure_context] }
  let!(:meeting) { create(:meeting, :published, component:) }
  let!(:user) { create(:user, :confirmed, organization:) }
  let(:server) { { slow: false } }

  def visit_meeting
    visit resource_locator(meeting).path
  end

  def wait_for_service_worker_control
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      navigator.serviceWorker.ready.then(() => done(true));
    JS

    # A page loaded before the service worker was activated is not controlled
    # by it until it is loaded again
    visit_meeting
    expect(page.evaluate_script("navigator.serviceWorker.controller !== null")).to be(true)
  end

  # Marks the current document and waits until the browser replaces it, so the
  # expectations that follow do not run against the previous page
  def wait_for_new_page
    page.execute_script("document.body.dataset.previousPage = 'true'")
    yield
    page.document.synchronize(errors: [Capybara::ExpectationNotMet, Selenium::WebDriver::Error::WebDriverError]) do
      raise Capybara::ExpectationNotMet, "The previous page is still loaded" if page.evaluate_script("document.body?.dataset.previousPage")
    end
  end

  def cached_page(path)
    page.evaluate_async_script(<<~JS, path)
      const [path, done] = arguments;
      caches.open("pages").then((cache) => cache.match(new URL(path, window.location.origin), { ignoreVary: true })).
        then((response) => (response ? response.text() : null)).
        then(done);
    JS
  end

  before do
    stub_geocoding_coordinates([meeting.latitude, meeting.longitude])
    meeting.update!(
      registrations_enabled: true,
      registration_form_enabled: false,
      available_slots: 20,
      registration_terms: { en: "A legal text" }
    )

    # Makes the meeting page take longer than the old 3 seconds network
    # timeout of the service worker, only when the spec asks for it
    allow(Decidim::Meetings::MeetingsController).to receive(:new).and_wrap_original do |method, *args|
      sleep 4 if server[:slow]
      method.call(*args)
    end

    login_as user, scope: :user
    visit_meeting
    wait_for_service_worker_control
  end

  after do
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      Promise.all([
        navigator.serviceWorker.getRegistrations().then((registrations) => Promise.all(registrations.map((registration) => registration.unregister()))),
        caches.keys().then((keys) => Promise.all(keys.map((key) => caches.delete(key))))
      ]).then(() => done(true));
    JS
  end

  it "shows the flash message of the last action when the page is slow" do
    click_on "Register"
    within "#meeting-registration-confirm-#{meeting.id}" do
      click_on "Confirm"
    end
    expect(page).to have_callout("You have joined the meeting successfully.")

    server[:slow] = true
    click_on "Cancel your registration"
    wait_for_new_page do
      within ".meeting__cancelation-modal" do
        click_on "Cancel your registration"
      end
    end

    expect(page).to have_callout("You have left the meeting successfully.")
    expect(page).to have_no_text("You have joined the meeting successfully.")
  end

  it "does not keep the flash messages in the pages stored for offline use" do
    click_on "Register"
    within "#meeting-registration-confirm-#{meeting.id}" do
      click_on "Confirm"
    end
    expect(page).to have_callout("You have joined the meeting successfully.")

    cached_meeting_page = cached_page(resource_locator(meeting).path)
    expect(cached_meeting_page).not_to include("You have joined the meeting successfully.")
    expect(cached_meeting_page).to include("Register")

    with_browser_in_offline_mode do
      visit_meeting
      expect(page).to have_text("Your network is offline.")
      expect(page).to have_no_text("You have joined the meeting successfully.")
    end
  end
end

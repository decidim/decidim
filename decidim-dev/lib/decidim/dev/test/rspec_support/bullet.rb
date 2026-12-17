# frozen_string_literal: true

require "bullet"

RSpec.configure do |config|
  Decidim::ApplicationJob.include(Bullet::ActiveJob) if defined?(Bullet::ActiveJob)

  Rails.application.config.after_initialize do
    Bullet.enable = Decidim::Env.new("DECIDIM_BULLET_ENABLED", "true").present?
    Bullet.rails_logger = true
    Bullet.raise = true
    Bullet.stacktrace_includes = %w(decidim-)

    # Detect N+1 queries
    Bullet.n_plus_one_query_enable = Decidim::Env.new("DECIDIM_BULLET_N_PLUS_ONE", "true").present?
    # Detect eager-loaded associations which are not used
    Bullet.unused_eager_loading_enable = Decidim::Env.new("DECIDIM_BULLET_UNUSED_EAGER", "true").present?
    # Detect unnecessary COUNT queries which could be avoided with a counter_cache
    Bullet.counter_cache_enable = Decidim::Env.new("DECIDIM_BULLET_COUNTER_CACHE", "true").present?

    # Having a counter cache for this column is too difficult, as this should also work for the Decidim::DummyResource
    # model, and counter_cache needs a real table in the database.
    Bullet.add_safelist type: :counter_cache, class_name: "Decidim::Proposals::Proposal", association: :attachments
  end

  # Gated per example rather than at load time, so the hooks apply even when this file
  # is required before the application is initialized.
  config.before(:each) do
    Bullet.start_request if Bullet.enable?
  end

  config.after(:each) do
    next unless Bullet.enable?

    Bullet.perform_out_of_channel_notifications if Bullet.notification?
    Bullet.end_request
    Bullet.clear_safelist
    Bullet.reset_safelist
  end
end

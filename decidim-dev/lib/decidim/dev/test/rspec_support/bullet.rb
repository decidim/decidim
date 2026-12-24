# frozen_string_literal: true

require "bullet"

module Decidim
  # Bullet only reports a lazy association read when the record is a "possible object"
  # (it came from a collection query) and not an "impossible" one. In specs, the records
  # the code under test reads lazily are created by FactoryBot during the example setup,
  # and every created record is registered as impossible with a "Class:id" key, which also
  # matches the instances the code under test reloads from the database later, so nothing
  # is ever reported. Scoping the protection to the instance that was created makes the
  # detection behave like it does within a real request.
  module Bullet
    module NPlusOneQuery
      def instance_key(object)
        "#{object.class}:#{object.object_id}"
      end

      def add_impossible_object(object)
        return super unless RSpec.current_example && ::Bullet.start?

        ::Bullet::Detector::NPlusOneQuery.send(:impossible_objects).add(instance_key(object))
      end

      def impossible?(object)
        return super unless RSpec.current_example && ::Bullet.start?

        ::Bullet::Detector::NPlusOneQuery.send(:impossible_objects).include?(instance_key(object))
      end
    end
  end
end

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

  Bullet::Detector::NPlusOneQuery.singleton_class.prepend(Decidim::Bullet::NPlusOneQuery)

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

# frozen_string_literal: true

module Decidim
  module Dev
    module Test
      class OriginRecorder
        def initialize(app)
          @app = app
        end

        def call(env)
          record_host(env) if defined?(Capybara)
          @app.call(env)
        end

        private

        def record_host(env)
          return unless Capybara.respond_to?(:record_app_host)

          Capybara.record_app_host(Rack::Request.new(env).base_url)
        end
      end
    end
  end
end

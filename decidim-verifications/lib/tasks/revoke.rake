# frozen_string_literal: true

namespace :decidim do
  namespace :verifications do
    namespace :revoke do
      Decidim.authorization_engines.pluck(:name).each do |authorization|
        desc "Revokes authorizations for the #{authorization} workflow"
        task authorization, [] => :environment do
          logger.info("=== Revoking authorizations for the #{authorization} workflow")
          # Destroying each authorization reads its transfers, so they are loaded with the
          # collection instead of once per authorization.
          Decidim::Authorization.where(name: authorization).includes(:transfers).destroy_all
          logger.info("===== Done")
        end
      end
    end
  end
end

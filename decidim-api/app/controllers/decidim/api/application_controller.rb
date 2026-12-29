# frozen_string_literal: true

module Decidim
  module Api
    # Base controller for `decidim-api`. All other controllers inherit from this.
    class ApplicationController < ::DecidimController
      # The API has no forms, so there is no authenticity token to verify, and the requests come from
      # integrations rather than from a browser form. The protection these requests have is the session cookie,
      # which `decidim_core` configures as `SameSite=Lax` and `HttpOnly`, together with the CORS rule which
      # serves the API with `origins "*"` and does not allow credentials (`decidim-api/lib/decidim/api/engine.rb`).
      # That is safe while the cookie keeps `SameSite=Lax` or `Strict`. An installation which changes the
      # session cookie to `SameSite=None`, for example to embed the instance in an iframe, sends the cookie on
      # a cross-site `POST`, and `multipart/form-data` is a simple content type a cross-site form can submit
      # without a preflight, so the protection is gone: such an installation has to verify the authenticity
      # token for the API, or restrict the API to an explicit origin allow-list with `supports_credentials`
      # instead of the wildcard origin.
      skip_before_action :verify_authenticity_token
      before_action :ensure_api_authenticated!

      include NeedsOrganization
      include UseOrganizationTimeZone
      include NeedsPermission
      include ImpersonateUsers
      include ForceAuthentication
      include UserBlockedChecker
      include DisableRedirectionToExternalHost
      include StoreCurrentViewer

      register_permissions(::Decidim::Api::ApplicationController,
                           ::Decidim::Permissions,
                           ::Decidim::Api::Permissions)

      def permission_class_chain
        ::Decidim.permissions_registry.chain_for(::Decidim::Api::ApplicationController)
      end

      def permission_scope
        :public
      end

      private

      def ensure_api_authenticated!
        return unless Decidim::Api.force_api_authentication
        return if user_signed_in?

        respond_to do |format|
          format.html do
            flash[:warning] = t("actions.login_before_access", scope: "decidim.core")
            store_location_for(:user, request.path)
            redirect_to decidim.new_user_session_path
          end
          format.json do
            render json: { error: "Access denied" }, status: :unauthorized
          end
        end
      end

      # The block is checked on the account the request is authenticated as, which for the API is the machine
      # account for a JWT and the participant for the session cookie. `Decidim::UserBlockedChecker` answers
      # with a flash and a redirect, which is not an API response, so the answer here is the JSON error.
      def check_user_not_blocked
        check_user_block_status(api_user)
      end

      def check_user_block_status(user)
        return if user.blank? || !user.blocked?

        sign_out user
        render json: { error: t("decidim.account.blocked") }, status: :forbidden
      end

      def context
        {
          current_organization:,
          current_user: api_user,
          scopes: api_scopes
        }
      end

      def api_user
        @api_user ||= organization_user(current_api_user || current_user)
      end

      def organization_user(user)
        return if user.blank? || current_organization.blank?
        return unless user.decidim_organization_id == current_organization.id

        user
      end

      # Determines the scopes for the user for API requests.
      #
      # @return [Doorkeeper::OAuth::Scopes]
      def api_scopes
        if doorkeeper_token
          doorkeeper_token.scopes
        elsif api_user.present?
          # In case a doorkeeper token is not available, we assume the user is
          # either:
          # - A regular authenticated user in Decidim using the API locally
          #   from within Decidim using the system with the cookie based
          #   authentication
          # - A Decidim::Api::ApiUser authenticated through the `/api/sign_in`
          #   endpoint for machine-to-machine integrations using the system with
          #   the assigned JSON Web Token (JWT).
          #
          # In both of these cases we assume all scopes as the user does not
          # request any specific scopes during the authentication process and
          # the user would be anyways able to perform any actions they are
          # normally allowed to perform within the regular user interface.
          ::Doorkeeper::OAuth::Scopes.from_array(::Doorkeeper.config.scopes.all)
        else
          # In case no user is present, we only allow the user to read the API.
          ::Doorkeeper::OAuth::Scopes.from_string("api:read")
        end
      end
    end
  end
end

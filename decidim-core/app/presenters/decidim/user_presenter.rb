# frozen_string_literal: true

module Decidim
  #
  # Decorator for users
  #
  class UserPresenter < SimpleDelegator
    include ActionView::Helpers::UrlHelper
    include Decidim::SanitizeHelper

    # name sanitized
    def name
      if visible? || deleted?
        decidim_sanitize_translated(__getobj__.name)
      else
        ""
      end
    end

    #
    # nickname presented in a twitter-like style
    #
    def nickname
      return "" unless visible?

      "@#{__getobj__.nickname}"
    end

    def badge
      return "" unless officialized?

      "verified-badge"
    end

    def profile_url
      return decidim.root_url unless visible?
      # Authors anonymised with a dummy user (`Decidim::Authorable`) have no profile
      # to link to.
      return "" if __getobj__.nickname.blank?

      decidim.profile_url(__getobj__.nickname)
    end

    def avatar
      attached_uploader(:avatar)
    end

    def avatar_url(variant = nil)
      return default_avatar_url if __getobj__.blocked?
      return default_avatar_url unless avatar.attached?

      avatar.url(variant:)
    end

    def default_avatar_url
      avatar.default_url
    end

    def profile_path
      return decidim.root_path unless visible?
      # Authors anonymised with a dummy user (`Decidim::Authorable`) have no profile
      # to link to.
      return "" if __getobj__.nickname.blank?

      decidim.profile_path(__getobj__.nickname)
    end

    def direct_messages_enabled?(context)
      return false unless __getobj__.respond_to?(:accepts_conversation?)

      __getobj__.accepts_conversation?(context[:current_user])
    end

    def display_mention
      link_to nickname, profile_url, data: { "external-link": false }
    end

    def can_be_contacted?
      true unless blocked?
    end

    def officialization_text
      translated_attribute(officialized_as).presence ||
        I18n.t("decidim.profiles.default_officialization_text_for_users")
    end

    def can_follow?
      true
    end

    def has_tooltip?
      visible?
    end

    private

    def decidim
      @decidim ||= Decidim::EngineRouter.new("decidim", { host: __getobj__.organization.host })
    end
  end
end

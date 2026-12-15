# frozen_string_literal: true

require "active_support/concern"

module Decidim
  module FlashHelperExtensions
    extend ActiveSupport::Concern

    included do
      DEFAULT_KEY_MATCHING = {
        alert: :alert,
        notice: :success,
        info: :info,
        secondary: :secondary,
        success: :success,
        error: :alert,
        warning: :warning,
        primary: :primary
      }.freeze

      # Displays the flash messages found in ActionDispatch's +flash+
      #
      # Allow flash messages with links inside.
      #
      # When there is any message to display, it marks the response with the
      # +X-Decidim-Flash+ header so the service worker does not store the page
      # in its cache, as the message only makes sense for the current request.
      #
      # @param closable [Boolean] - Whether the displayed flash messages
      #                             should be closable by the user. Defaults to true.
      # @param key_matching [Hash] - A mapping of the flash keys to the
      #                              corresponding class to use for the callout box.
      #
      # @return [String] the HTML with all the flash messages
      def display_flash_messages(closable: true, key_matching: {})
        key_matching = DEFAULT_KEY_MATCHING.merge(key_matching)
        key_matching.default = :primary

        capture do
          flash.each do |key, value|
            next if ignored_key?(key.to_sym)

            mark_response_with_flash_messages
            alert_class = key_matching[key.to_sym]
            concat alert_box(value.try(:html_safe), alert_class, closable)
          end
        end
      end

      private

      # Lets the service worker know that the page displays flash messages.
      #
      # @private
      def mark_response_with_flash_messages
        response&.set_header("X-Decidim-Flash", "true")
      end

      # Adding accessibility tags to announcement boxes.
      #
      # @private
      #
      # @param value [String] - The flash message.
      # @param alert_class [String] - The foundation class of the alert message.
      # @param closable [Boolean] - Whether the close icon is added.
      #
      # @return [String] the HTML with the alert box
      # @param [Hash{Symbol => Object}] opts
      def alert_box(value, alert_class, closable, opts = {})
        options = {
          class: "flash #{alert_class}",
          data: { "alert-box": "" },
          role: "alert",
          aria: { atomic: "true" }
        }.merge(opts)

        options[:data] = options[:data].merge(closable: "") if closable
        content_tag(:div, options) do
          concat flash_icon(alert_class)
          concat message(value)
          concat close_link if closable
        end
      end

      # Icon with wrapper class
      #
      # @private
      #
      # @param alert_class [String] - The CSS class of the alert message.
      #
      # @return [String] the HTML with the icon
      def flash_icon(alert_class)
        icon = {
          secondary: "information-line",
          alert: "alert-line",
          warning: "alert-line",
          success: "checkbox-circle-line",
          info: "information-line",
          notice: "checkbox-circle-line",
          primary: "checkbox-circle-line",
          error: "alert-line"
        }

        content_tag(:div, class: "flash__icon") do
          icon(icon[alert_class])
        end
      end

      # Adds the alert box close link helper for the aria-label translations.
      #
      # @private
      #
      # @return [String] the HTML with the close link
      def close_link
        button_tag(
          class: "close-button",
          type: "button",
          data: { close: "" },
          aria: { label: I18n.t("decidim.alert.dismiss") }
        ) do
          icon "close-line"
        end
      end

      def message(value)
        return content_tag(:p, value, class: "flash__message") unless value.is_a?(Hash)

        content_tag(:p, class: "flash__message") do
          concat value[:title]
          concat content_tag(:span, value[:body], class: "flash__message-body")
        end
      end

      def ignored_key?(key)
        [:timedout].include?(key)
      end
    end
  end
end

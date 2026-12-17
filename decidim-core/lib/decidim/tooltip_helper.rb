# frozen_string_literal: true

module Decidim
  # This helper includes some methods to help with the inclusion of tooltips
  # on the layout.
  module TooltipHelper
    def with_tooltip(title, opts = {}, &)
      tooltip = content_tag(:p, title, id: opts[:id], class: opts[:class] || "bottom", role: "tooltip", "aria-hidden": "true")

      # The tooltip markup is stored in a data attribute and the tooltip
      # controller reads it and assigns it to `innerHTML`. As the browser
      # decodes the HTML entities of the attribute value before the controller
      # parses it, the markup has to be escaped as regular text, otherwise any
      # HTML entity in the tooltip content would be decoded twice and
      # interpreted as HTML (stored XSS).
      content_tag(:span,
                  class: "inline-block",
                  data: { controller: :tooltip,
                          "tooltip-tooltip-value": String.new(tooltip) }) do
        capture(&).html_safe
      end
    end
  end
end

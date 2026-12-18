# frozen_string_literal: true

module Decidim
  # A presenter to render attributes for resources
  class ResourcePresenter < SimpleDelegator
    include Decidim::TranslatableAttributes
    include Decidim::SanitizeHelper

    def title(resource_title, html_escape, all_locales)
      handle_locales(resource_title, all_locales) do |content|
        content = decidim_html_escape(content) if html_escape

        renderer = Decidim::ContentRenderers::BlobRenderer.new(content)
        renderer.render(organization: try(:organization)).html_safe
      end
    end

    def handle_locales(content, all_locales, &block)
      if all_locales
        content.each_with_object({}) do |(key, value), parsed_content|
          parsed_content[key] = if key == "machine_translations"
                                  handle_locales(value, all_locales, &block)
                                else
                                  block.call(value)
                                end
        end
      else
        yield(translated_attribute(content))
      end
    end

    # Prepares the HTML content for the editors with the correct tags included
    # to identify the mentions.
    def editor_locales(data, all_locales)
      handle_locales(data, all_locales) do |content|
        [
          Decidim::ContentRenderers::BlobRenderer,
          Decidim::ContentRenderers::UserRenderer,
          Decidim::ContentRenderers::MentionResourceRenderer
        ].each do |renderer_class|
          renderer = renderer_class.new(content)
          content = renderer.render(editor: true, organization: try(:organization)).html_safe
        end

        content
      end
    end

    # Prepares content for plain text areas (non-editor). Renders mentions
    # to plain @nickname text instead of editor-specific HTML tags. References
    # that cannot be rendered because the record is not publicly visible right
    # now are kept as Global IDs, so that saving the form does not lose them.
    def plain_locales(data, all_locales)
      handle_locales(data, all_locales) do |content|
        # Keep private or hidden blob references as Global IDs so they survive
        # the form round-trip (see `BlobRenderer`'s `:editor` option).
        content = Decidim::ContentRenderers::BlobRenderer.new(content).render(editor: true, organization: try(:organization))
        content = Decidim::ContentRenderers::UserRenderer.new(content).render(plain: true, preserve: true, organization: try(:organization))
        content = Decidim::ContentRenderers::MentionResourceRenderer.new(content).render(plain: true, preserve: true, organization: try(:organization))
        content.html_safe
      end
    end
  end
end

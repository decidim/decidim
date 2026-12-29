# frozen_string_literal: true

module Decidim
  module ContentRenderers
    # Original: https://github.com/neighborland/anchored/
    # A renderer that converts URLs to links and strips attributes in anchors.
    #
    # Examples:
    # `<a href="http://urls.net" onmouseover="alert('hello')">URLs</a>`
    # Gets rendered as:
    # `<a href="https://decidim.org" target="_blank" rel="noopener">https://decidim.org</a>`
    # And:
    # `<a href="javascript:document.cookies">click me</a>`
    # Gets rendered as:
    # `click me`
    #
    # @see BaseRenderer Examples of how to use a content renderer
    class LinkRenderer < BaseRenderer
      # @param options [Hash] the anchor attributes added to the rendered
      #   links. The `organization` option is not an anchor attribute: it is
      #   only used by the renderers to scope the content to the current
      #   tenant, so it is removed and never emitted as an HTML attribute.
      # @return [String] the content ready to display (contains HTML)
      def render(options = {})
        return content unless content.is_a?(String)

        options = options.transform_keys(&:to_sym).except(:organization)
        options = { target: "_blank", rel: "nofollow noopener noreferrer ugc" }.merge(options)
        rendered = auto_link(content, options)

        # In case the content was already in HTML format, it may be that it
        # contained links that were incorrectly formatted, e.g. with incorrect
        # attributes.
        fragment = html_fragment(rendered)
        fragment.search("a[href]").each do |el|
          attrs = el.attributes.transform_keys(&:to_sym).transform_values(&:value)
          link_options = attrs.merge(options)

          # Preserve supported target values selected in the editor.
          link_options[:target] = attrs[:target] if %w(_self _blank).include?(attrs[:target])
          el.replace anchor_tag(attrs.delete(:href), el.inner_html, link_options)
        end
        fragment.to_s
      end

      def auto_link(text, options = {}, &)
        return "" if text.to_s.empty?

        auto_link_urls(text, options, &)
      end

      # remove_target_if_local("http://same.com/x", "same.com", target: "_blank")
      # => <a href="http://same.com/x">http://same.com/x</a>
      #
      # remove_target_if_local("http://same.com/x", "different.com", target: "_blank")
      # => <a href="http://same.com/x" target="_blank">http://same.com/x</a>
      #
      # modifies options in place
      def remove_target_if_local(href, domain, options)
        return unless options[:target]

        options.delete(:target) if href.include?("//#{domain}")
      end

      private

      AUTO_LINK_RE = %r{(?: ((?:ftp|http|https):)// | www\. )[^\s<\u00A0"]+}ix

      # # regexps for determining context, used high-volume
      AUTO_LINK_CRE = [/<[^>]+$/, /^[^>]*>/, /<a\b.*?>/i, %r{</a>}i].freeze

      PUNCTUATION_RE = %r{[^\p{Word}/=&]$}

      BRACKETS = { "]" => "[", ")" => "(", "}" => "{" }.freeze

      # Turns all urls into clickable links.  If a block is given, each url
      # is yielded and the result is used as the link text.
      def auto_link_urls(text, options = {})
        # to_str is for SafeBuffer objects (text marked html_safe)
        text.to_str.gsub(AUTO_LINK_RE) do
          match = Regexp.last_match
          href = match[0]
          scheme = match[1]
          punctuation = []

          if auto_linked?(match)
            # do not change string; URL is already linked
            href
          else
            # do not include trailing punctuation character as part of the URL
            while href.sub!(PUNCTUATION_RE, "")
              punctuation.push Regexp.last_match(0)
              if (opening = BRACKETS[punctuation.last]) && href.scan(opening).size > href.scan(punctuation.last).size
                href << punctuation.pop
                break
              end
            end

            link_text = block_given? ? yield(href) : href
            href = "http://#{href}" unless scheme

            # content_tag(:a, link_text, html.merge(href: href)) + punctuation.reverse.join('')
            anchor_tag(href, link_text, options) + punctuation.reverse.join
          end
        end
      end

      # Detects already linked context or position in the middle of a tag
      # Note: this changes the current Regexp
      def auto_linked?(match)
        left = match.pre_match
        right = match.post_match
        (left =~ AUTO_LINK_CRE[0] && right =~ AUTO_LINK_CRE[1]) ||
          (left.rindex(AUTO_LINK_CRE[2]) && Regexp.last_match.post_match !~ AUTO_LINK_CRE[3])
      end

      def anchor_attrs(options)
        options.map { |k, v| %(#{k}="#{v}") }.unshift("").join(" ")
      end

      def anchor_tag(href, text, options)
        options = options.dup
        if (domain = options.delete(:domain))
          remove_target_if_local href, domain, options
        end
        %(<a href="#{href}"#{anchor_attrs(options)}>#{text}</a>)
      end
    end
  end
end

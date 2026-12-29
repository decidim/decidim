# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::LinkRenderer do
    let(:renderer) { described_class.new(content) }
    let(:urls) do
      %w(
        http://example.com/SystemTestHtmlScreenshotsurl
        https://example.com/url
        http://localhost:3000/some/url
        http://example.com/引き割り.html
        http://example.com/%E5%BC%95%E3%81%8D%E5%89%B2%E3%82%8A.html
        https://ëxämplö.com
        http://www.example.technology/about/
        http://en.wikipedia.org/wiki/Sprite_(computer_graphics)
      )
    end

    describe "#render" do
      context "when content is hello world" do
        let(:content) { "Hello world!" }

        it "renders hello world" do
          expect(renderer.render).to eq(content)
        end
      end

      describe "options" do
        let(:options) { { domain: "meta.decidim.org", target: "_blank" } }
        let(:url) { "https://meta.decidim.org" }
        let(:content) { "foo #{url} bar" }

        it "does not include target" do
          expect(renderer.render(options)).to eq("foo <a href=\"#{url}\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a> bar")
        end
      end

      describe "organization option" do
        let(:organization) { build(:organization) }
        let(:url) { "https://decidim.org" }
        let(:content) { "foo #{url} bar" }
        let(:expected) { "foo <a href=\"#{url}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a> bar" }

        it "does not add an organization attribute" do
          expect(renderer.render(organization:)).to eq(expected)
          expect(renderer.render("organization" => organization)).to eq(expected)
        end

        it "renders the same links as without the option" do
          expect(renderer.render(organization:)).to eq(renderer.render)
        end
      end

      describe "just a link" do
        it "renders link tag" do
          urls.each do |url|
            rendered = described_class.new(url).render
            expect(rendered).to eq("<a href=\"#{link_href(url)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a>")
          end
        end
      end

      describe "text before link" do
        it "renders text and link tag" do
          urls.each do |url|
            text = ::Faker::Lorem.sentence
            rendered = described_class.new("#{text} #{url}").render
            expect(rendered).to eq("#{text} <a href=\"#{link_href(url)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a>")
          end
        end
      end

      describe "single punctuation after link" do
        let(:punctuation_marks) { %w(, . ; - ] [ } { ( )) }

        it "renders punctuation after the link" do
          urls.each do |url|
            punctuation_marks.each do |punctuation|
              rendered = described_class.new("#{url}#{punctuation}").render
              expect(rendered).to eq("<a href=\"#{link_href(url)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a>#{punctuation}")
            end
          end
        end
      end

      describe "text after link" do
        it "renders link tag and text" do
          urls.each do |url|
            text = ::Faker::Lorem.sentence
            rendered = described_class.new("#{url} #{text}").render
            expect(rendered).to eq("<a href=\"#{link_href(url)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a> #{text}")
          end
        end
      end

      describe "link between texts" do
        it "renders link tag and text" do
          urls.each do |url|
            before_text = ::Faker::Lorem.paragraph
            after_text = ::Faker::Lorem.sentence
            rendered = described_class.new("#{before_text} #{url} #{after_text}").render
            expect(rendered).to eq("#{before_text} <a href=\"#{link_href(url)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url}</a> #{after_text}")
          end
        end
      end

      describe "link is not separated with spaces" do
        it "does not render a tag" do
          urls.each do |url|
            before_text = ::Faker::Lorem.sentence
            after_text = ::Faker::Lorem.paragraph
            rendered = described_class.new("#{before_text}#{url}#{after_text}").render
            expect(rendered).to eq("#{before_text}<a href=\"#{link_href(url + after_text.split.first)}\" target=\"_blank\" rel=\"nofollow noopener noreferrer ugc\">#{url + after_text.split.first}</a> #{after_text.split.drop(1).join(" ")}")
          end
        end
      end

      describe "existing html links in texts" do
        context "when the link does not define a target" do
          let(:content) { '<a href="/processes" target="_self">Link</a>' }

          it "preserves the same-tab behavior" do
            expect(renderer.render).to eq('<a href="/processes" target="_self" rel="nofollow noopener noreferrer ugc">Link</a>')
          end
        end

        context "when the link explicitly opens in a new tab" do
          let(:content) { '<a href="/processes" target="_blank">Link</a>' }

          it "preserves the target attribute" do
            expect(renderer.render).to eq('<a href="/processes" target="_blank" rel="nofollow noopener noreferrer ugc">Link</a>')
          end
        end
      end

      def link_href(url)
        if url.match?("%[A-Z0-9]{2}")
          # Already escaped
          url
        else
          CGI.escape(url).gsub("%3A", ":").gsub("%2F", "/").gsub("%28", "(").gsub("%29", ")")
        end
      end
    end
  end
end

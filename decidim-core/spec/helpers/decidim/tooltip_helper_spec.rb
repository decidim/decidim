# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe TooltipHelper do
    describe "#with_tooltip" do
      subject(:tooltip) do
        html = helper.with_tooltip(title) { "Trigger" }
        attribute = Nokogiri::HTML.fragment(html).at_css("[data-tooltip-tooltip-value]")
        value = attribute["data-tooltip-tooltip-value"]

        # Simulate the tooltip controller behavior: the browser decodes the
        # entities of the attribute value and the controller parses the result
        # as HTML.
        Nokogiri::HTML.fragment(value)
      end

      context "when the title contains an HTML injection" do
        let(:title) { "<img src=x onerror=alert(1)>" }

        it "renders the content as text" do
          expect(tooltip.css("img")).to be_empty
          expect(tooltip.text).to eq("<img src=x onerror=alert(1)>")
        end
      end

      context "when the title contains an entity-encoded HTML injection" do
        let(:title) { helper.strip_tags("&lt;img src=x onerror=alert(1)&gt;") }

        it "renders the content as text" do
          expect(tooltip.css("img")).to be_empty
          expect(tooltip.text).to eq("<img src=x onerror=alert(1)>")
        end
      end

      context "when the title contains HTML entities" do
        let(:title) { "Tom & Jerry" }

        it "renders the content as text" do
          expect(tooltip.text).to eq("Tom & Jerry")
        end
      end

      context "when the title contains safe HTML" do
        let(:title) { "<strong>Bold</strong>".html_safe }

        it "renders the HTML markup" do
          expect(tooltip.at_css("p strong")).to be_present
        end
      end
    end
  end
end

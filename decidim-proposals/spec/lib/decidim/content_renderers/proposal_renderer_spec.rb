# frozen_string_literal: true

require "spec_helper"

module Decidim
  module ContentRenderers
    describe ProposalRenderer do
      let!(:renderer) { Decidim::ContentRenderers::ProposalRenderer.new(content) }

      describe "on parse" do
        subject { renderer.render }

        context "when content is nil" do
          let(:content) { nil }

          it { is_expected.to eq("") }
        end

        context "when content is empty string" do
          let(:content) { "" }

          it { is_expected.to eq("") }
        end

        context "when content has no gids" do
          let(:content) { "whatever content with @mentions and #hashes but no gids." }

          it { is_expected.to eq(content) }
        end

        context "when content has one gid" do
          subject { renderer.render(organization: proposal.organization) }

          let(:proposal) { create(:proposal) }
          let(:content) do
            "This content references proposal #{proposal.to_global_id}."
          end

          it { is_expected.to eq("This content references proposal #{resource_as_html_link(proposal)}.") }
        end

        context "when content has many links" do
          subject { renderer.render(organization: proposal1.organization) }

          let(:component) { create(:proposal_component) }
          let(:proposal1) { create(:proposal, component:) }
          let(:proposal2) { create(:proposal, component:) }
          let(:proposal3) { create(:proposal, component:) }
          let(:content) do
            gid1 = proposal1.to_global_id
            gid2 = proposal2.to_global_id
            gid3 = proposal3.to_global_id
            "This content references the following proposals: #{gid1}, #{gid2} and #{gid3}. Great?I like them!"
          end

          it { is_expected.to eq("This content references the following proposals: #{resource_as_html_link(proposal1)}, #{resource_as_html_link(proposal2)} and #{resource_as_html_link(proposal3)}. Great?I like them!") }
        end

        context "when the proposal title contains HTML" do
          let(:title) { %(Check this proposal"><img src=x onerror=alert(document.cookie)>) }
          let(:proposal) { create(:proposal, title: { en: title }) }
          let(:content) { "This content references proposal #{proposal.to_global_id}." }

          it "escapes the title" do
            result = renderer.render(organization: proposal.organization)
            fragment = Loofah.fragment(result)

            expect(result).to include("&lt;img")
            expect(fragment.css("img[onerror]")).to be_empty
            expect(fragment.css('img[src="x"]')).to be_empty
          end
        end

        context "when no organization is given" do
          subject { renderer.render }

          let(:proposal) { create(:proposal) }
          let(:content) { "This content references proposal #{proposal.to_global_id}." }

          it { is_expected.to eq("This content references proposal .") }
        end
      end

      def resource_url(resource)
        Decidim::ResourceLocatorPresenter.new(resource).path
      end

      def resource_as_html_link(resource)
        href = resource_url(resource)
        title = Loofah.fragment(CGI.escapeHTML(translated(resource.title))).to_s
        %(<a href="#{href}">#{title}</a>)
      end
    end
  end
end

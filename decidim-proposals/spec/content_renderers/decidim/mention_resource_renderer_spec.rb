# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::MentionResourceRenderer do
    let(:renderer) { described_class.new(content) }
    let(:current_host) { proposal.organization.host }
    let(:proposal) { create(:proposal) }
    let(:presenter) { Decidim::ResourceLocatorPresenter.new(proposal) }
    let(:proposal_path) { presenter.path }
    let(:proposal_url) { presenter.url }
    let(:title) { proposal.presenter.title }
    let(:avatar_url) { proposal.creator.author.presenter.avatar_url(:thumb) }
    let(:content) do
      <<~HTML.squish
        <p>#{proposal.to_global_id}</p>
      HTML
    end

    before do
      ActiveStorage::Current.url_options = { host: current_host } if current_host
    end

    describe "#render" do
      subject { renderer.render(organization: proposal.organization) }

      it "transforms GIDs to links with mentions tags" do
        fragment = Loofah.fragment(subject)
        link = fragment.at_css("p > a")

        expect(link["href"]).to eq(proposal_path)
        expect(link.at_css(".editor-mention img")["src"]).to eq(avatar_url)
        expect(link.at_css(".editor-mention span").text).to eq(title.to_s)
      end

      context "when using URLs in the editor" do
        let(:content) do
          <<~HTML.squish
            <p>#{proposal_url}</p>
          HTML
        end

        it "does nothing" do
          expect(subject).to match(%(<p>#{proposal_url}</p>))
        end
      end

      context "when GID is inside an anchor tag" do
        let(:content) do
          <<~HTML.squish
            <p><a href="#{proposal.to_global_id}">Link to GID</a></p>
          HTML
        end

        it "transforms GIDs inside anchor tags to URLs" do
          expect(subject).to match(%(<p><a href="#{proposal_url}">Link to GID</a></p>))
        end
      end

      context "when GID is inside an anchor tag in editor mode" do
        subject { renderer.render(editor: true, organization: proposal.organization) }

        let(:content) do
          <<~HTML.squish
            <p><a href="#{proposal.to_global_id}">Link to GID</a></p>
          HTML
        end

        it "transforms GIDs inside anchor tags to paths" do
          expect(subject).to match(%(<p><a href="#{proposal_path}">Link to GID</a></p>))
        end
      end

      context "when URLs are inside anchor tags" do
        let(:content) do
          <<~HTML.squish
            <p><a href="#{proposal_url}">Link to proposal</a></p>
          HTML
        end

        it "does not transform GIDs inside anchor tags with different href attributes" do
          expect(subject).to match(%(<p><a href="#{proposal_url}">Link to proposal</a></p>))
        end
      end

      context "when the proposal title contains HTML" do
        let(:title) { %(Check this proposal"><img src=x onerror=alert(document.cookie)>) }
        let(:proposal) { create(:proposal, title: { en: title }) }

        it "escapes the title in editor mode" do
          result = renderer.render(editor: true, organization: proposal.organization)

          expect(result).to include("&lt;img")
          expect(result).not_to include("<img")
        end

        it "escapes the title in rendered links" do
          result = renderer.render(organization: proposal.organization)
          fragment = Loofah.fragment(result)

          expect(result).to include("&lt;img")
          expect(fragment.css("img[onerror]")).to be_empty
          expect(fragment.css('img[src="x"]')).to be_empty
        end

        it "escapes the title in plain text" do
          result = renderer.render(plain: true, organization: proposal.organization)

          expect(result).to include("&lt;img")
          expect(result).not_to include("<img")
        end

        it "does not escape the title in plain text when HTML escaping is disabled" do
          result = renderer.render(plain: true, organization: proposal.organization, html_escape: false)

          expect(result).to include("<img")
          expect(result).not_to include("&lt;img")
        end
      end

      context "when the proposal title contains special characters" do
        let(:title) { "Fish & Chips proposal" }
        let(:proposal) { create(:proposal, title: { en: title }) }

        it "escapes the title in plain text by default" do
          expect(renderer.render(plain: true, organization: proposal.organization)).to include("Fish &amp; Chips proposal")
        end

        it "does not escape the title in plain text when HTML escaping is disabled" do
          expect(renderer.render(plain: true, organization: proposal.organization, html_escape: false)).to include("Fish & Chips proposal")
        end
      end

      context "when the proposal is not published" do
        let(:proposal) { create(:proposal, :unpublished) }

        it "does not render the mention" do
          expect(subject).not_to include("editor-mention")
          expect(Nokogiri::HTML(subject).at_css("a")).to be_nil
        end

        it "does not render the mention in plain text" do
          expect(renderer.render(plain: true, organization: proposal.organization)).not_to include(proposal.title["en"])
        end

        it "keeps the reference in editor mode without exposing the title" do
          result = renderer.render(editor: true, organization: proposal.organization)
          fragment = Loofah.fragment(result)
          span = fragment.at_css(%(span[data-type="mentionResource"]))

          expect(span["data-id"]).to eq(proposal.to_global_id.to_s)
          expect(span["data-label"]).to be_empty
          expect(span.text).to be_empty
          expect(result).not_to include(proposal.title["en"])
          expect(fragment.at_css("a")).to be_nil
        end
      end

      context "when the proposal does not exist" do
        let(:content) do
          <<~HTML.squish
            <p>#{proposal.to_global_id.to_s.sub(%r{/\d+\z}, "/0")}</p>
          HTML
        end

        it "removes the mention in editor mode" do
          expect(renderer.render(editor: true, organization: proposal.organization)).not_to include("mentionResource")
        end
      end

      context "when the proposal no longer exists and plain text is rendered" do
        subject { renderer.render(plain: true, organization: proposal.organization) }

        before { proposal.really_destroy! }

        it "removes the Global ID" do
          expect(subject).to eq("<p></p>")
        end

        it "does not raise an exception" do
          expect { renderer.render(plain: true, organization: proposal.organization) }.not_to raise_error
        end
      end

      context "when the proposal is hidden" do
        let(:proposal) { create(:proposal, :hidden) }

        it "does not render the mention" do
          expect(subject).not_to include("editor-mention")
          expect(Nokogiri::HTML(subject).at_css("a")).to be_nil
        end
      end

      context "when the proposal is in a restricted space" do
        let(:restricted_process) { create(:participatory_process, :published, :restricted) }
        let(:component) { create(:proposal_component, participatory_space: restricted_process) }
        let(:proposal) { create(:proposal, component:) }
        let(:user) { create(:user, organization: proposal.organization) }

        subject { renderer.render(viewer: user, organization: proposal.organization) }

        it "does not render the mention for a visitor" do
          rendered = described_class.new(content).render(organization: proposal.organization)

          expect(rendered).not_to include("editor-mention")
          expect(Nokogiri::HTML(rendered).at_css("a")).to be_nil
        end

        it "does not render the mention for a user that is not a member of the space" do
          expect(subject).not_to include("editor-mention")
          expect(Nokogiri::HTML(subject).at_css("a")).to be_nil
        end

        it "does not reuse the visibility decision of another viewer" do
          member = create(:user, organization: proposal.organization)
          create(:member, participatory_space: restricted_process, user: member)
          non_member = create(:user, organization: proposal.organization)

          rendered_for_member = renderer.render(viewer: member, organization: proposal.organization)
          rendered_for_non_member = renderer.render(viewer: non_member, organization: proposal.organization)

          expect(rendered_for_member).to include("editor-mention")
          expect(rendered_for_non_member).not_to include("editor-mention")
          expect(Nokogiri::HTML(rendered_for_non_member).at_css("a")).to be_nil
        end

        context "when the user is a member of the space" do
          before { create(:member, participatory_space: restricted_process, user:) }

          it "renders the mention" do
            expect(subject).to include("editor-mention")
            expect(Nokogiri::HTML(subject).at_css("a")["href"]).to eq(proposal_path)
          end

          it "keeps the reference in editor mode" do
            result = renderer.render(editor: true, viewer: user, organization: proposal.organization)

            expect(Loofah.fragment(result).at_css(%(span[data-type="mentionResource"]))["data-label"]).to eq(title.to_s)
          end

          context "when the user of the request is the viewer" do
            before { RequestStore.store[:current_user] = user }
            after { RequestStore.store[:current_user] = nil }

            it "renders the mention" do
              rendered = described_class.new(content).render(organization: proposal.organization)

              expect(rendered).to include("editor-mention")
            end
          end
        end
      end

      context "when no organization is given" do
        it "does not render the mention" do
          result = described_class.new(content).render

          expect(result).not_to include("editor-mention")
          expect(result).not_to include(title.to_s)
          expect(Nokogiri::HTML(result).at_css("a")).to be_nil
        end

        it "does not render the mention in plain text" do
          result = described_class.new(content).render(plain: true)

          expect(result).not_to include(title.to_s)
        end

        it "keeps the reference in editor mode without exposing the title" do
          result = described_class.new(content).render(editor: true)
          fragment = Loofah.fragment(result)
          span = fragment.at_css(%(span[data-type="mentionResource"]))

          expect(span["data-id"]).to eq(proposal.to_global_id.to_s)
          expect(span["data-label"]).to be_empty
          expect(span.text).to be_empty
          expect(result).not_to include(title.to_s)
          expect(fragment.at_css("a")).to be_nil
        end
      end

      context "when the proposal belongs to another organization" do
        let(:organization) { create(:organization) }
        let(:other_organization) { create(:organization) }
        let(:component) { create(:proposal_component, organization: other_organization) }
        let(:proposal) { create(:proposal, component:) }

        subject { renderer.render(organization:) }

        it "does not render the mention" do
          expect(subject).not_to include("editor-mention")
          expect(Nokogiri::HTML(subject).at_css("a")).to be_nil
        end

        it "does not keep the reference in editor mode" do
          result = renderer.render(editor: true, organization:)

          expect(result).not_to include("mentionResource")
          expect(result).not_to include(proposal.to_global_id.to_s)
        end
      end

      context "when the proposal belongs to the current organization" do
        subject { renderer.render(organization: proposal.organization) }

        it "renders the mention" do
          expect(Nokogiri::HTML(subject).at_css("a")["href"]).to eq(Decidim::ResourceLocatorPresenter.new(proposal).path)
        end
      end
    end
  end
end

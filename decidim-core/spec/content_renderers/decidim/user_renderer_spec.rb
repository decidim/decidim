# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::UserRenderer do
    let(:user) { create(:user, :confirmed) }
    let(:renderer) { described_class.new(content) }
    let(:presenter) { Decidim::UserPresenter.new(user) }
    let(:profile_url) { "http://#{user.organization.host}:#{Capybara.server_port}/en/profiles/#{user.nickname}" }

    context "when content has a valid Decidim::User Global ID" do
      let(:content) { "This text contains a valid Decidim::User Global ID: #{user.to_global_id}" }

      it "renders the mention" do
        expect(renderer.render(organization: user.organization)).to eq(%(This text contains a valid Decidim::User Global ID: <a data-external-link="false" href="#{profile_url}">@#{user.nickname}</a>))
      end
    end

    context "when content has more than one Decidim::User Global ID" do
      let(:content) { "This text contains two valid Decidim::User Global ID: #{user.to_global_id} #{user.to_global_id}" }

      it "renders the two mentions" do
        rendered = renderer.render(organization: user.organization)
        mention = %(<a data-external-link="false" href="#{profile_url}">@#{user.nickname}</a>)
        expect(rendered.scan(mention).length).to eq(2)
      end
    end

    context "when content has an unparsed mention" do
      let(:content) { "This text mentions a non valid user: @unvalid" }

      it "ignores the mention" do
        expect(renderer.render(organization: user.organization)).to eq(content)
      end
    end

    context "when content has an invalid Decidim::User Global ID" do
      let(:content) { "This text contains a invalid gid for removed user: #{user.to_global_id}" }

      before { user.destroy }

      it "removes the Global ID" do
        expect(renderer.render(organization: user.organization)).to eq("This text contains a invalid gid for removed user: ")
      end

      it "does not raises an exception" do
        expect { renderer.render(organization: user.organization) }.not_to raise_error
      end
    end

    context "when content has an invalid Decidim::User Global ID and plain text is rendered" do
      let(:content) { "This text contains a invalid gid for removed user: #{user.to_global_id}" }

      before { user.destroy }

      it "removes the Global ID" do
        expect(renderer.render(plain: true, organization: user.organization)).to eq("This text contains a invalid gid for removed user: ")
      end

      it "does not raise an exception" do
        expect { renderer.render(plain: true, organization: user.organization) }.not_to raise_error
      end
    end

    context "when markdown is rendered" do
      let(:content) { "<p>#{user.to_global_id}</p><p>#{user.to_global_id}</p>" }

      it "ensure regex does not match across multiple gids" do
        rendered = renderer.render(organization: user.organization)
        mention = %(<a data-external-link="false" href="#{profile_url}">@#{user.nickname}</a>)
        expect(rendered.scan(mention).length).to eq(2)
      end
    end

    context "when rendering for editor" do
      let(:content) { "This text contains a valid Decidim::User Global ID: #{user.to_global_id}" }
      let(:mention) { "@#{user.nickname}" }
      let(:label) { mention }

      it "renders the mention wrapper for the editor" do
        expect(renderer.render(editor: true, organization: user.organization)).to eq(
          %(This text contains a valid Decidim::User Global ID: <span data-type="mention" data-id="#{label}" data-label="#{label}">#{label}</span>)
        )
      end
    end

    context "when rendering for editor with a nickname containing HTML special characters" do
      let(:content) { "Mention: #{user.to_global_id}" }

      it "escapes the data-id attribute to prevent XSS" do
        renderer = described_class.new(content)
        allow(renderer).to receive(:render_text).and_return("user<script>alert(1)</script>")

        result = renderer.send(:render_editor, double)

        expect(result).to include("data-id=\"user&lt;script&gt;alert(1)&lt;/script&gt;\"")
        expect(result).to include("data-label=\"user&lt;script&gt;alert(1)&lt;/script&gt;\"")
        expect(result).not_to include("data-id=\"user<script>")
      end
    end

    context "when user GID is inside an anchor tag" do
      let(:content) { "<a href=\"#{user.to_global_id}\">Link to user</a>" }
      let(:profile_path) { Decidim::UserPresenter.new(user).profile_path }

      it "transforms user GID in href to profile path" do
        fragment = Loofah.fragment(renderer.render(organization: user.organization))
        link = fragment.at_css("a")

        expect(link["href"]).to eq(profile_path)
        expect(link.text).to eq("Link to user")
      end
    end

    context "when user GID is inside an anchor tag in editor mode" do
      let(:content) { "<a href=\"#{user.to_global_id}\">Link to user</a>" }
      let(:profile_path) { Decidim::UserPresenter.new(user).profile_path }

      it "transforms user GID in href to profile path in editor mode" do
        fragment = Loofah.fragment(renderer.render(editor: true, organization: user.organization))
        link = fragment.at_css("a")

        expect(link["href"]).to eq(profile_path)
        expect(link.text).to eq("Link to user")
      end
    end

    context "when the user belongs to the current organization" do
      let(:content) { "This text mentions #{user.to_global_id}" }

      it "renders the mention" do
        expect(renderer.render(organization: user.organization)).to eq(
          %(This text mentions <a data-external-link="false" href="#{profile_url}">@#{user.nickname}</a>)
        )
      end
    end

    context "when the organization is only available from the request store" do
      let(:other_organization) { create(:organization) }
      let(:other_user) { create(:user, :confirmed, organization: other_organization) }
      let(:content) { "This text mentions #{other_user.to_global_id} and #{user.to_global_id}" }

      around do |example|
        RequestStore.store[:current_organization] = user.organization
        example.run
      ensure
        RequestStore.store[:current_organization] = nil
      end

      it "renders only the mention of the user of the current organization" do
        rendered = renderer.render

        expect(rendered).to include("@#{user.nickname}")
        expect(rendered).not_to include(other_user.nickname)
      end
    end

    context "when no organization is given" do
      let(:content) { "This text mentions #{user.to_global_id}" }

      it "does not render the mention" do
        expect(renderer.render).to eq("This text mentions ")
      end

      it "does not render the nickname in plain text" do
        expect(renderer.render(plain: true)).to eq("This text mentions ")
      end

      it "does not render the profile path when the GID is inside an attribute" do
        renderer = described_class.new(%(<a href="#{user.to_global_id}">Link to user</a>))
        fragment = Loofah.fragment(renderer.render)

        expect(fragment.at_css("a")["href"]).to be_empty
      end

      it "keeps the reference in editor mode without exposing the nickname" do
        rendered = renderer.render(editor: true)
        span = Loofah.fragment(rendered).at_css(%(span[data-type="mention"]))

        expect(span["data-id"]).to eq(user.to_global_id.to_s)
        expect(span["data-label"]).to be_empty
        expect(span.text).to be_empty
        expect(rendered).not_to include(user.nickname)
      end
    end

    context "when the user belongs to another organization" do
      let(:other_organization) { create(:organization) }
      let(:other_user) { create(:user, :confirmed, organization: other_organization) }
      let(:content) { "This text mentions #{other_user.to_global_id}" }

      it "does not render the mention" do
        expect(renderer.render(organization: user.organization)).to eq("This text mentions ")
      end

      it "does not render the nickname in plain text" do
        expect(renderer.render(plain: true, organization: user.organization)).to eq("This text mentions ")
      end

      it "does not keep the reference in plain text with preserve" do
        expect(renderer.render(plain: true, preserve: true, organization: user.organization)).to eq("This text mentions ")
      end

      it "does not render the profile path when the GID is inside an attribute" do
        renderer = described_class.new(%(<a href="#{other_user.to_global_id}">Link to user</a>))
        fragment = Loofah.fragment(renderer.render(organization: user.organization))

        expect(fragment.at_css("a")["href"]).to be_empty
      end

      it "does not render the mention in editor mode" do
        rendered = renderer.render(editor: true, organization: user.organization)

        expect(rendered).not_to include(%(data-type="mention"))
        expect(rendered).not_to include(other_user.nickname)
      end
    end

    context "when the user is blocked" do
      let(:blocked_user) { create(:user, :confirmed, :blocked, organization: user.organization) }
      let(:content) { "This text mentions #{blocked_user.to_global_id}" }

      it "does not render the mention" do
        expect(renderer.render(organization: user.organization)).to eq("This text mentions ")
      end

      it "does not render the nickname in plain text" do
        expect(renderer.render(plain: true, organization: user.organization)).to eq("This text mentions ")
      end

      it "keeps the reference in plain text with preserve without exposing the nickname" do
        rendered = renderer.render(plain: true, preserve: true, organization: user.organization)

        expect(rendered).to eq("This text mentions #{blocked_user.to_global_id}")
        expect(rendered).not_to include(blocked_user.nickname)
      end

      it "does not render the profile path when the GID is inside an attribute" do
        renderer = described_class.new(%(<a href="#{blocked_user.to_global_id}">Link to user</a>))
        fragment = Loofah.fragment(renderer.render(organization: user.organization))

        expect(fragment.at_css("a")["href"]).to be_empty
      end

      it "keeps the reference in editor mode without exposing the nickname" do
        rendered = renderer.render(editor: true, organization: user.organization)
        span = Loofah.fragment(rendered).at_css(%(span[data-type="mention"]))

        expect(span["data-id"]).to eq(blocked_user.to_global_id.to_s)
        expect(span["data-label"]).to be_empty
        expect(span.text).to be_empty
        expect(rendered).not_to include(blocked_user.nickname)
      end
    end

    context "when the user is deleted" do
      let(:deleted_user) { create(:user, :confirmed, :deleted, organization: user.organization) }
      let(:content) { "This text mentions #{deleted_user.to_global_id}" }

      it "does not render the mention" do
        expect(renderer.render(organization: user.organization)).to eq("This text mentions ")
      end

      it "keeps the reference in plain text with preserve" do
        expect(renderer.render(plain: true, preserve: true, organization: user.organization)).to eq("This text mentions #{deleted_user.to_global_id}")
      end

      it "does not render the reference when preserve is used outside plain text mode" do
        expect(renderer.render(preserve: true, organization: user.organization)).to eq("This text mentions ")
      end

      it "keeps the reference in editor mode without exposing the nickname" do
        rendered = renderer.render(editor: true, organization: user.organization)
        span = Loofah.fragment(rendered).at_css(%(span[data-type="mention"]))

        expect(span["data-id"]).to eq(deleted_user.to_global_id.to_s)
        expect(span["data-label"]).to be_empty
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::ResourceRenderer do
    let(:renderer_class) do
      Class.new(described_class) do
        def regex
          %r{gid://[\w-]+/Decidim::User/\d+}
        end
      end
    end

    let(:user) { create(:user, :confirmed) }
    let(:renderer) { renderer_class.new(content) }
    let(:profile_path) { Decidim::UserPresenter.new(user).profile_path }

    describe "#render" do
      context "when content has a valid resource GID" do
        let(:content) { "User mentioned: #{user.to_global_id}" }

        it "renders the resource mention" do
          rendered = renderer.render(organization: user.organization)
          expect(rendered).to include(user.nickname)
        end
      end

      context "when resource GID is inside a code tag" do
        let(:content) do
          "<code>#{user.to_global_id}</code>"
        end

        it "does not replace resource GID inside code tags" do
          rendered = Loofah.fragment(renderer.render(organization: user.organization))
          code = rendered.at_css("code")

          expect(code.text).to eq(user.to_global_id.to_s)
        end
      end

      context "when resource GID is inside a pre tag" do
        let(:content) do
          "<pre>#{user.to_global_id}</pre>"
        end

        it "does not replace resource GID inside pre tags" do
          rendered = Loofah.fragment(renderer.render(organization: user.organization))
          pre = rendered.at_css("pre")

          expect(pre.text).to eq(user.to_global_id.to_s)
        end
      end

      context "when resource GID is inside an anchor href" do
        let(:content) do
          "<a href=\"#{user.to_global_id}\">User link</a>"
        end

        it "converts resource GID in href to profile path" do
          rendered = Loofah.fragment(renderer.render(organization: user.organization))
          link = rendered.at_css("a")

          expect(link["href"]).to eq(profile_path)
        end
      end

      context "when resource GID is invalid" do
        let(:content) { "Invalid user: gid://app/Decidim::User/999999" }

        it "replaces with tilde notation" do
          rendered = renderer.render(organization: user.organization)
          expect(rendered).to include("~999999")
        end
      end

      context "when no organization is given" do
        let(:content) { "User mentioned: #{user.to_global_id}" }

        it "does not render the resource mention" do
          expect(renderer.render).to eq("User mentioned: ")
        end

        it "does not render the profile path when the GID is inside an attribute" do
          renderer = renderer_class.new(%(<a href="#{user.to_global_id}">User link</a>))
          fragment = Loofah.fragment(renderer.render)

          expect(fragment.at_css("a")["href"]).to be_empty
        end
      end

      context "when the resource belongs to another organization" do
        subject { renderer.render(organization: create(:organization)) }

        let(:content) { "User mentioned: #{user.to_global_id}" }

        it "does not render the resource mention" do
          expect(subject).not_to include(user.nickname)
        end
      end

      context "when the resource is hidden" do
        let(:user) { create(:user, :confirmed, :blocked) }
        let(:content) { "User mentioned: #{user.to_global_id}" }

        it "does not render the resource mention" do
          expect(renderer.render(organization: user.organization)).not_to include(user.nickname)
        end
      end
    end
  end
end

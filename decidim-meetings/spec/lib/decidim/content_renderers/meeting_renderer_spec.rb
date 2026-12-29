# frozen_string_literal: true

require "spec_helper"

module Decidim
  module ContentRenderers
    describe MeetingRenderer do
      let!(:renderer) { Decidim::ContentRenderers::MeetingRenderer.new(content) }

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
          let(:content) { "whatever content with @mentions but no gids." }

          it { is_expected.to eq(content) }
        end

        context "when content has one gid" do
          subject { renderer.render(organization: meeting.organization) }

          let(:meeting) { create(:meeting, :published) }
          let(:content) do
            "This content references meeting #{meeting.to_global_id}."
          end

          it { is_expected.to eq("This content references meeting #{resource_as_html_link(meeting)}.") }
        end

        context "when content has many links" do
          subject { renderer.render(organization: meeting1.organization) }

          let(:component) { create(:meeting_component) }
          let(:meeting1) { create(:meeting, :published, component:) }
          let(:meeting2) { create(:meeting, :published, component:) }
          let(:meeting3) { create(:meeting, :published, component:) }
          let(:content) do
            gid1 = meeting1.to_global_id
            gid2 = meeting2.to_global_id
            gid3 = meeting3.to_global_id
            "This content references the following proposals: #{gid1}, #{gid2} and #{gid3}. Great?I like them!"
          end

          it { is_expected.to eq("This content references the following proposals: #{resource_as_html_link(meeting1)}, #{resource_as_html_link(meeting2)} and #{resource_as_html_link(meeting3)}. Great?I like them!") }
        end

        context "when the meeting title contains HTML" do
          let(:title) { %(Check this meeting"><img src=x onerror=alert(document.cookie)>) }
          let(:meeting) { create(:meeting, :published, title: { en: title }) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }

          it "escapes the title" do
            result = renderer.render(organization: meeting.organization)
            fragment = Loofah.fragment(result)

            expect(result).to include("&lt;img")
            expect(fragment.css("img[onerror]")).to be_empty
            expect(fragment.css('img[src="x"]')).to be_empty
          end
        end

        context "when the meeting is not published" do
          subject { renderer.render(organization: meeting.organization) }

          let(:meeting) { create(:meeting) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }

          it { is_expected.to eq("This content references meeting .") }
        end

        context "when the meeting is hidden by moderation" do
          subject { renderer.render(organization: meeting.organization) }

          let(:meeting) { create(:meeting, :published) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }

          before { create(:moderation, :hidden, reportable: meeting) }

          it { is_expected.to eq("This content references meeting .") }
        end

        context "when the meeting is private and not transparent" do
          subject { renderer.render(organization: meeting.organization) }

          let(:meeting) { create(:meeting, :published, private_meeting: true, transparent: false) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }
          let(:user) { create(:user, organization: meeting.organization) }

          it { is_expected.to eq("This content references meeting .") }

          context "when the viewer is registered in the meeting" do
            subject { renderer.render(organization: meeting.organization, viewer: user) }

            before { create(:registration, meeting:, user:) }

            it { is_expected.to eq("This content references meeting #{resource_as_html_link(meeting)}.") }
          end

          context "when the viewer is not registered in the meeting" do
            subject { renderer.render(organization: meeting.organization, viewer: user) }

            it { is_expected.to eq("This content references meeting .") }
          end
        end

        context "when no organization is given" do
          subject { renderer.render }

          let(:meeting) { create(:meeting, :published) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }

          it { is_expected.to eq("This content references meeting .") }
        end

        context "when the meeting belongs to another organization" do
          subject { renderer.render(organization: create(:organization)) }

          let(:meeting) { create(:meeting, published_at: Time.current) }
          let(:content) { "This content references meeting #{meeting.to_global_id}." }

          it { is_expected.to eq("This content references meeting .") }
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

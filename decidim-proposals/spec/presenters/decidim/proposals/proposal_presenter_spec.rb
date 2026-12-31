# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Proposals
    describe ProposalPresenter, type: :helper do
      subject(:presenter) { described_class.new(proposal) }

      let(:proposal) { build(:proposal, body: content) }

      describe "when content contains urls" do
        let(:content) { <<~EOCONTENT }
          Content with <a href="http://urls.net" onmouseover="alert('hello')">URLs</a> of anchor type and text urls like https://decidim.org.
          And a malicious <a href="javascript:document.cookies">click me</a>
        EOCONTENT
        let(:result) { <<~EORESULT }
          Content with URLs of anchor type and text urls like <a href="https://decidim.org" target="_blank" rel="nofollow noopener noreferrer ugc">https://decidim.org</a>.
          And a malicious click me
        EORESULT

        it "converts all URLs to links and strips attributes in anchors" do
          expect(subject.body(links: true, strip_tags: true)).to eq(result)
        end
      end

      describe "when content contains paragraphs" do
        let(:content) { <<~EOCONTENT }
          Content with

          <p>some</p><p>paragraphs</p><p>with some interesting</p><p>content</p>on the text.
        EOCONTENT
        let(:result) { <<~EORESULT }
          Content with

          some

          paragraphs

          with some interesting

          content

          on the text.
        EORESULT

        it "adds line feeds to paragraphs" do
          expect(subject.body(links: false, strip_tags: true)).to eq(result)
        end
      end

      describe "when content contains an ordered list but not unordered" do
        let(:content) { <<~EOCONTENT }
          Content with

          <ol><li>a</li><li>random</li><li>ordered</li><li>list</li></ol>
        EOCONTENT
        let(:result) { <<~EORESULT }
          Content with

          1. a
          2. random
          3. ordered
          4. list

        EORESULT

        it "adds numberings to ordered lists" do
          expect(subject.body(links: false, strip_tags: true)).to eq(result)
        end
      end

      describe "when content contains an unordered list but not ordered" do
        let(:content) { <<~EOCONTENT }
          Content with

          <ul><li>a</li><li>random</li><li>unordered</li><li>list</li></ul>
        EOCONTENT
        let(:result) { <<~EORESULT }
          Content with

          • a
          • random
          • unordered
          • list

        EORESULT

        it "adds bullet points to unordered lists" do
          expect(subject.body(links: false, strip_tags: true)).to eq(result)
        end
      end

      describe "when content contains paragraphs, ordered and unordered lists" do
        let(:content) { <<~EOCONTENT }
          Content with

          <p>some</p><p>paragraphs,</p><ul><li>unordered</li><li>list</li></ul>
          and a

          <ol><li>random</li><li>ordered</li><li>list</li></ol>
          and then again another

          <ul><li>unordered</li><li>list</li></ul>
        EOCONTENT
        let(:result) { <<~EORESULT }
          Content with

          some

          paragraphs,

          • unordered
          • list

          and a

          1. random
          2. ordered
          3. list

          and then again another

          • unordered
          • list

        EORESULT

        it "adds line feeds to paragraphs, bullet points to unordered lists, and numberings to ordered lists" do
          expect(subject.body(links: false, strip_tags: true)).to eq(result)
        end
      end

      describe "when the body references a blob from another organization" do
        let(:other_organization) { create(:organization) }
        let(:other_blob) { create(:editor_image, organization: other_organization).file.blob }
        let(:content) { %(<p>Image: #{other_blob.to_global_id}</p>) }

        it "does not render the blob URL" do
          expect(subject.body).not_to include("/rails/active_storage/")
        end
      end

      describe "when the body references a blob from a private record of another organization" do
        let(:other_organization) { create(:organization) }
        let(:private_export) { create(:private_export, organization: other_organization) }
        let(:content) { %(<p>File: #{private_export.file.blob.to_global_id}</p>) }

        it "does not render the private download URL" do
          expect(subject.body).not_to include("/private_downloads/")
        end
      end

      describe "when the body references a blob from a private record of the same organization" do
        let(:organization) { create(:organization) }
        let(:proposal) { build(:proposal, component: create(:proposal_component, organization:), body: content) }
        let(:private_export) { create(:private_export, organization:) }
        let(:content) { %(<p>File: #{private_export.file.blob.to_global_id}</p>) }

        it "renders the private download URL" do
          expect(subject.body).to include("/private_downloads/")
          expect(subject.body).not_to include("/rails/active_storage/")
        end
      end

      describe "#versions", versioning: true do
        subject { presenter.versions }

        let(:proposal) { create(:proposal) }

        it { is_expected.to eq(proposal.versions) }

        context "when the proposal has multiple versions" do
          before do
            proposal.update!(body: { en: "Updated body" })
            proposal.reload
          end

          it "eager loads the items of the versions" do
            queries = []
            callback = lambda do |_name, _start, _finish, _id, payload|
              queries << payload[:sql] unless payload[:cached] || payload[:name] == "SCHEMA"
            end

            ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { subject }

            expect(queries.grep(/FROM "decidim_proposals_proposals"/).size).to eq(1)
          end

          it "memoizes the versions" do
            versions = presenter.versions

            expect(presenter.versions).to be(versions)
          end
        end

        context "when proposal has an answer that was not published yet" do
          before do
            proposal.assign_status("accepted")
            proposal.update!(answer: "an answer", answered_at: Time.current)
          end

          it "only consider the first version" do
            expect(subject.count).to eq(1)
          end

          it "does not include status on the version" do
            expect(subject.first.changeset.keys).not_to include("status")
          end
        end

        context "when a proposal's answer gets published" do
          let(:proposal) { create(:proposal) }

          before do
            proposal.assign_status("accepted")
            proposal.update!(answer: "an answer", answered_at: Time.current)
            proposal.update!(status_published_at: Time.current)
          end

          it "only consider two versions" do
            expect(subject.count).to eq(2)
          end

          it "does not include status on the first version" do
            expect(subject.first.changeset.keys).not_to include("decidim_proposals_proposal_status_id")
          end

          it "includes the status and the status_published_at fields in the last version" do
            expect(subject.last.changeset.keys).to include("decidim_proposals_proposal_status_id", "status_published_at")
          end
        end
      end

      describe "#plain_locales" do
        let(:organization) { create(:organization) }
        let(:component) { create(:proposal_component, organization:) }
        let(:proposal) { create(:proposal, :unpublished, component:) }
        let(:blocked_user) { create(:user, :confirmed, :blocked, organization:) }
        let(:other_organization) { create(:organization) }
        let(:other_user) { create(:user, :confirmed, organization: other_organization) }

        def plain(content)
          presenter.plain_locales({ "en" => content }, true)["en"]
        end

        it "keeps the reference to an unpublished proposal so that saving the form does not lose it" do
          expect(plain("Look #{proposal.to_global_id}")).to eq("Look #{proposal.to_global_id}")
        end

        it "keeps the reference to a blocked user without exposing the nickname" do
          content = plain("Hello #{blocked_user.to_global_id}")

          expect(content).to eq("Hello #{blocked_user.to_global_id}")
          expect(content).not_to include(blocked_user.nickname)
        end

        it "removes the reference to a user of another organization" do
          expect(plain("Hello #{other_user.to_global_id}")).to eq("Hello ")
        end

        it "removes the reference to a proposal of another organization" do
          other_component = create(:proposal_component, organization: other_organization)
          other_proposal = create(:proposal, :unpublished, component: other_component)

          expect(plain("Look #{other_proposal.to_global_id}")).to eq("Look ")
        end
      end

      describe "#editor_body" do
        let(:organization) { create(:organization) }
        let(:component) { create(:proposal_component, organization:) }
        let(:proposal) { build(:proposal, body: content, component:) }
        let(:html) do
          <<~HTML
            <p>Paragraph with a user mention #{user.to_global_id} and another user mention #{user2.to_global_id}</p>
          HTML
        end

        let(:editor_html) do
          <<~HTML
            <p>Paragraph with a user mention #{html_mention(user)} and another user mention #{html_mention(user2)}</p>
          HTML
        end
        let(:content) { html }

        include_context "with editor content containing mentions"

        it "converts the mentions to WYSIWYG editor ready elements" do
          expect(subject.editor_body).to eq(editor_html)
        end

        context "when modifying all locales" do
          let(:content) { { en: html, es: html } }

          it "converts the mentions to WYSIWYG editor ready elements" do
            expect(subject.editor_body(all_locales: true)).to eq("en" => editor_html, "es" => editor_html)
          end
        end
      end
    end
  end
end

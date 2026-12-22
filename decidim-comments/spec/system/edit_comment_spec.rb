# frozen_string_literal: true

require "spec_helper"

describe "Edit comments" do
  let!(:organization) { create(:organization) }
  let!(:component) { create(:component, manifest_name: :dummy, organization:) }
  let!(:commentable) { create(:dummy_resource, component:) }
  let!(:user) { create(:user, :confirmed, organization:) }
  let!(:thread_root) { create(:comment, commentable:, author: user) }
  let!(:reply) { create(:comment, commentable: thread_root, root_commentable: commentable, author: user) }
  let!(:target_comment) { create(:comment, commentable: reply, root_commentable: commentable, author: user) }
  let!(:other_user) { create(:user, :confirmed, organization:) }
  let!(:lonely_comment) { create(:comment, commentable:, author: user) }

  let(:resource_path) { resource_locator(commentable).path }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  after do
    expect_no_js_errors
  end

  def edit_comment(comment)
    page.find("#dropdown-trigger-toggle-context-menu-#{comment.id}").click

    within "#dropdown-menu-toggle-context-menu-#{comment.id}" do
      click_on "Edit"
    end

    fill_in "edit_comment_#{comment.id}", with: "This comment has been fixed"
    click_on "Send"
  end

  def toggle_replies(comment)
    page.find("#comment-#{comment.id}-replies-trigger").click
  end

  context "when editing a comment of the thread chain shown by a link to it" do
    before do
      visit "#{resource_path}?commentId=#{target_comment.id}"
    end

    it "renders the thread chain leading to the target comment" do
      expect(page).to have_css("#comment_#{thread_root.id}")
      expect(page).to have_css("#comment_#{reply.id}")
      expect(page).to have_css("#comment_#{target_comment.id}.comment--highlighted[aria-current='true']")
    end

    context "when editing the target comment" do
      it "keeps the comment highlighted" do
        edit_comment(target_comment)

        expect(page).to have_text("This comment has been fixed")
        expect(page).to have_css("#comment_#{target_comment.id}.comment--highlighted[aria-current='true']")
      end
    end

    context "when editing an ancestor comment of the chain" do
      it "keeps the chain rendered below the edited comment" do
        edit_comment(thread_root)

        expect(page).to have_text("This comment has been fixed")
        expect(page).to have_css("#comment-#{thread_root.id}-replies.comment-reply[aria-hidden='false']")
        expect(page).to have_css("#comment_#{reply.id}")
        expect(page).to have_css("#comment_#{target_comment.id}.comment--highlighted")
      end
    end

    context "when a comment of the chain has its own replies" do
      before do
        visit "#{resource_path}?commentId=#{reply.id}"
      end

      it "keeps the chain rendered below the edited ancestor" do
        edit_comment(thread_root)

        within "#comment_#{thread_root.id}" do
          expect(page).to have_text("This comment has been fixed")
        end

        expect(page).to have_css("#comment-#{thread_root.id}-replies.comment-reply[aria-hidden='false'] #comment_#{reply.id}")
        expect(page).to have_css("#comment_#{reply.id}.comment--highlighted[aria-current='true']")
      end
    end
  end

  context "when editing a comment displayed in the comments section" do
    before do
      visit resource_path
      expect(page).to have_css("#comment_#{lonely_comment.id}")
    end

    it "keeps the loaded replies displayed and toggleable after editing their parent" do
      toggle_replies(thread_root)
      expect(page).to have_css("#comment-#{thread_root.id}-replies[aria-hidden='false'] #comment_#{reply.id}")

      edit_comment(thread_root)

      within "#comment_#{thread_root.id}" do
        expect(page).to have_text("This comment has been fixed")
      end

      expect(page).to have_css("#comment-#{thread_root.id}-replies[aria-hidden='false'] #comment_#{reply.id}")

      toggle_replies(thread_root)
      expect(page).to have_css("#comment-#{thread_root.id}-replies[aria-hidden='true']", visible: :all)

      toggle_replies(thread_root)
      expect(page).to have_css("#comment-#{thread_root.id}-replies[aria-hidden='false'] #comment_#{reply.id}")
    end

    context "when the comment had no replies when the page was rendered" do
      it "keeps the control to load the replies added while the page was open" do
        added_reply = create(:comment, commentable: lonely_comment, root_commentable: commentable, author: other_user)

        edit_comment(lonely_comment)

        within "#comment_#{lonely_comment.id}" do
          expect(page).to have_text("This comment has been fixed")
        end

        expect(page).to have_css("#comment-#{lonely_comment.id}-replies-trigger")

        toggle_replies(lonely_comment)

        expect(page).to have_css("#comment-#{lonely_comment.id}-replies[aria-hidden='false'] #comment_#{added_reply.id}")
      end
    end
  end
end

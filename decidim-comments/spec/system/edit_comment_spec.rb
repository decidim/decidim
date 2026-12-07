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

  let(:resource_path) { resource_locator(commentable).path }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
    visit "#{resource_path}?commentId=#{target_comment.id}"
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
      expect(page).to have_css("#comment-#{thread_root.id}-replies.comment-reply:not(.hidden)")
      expect(page).to have_css("#comment_#{reply.id}")
      expect(page).to have_css("#comment_#{target_comment.id}.comment--highlighted")
    end
  end
end

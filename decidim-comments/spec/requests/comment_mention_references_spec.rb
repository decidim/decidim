# frozen_string_literal: true

require "spec_helper"
require "decidim/proposals/test/factories"

describe "Comment body mention references" do
  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, :published, organization:) }
  let(:component) { create(:component, :published, participatory_space: participatory_process) }
  let(:commentable) { create(:dummy_resource, :published, component:) }
  let(:participant) { create(:user, :confirmed, locale: "en", organization:) }
  let(:headers) { { "HOST" => organization.host } }

  let(:proposal_component) { create(:proposal_component, organization:) }
  let(:published_proposal) { create(:proposal, component: proposal_component) }

  before { login_as participant, scope: :user }

  def post_comment(body)
    post(
      "/comments",
      params: { comment: { commentable_gid: commentable.to_signed_global_id.to_s, body:, alignment: 0 } },
      headers:,
      xhr: true
    )
    expect(response).to have_http_status(:ok)
    response.body
  end

  # The rendered comment content (not the avatars or the rest of the page).
  def comment_content(body)
    body[%r{class=\\"editor-content\\">(.*?)<\\/div>}m, 1].to_s
  end

  describe "control" do
    it "renders the mention of a published proposal of the current organization" do
      content = comment_content(post_comment("See #{published_proposal.to_global_id}"))

      expect(content).to include("editor-mention")
      expect(content).to include(Decidim::ResourceLocatorPresenter.new(published_proposal).path)
    end

    it "renders the mention of a user of the current organization" do
      mentioned_user = create(:user, :confirmed, organization:)
      content = comment_content(post_comment("Hello #{mentioned_user.to_global_id}"))
      presenter = Decidim::UserPresenter.new(mentioned_user)

      expect(content).to include(presenter.nickname)
      expect(content).to include(presenter.profile_path)
    end
  end

  describe "security" do
    it "does not render the mention of an unpublished proposal" do
      proposal = create(:proposal, :unpublished, component: proposal_component)
      content = comment_content(post_comment("See #{proposal.to_global_id}"))

      expect(content).not_to include("editor-mention")
      expect(Nokogiri::HTML(content).at_css("a")).to be_nil
    end

    it "does not render the mention of a proposal hidden by moderation" do
      proposal = create(:proposal, :hidden, component: proposal_component)
      content = comment_content(post_comment("See #{proposal.to_global_id}"))

      expect(content).not_to include("editor-mention")
      expect(Nokogiri::HTML(content).at_css("a")).to be_nil
    end

    it "does not render the mention of a proposal in a restricted space" do
      restricted_process = create(:participatory_process, :published, :restricted, organization:)
      component = create(:proposal_component, participatory_space: restricted_process)
      proposal = create(:proposal, component:)
      content = comment_content(post_comment("See #{proposal.to_global_id}"))

      expect(content).not_to include("editor-mention")
      expect(Nokogiri::HTML(content).at_css("a")).to be_nil
    end

    it "does not render the mention of a proposal of another organization" do
      other_component = create(:proposal_component, organization: create(:organization))
      proposal = create(:proposal, component: other_component)
      content = comment_content(post_comment("See #{proposal.to_global_id}"))

      expect(content).not_to include("editor-mention")
      expect(Nokogiri::HTML(content).at_css("a")).to be_nil
    end

    it "does not render the mention of a user of another organization" do
      other_user = create(:user, :confirmed, organization: create(:organization))
      content = comment_content(post_comment("Hello #{other_user.to_global_id}"))
      presenter = Decidim::UserPresenter.new(other_user)

      expect(content).not_to include(other_user.nickname)
      expect(content).not_to include(presenter.profile_path)
      expect(Nokogiri::HTML(content).at_css("a")).to be_nil
    end
  end
end

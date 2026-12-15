# frozen_string_literal: true

require "spec_helper"

describe "Comment body mention references" do
  let(:organization) { create(:organization) }
  let(:participatory_process) { create(:participatory_process, :published, organization:) }
  let(:component) { create(:component, :published, participatory_space: participatory_process) }
  let(:commentable) { create(:dummy_resource, :published, component:) }
  let(:participant) { create(:user, :confirmed, locale: "en", organization:) }
  let(:headers) { { "HOST" => organization.host } }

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
    it "renders the mention of a user of the current organization" do
      mentioned_user = create(:user, :confirmed, organization:)
      content = comment_content(post_comment("Hello #{mentioned_user.to_global_id}"))
      presenter = Decidim::UserPresenter.new(mentioned_user)

      expect(content).to include(presenter.nickname)
      expect(content).to include(presenter.profile_path)
    end
  end

  describe "security" do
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

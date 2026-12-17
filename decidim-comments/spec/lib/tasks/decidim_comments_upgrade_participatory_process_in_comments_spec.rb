# frozen_string_literal: true

require "spec_helper"

describe "rake decidim_comments:upgrade:participatory_process_in_comments", type: :task do
  let(:commentable) { create(:dummy_resource) }
  let!(:comment) { create(:comment, participatory_space: nil, commentable:) }

  it "populates the participatory space" do
    expect(comment.reload.decidim_participatory_space_id).to be_nil
    task.execute
    expect(comment.reload.decidim_participatory_space_id).to eq(commentable.participatory_space.try(:id))
  end
end

# frozen_string_literal: true

class AddRenderFormatToCollaborativeTextSuggestions < ActiveRecord::Migration[8.0]
  def change
    add_column :decidim_collaborative_texts_suggestions, :render_format, :integer
  end
end

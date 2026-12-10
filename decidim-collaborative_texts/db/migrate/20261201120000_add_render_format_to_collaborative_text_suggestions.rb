# frozen_string_literal: true

class AddRenderFormatToCollaborativeTextSuggestions < ActiveRecord::Migration[7.2]
  def change
    add_column :decidim_collaborative_texts_suggestions, :render_format, :integer
  end
end

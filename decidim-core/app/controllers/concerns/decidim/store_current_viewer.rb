# frozen_string_literal: true

module Decidim
  # Stores the user of the current request so the content renderers can decide
  # whether a referenced record is visible to the viewer. The renderers are
  # used from presenters, cells and models that do not have access to the
  # controller.
  module StoreCurrentViewer
    extend ActiveSupport::Concern

    included do
      around_action :with_current_viewer
    end

    private

    def with_current_viewer
      RequestStore.store[:current_user] = respond_to?(:current_user) ? current_user : nil
      yield
    ensure
      RequestStore.store[:current_user] = nil
    end
  end
end

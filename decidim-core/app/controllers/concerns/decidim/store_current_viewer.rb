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
      RequestStore.store[:current_user] = current_viewer
      yield
    ensure
      RequestStore.store[:current_user] = nil
    end

    # The user the content is rendered for. Controllers can override this to
    # supply a viewer resolved from another authentication scope, such as the
    # API user authenticated through a token.
    def current_viewer
      current_user if respond_to?(:current_user)
    end
  end
end

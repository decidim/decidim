# frozen_string_literal: true

require "active_support/concern"

module Decidim
  # A concern that adds logging capability to the given model. Including this
  # allows `Decidim::ActionLog` instances related to this class to properly
  # render.
  #
  # We encourage you to overwrite the `log_presenter_class_for` class method
  # to return your custom presenter for the given log type.
  #
  # Example:
  #
  #     class MyModel < ApplicationRecord
  #       include Decidim::Loggable
  #     end
  module Loggable
    extend ActiveSupport::Concern

    class_methods do
      # Public: Finds the presenter class for the given log type.
      #
      # log - a symbol representing the log type.
      #
      # Returns a Class.
      def log_presenter_class_for(_log)
        Decidim::Log::BasePresenter
      end

      # Public: The associations the log presenters read for the records of this
      # class, in addition to the ones that can be eager loaded together with the
      # polymorphic `resource` association. Models that resolve their path
      # through a parent resource have to declare them here, as they cannot be
      # eager loaded along with the polymorphic association and would be queried
      # once per log.
      #
      # Returns an Array of association names.
      def log_resource_associations
        []
      end
    end
  end
end

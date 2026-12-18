# frozen_string_literal: true

require "graphql"

module Decidim
  module Api
    # graphql 1.12 checks that an interface is attached to an object type with
    # `implements` by looking for "in `implements'" in the backtrace, but Ruby
    # 3.4 prints that frame as "in 'GraphQL::Schema::Object.implements'", so
    # valid types fail to load. This does the same check with
    # Thread::Backtrace::Location#base_label, as graphql 1.13.24 does.
    module GraphqlInterfaceInclusion
      def included(child_class)
        return super unless child_class.is_a?(Class) && child_class < GraphQL::Schema::Object

        from_implements = caller_locations(0, 10).any? do |location|
          location.base_label == "implements" && location.path.end_with?("schema/object.rb")
        end
        raise "Attach interfaces using `implements(#{self})`, not `include(#{self})`" unless from_implements

        # Skip the original method, whose check fails on Ruby 3.4, and call the hooks after it, as it does
        original = GraphqlInterfaceInclusion.instance_method(:included).bind(self).super_method
        original.super_method&.call(child_class)
      end
    end
  end
end

GraphQL::Schema::Interface::DefinitionMethods.prepend(Decidim::Api::GraphqlInterfaceInclusion)

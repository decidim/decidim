# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Api
    describe GraphqlInterfaceInclusion do
      let(:interface) do
        Module.new do
          include GraphQL::Schema::Interface
          graphql_name "GraphqlInterfaceInclusionSpecInterface"
        end
      end

      it "allows attaching an interface with implements" do
        expect do
          Class.new(GraphQL::Schema::Object) do
            graphql_name "GraphqlInterfaceInclusionSpecObject"
          end.implements(interface)
        end.not_to raise_error
      end

      it "allows attaching an interface with implements when the backtrace has the Ruby 3.4 format" do
        # graphql 1.12 reads caller(0, 10) and only knows the "in `implements'" format
        allow(interface).to receive(:caller).and_return(["/gems/graphql/schema/object.rb:1:in 'GraphQL::Schema::Object.implements'"])

        expect do
          Class.new(GraphQL::Schema::Object) do
            graphql_name "GraphqlInterfaceInclusionSpecRuby34Object"
          end.implements(interface)
        end.not_to raise_error
      end

      it "rejects including an interface directly" do
        expect do
          Class.new(GraphQL::Schema::Object).include(interface)
        end.to raise_error(RuntimeError, /Attach interfaces using `implements/)
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Core
    describe AttachableInterface do
      include_context "with a graphql class type"

      # An interface cannot be the query root, so the spec queries a type which implements it, as the models
      # with attachments do.
      let(:type_class) do
        Class.new(Decidim::Api::Types::BaseObject) do
          graphql_name "AttachableTestType"

          implements Decidim::Core::AttachableInterface
        end
      end

      # `fileBlob` is only returned for an admin, so the caller is one here.
      let(:current_user) { create(:user, :admin, :confirmed, organization: current_organization) }
      let(:model) { create(:attachment_collection, collection_for: create(:component, organization: current_organization)) }

      describe "attachments" do
        def table_queries(queries, table)
          queries.select { |sql| sql.include?("FROM \"#{table}\"") }
        end

        def count_queries
          queries = []
          subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| queries << payload[:sql] }
          begin
            yield
          ensure
            ActiveSupport::Notifications.unsubscribe(subscriber)
          end
          queries
        end

        context "when the object has several attachments" do
          let!(:attachments) { create_list(:attachment, 4, :with_image, attachment_collection: model) }
          let(:query) { "{ attachments { id fileBlob { filename } } }" }

          it "reads the rows, their file attachments and their blobs in one query each" do
            queries = count_queries { response }

            expect(table_queries(queries, "decidim_attachments").length).to eq(1)
            expect(table_queries(queries, "active_storage_attachments").length).to eq(1)
            expect(table_queries(queries, "active_storage_blobs").length).to eq(1)
            expect(response["attachments"].length).to eq(4)
          end
        end

        context "when the object is not an ActiveRecord model" do
          # The resolver returns the attachments as they are when they cannot be preloaded.
          let(:model) { OpenStruct.new(attachments: [create(:attachment)]) }
          let(:query) { "{ attachments { id } }" }

          it "returns the attachments" do
            expect(response["attachments"]).to eq([{ "id" => model.attachments.first.id.to_s }])
          end
        end
      end
    end
  end
end

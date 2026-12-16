# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Core
    describe AttachmentCollectionType do
      include_context "with a graphql class type"

      let(:model) { create(:attachment_collection) }

      describe "name" do
        let(:query) { '{ name { translation(locale: "en")}}' }

        it "returns the name field" do
          expect(response["name"]["translation"]).to eq(translated(model.name))
        end
      end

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

        let(:query) { "{ attachments { id } }" }

        context "when the attachment collection has attachments" do
          let!(:attachment) { create(:attachment, :with_image, attachment_collection: model) }

          it "returns the attachment id field" do
            expect(response["attachments"]).to eq([{ "id" => attachment.id.to_s }])
          end
        end

        context "when the collection has several attachments" do
          # `fileBlob` is only returned for an admin, so the caller is one here.
          let(:current_user) { create(:user, :admin, :confirmed, organization: current_organization) }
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
      end

      describe "description" do
        let(:query) { '{ description { translation(locale: "en")}}' }

        it "returns the description field" do
          expect(response["description"]["translation"]).to eq(translated(model.description))
        end
      end

      describe "weight" do
        let(:query) { "{ weight }" }

        it "returns the weight field" do
          expect(response).to eq("weight" => model.weight)
        end
      end

      describe "id" do
        let(:query) { "{ id }" }

        it "returns the id field" do
          expect(response).to eq("id" => model.id.to_s)
        end
      end
    end
  end
end

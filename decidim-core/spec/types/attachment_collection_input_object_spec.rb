# frozen_string_literal: true

require "spec_helper"
require "decidim/api/test"

module Decidim
  module Core
    describe AttachmentCollectionInputObject, type: :graphql do
      include_context "with a graphql class mutation"

      # The input object has no query root of its own, so it is checked through the mutation which uses it:
      # `prepare` runs when the arguments are prepared, before the mutation resolves.
      let!(:type_class) { Decidim::Core::CreateAttachmentType }
      let(:root_klass) { Decidim::Api::MutationType }
      let!(:model) { create(:participatory_process) }
      let(:user_type) { :admin }
      let(:query) { %(mutation($input: CreateAttachmentInput!) { createAttachment(input: $input) { id } }) }
      let(:variables) do
        {
          input: {
            attributes: {
              title: { "en" => "title" },
              description: { "en" => "description" },
              file: nil,
              collection:
            }
          }
        }
      end
      let(:collection) { {} }

      it "reports that neither value was given" do
        expect { response }.to raise_error(Decidim::Api::Errors::ValidationError, /Either id or key needs to be provided/)
      end

      context "when the key is an empty string" do
        let(:collection) { { key: "" } }

        # An empty key is a value the caller sent, so it is reported as empty rather than as a missing key.
        it "reports the key as empty" do
          expect { response }.to raise_error(Decidim::Api::Errors::ValidationError, /The key cannot be empty/)
        end
      end

      context "when both values are given" do
        let(:collection) { { id: 1, key: "the-key" } }

        it "reports that only one of them can be used" do
          expect { response }.to raise_error(Decidim::Api::Errors::ValidationError, /Only one of id or key can be provided at a time/)
        end
      end

      context "when the key does not exist on the record" do
        let(:collection) { { key: "unknown-key" } }

        it "reports the collection as not found" do
          expect { response }.to raise_error(Decidim::Api::Errors::NotFoundError, /Key not found within the record's collections/)
        end
      end
    end
  end
end

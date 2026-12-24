# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Admin
    describe NewslettersHelper do
      let(:organization) { create(:organization) }
      let(:current_user) { create(:user, :admin, :confirmed, organization:) }

      before do
        allow(view).to receive(:current_organization).and_return(organization)
        allow(view).to receive(:current_user).and_return(current_user)
        allow(view).to receive(:current_locale).and_return(I18n.locale)

        # Associations eager loaded by the participatory spaces query, unrelated to this spec.
        # ::Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::ParticipatoryProcess", association: :hero_image_attachment
        # ::Bullet.add_safelist type: :unused_eager_loading, class_name: "Decidim::ParticipatoryProcess", association: :active_phase
        # ::Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :variant_records
        # ::Bullet.add_safelist type: :unused_eager_loading, class_name: "ActiveStorage::Blob", association: :preview_image_attachment
      end

      def organization_queries(&)
        queries = []
        callback = lambda do |_name, _start, _finish, _id, payload|
          sql = payload[:sql]
          queries << sql if sql&.match?(/decidim_organizations/)
        end

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)
        queries
      end

      describe "organization_participatory_space" do
        let(:spaces) { create_list(:participatory_process, 3, organization:) }
        let(:other_organization) { create(:organization) }

        before do
          spaces.each do |space|
            create(:participatory_process_user_role, user: current_user, participatory_process: space, role: "admin")
          end
        end

        it "eager loads the organization for all the spaces" do
          result = helper.organization_participatory_space("participatory_processes")

          expect(result.size).to eq(3)
          expect(result.map { |space| space.association(:organization).loaded? }).to all(be(true))
        end

        it "excludes the published spaces of other organizations" do
          foreign_space = create(:participatory_process, organization: other_organization)

          result = helper.organization_participatory_space("participatory_processes")

          expect(result).not_to include(foreign_space)
          expect(result.map(&:organization)).to all(eq(organization))
        end

        it "does not query the organization for each space the user can admin" do
          queries = organization_queries do
            helper.organization_participatory_space("participatory_processes").each do |space|
              space.admins.exists?(id: current_user.id)
            end
          end

          expect(queries.size).to eq(1)
        end
      end
    end
  end
end

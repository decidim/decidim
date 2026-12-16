# frozen_string_literal: true

require "spec_helper"

module Decidim::Core
  describe Engine do
    it_behaves_like "clean engine"

    describe "initializers" do
      let(:initializer_name) { nil }
      let(:initializer) { described_class.initializers.find { |i| i.name == initializer_name } }

      context "when running the 'decidim_core.ssl_and_hsts' initializer" do
        let(:initializer_name) { "decidim_core.ssl_and_hsts" }

        before do
          allow(Decidim.config).to receive(:force_ssl).and_return(decidim_force_ssl)
          initializer.run
        end

        after do
          Rails.application.config.force_ssl = false
        end

        context "when Decidim.config.force_ssl is true" do
          let(:decidim_force_ssl) { true }

          it "configures the force_ssl according to the Decidim setting" do
            expect(Rails.application.config.force_ssl).to be(true)
          end
        end

        context "when Decidim.config.force_ssl is false" do
          let(:decidim_force_ssl) { false }

          it "configures the force_ssl according to the Decidim setting" do
            expect(Rails.application.config.force_ssl).to be(false)
          end
        end
      end

      context "when running the 'decidim_core.session_store' initializer" do
        let(:initializer_name) { "decidim_core.session_store" }
        let(:decidim_force_ssl) { false }
        let(:decidim_expire_session_after) { 30.minutes }
        let(:app) { Rails.application }

        around do |example|
          current_store = Rails.application.config.session_store
          current_options = Rails.application.config.session_options
          Rails.application.config.remove_instance_variable(:@session_store)
          example.run
          Rails.application.config.session_store current_store, **current_options
        end

        before do
          allow(Decidim.config).to receive(:force_ssl).and_return(decidim_force_ssl)
          allow(Decidim.config).to receive(:expire_session_after).and_return(decidim_expire_session_after)
        end

        context "when the session store has not been configured" do
          before { initializer.run(app) }

          after do
            Rails.application.config.force_ssl = false
            Rails.application.config.expire_session_after = 30.minutes
          end

          context "when Decidim.config.force_ssl is true" do
            let(:decidim_force_ssl) { true }

            it "configures the session cookie store with the secure flag" do
              expect(Rails.application.config.session_store).to eq(ActionDispatch::Session::ActiveRecordStore)
              expect(Rails.application.config.session_options).to eq(
                secure: true,
                httponly: true,
                key: "_decidim_session_id",
                same_site: :lax,
                expire_after: 30.minutes,
                secure_session_only: true
              )
            end
          end

          context "when Decidim.config.force_ssl is false" do
            let(:decidim_force_ssl) { false }

            it "configures the session cookie store without the secure flag" do
              expect(Rails.application.config.session_store).to eq(ActionDispatch::Session::ActiveRecordStore)
              expect(Rails.application.config.session_options).to eq(
                secure: false,
                httponly: true,
                key: "_decidim_session_id",
                same_site: :lax,
                expire_after: 30.minutes,
                secure_session_only: true
              )
            end
          end

          context "when expire session after is set to a custom amount" do
            let(:decidim_expire_session_after) { 1.hour }

            it "configures the session cookie store with the correct expire after value" do
              expect(Rails.application.config.session_store).to eq(ActionDispatch::Session::ActiveRecordStore)
              expect(Rails.application.config.session_options).to eq(
                secure: false,
                httponly: true,
                key: "_decidim_session_id",
                same_site: :lax,
                expire_after: 1.hour,
                secure_session_only: true
              )
            end
          end
        end

        context "when the session store has already been configured" do
          before do
            Rails.application.config.session_store :cache_store, expire_after: 36.minutes
          end

          it "does not reconfigure it" do
            deprecator = instance_double(ActiveSupport::Deprecation, warn: nil)
            allow(Decidim).to receive(:deprecator).and_return(deprecator)

            initializer.run(app)

            expect(Rails.application.config.session_store).to eq(ActionDispatch::Session::CacheStore)
            expect(Rails.application.config.session_options).to eq(expire_after: 36.minutes)
          end
        end
      end

      context "when running the 'decidim_core.session_store_override' initializer" do
        let(:initializer_name) { "decidim_core.session_store_override" }
        let(:session_record) { ActiveRecord::SessionStore::Session.create!(session_id: "session-store-override-spec", data: { "foo" => "bar" }) }
        # `data` is memoized in the instance, so a new instance is needed to check what was stored
        let(:persisted_record) { ActiveRecord::SessionStore::Session.find_by(session_id: session_record.session_id) }

        before { initializer.run }

        it "marks the data as changed when different data is assigned" do
          session_record.data = { "foo" => "baz" }

          expect(session_record).to be_changed
        end

        it "marks the data as changed when the data structure changes" do
          session_record.data = { "foo" => { "bar" => "baz" } }

          expect(session_record).to be_changed
        end

        context "with nested session data" do
          let(:session_record) { ActiveRecord::SessionStore::Session.create!(session_id: "session-store-override-spec", data: { "foo" => { "bar" => "baz" } }) }

          it "marks the data as changed when a nested value changes" do
            session_record.data = { "foo" => { "bar" => "qux" } }

            expect(session_record).to be_changed
          end

          it "does not mark the data as changed when the nested data is identical" do
            session_record.data = { "foo" => { "bar" => "baz" } }

            expect(session_record).not_to be_changed
          end
        end

        it "saves the changed data" do
          session_record.data = { "foo" => "baz" }
          session_record.save!

          expect(persisted_record.data).to eq({ "foo" => "baz" })
        end

        it "does not mark the data as changed when the assigned data is identical" do
          session_record.data = { "foo" => "bar" }

          expect(session_record).not_to be_changed
        end

        context "when the same data object is modified in place" do
          # This is the case the override is needed for: the session store reassigns the hash
          # it read from the record, so the implementation shipped by activerecord-session_store
          # compares it with itself and never marks the record as changed, which means the
          # session is never saved. See https://github.com/rails/activerecord-session_store/issues/236

          it "marks the data as changed" do
            session_record.data["foo"] = "baz"
            session_record.data = session_record.data

            expect(session_record).to be_changed
          end

          it "saves the modified data" do
            session_record.data["foo"] = "baz"
            session_record.data = session_record.data
            session_record.save!

            expect(persisted_record.data).to eq({ "foo" => "baz" })
          end
        end
      end

      context "when running the 'decidim_core.param_filtering' initializer" do
        let(:initializer_name) { "decidim_core.param_filtering" }
        let(:app) { Rails.application }
        let(:filter) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters) }

        before { initializer.run(app) }

        it "filters the credentials key, which the partial `_key` match does not cover" do
          expect(filter.filter({ "api_user" => { "key" => "dummykey123456", "secret" => "decidim123456789" } })).to eq(
            { "api_user" => { "key" => "[FILTERED]", "secret" => "[FILTERED]" } }
          )
        end

        it "filters an uploaded file, which is named by the multipart part index and not by a name" do
          uploaded = ActionDispatch::Http::UploadedFile.new(
            filename: "personal-name-with-iban.jpg",
            type: "image/jpeg",
            tempfile: StringIO.new("the file contents")
          )
          filtered = filter.filter({ "0" => uploaded })

          expect(filtered["0"].original_filename).to eq("[FILTERED]")
          expect(filtered["0"].headers).to eq("[FILTERED]")
          expect(uploaded.original_filename).to eq("personal-name-with-iban.jpg")
        end
      end
    end

    describe "decidim_core.authorization_transfer" do
      include_context "authorization transfer"

      let(:component) { create(:component, organization:) }
      let(:coauthorables) { build_list(:dummy_resource, 5, component:) }
      let(:likeables) { build_list(:dummy_resource, 10, component:) }
      let(:amendable) { build(:dummy_resource, component:) }
      let(:emendation) { build(:dummy_resource, component:) }
      let(:original_records) do
        {
          amendments: create_list(:amendment, 3, amendable:, emendation:, amender: original_user),
          coauthorships: coauthorables.map { |coauthorable| create(:coauthorship, coauthorable:, author: original_user) },
          likes: likeables.map { |likeable| create(:like, resource: likeable, author: original_user) }
        }
      end
      let(:transferred_amendments) { Decidim::Amendment.where(amender: target_user).order(:id) }
      let(:transferred_coauthorships) { Decidim::Coauthorship.where(author: target_user).order(:id) }
      let(:transferred_likes) { Decidim::Like.where(author: target_user).order(:id) }

      it "handles authorization transfer correctly" do
        expect(transferred_amendments.count).to eq(3)
        expect(transferred_coauthorships.count).to eq(5)
        expect(transferred_likes.count).to eq(10)
        expect(transfer.records.count).to eq(18)
        expect(transferred_resources).to eq(transferred_amendments + transferred_coauthorships + transferred_likes)
      end
    end

    it "loads engine mailer previews" do
      expect(ActionMailer::Preview.all).to include(Decidim::DeviseMailerPreview)
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim::ParticipatoryProcesses
  describe Admin::DuplicateParticipatoryProcess do
    subject { described_class.new(form, participatory_process) }

    let(:organization) { create(:organization) }
    let(:current_user) { create(:user, organization:) }
    let(:participatory_process_group) { create(:participatory_process_group, organization:, taxonomies: [taxonomy]) }
    let(:taxonomy) { create(:taxonomy, with_parent, organization:) }
    let(:errors) { double.as_null_object }
    let!(:participatory_process) { create(:participatory_process, :with_phases) }
    let!(:content_block) { create(:content_block, manifest_name: :hero, organization: participatory_process.organization, scope_name: :participatory_process_homepage, scoped_resource_id: participatory_process.id) }
    let!(:component) { create(:component, manifest_name: :dummy, participatory_space: participatory_process) }
    let(:form) do
      instance_double(
        Admin::ParticipatoryProcessDuplicateForm,
        invalid?: invalid,
        title: { en: "title" },
        slug: "duplicated-slug",
        duplicate_phases?: duplicate_phases,
        duplicate_components?: duplicate_components,
        current_user:
      )
    end

    let(:invalid) { false }
    let(:duplicate_phases) { false }
    let(:duplicate_components) { false }

    context "when the form is not valid" do
      let(:invalid) { true }

      it "broadcasts invalid" do
        expect { subject.call }.to broadcast(:invalid)
      end
    end

    context "when there is a trashed space with the same slug" do
      let!(:trashed_space) { create(:participatory_process, :trashed, :open, slug: "duplicated-slug", organization:) }

      let(:form) do
        Admin::ParticipatoryProcessDuplicateForm.from_params({
                                                               title: { en: "title" },
                                                               slug: "duplicated-slug",
                                                               duplicate_phases?: duplicate_phases,
                                                               duplicate_components?: duplicate_components
                                                             })
                                                .with_context({
                                                                current_user:,
                                                                current_organization: organization
                                                              })
      end

      it "broadcasts invalid" do
        expect { subject.call }.to broadcast(:invalid)
        expect(form.errors[:slug]).not_to be_empty
      end
    end

    context "when everything is ok" do
      it "duplicates a participatory process" do
        expect { subject.call }.to change(Decidim::ParticipatoryProcess, :count).by(1)

        old_participatory_process = Decidim::ParticipatoryProcess.first
        new_participatory_process = Decidim::ParticipatoryProcess.last

        expect(new_participatory_process.slug).to eq("duplicated-slug")
        expect(new_participatory_process.title["en"]).to eq("title")
        expect(new_participatory_process).not_to be_published
        expect(new_participatory_process.organization).to eq(old_participatory_process.organization)
        expect(new_participatory_process.subtitle).to eq(old_participatory_process.subtitle)
        expect(new_participatory_process.description).to eq(old_participatory_process.description)
        expect(new_participatory_process.short_description).to eq(old_participatory_process.short_description)
        expect(new_participatory_process.promoted).to eq(old_participatory_process.promoted)
        expect(new_participatory_process.developer_group).to eq(old_participatory_process.developer_group)
        expect(new_participatory_process.local_area).to eq(old_participatory_process.local_area)
        expect(new_participatory_process.target).to eq(old_participatory_process.target)
        expect(new_participatory_process.participatory_scope).to eq(old_participatory_process.participatory_scope)
        expect(new_participatory_process.meta_scope).to eq(old_participatory_process.meta_scope)
        expect(new_participatory_process.end_date).to eq(old_participatory_process.end_date)
        expect(new_participatory_process.participatory_process_group).to eq(old_participatory_process.participatory_process_group)
        expect(new_participatory_process.access_mode).to eq(old_participatory_process.access_mode)
        expect(new_participatory_process.taxonomies).to eq(old_participatory_process.taxonomies)
      end

      it "broadcasts ok" do
        expect { subject.call }.to broadcast(:ok)
      end

      it "traces the action", versioning: true do
        expect(Decidim.traceability)
          .to receive(:perform_action!)
          .with("duplicate", Decidim::ParticipatoryProcess, current_user)
          .and_call_original
        expect { subject.call }.to change(Decidim::ActionLog, :count)
        action_log = Decidim::ActionLog.last
        expect(action_log.action).to eq("duplicate")
        expect(action_log.version).to be_present
      end

      describe "landing page content blocks" do
        let(:original_image) { Decidim::Dev.test_file("city.jpeg", "image/jpeg") }

        before do
          content_block.images_container.background_image.purge
          content_block.images_container.background_image = original_image
          content_block.save
          content_block.reload
        end

        it "duplicates a participatory_process and the content_block with its attachments" do
          expect { subject.call }.to change(Decidim::ContentBlock, :count).by(1)

          old_block = Decidim::ContentBlock.unscoped.first
          new_block = Decidim::ContentBlock.unscoped.last
          last_process = Decidim::ParticipatoryProcess.last

          expect(new_block.scope_name).to eq(old_block.scope_name)
          expect(new_block.manifest_name).to eq(old_block.manifest_name)
          # published_at is set in content_block factory
          expect(new_block.published_at).not_to be_nil
          expect(new_block.scoped_resource_id).to eq(last_process.id)
          expect(new_block.attachments.length).to eq(1)
          expect(new_block.attachments.first.name).to eq("background_image")
          expect(new_block.images_container.attached_uploader(:background_image).url).not_to be_nil
        end
      end
    end

    describe "query efficiency" do
      def duplicate(slug)
        duplicate_form = instance_double(
          Admin::ParticipatoryProcessDuplicateForm,
          invalid?: false,
          title: { en: "title" },
          slug:,
          duplicate_phases?: false,
          duplicate_components?: false,
          current_user:
        )

        described_class.new(duplicate_form, participatory_process).call
      end

      def organization_queries
        queries = []
        callback = lambda do |_name, _start, _finish, _id, payload|
          sql = payload[:sql]
          queries << sql if sql&.match?(/FROM "decidim_organizations"/)
        end

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

        queries
      end

      def attachment_queries
        queries = []
        callback = lambda do |_name, _start, _finish, _id, payload|
          sql = payload[:sql]
          next unless sql&.match?(/SELECT .*FROM "decidim_content_block_attachments"/)

          # The per attachment lookups done while saving the duplicated block are
          # single record queries that cannot be eager loaded, so only the
          # association loads are counted here.
          queries << sql unless sql.match?(/"name" =/)
        end

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

        queries
      end

      it "eager loads the organization instead of querying it per content block" do
        # Resolve the lazily created records outside of the measured blocks, so
        # that only the queries done by the command are counted.
        participatory_process
        current_user

        create_list(:content_block, 2, organization: participatory_process.organization, scope_name: :participatory_process_homepage, scoped_resource_id: participatory_process.id)
        few_queries = organization_queries { duplicate("process-1") }

        create_list(:content_block, 2, organization: participatory_process.organization, scope_name: :participatory_process_homepage, scoped_resource_id: participatory_process.id)
        many_queries = organization_queries { duplicate("process-2") }

        expect(many_queries.size).to eq(few_queries.size)
      end

      it "eager loads the attachments instead of querying them per content block" do
        participatory_process
        current_user

        create_list(:content_block, 2, organization: participatory_process.organization, scope_name: :participatory_process_homepage, scoped_resource_id: participatory_process.id)
        few_queries = attachment_queries { duplicate("process-3") }

        create_list(:content_block, 2, organization: participatory_process.organization, scope_name: :participatory_process_homepage, scoped_resource_id: participatory_process.id)
        many_queries = attachment_queries { duplicate("process-4") }

        expect(many_queries.size).to eq(few_queries.size)
      end
    end

    context "when duplicate_phases exists" do
      let(:duplicate_phases) { true }

      it "duplicates a participatory process and the phases" do
        expect { subject.call }.to change(Decidim::ParticipatoryProcessPhase, :count).by(1)
        expect(Decidim::ParticipatoryProcessPhase.distinct.pluck(:decidim_participatory_process_id).count).to eq 2

        old_participatory_process_phase = Decidim::ParticipatoryProcessPhase.first
        new_participatory_process_phase = Decidim::ParticipatoryProcessPhase.last

        expect(new_participatory_process_phase.title).to eq(old_participatory_process_phase.title)
        expect(new_participatory_process_phase.description).to eq(old_participatory_process_phase.description)
        expect(new_participatory_process_phase.end_date).to eq(old_participatory_process_phase.end_date)
        expect(new_participatory_process_phase.start_date).to eq(old_participatory_process_phase.start_date)
      end
    end

    context "when duplicate_components exists" do
      let(:duplicate_components) { true }

      it "duplicates a participatory process and the components" do
        dummy_hook = proc {}
        component.manifest.on :duplicate, &dummy_hook
        expect(dummy_hook).to receive(:call).with({ new_component: an_instance_of(Decidim::Component), old_component: component })

        expect { subject.call }.to change(Decidim::Component, :count).by(1)

        last_participatory_process = Decidim::ParticipatoryProcess.last
        last_component = Decidim::Component.reorder(:id).last

        expect(last_component.participatory_space).to eq(last_participatory_process)
        expect(last_component.name).to eq(component.name)
        expect(last_component.settings.attributes.except("dummy_global_translatable_text")).to eq(component.settings.attributes.except("dummy_global_translatable_text"))
        expect(last_component.settings.attributes["dummy_global_translatable_text"]).to include(component.settings.attributes["dummy_global_translatable_text"])
        expect(last_component.phase_settings.keys).not_to eq(component.phase_settings.keys)
        expect(last_component.phase_settings.values).not_to eq(component.phase_settings.values)
      end
    end
  end
end

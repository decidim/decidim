# frozen_string_literal: true

require "spec_helper"

module Decidim::Meetings
  describe CloseMeetingReminderGenerator do
    subject { described_class.new }

    let(:manifest) do
      double(
        settings: double(
          attributes: {
            reminder_times: double(default: intervals)
          }
        )
      )
    end
    let(:intervals) { [3.days, 7.days] }
    let(:organization) { create(:organization) }
    let(:participatory_space) { create(:participatory_process, organization:) }
    let!(:component) { create(:component, :published, manifest_name: "meetings", participatory_space:) }
    let(:user) { create(:user, :confirmed, :admin, organization:, email: "user@example.org") }
    let!(:meeting) { create(:meeting, :published, component:, author: user, start_time:, end_time:, closed_at:) }
    let(:closed_at) { nil }

    before do
      # Components are processed one by one, and the official meeting factory reads their
      # organization through the polymorphic participatory space, which cannot be eager loaded.
      ::Bullet.add_safelist :type => :n_plus_one_query, :class_name => "Decidim::Component", :association => :participatory_space

      allow(Decidim.reminders_registry).to receive(:for).with(:close_meeting).and_return(manifest)
    end

    describe "#generate" do
      context "when there is a past meeting without a report in the last 3 days" do
        let(:start_time) { 4.days.ago }
        let(:end_time) { 3.days.ago }

        context "and the meeting is closed" do
          let(:closed_at) { 2.days.ago }

          it "does not send the reminder" do
            expect { subject.generate }.not_to change(Decidim::Reminder, :count)
            expect { subject.generate }.not_to have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
          end
        end

        context "and the user meeting is not closed" do
          it "sends reminder" do
            expect { subject.generate }.to change(Decidim::Reminder, :count).by(1).and have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
          end
        end

        context "and the official meeting is not closed" do
          let(:other_organization) { create(:organization) }
          let!(:user) { create(:user, :admin, organization:, email: "user@example.org") }
          let!(:other_admin) { create(:user, :admin, organization: other_organization, email: "user@example.org") }
          let!(:meeting) { create(:meeting, :published, :official, component:, start_time:, end_time:, closed_at:) }

          it "sends reminder" do
            expect { subject.generate }.to change(Decidim::Reminder, :count).by(1).and have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
          end

          context "and there are space admins" do
            context "and space admin is Participatory Process" do
              let(:participatory_space) { create(:participatory_process, organization:) }
              let!(:process_admin) { create(:process_admin, participatory_process: participatory_space) }

              it "sends reminder" do
                expect { subject.generate }.to change(Decidim::Reminder, :count).by(2).and have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob).twice
              end
            end

            context "and space admin is Assembly" do
              let(:participatory_space) { create(:assembly, organization:) }
              let!(:process_admin) { create(:assembly_admin, assembly: participatory_space) }

              it "sends reminder" do
                expect { subject.generate }.to change(Decidim::Reminder, :count).by(2).and have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob).twice
              end
            end
          end
        end
      end

      context "when there is a past meeting without a report in the last 7 days" do
        let(:start_time) { 8.days.ago }
        let(:end_time) { 7.days.ago }

        context "when the meeting is closed" do
          let(:closed_at) { 2.days.ago }

          it "does not send the reminder" do
            expect { subject.generate }.not_to change(Decidim::Reminder, :count)
            expect { subject.generate }.not_to have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
            expect(Decidim::Reminder.first).to be_nil
          end
        end

        context "when the meeting is not closed" do
          it "sends reminder" do
            expect { subject.generate }.to change(Decidim::Reminder, :count).by(1).and have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
            expect(Decidim::Reminder.first.records.count).to eq(1)
          end
        end
      end

      context "when the meeting is in the past but end date does not correspond to the interval" do
        let(:start_time) { 10.days.ago }
        let(:end_time) { 9.days.ago }

        it "does not send the reminder" do
          expect { subject.generate }.not_to change(Decidim::Reminder, :count)
          expect { subject.generate }.not_to have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
          expect(Decidim::Reminder.first).to be_nil
        end
      end

      context "when the reminder exists" do
        let!(:reminder) { create(:reminder, user:, component:) }
        let(:start_time) { 4.days.ago }
        let(:end_time) { 3.days.ago }

        it "sends existing reminder" do
          expect { subject.generate }.not_to change(Decidim::Reminder, :count)
          expect { subject.generate }.to have_enqueued_job(Decidim::Meetings::SendCloseMeetingReminderJob)
        end
      end

      context "when the meeting is official and the space has admins" do
        let(:intervals) { [3.days] }
        let(:start_time) { 4.days.ago }
        let(:end_time) { 3.days.ago }
        let!(:meeting) { create(:meeting, :published, :official, component:, start_time:, end_time:, closed_at:) }

        def count_queries
          queries = []
          callback = lambda do |_name, _start, _finish, _id, payload|
            queries << payload[:sql] unless payload[:name] == "SCHEMA"
          end

          ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }

          queries
        end

        # Only the users loaded through the user roles, so the organization admins
        # query does not interfere with the count.
        def user_queries(queries)
          queries.grep(/FROM "decidim_users" WHERE .*"decidim_users"\."id"/)
        end

        def create_admin_roles(count, space)
          count.times.collect do
            create(
              :participatory_process_user_role,
              participatory_process: space,
              role: "admin",
              user: create(:user, organization: space.organization)
            )
          end
        end

        it "eager loads the users instead of querying them per user role" do
          create_admin_roles(1, participatory_space)
          few = count_queries { described_class.new.generate }

          create_admin_roles(3, participatory_space)
          many = count_queries { described_class.new.generate }

          expect(user_queries(many).size).to eq(user_queries(few).size)
        end

        it "uses the admins of each component's own participatory space" do
          other_space = create(:participatory_process, organization:)
          other_component = create(:component, :published, manifest_name: "meetings", participatory_space: other_space)
          create(:meeting, :published, :official, component: other_component, start_time:, end_time:)

          first_admin = create_admin_roles(1, participatory_space).first.user
          second_admin = create_admin_roles(1, other_space).first.user

          subject.generate

          expect(Decidim::Reminder.pluck(:decidim_user_id, :decidim_component_id)).to contain_exactly(
            [first_admin.id, component.id],
            [second_admin.id, other_component.id]
          )
        end
      end
    end
  end
end

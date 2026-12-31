# frozen_string_literal: true

require "spec_helper"

module Decidim::Meetings
  describe Admin::ExportMeetingRegistrations do
    subject { described_class.new(meeting, format, user) }

    let(:meeting) { create(:meeting) }
    let(:format) { "CSV" }
    let(:user) { create(:user, :admin) }

    context "when everything is ok" do
      it "exports the meeting registrations" do
        exporter_double = double(export: true)
        class_double = double(new: exporter_double)
        allow(Decidim::Exporters)
          .to receive(:find_exporter)
          .with(format)
          .and_return(class_double)

        expect { subject.call }.not_to raise_error
      end

      it "traces the action", versioning: true do
        expect(Decidim.traceability)
          .to receive(:perform_action!)
          .with(:export_registrations, meeting, user)
          .and_call_original

        expect { subject.call }.to change(Decidim::ActionLog, :count)
        action_log = Decidim::ActionLog.last
        expect(action_log.version).to be_present
      end
    end

    context "when the participants filled in the registration form" do
      let(:meeting) { create(:meeting, :with_registrations_enabled) }
      let(:questionnaire) { meeting.questionnaire }
      let(:question) { create(:questionnaire_question, questionnaire:, position: 0) }
      let(:participants) { create_list(:user, 2, organization: meeting.organization) }

      before { participants.each { |participant| register(participant, "Response of #{participant.nickname}") } }

      def register(participant, value)
        create(:registration, meeting:, user: participant)
        create(:response, questionnaire:, question:, user: participant, value:)
      end

      def export(meeting)
        JSON.parse(described_class.call(meeting, "JSON", user)[:ok].read)
      end

      def count_queries(&)
        count = 0
        callback = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name] == "SCHEMA" }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)
        count
      end

      it "exports the latest submission of each participant" do
        old_submission = create(:submission, questionnaire:, user: participants.first, session_token: "legacy", created_at: 1.day.ago)
        create(:response, questionnaire:, question:, user: participants.first, submission: old_submission, value: "Old response")

        responses = export(meeting).to_h { |row| [row["user"]["email"], row["registration_form_responses"]["1. #{translated(question.body)}"]] }
        expect(responses).to eq(participants.to_h { |participant| [participant.email, "Response of #{participant.nickname}"] })
      end

      it "exports a participant without a submission" do
        registration = create(:registration, meeting:)

        row = export(meeting).find { |exported| exported["id"] == registration.id }
        expect(row["registration_form_responses"]).to include("Response ID" => nil, "User status" => "Unregistered")
      end

      it "does not increase the number of queries when there are more registrations" do
        export(Meeting.find(meeting.id))
        queries = count_queries { export(Meeting.find(meeting.id)) }
        create_list(:user, 3, organization: meeting.organization).each { |participant| register(participant, "Another response") }

        expect(count_queries { export(Meeting.find(meeting.id)) }).to eq(queries)
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim::Meetings
  describe Meeting do
    subject { meeting }

    let(:address) { Faker::Lorem.sentence(word_count: 3) }
    let(:meeting) { build(:meeting, address:) }

    it { is_expected.to be_valid }
    it { is_expected.to be_versioned }
    it { is_expected.to act_as_paranoid }

    include_examples "has component"
    include_examples "has reference"
    include_examples "resourceable"
    include_examples "reportable"
    include_examples "has comments availability attributes"

    context "when it has taxonomies" do
      subject { create(:meeting) }
      include_examples "has taxonomies"
    end

    it "has an association with one agenda" do
      subject.agenda = build_stubbed(:agenda)
      expect(subject.agenda).to be_present
    end

    it "has an association of invites" do
      subject.invites << build_stubbed(:invite)
      subject.invites << build_stubbed(:invite)
      expect(subject.invites.size).to eq(2)
    end

    it "has an association with one questionnaire" do
      subject.questionnaire = build_stubbed(:questionnaire)
      expect(subject.questionnaire).to be_present
    end

    context "without a title" do
      let(:meeting) { build(:meeting, title: nil) }

      it { is_expected.not_to be_valid }
    end

    context "when geocoding is enabled" do
      let(:address) { "Carrer del Pare Llaurador, 113" }
      let(:latitude) { 40.1234 }
      let(:longitude) { 2.1234 }

      before do
        stub_geocoding(address, [latitude, longitude])
      end

      it "geocodes address and find latitude and longitude" do
        subject.geocode
        expect(subject.latitude).to eq(latitude)
        expect(subject.longitude).to eq(longitude)
      end
    end

    describe "#users_to_notify_on_comment_created" do
      let!(:follows) { create_list(:follow, 3, followable: subject) }

      it "returns the followers" do
        expect(subject.users_to_notify_on_comment_created).to match_array(follows.map(&:user))
      end
    end

    describe "#visible_for" do
      subject { Decidim::Meetings::Meeting.visible_for(user) }
      let(:meeting) { create(:meeting, :published) }
      let(:user) { create(:user, organization: meeting.component.organization) }

      it "returns published meetings" do
        expect(subject).to include(meeting)
      end

      context "when the meeting is not published" do
        let(:meeting) { create(:meeting) }

        it "does not returns the meeting" do
          expect(subject).not_to include(meeting)
        end
      end

      context "when some participatory space does not have a model" do
        before do
          allow(Decidim::Assembly).to receive(:table_name).and_return(nil)
        end

        it "does not return an exception" do
          expect(subject).to include(meeting)
        end
      end
    end

    describe "#visible_for?" do
      subject { meeting.visible_for?(user) }

      let(:meeting) { create(:meeting, :published, private_meeting:, transparent:) }
      let(:user) { create(:user, organization: meeting.component.organization) }

      context "when the meeting is public" do
        let(:private_meeting) { false }
        let(:transparent) { false }

        it { is_expected.to be(true) }

        context "when there is no user" do
          let(:user) { nil }

          it { is_expected.to be(true) }
        end
      end

      context "when the meeting is private and transparent" do
        let(:private_meeting) { true }
        let(:transparent) { true }

        it { is_expected.to be(true) }

        context "when there is no user" do
          let(:user) { nil }

          it { is_expected.to be(true) }
        end
      end

      context "when the meeting is private and not transparent" do
        let(:private_meeting) { true }
        let(:transparent) { false }

        it { is_expected.to be(false) }

        context "when there is no user" do
          let(:user) { nil }

          it { is_expected.to be(false) }
        end

        context "when the user is registered in the meeting" do
          before { create(:registration, meeting:, user:) }

          it { is_expected.to be(true) }
        end

        context "when the user is an administrator of the participatory space" do
          before { create(:participatory_process_user_role, user:, participatory_process: meeting.participatory_space, role: :admin) }

          it { is_expected.to be(true) }
        end
      end
    end

    describe "#can_be_joined_by?" do
      subject { meeting.can_be_joined_by?(user) }

      let(:user) { build(:user, organization: meeting.component.organization) }

      context "when registrations are disabled" do
        let(:meeting) { build(:meeting, registrations_enabled: false) }

        it { is_expected.to be false }
      end

      context "when meeting is closed" do
        let(:meeting) { build(:meeting, :closed) }

        it { is_expected.to be false }
      end

      context "when the user cannot participate to the meeting" do
        let(:meeting) { build(:meeting, :closed) }

        before do
          allow(meeting).to receive(:can_participate?).and_return(false)
        end

        it { is_expected.to be false }
      end

      context "when everything is OK" do
        let(:meeting) { build(:meeting, registrations_enabled: true) }

        it { is_expected.to be true }
      end
    end

    describe "#withdrawn?" do
      context "when meeting is withdrawn" do
        let(:meeting) { build(:meeting, :withdrawn) }

        it { is_expected.to be_withdrawn }
      end

      context "when meeting is not withdrawn" do
        let(:meeting) { build(:meeting) }

        it { is_expected.not_to be_withdrawn }
      end
    end

    describe "#withdrawable_by" do
      let(:organization) { create(:organization, available_locales: [:en]) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:component) { create(:component, participatory_space: participatory_process, manifest_name: "meetings") }
      let(:author) { create(:user, :confirmed, organization:) }

      context "when user is author" do
        let(:meeting) { create(:meeting, component:, author:, created_at: Time.current) }

        it { is_expected.to be_withdrawable_by(author) }
      end

      context "when user is admin" do
        let(:admin) { build(:user, :admin, organization:) }
        let(:meeting) { build(:meeting, author:, created_at: Time.current) }

        it { is_expected.not_to be_withdrawable_by(admin) }
      end

      context "when user is not the author" do
        let(:someone_else) { build(:user, :confirmed, organization:) }
        let(:meeting) { build(:meeting, author:, created_at: Time.current) }

        it { is_expected.not_to be_withdrawable_by(someone_else) }
      end

      context "when meeting is already withdrawn" do
        let(:meeting) { build(:meeting, :withdrawn, author:, created_at: Time.current) }

        it { is_expected.not_to be_withdrawable_by(author) }
      end
    end

    describe "#can_register_invitation?" do
      subject { meeting.can_register_invitation?(user) }

      let(:user) { build(:user, organization: meeting.component.organization) }

      context "when registrations are disabled" do
        let(:meeting) { build(:meeting, registrations_enabled: false) }

        it { is_expected.to be false }
      end

      context "when meeting is closed" do
        let(:meeting) { build(:meeting, :closed) }

        it { is_expected.to be false }
      end

      context "when the user cannot participate to the meeting" do
        let(:meeting) { build(:meeting, :closed) }

        before do
          allow(meeting).to receive(:can_register_invitation?).and_return(false)
        end

        it { is_expected.to be false }
      end

      context "when everything is OK" do
        let(:meeting) { build(:meeting, registrations_enabled: true) }

        it { is_expected.to be true }
      end

      context "when no user on register process" do
        let(:meeting) { build(:meeting, registrations_enabled: true, private_meeting: true, transparent: false) }
        let(:user) { nil }

        it { is_expected.to be false }
      end

      context "when user has invitation to register" do
        let(:meeting) { create(:meeting, registrations_enabled: true, private_meeting: true, transparent: false) }
        let(:invite) { create(:invite, accepted_at: Time.current, rejected_at: nil, user:, meeting:) }

        it "allows the user to join the meeting" do
          meeting.invites << invite
          expect(subject).to be true
        end
      end

      context "when user has no invitation to register" do
        let(:meeting) { build(:meeting, registrations_enabled: true, private_meeting: true, transparent: false) }

        it { is_expected.to be false }
      end
    end

    describe "#meeting_duration" do
      let(:start_time) { 1.day.from_now }
      let!(:meeting) { build(:meeting, start_time:, end_time: start_time.advance(hours: 2)) }

      it "return the duration of the meeting in minutes" do
        expect(subject.meeting_duration).to eq(120)
      end
    end

    describe "#resource_visible?" do
      context "when Meeting is private non transparent" do
        before { subject.update(private_meeting: true, transparent: false) }

        it { is_expected.not_to be_resource_visible }
      end

      context "when Meeting is private but transparent" do
        before { subject.update(private_meeting: true, transparent: true) }

        it { is_expected.to be_resource_visible }
      end

      context "when Meeting is moderated" do
        let!(:moderation) { create(:moderation, :hidden, reportable: meeting) }

        before { subject.reload }

        it { is_expected.not_to be_resource_visible }
      end
    end

    describe "#private_download_required?" do
      subject { meeting.private_download_required? }

      let(:organization) { create(:organization) }
      let(:component) { create(:meeting_component, :published, organization:) }
      let(:meeting) { create(:meeting, :published, component:, private_meeting:, transparent:) }

      context "when the meeting is private and not transparent" do
        let(:private_meeting) { true }
        let(:transparent) { false }

        it { is_expected.to be(true) }
      end

      context "when the meeting is private but transparent" do
        let(:private_meeting) { true }
        let(:transparent) { true }

        it { is_expected.to be(false) }
      end

      context "when the meeting is public" do
        let(:private_meeting) { false }
        let(:transparent) { true }

        it { is_expected.to be(false) }
      end
    end

    describe "#private_download_authorized?" do
      subject { meeting.private_download_authorized?(user, attachment_name) }

      let(:organization) { create(:organization) }
      let(:component) { create(:meeting_component, :published, organization:) }
      let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: false) }
      let(:attachment_name) { "file" }
      let(:user) { create(:user, :confirmed, organization:) }

      context "when the user is registered in the meeting" do
        before { create(:registration, meeting:, user:) }

        it { is_expected.to be(true) }
      end

      context "when the user is a space administrator" do
        before { create(:participatory_process_user_role, user:, participatory_process: meeting.participatory_space, role: :admin) }

        it { is_expected.to be(true) }
      end

      context "when the user is an organization administrator" do
        let(:user) { create(:user, :admin, :confirmed, organization:) }

        it { is_expected.to be(true) }
      end

      context "when the user is an administrator of another organization" do
        let(:other_organization) { create(:organization) }
        let(:user) { create(:user, :admin, :confirmed, organization: other_organization) }

        it { is_expected.to be(false) }
      end

      context "when the user is not registered in the meeting" do
        it { is_expected.to be(false) }
      end

      context "when there is no user" do
        let(:user) { nil }

        it { is_expected.to be(false) }
      end

      context "when the requested attachment name is not the file" do
        let(:attachment_name) { "photo" }

        before { create(:registration, meeting:, user:) }

        it { is_expected.to be(false) }
      end

      context "when the meeting is public in a restricted space" do
        let(:participatory_space) { create(:participatory_process, :restricted, organization:) }
        let(:component) { create(:meeting_component, :published, organization:, participatory_space:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: false) }

        context "when the user is a member of the space" do
          before { create(:member, user:, participatory_space:) }

          it { is_expected.to be(true) }
        end

        context "when the user is a space administrator" do
          before { create(:participatory_process_user_role, user:, participatory_process: participatory_space, role: :admin) }

          it { is_expected.to be(true) }
        end

        context "when the user is not a member of the space" do
          it { is_expected.to be(false) }
        end

        context "when the user is an organization administrator" do
          let(:user) { create(:user, :admin, :confirmed, organization:) }

          it { is_expected.to be(true) }
        end
      end

      context "when the meeting is public in an open space" do
        let(:participatory_space) { create(:participatory_process, :open, organization:) }
        let(:component) { create(:meeting_component, :published, organization:, participatory_space:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: false) }

        it { is_expected.to be(true) }
      end
    end

    describe "#salt" do
      it "salt is empty before saving" do
        expect(subject.salt).not_to be_present
      end

      context "when is created" do
        before do
          meeting.save!
        end

        it "has a salt defined" do
          expect(subject.salt).to be_present
        end
      end

      context "when is updated" do
        let!(:meeting) { create(:meeting) }

        context "and salt is empty" do
          before do
            meeting.start_time = 1.day.from_now
            meeting.salt = ""
            meeting.save!
          end

          it "salt remains empty" do
            expect(subject.salt).not_to be_present
          end
        end

        context "and salt is present" do
          before do
            meeting.start_time = 1.day.from_now
            meeting.save!
          end

          it "salt remains the same" do
            expect(subject.salt).to be_present
          end
        end
      end
    end

    describe "pad_is_visible?" do
      let(:pad) { instance_double(Decidim::Etherpad::Pad, id: "pad-id", read_only_id: "read-only-id") }

      before do
        allow(meeting).to receive(:pad).and_return(pad)
      end

      context "when there is no pad" do
        let(:pad) { nil }

        it "returns false" do
          expect(subject).not_to be_pad_is_visible
        end
      end

      context "when the meeting starts more than 24 hours from now" do
        before do
          meeting.start_time = 2.days.from_now
        end

        it "returns false" do
          expect(subject).not_to be_pad_is_visible
        end
      end

      context "when the meeting starts less than 24 hours from now" do
        before do
          meeting.start_time = 24.hours.from_now
        end

        it "returns true" do
          expect(subject).to be_pad_is_visible
        end
      end

      context "when the meeting has started" do
        before do
          meeting.start_time = 1.hour.ago
        end

        it "returns true" do
          expect(subject).to be_pad_is_visible
        end
      end
    end

    describe "pad_is_writable?" do
      let(:pad) { instance_double(Decidim::Etherpad::Pad, id: "pad-id", read_only_id: "read-only-id") }

      before do
        allow(meeting).to receive(:pad).and_return(pad)
        subject.start_time = Time.current
        expect(subject).to be_pad_is_visible
      end

      context "when the meeting ended more than 72 hours ago" do
        before do
          meeting.end_time = 4.days.ago
        end

        it "returns false" do
          expect(subject).not_to be_pad_is_writable
        end
      end

      context "when the meeting ended less than 72 hours ago" do
        before do
          meeting.end_time = 2.days.ago
        end

        it "returns true" do
          expect(subject).to be_pad_is_writable
        end
      end

      context "when the pad is not visible" do
        before do
          allow(meeting).to receive(:pad_is_visible?).and_return(false)
        end

        it "returns false" do
          expect(subject).not_to be_pad_is_writable
        end
      end
    end

    describe "#past?" do
      context "when past meeting" do
        let(:meeting) { build(:meeting, :past) }

        it "returns true" do
          expect(subject.past?).to be true
        end
      end

      context "when future meeting" do
        it "returns false" do
          expect(subject.past?).to be false
        end
      end
    end

    describe "#has_contributions?" do
      context "when the meeting has contributions" do
        let(:meeting) { build(:meeting, contributions_count: 10) }

        it "returns true" do
          expect(subject.has_contributions?).to be true
        end
      end

      context "when the meeting does not have contributions" do
        let(:meeting) { build(:meeting) }

        it "returns false" do
          expect(subject.has_contributions?).to be false
        end
      end
    end

    describe "#has_attendees?" do
      context "when the meeting has attendees" do
        let(:meeting) { build(:meeting, attendees_count: 10) }

        it "returns true" do
          expect(subject.has_attendees?).to be true
        end
      end

      context "when the meeting does not have attendees" do
        let(:meeting) { build(:meeting) }

        it "returns false" do
          expect(subject.has_attendees?).to be false
        end
      end
    end

    describe "#authored_proposals" do
      let(:meeting) { create(:meeting, address:, component: meeting_component) }
      let(:meeting_component) { create(:meeting_component) }
      let(:proposal_component) { create(:proposal_component, participatory_space: meeting_component.participatory_space) }
      let!(:proposals) do
        proposals = build_list(:proposal, 5, component: proposal_component)
        proposals.each do |proposal|
          proposal.coauthorships.target.clear
          proposal.coauthorships.build(author: meeting)
          proposal.save!
        end
        proposals
      end
      let!(:proposals_outside_meeting) { create_list(:proposal, 5, component: proposal_component) }

      it "returns the proposals authored in the meeting" do
        expect(subject.authored_proposals.count).to eq(5)
        expect(subject.authored_proposals.map(&:id)).to match_array(proposals.map(&:id))
      end

      context "when the proposal module is not installed" do
        before do
          allow(Decidim).to receive(:module_installed?).and_return(false)
        end

        it "returns an empty array and does not call authored_proposals" do
          expect(Decidim::Proposals::Proposal).not_to receive(:where)
          expect(subject.authored_proposals).to eq([])
        end
      end
    end

    describe "search index updates with linked meetings" do
      let(:organization) { create(:organization, available_locales: [:en]) }
      let(:space_a) { create(:participatory_process, organization:) }
      let(:space_b) { create(:participatory_process, organization:) }
      let(:component_a) { create(:meeting_component, participatory_space: space_a) }
      let(:component_b) { create(:meeting_component, participatory_space: space_b) }
      let!(:meeting_a) { create(:meeting, :published, component: component_a, title: { en: "Meeting A" }) }
      let!(:meeting_b) { create(:meeting, :published, component: component_b, title: { en: "Meeting B" }) }

      before do
        create(:meeting_link, meeting: meeting_a, component: component_b)
        create(:meeting_link, meeting: meeting_b, component: component_a)
      end

      it "does not enqueue descendants indexing indefinitely" do
        clear_enqueued_jobs
        clear_performed_jobs

        perform_enqueued_jobs(only: [Decidim::FindAndUpdateDescendantsJob, Decidim::UpdateSearchIndexesJob]) do
          meeting_a.update!(title: { en: "Updated meeting A" })
        end

        find_jobs = performed_jobs.count { |job| job[:job] == Decidim::FindAndUpdateDescendantsJob }
        update_jobs = performed_jobs.count { |job| job[:job] == Decidim::UpdateSearchIndexesJob }

        expect(find_jobs).to be <= Decidim::FindAndUpdateDescendantsJob::MAX_DEPTH + 1
        expect(update_jobs).to be <= Decidim::FindAndUpdateDescendantsJob::MAX_DEPTH
      end

      it "does not reindex resources in linked components as descendants" do
        expect do
          Decidim::FindAndUpdateDescendantsJob.perform_now(meeting_a)
        end.not_to have_enqueued_job(Decidim::UpdateSearchIndexesJob)
      end
    end

    describe ".ransackable_attributes" do
      let(:admin) { build(:user, :admin, :confirmed) }

      it "allows admins to sort by start_time" do
        expect(described_class.ransackable_attributes(admin)).to include("start_time")
      end

      it "allows admins to sort by end_time" do
        expect(described_class.ransackable_attributes(admin)).to include("end_time")
      end

      it "allows admins to sort by closed" do
        expect(described_class.ransackable_attributes(admin)).to include("closed")
      end

      it "allows admins to sort by translated_title" do
        expect(described_class.ransackable_attributes(admin)).to include("translated_title")
      end
    end

    describe ".authored_by" do
      subject { described_class.authored_by(provided_author) }

      let(:organization) { create(:organization, id: 1) }
      let(:component) { create(:meeting_component, organization:) }
      let(:user_author) { create(:user, :confirmed, id: 1, organization:) }
      let!(:meeting_by_user) { create(:meeting, component:, author: user_author) }
      let!(:meeting_by_organization) { create(:meeting, component:, author: organization) }

      context "with user author" do
        let(:provided_author) { user_author }

        it "returns the correct meeting" do
          expect(subject).to contain_exactly(meeting_by_user)
        end
      end

      context "with organization author" do
        let(:provided_author) { organization }

        it "returns the correct meeting" do
          expect(subject).to contain_exactly(meeting_by_organization)
        end
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

describe Decidim::Forms::ExportQuestionnaireResponsesJob do
  subject { described_class }

  let!(:organization) { user.organization }
  let!(:user) { create(:user, :admin) }
  let!(:title) { "The responses" }
  let!(:questionnaire) { create(:questionnaire) }
  let!(:questions) { create_list(:questionnaire_question, 3, questionnaire:) }
  let!(:responses) { questions.map { |q| create(:response, question: q, questionnaire:) } }
  let!(:collection) { [responses] }

  describe "queue" do
    it "is queued to events" do
      expect(subject.queue_name).to eq "exports"
    end
  end

  describe "when everything is OK" do
    let(:mailer) { double :mailer }

    it "sends an email" do
      allow(Decidim::ExportMailer)
        .to receive(:export)
        .and_return(mailer)
      expect(mailer)
        .to receive(:deliver_later)

      subject.perform_now(user, title, collection)
    end

    it "does not change ActiveStorage::Current.url_options" do
      expect { subject.perform_now(user, title, collection) }.not_to change(ActiveStorage::Current, :url_options)
    end

    it "changes the ActiveStorage::Current.url_options host during the job" do
      allow(Decidim::ExportMailer).to receive(:export) do |*|
        expect(ActiveStorage::Current.url_options).to eq(host: organization.host, port: Capybara.server_port)

        double(deliver_later: true)
      end

      subject.perform_now(user, title, collection)
    end
  end

  describe "when no responses" do
    it "does not send the email" do
      collection = []

      expect(Decidim::ExportMailer)
        .not_to receive(:export)

      subject.perform_now(user, title, collection)
    end
  end

  describe "when no user" do
    it "does not send the email" do
      user = nil

      expect(Decidim::ExportMailer)
        .not_to receive(:export)

      subject.perform_now(user, title, collection)
    end
  end

  describe "when user has no email" do
    it "does not send the email" do
      user.update(email: "")

      expect(Decidim::ExportMailer)
        .not_to receive(:export)

      subject.perform_now(user, title, collection)
    end
  end
end

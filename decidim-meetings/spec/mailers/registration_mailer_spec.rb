# frozen_string_literal: true

require "spec_helper"

module Decidim::Meetings
  describe RegistrationMailer do
    include ActionView::Helpers::SanitizeHelper

    let(:organization) { create(:organization) }
    let(:participatory_process) { create(:participatory_process, organization:) }
    let(:component) { create(:component, manifest_name: :meetings, participatory_space: participatory_process) }
    let(:user) { create(:user, organization:) }
    let(:meeting) { create(:meeting, component:) }
    let(:registration) { create(:registration, meeting:, user:) }
    let(:mail) { described_class.confirmation(user, meeting, registration) }

    describe "confirmation" do
      let(:mail_subject) { "La teva inscripció a la trobada ha estat confirmada" }
      let(:default_subject) { "Your meeting's registration has been confirmed" }

      let(:body) { "arxiu adjunt" }
      let(:default_body) { "You will find the meeting" }

      include_examples "localised email"
    end

    context "when the meeting title contains HTML" do
      let(:payload) { %(Check this meeting"><img src=x onerror=alert("XSS")>) }
      let(:meeting) { create(:meeting, component:, title: { en: payload }) }

      it "escapes the meeting title" do
        body = email_body(mail)

        expect(body).to include("&lt;img")
        expect(body).not_to include("<img src=x onerror")
      end
    end

    context "when registration code is enabled" do
      before do
        component.update!(settings: { registration_code_enabled: true })
      end

      it "includes the registration code" do
        expect(email_body(mail)).to match("Your registration code is #{registration.code}")
      end
    end

    context "when registration code is disabled" do
      before do
        component.update!(settings: { registration_code_enabled: false })
      end

      it "does not include the registration code" do
        expect(email_body(mail)).not_to match("Your registration code is #{registration.code}")
      end
    end

    describe "custom content" do
      context "when custom content is enabled" do
        before do
          meeting.customize_registration_email = true
          meeting.registration_email_custom_content = { "en" => "Customized registration email content" }
        end

        it "includes the customized content" do
          expect(email_body(mail)).to match("Customized registration email content")
        end
      end

      context "when custom content is disabled" do
        it "does not include the customized content" do
          expect(email_body(mail)).not_to match("Customized registration email content")
        end
      end

      describe "when custom content is enabled and graphics is used" do
        let(:image) { create(:editor_image, organization:) }
        let(:file) { upload_test_file(Decidim::Dev.test_file("city.jpeg", "image/jpeg")) }
        let(:image_src) { image.attached_uploader(:file).path }
        let(:editor_content) do
          <<~HTML
            <p> Customized registration email content with graphic added </p>
            <div class="editor-content-image" data-image="">
              <img src="#{image_src}" alt="Test">
            </div>
          HTML
        end

        before do
          meeting.customize_registration_email = true
          meeting.registration_email_custom_content = { "en" => editor_content }
        end

        it "includes the customized content and graphic" do
          expect(email_body(mail)).to match("Customized registration email content with graphic added")
          expect(email_body(mail)).to have_css(".editor-content-image")
          expect(email_body(mail)).to have_css("img[src=\"#{image_src}\"][alt=\"Test\"]")
        end
      end

      context "when custom content references a graphic from another organization" do
        let(:other_organization) { create(:organization) }
        let(:other_blob) { create(:editor_image, organization: other_organization).file.blob }
        let(:editor_content) { %(<p>Customized content with <img src="#{other_blob.to_global_id}" alt="Foreign"></p>) }

        before do
          meeting.customize_registration_email = true
          meeting.registration_email_custom_content = { "en" => editor_content }
        end

        it "does not render the blob URL" do
          expect(email_body(mail)).not_to include(other_blob.signed_id)
        end
      end

      it "includes the meeting's details in a ics file" do
        attachment = mail.attachments.first
        expect(attachment.filename).to match(/meeting-calendar-info.ics/)

        events = Icalendar::Event.parse(attachment.read)
        event = events.first
        expect(event.summary).to eq(translated(meeting.title))
        expect(event.description).to include(strip_tags(translated(meeting.description)))
        expect(event.description).to include(Decidim::ResourceLocatorPresenter.new(meeting).url)
        expect(event.dtstart.value.to_i).to eq(Icalendar::Values::DateTime.new(meeting.start_time).value.to_i)
        expect(event.dtend.value.to_i).to eq(Icalendar::Values::DateTime.new(meeting.end_time).value.to_i)
        expect(event.geo).to eq([meeting.latitude, meeting.longitude])
      end

      it "includes a QR with the registration code" do
        attachment = mail.attachments.last
        expect(attachment.filename).to match(/qr-#{registration.code.parameterize}.png/)
        expect(attachment.content_type).to include("image/png")
      end
    end
  end
end

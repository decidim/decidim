# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ContentRenderers::BlobRenderer do
    let(:renderer) { described_class.new(content) }
    let(:organization) { create(:organization) }

    describe "#render" do
      context "when the blob is attached to a private non-transparent meeting attachment" do
        let(:component) { create(:meeting_component, :published, organization:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: false) }
        let(:attachment) { create(:attachment, :with_pdf, attached_to: meeting) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }
        let(:participant) { create(:user, :confirmed, organization:) }

        before { create(:registration, meeting:, user: participant) }

        context "when the viewer is a registered participant" do
          subject { renderer.render(organization:, viewer: participant) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(subject).to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the viewer is not a participant" do
          let(:viewer) { create(:user, :confirmed, organization:) }

          subject { renderer.render(organization:, viewer:) }

          it "renders the private download path instead of an Active Storage URL" do
            expect(subject).to include("/private_downloads/")
            expect(subject).not_to include("/rails/active_storage/")
          end
        end

        context "when the viewer is anonymous" do
          it "renders the private download path instead of an Active Storage URL" do
            rendered = renderer.render(organization:)

            expect(rendered).to include("/private_downloads/")
            expect(rendered).not_to include("/rails/active_storage/")
          end
        end
      end

      context "when the blob is attached to a private transparent meeting attachment" do
        let(:component) { create(:meeting_component, :published, organization:) }
        let(:meeting) { create(:meeting, :published, component:, private_meeting: true, transparent: true) }
        let(:attachment) { create(:attachment, :with_pdf, attached_to: meeting) }
        let(:content) { %(<p>#{attachment.file.blob.to_global_id}</p>) }

        subject { renderer.render(organization:) }

        it "renders the Active Storage URL" do
          expect(subject).to include("/rails/active_storage/")
          expect(subject).not_to include("/private_downloads/")
        end
      end
    end
  end
end

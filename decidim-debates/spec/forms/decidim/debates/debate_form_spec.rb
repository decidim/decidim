# frozen_string_literal: true

require "spec_helper"
require "decidim/proposals/test/factories"

describe Decidim::Debates::DebateForm do
  subject(:form) { described_class.from_params(attributes).with_context(context) }

  let(:organization) { create(:organization) }
  let(:context) do
    {
      current_organization: organization,
      current_component:,
      current_participatory_space: participatory_process
    }
  end
  let(:participatory_process) { create(:participatory_process, organization:) }
  let(:current_component) { create(:component, participatory_space: participatory_process, manifest_name: "debates") }
  let(:title) { "My title" }
  let(:description) { "My description" }
  let(:uploaded_files) { [] }
  let(:current_files) { [] }
  let(:taxonomies) { [] }
  let(:attributes) do
    {
      taxonomies:,
      title:,
      description:,
      add_attachments: uploaded_files,
      attachments: current_files
    }
  end

  describe "taxonomies" do
    let(:component) { current_component }
    let(:participatory_space) { participatory_process }

    it_behaves_like "a taxonomizable resource"
  end

  it_behaves_like "etiquette validator", fields: [:title, :description]

  it { is_expected.to be_valid }

  describe "when title is missing" do
    let(:title) { nil }

    it { is_expected.not_to be_valid }
  end

  describe "when description is missing" do
    let(:description) { nil }

    it { is_expected.not_to be_valid }
  end

  context "when a debate exists" do
    subject { described_class.from_model(debate).with_context(context.merge(current_user: user)) }

    let(:debate) { create(:debate, component: current_component, description: { en: "A valid description for the debate." }) }

    describe "when the user is the author" do
      let(:user) { debate.author }

      it { is_expected.to be_valid }
    end

    describe "when the user is not the author" do
      let(:user) { create(:user, organization:) }

      it { is_expected.not_to be_valid }
    end
  end

  context "when handling attachments" do
    let(:uploaded_files) do
      [
        { file: upload_test_file(Decidim::Dev.asset("city.jpeg"), content_type: "image/jpeg") },
        { file: upload_test_file(Decidim::Dev.asset("Exampledocument.pdf"), content_type: "application/pdf") }
      ]
    end

    it "accepts valid attachments" do
      expect(form).to be_valid
      expect(form.add_attachments.count).to eq(2)
    end
  end

  describe "map_model" do
    subject { described_class.from_model(debate).with_context(context) }

    let(:debate) { create(:debate, component: current_component) }

    it "sets the title" do
      expect(subject.title).to be_present
    end

    it "sets the description" do
      expect(subject.description).to be_present
    end

    it "sets the debate" do
      expect(subject.debate).to eq(debate)
    end

    it "sets the attachments" do
      expect(subject.attachments).to eq(debate.attachments)
    end

    context "when description contains a user mention" do
      let(:mentioned_user) { create(:user, :confirmed, organization:) }
      let(:debate) do
        create(:debate, component: current_component,
                        description: { en: "Hello #{mentioned_user.to_global_id}" })
      end

      context "when rich text editor is enabled" do
        before { organization.update!(rich_text_editor_in_public_views: true) }

        it "renders the mention with editor span tags" do
          expect(subject.description).to include(
            %(<span data-type="mention" data-id="@#{mentioned_user.nickname}" data-label="@#{mentioned_user.nickname}">@#{mentioned_user.nickname}</span>)
          )
        end
      end

      context "when rich text editor is disabled" do
        before { organization.update!(rich_text_editor_in_public_views: false) }

        it "renders the mention as plain @nickname" do
          expect(subject.description).to include("@#{mentioned_user.nickname}")
        end

        it "does not include editor span tags" do
          expect(subject.description).not_to include("<span data-type=\"mention\"")
        end
      end
    end

    context "when description contains a resource mention" do
      let(:mentioned_proposal) do
        create(:proposal, component: create(:proposal_component, participatory_space: participatory_process),
                          title: { en: "Fish & Chips proposal" })
      end
      let(:debate) do
        create(:debate, component: current_component,
                        description: { en: "Hello #{mentioned_proposal.to_global_id}" })
      end

      context "when rich text editor is disabled" do
        before { organization.update!(rich_text_editor_in_public_views: false) }

        it "renders the mention with the plain title" do
          expect(subject.description).to include("Fish & Chips proposal")
          expect(subject.description).not_to include("Fish &amp; Chips proposal")
        end
      end
    end
  end
end

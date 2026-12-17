# frozen_string_literal: true

require "spec_helper"

describe "Import proposals answers from a file" do
  let(:organization) { create(:organization, available_locales: [:en, :ca, :es]) }
  let(:component) { create(:proposal_component, organization:) }
  let(:proposals) { create_list(:proposal, amount, component:) }

  let(:manifest_name) { "proposals" }
  let(:participatory_space) { component.participatory_space }
  let(:user) { create(:user, organization:) }

  let(:answers) do
    proposals.map do |proposal|
      {
        id: proposal.id,
        status: %w(accepted rejected evaluating).sample,
        "answer/en": Faker::Lorem.sentence,
        "answer/ca": Faker::Lorem.sentence,
        "answer/es": Faker::Lorem.sentence
      }
    end
  end

  let(:missing_answers) do
    proposals.map do |proposal|
      {
        id: proposal.id,
        status: %w(accepted rejected evaluating).sample,
        "answer/fi": Faker::Lorem.sentence,
        hello: "world"
      }
    end
  end

  let(:amount) { rand(1..5) }
  let(:json_file) { Rails.root.join("tmp/import_proposal_answers.json") }

  include_context "when managing a component as an admin"

  before do
    click_on "Import"
    click_on "Import answers from a file"
  end

  describe "import answers from a file" do
    it "has start import button" do
      expect(page).to have_text("Import")
    end

    it "returns error without a file" do
      click_on "Import"
      expect(page).to have_text("There is an error in this field")
    end

    it "adds proposal answers after successfully import" do
      File.write(json_file, JSON.pretty_generate(answers))
      dynamically_attach_file(:import_file, json_file)

      notifier = instance_double(Decidim::Proposals::Import::BatchNotifier, notify!: nil)
      allow(Decidim::Proposals::Import::BatchNotifier).to receive(:new).and_return(notifier)
      expect(notifier).to receive(:notify!).once
      expect(Decidim::Proposals::Admin::NotifyProposalAnswer).to receive(:call).with(
        instance_of(Decidim::Proposals::Proposal),
        anything,
        notify_followers: false
      ).exactly(amount).times

      click_on "Import"
      expect(page).to have_text("#{amount} proposal #{amount == 1 ? "answer" : "answers"} successfully imported")
      expect(Decidim::Proposals::Import::BatchNotifier).to have_received(:new).with(
        collection: satisfy { |collection| collection.compact.size == amount },
        context: hash_including(
          current_component: component,
          current_participatory_space: participatory_space,
          current_user: user,
          import_creator_class: Decidim::Proposals::Import::ProposalAnswerCreator
        )
      )
      answers.each do |answer|
        proposal = Decidim::Proposals::Proposal.find(answer[:id])
        expect(proposal.status).to eq(answer[:status])
        expect(proposal.answer["en"]).to eq(answer[:"answer/en"])
        expect(proposal.answer["ca"]).to eq(answer[:"answer/ca"])
        expect(proposal.answer["es"]).to eq(answer[:"answer/es"])
      end
    end

    it "does not accept file without required headers" do
      File.write(json_file, JSON.pretty_generate(missing_answers))
      dynamically_attach_file(:import_file, json_file)
      click_on "Import"
      expect(page).to have_text("Missing column answer/en. Please check that the file contains required columns.")
    end

    context "with nested JSON" do
      let(:answers) do
        proposals.map do |proposal|
          {
            id: proposal.id,
            status: %w(accepted rejected evaluating).sample,
            answer: {
              en: Faker::Lorem.sentence,
              ca: Faker::Lorem.sentence,
              es: Faker::Lorem.sentence
            }
          }
        end
      end

      it "adds proposal answers after successfully import" do
        File.write(json_file, JSON.pretty_generate(answers))
        dynamically_attach_file(:import_file, json_file)

        notifier = instance_double(Decidim::Proposals::Import::BatchNotifier, notify!: nil)
        allow(Decidim::Proposals::Import::BatchNotifier).to receive(:new).and_return(notifier)
        expect(notifier).to receive(:notify!).once
        expect(Decidim::Proposals::Admin::NotifyProposalAnswer).to receive(:call).with(
          instance_of(Decidim::Proposals::Proposal),
          anything,
          notify_followers: false
        ).exactly(amount).times

        click_on "Import"
        expect(page).to have_text("#{amount} proposal #{amount == 1 ? "answer" : "answers"} successfully imported")
        expect(Decidim::Proposals::Import::BatchNotifier).to have_received(:new).with(
          collection: satisfy { |collection| collection.compact.size == amount },
          context: hash_including(
            current_component: component,
            current_participatory_space: participatory_space,
            current_user: user,
            import_creator_class: Decidim::Proposals::Import::ProposalAnswerCreator
          )
        )
        answers.each do |answer|
          proposal = Decidim::Proposals::Proposal.find(answer[:id])
          expect(proposal.status).to eq(answer[:status])
          expect(proposal.answer["en"]).to eq(answer[:answer][:en])
          expect(proposal.answer["ca"]).to eq(answer[:answer][:ca])
          expect(proposal.answer["es"]).to eq(answer[:answer][:es])
        end
      end
    end
  end

  describe "download examples", download: true do
    it "provides example downloads" do
      expect(page).to have_text("Download example")

      click_on "Download example"
      expect(page).to have_text("Example as CSV")
      expect(page).to have_text("Example as JSON")
      expect(page).to have_text("Example as Excel (.xlsx)")
    end

    context "when downloading the examples" do
      before do
        click_on "Download example"
      end

      it "downloads a correct CSV example" do
        click_on "Example as CSV"

        expect(File.basename(download_path)).to eq("proposals-answers-example.csv")
        expect(File.read(download_path)).to eq(
          <<~CSV
            id;status;answer/en;answer/ca;answer/es
            1;accepted;Example answer;Example answer;Example answer
            2;rejected;Example answer;Example answer;Example answer
            3;evaluating;Example answer;Example answer;Example answer
          CSV
        )
      end

      it "downloads a correct JSON example" do
        click_on "Example as JSON"

        expect(File.basename(download_path)).to eq("proposals-answers-example.json")
        expect(File.read(download_path)).to eq(
          <<~JSON.strip
            [
              {
                "id": 1,
                "status": "accepted",
                "answer": {
                  "en": "Example answer",
                  "ca": "Example answer",
                  "es": "Example answer"
                }
              },
              {
                "id": 2,
                "status": "rejected",
                "answer": {
                  "en": "Example answer",
                  "ca": "Example answer",
                  "es": "Example answer"
                }
              },
              {
                "id": 3,
                "status": "evaluating",
                "answer": {
                  "en": "Example answer",
                  "ca": "Example answer",
                  "es": "Example answer"
                }
              }
            ]
          JSON
        )
      end

      it "downloads a correct XLSX example" do
        click_on "Example as Excel (.xlsx)"

        expect(File.basename(download_path)).to eq("proposals-answers-example.xlsx")

        # The generated XLSX can have some byte differences which is why we need
        # to read the values from both files and compare them instead.
        workbook = RubyXL::Parser.parse(download_path)
        actual = workbook.worksheets[0].map { |row| row.cells.map(&:value) }

        expect(actual).to eq(
          [
            %w(id status answer/en answer/ca answer/es),
            [1, "accepted", "Example answer", "Example answer", "Example answer"],
            [2, "rejected", "Example answer", "Example answer", "Example answer"],
            [3, "evaluating", "Example answer", "Example answer", "Example answer"]
          ]
        )
      end
    end
  end
end

# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Initiatives
    describe PdfSignatureExample do
      subject { described_class.new(pdf: pdf) }

      let(:pdf) do
        document = HexaPDF::Document.new
        document.pages.add
        StringIO.new.tap { |io| document.write(io) }.string
      end

      it "adds a valid digital signature to the PDF" do
        signatures = HexaPDF::Document.new(io: StringIO.new(subject.signed_pdf)).signatures

        expect(signatures.count).to eq(1)
        # The example signs with a throwaway certificate, so only check the signature itself
        expect(signatures.first.verify(allow_self_signed: true).messages.map(&:content)).to include("Signature valid")
      end
    end
  end
end

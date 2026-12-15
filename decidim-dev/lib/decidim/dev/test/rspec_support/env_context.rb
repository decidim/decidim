# frozen_string_literal: true

shared_context "without ENV hostname" do
  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("HOSTNAME", "localhost").and_return("localhost")
    allow(ENV).to receive(:fetch).with("HOSTNAME", nil).and_return(nil)
  end
end

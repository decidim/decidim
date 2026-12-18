# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Conferences
    describe ConferenceProgramHelper do
      let(:component) { create(:component, manifest_name: :meetings, participatory_space: create(:conference)) }
      let(:start_time) { 2.days.from_now.change(hour: 9) }
      let(:end_time) { start_time + 1.hour }
      let!(:meetings) { create_list(:meeting, 2, :published, component: component, start_time: start_time, end_time: end_time) }
      let!(:later_meeting) { create(:meeting, :published, component: component, start_time: end_time, end_time: end_time + 1.hour) }

      it "groups the meetings of the day by start and end time" do
        meetings_by_time = helper.meetings_for_day(component, start_time.to_date, nil)

        expect(meetings_by_time.keys).to eq(
          [
            { start_time: start_time, end_time: end_time },
            { start_time: end_time, end_time: end_time + 1.hour }
          ]
        )
        expect(meetings_by_time.values.first.pluck(:meeting)).to match_array(meetings)
        expect(meetings_by_time.values.last.pluck(:meeting)).to eq([later_meeting])
      end
    end
  end
end

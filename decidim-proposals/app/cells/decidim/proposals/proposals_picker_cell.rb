# frozen_string_literal: true

require "cell/partial"

module Decidim
  module Proposals
    # This cell renders a proposals picker.
    class ProposalsPickerCell < Decidim::ViewModel
      def show
        render
      end

      alias component model

      def form
        options[:form]
      end

      def field
        options[:field]
      end

      def form_name
        "#{form.object_name}[#{method_name}]"
      end

      def method_name
        field.to_s.sub(/s$/, "_ids")
      end

      def selected_ids
        form.object.send(method_name)
      end

      def proposal_options
        ProposalPicker.new(component).initial(selected_ids)
      end
    end
  end
end

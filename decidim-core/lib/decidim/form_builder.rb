# frozen_string_literal: true

module Decidim
  # This custom FormBuilder adds fields needed to deal with translatable fields,
  # following the conventions set on `Decidim::TranslatableAttributes`.
  class FormBuilder < LegacyFormBuilder
    include ActionView::Context
    include Decidim::TranslatableAttributes
    include Decidim::Map::Autocomplete::FormBuilder
    include Decidim::TooltipHelper

    EDITOR_IMAGE_UPLOAD_MODAL_ID = "decidim-editor-image-upload"
    EDITOR_IMAGE_UPLOAD_SNIPPET = :foot

    # Public: generates a check boxes input from a collection and adds help
    # text and errors.
    #
    # attribute - the name of the field
    # collection - the collection from which we will render the check boxes
    # value_attribute - a Symbol or a Proc defining how to find the value
    #   attribute
    # text_attribute - a Symbol or a Proc defining how to find the text
    #   attribute
    # options - a Hash with options
    # html_options - a Hash with options
    #
    # Renders a collection of check boxes.
    # rubocop:disable-next Metrics/ParameterLists
    def collection_check_boxes(attribute, collection, value_attribute, text_attribute, options = {}, html_options = {})
      error_and_help_text(attribute, options) + super
    end

    # Public: generates a radio buttons input from a collection and adds help
    # text and errors.
    #
    # attribute       - the name of the field
    # collection      - the collection from which we will render the radio buttons
    # value_attribute - a Symbol or a Proc defining how to find the value attribute
    # text_attribute  - a Symbol or a Proc defining how to find the text attribute
    # options         - a Hash with options
    # html_options    - a Hash with options
    #
    # Renders a collection of radio buttons.
    # rubocop:disable-next Metrics/ParameterLists
    def collection_radio_buttons(attribute, collection, value_attribute, text_attribute, options = {}, html_options = {})
      error_and_help_text(attribute, options) + super
    end

    # Public: Generates a form field for each locale.
    #
    # type - The form field's type, like `text_area` or `text_field`
    # name - The name of the field
    # options - The set of options to send to the field
    #
    # Renders form fields for each locale.
    def translated(type, name, options = {})
      return translated_one_locale(type, name, locales.first, options.merge(label: options[:label] || label_for(name))) if locales.count == 1

      tabs_id = sanitize_tabs_selector(options[:tabs_id] || "#{object_name}-#{name}-tabs")

      error_on_locale = locales.find { |locale| error?(name_with_locale(name, locale)) }

      label_tabs = translated_labels(name, options, tabs_id, error_on_locale)

      tabs_content = translated_tabs(type, name, options, tabs_id, error_on_locale)

      safe_join [label_tabs, tabs_content]
    end

    def datetime_field(attribute, opts = {})
      label = label_for(attribute)
      opts.reverse_merge!(
        data: {
          "date-label": I18n.t("datetime.widget.label.date", label:),
          "time-label": I18n.t("datetime.widget.label.time", label:),
          "button-date-label": I18n.t("datetime.widget.picker.date_button", label:),
          "button-time-label": I18n.t("datetime.widget.picker.time_button", label:)
        }
      )

      super
    end

    def password_field(attribute, options = {})
      field attribute, options do |opts|
        opts[:autocomplete] ||= :off
        opts[:class] ||= "input-group-field"
        super(attribute, opts)
      end
    end

    def translated_one_locale(type, name, locale, options = {})
      send(
        type,
        "#{name}_#{locale.to_s.gsub("-", "__")}",
        options.merge(label: options[:label] || label_for(name))
      )
    end

    # Public: Generates a form field for each social.
    #
    # type - The form field's type, like `text_area` or `text_field`
    # name - The name of the field
    # handlers - The social handlers to be created
    # options - The set of options to send to the field
    #
    # Renders form fields for each locale.
    def social_field(type, name, handlers, options = {})
      tabs_id = sanitize_tabs_selector(options[:tabs_id] || "#{object_name}-#{name}-tabs")

      label_tabs = content_tag(:div, class: "label--tabs") do
        field_label = label_i18n(name, options[:label] || label_for(name), required: options[:required])

        tabs_panels = "".html_safe
        if options[:label] != false
          tabs_panels = content_tag(:ul, class: "tabs tabs--lang", id: tabs_id, data: { controller: "tabs" }) do
            handlers.each_with_index.inject("".html_safe) do |string, (handler, index)|
              string + content_tag(:li, class: tab_element_class_for("title", index)) do
                title = I18n.t(".#{handler}", scope: "activemodel.attributes.#{object_name}")
                tab_content_id = sanitize_tabs_selector "#{tabs_id}-#{name}-panel-#{index}"
                content_tag(:a, title, href: "##{tab_content_id}")
              end
            end
          end
        end

        safe_join [field_label, tabs_panels]
      end

      tabs_content = content_tag(:div, class: "tabs-content", data: { tabs_content: tabs_id }) do
        handlers.each_with_index.inject("".html_safe) do |string, (handler, index)|
          tab_content_id = sanitize_tabs_selector "#{tabs_id}-#{name}-panel-#{index}"
          string + content_tag(:div, class: tab_element_class_for("panel", index), id: tab_content_id, "aria-hidden": tab_attr_aria_hidden_for(index)) do
            send(type, "#{handler}_handler", options.merge(label: false))
          end
        end
      end

      safe_join [label_tabs, tabs_content]
    end

    # Public: generates a hidden field and a container for WYSIWYG editor
    #
    # name - The name of the field
    # options - The set of options to send to the field
    #           :label - The Boolean value to create or not the input label (optional) (default: true)
    #           :toolbar - The String value to configure WYSIWYG toolbar. It should be 'basic' or
    #                      or 'full' (optional) (default: 'basic')
    #           :lines - The Integer to indicate how many lines should editor have (optional) (default: 10)
    #           :help_text - The help text to display
    #           :disabled - Whether the editor should be disabled
    #
    # Renders a container with both hidden field and editor container
    def editor(name, options = {})
      options[:disabled] ||= false
      toolbar = options.delete(:toolbar) || "basic"
      lines = options.delete(:lines) || 10
      label_text = options[:label].to_s
      label_text = label_for(name) if label_text.blank?
      options.delete(:required)
      help_text = options.delete(:help_text)
      editor_value = options.fetch(:value) { object.public_send(name) }
      editor_image = Decidim::EditorImage.new
      editor_options = editor_options(editor_image, options)
      hidden_options = editor_hidden_options(name, options)

      @template.append_stylesheet_pack_tag "decidim_editor"
      @template.append_javascript_pack_tag "decidim_editor", defer: false

      content_tag(
        :div,
        class: "editor",
        id: "#{sanitize_for_dom_selector(@object_name)}_#{sanitize_for_dom_selector(name)}"
      ) do
        template = ""
        template += label(name, label_text + required_for_attribute(name), for: nil) if options.fetch(:label, true)
        template += hidden_field(name, hidden_options.merge(id: nil))
        template += content_tag(:span, help_text, class: "help-text") if help_text
        template += content_tag(
          :div,
          nil,
          class: editor_options[:editor].delete("class").join(" "),
          data: {
            controller: :editor,
            toolbar:,
            disabled: options[:disabled],
            options: editor_options[:editor]
          }
        ) do
          safe_join [
            editor_preview(editor_value, lines, editor_options[:editor]["context"], disabled: options[:disabled]),
            content_tag(:div, nil, class: "editor-input", style: "min-height: #{lines}rem", hidden: true)
          ]
        end
        template += error_for(name, options) if error?(name)
        template += editor_upload(editor_image, editor_options[:upload])
        template.html_safe
      end
    end

    # Public: Generates a select field for areas.
    #
    # name       - The name of the field (usually area_id)
    # collection - A collection of areas or area_types.
    #              If it is areas, we sort the selectable options alphabetically.
    #
    # Returns a String.
    def areas_select(name, collection, options = {}, html_options = {})
      selectables = if collection.first.is_a?(Decidim::Area)
                      assemblies = collection
                                   .map { |a| [a.name[I18n.locale.to_s], a.id] }
                                   .sort_by { |arr| arr[0] }

                      @template.options_for_select(
                        assemblies,
                        selected: options[:selected]
                      )
                    else
                      @template.option_groups_from_collection_for_select(
                        collection,
                        :areas,
                        :translated_name,
                        :id,
                        :translated_name,
                        selected: options[:selected]
                      )
                    end

      select(name, selectables, options, html_options)
    end

    # Public: Generates a select field for resource types.
    #
    # name       - The name of the field (usually resource_type)
    # collection - A collection of resource types.
    #              The options are sorted alphabetically.
    #
    # Returns a String.
    def resources_select(name, collection, options = {})
      resources =
        collection
        .map { |r| [I18n.t(r.split("::").last.underscore, scope: "decidim.components.component_order_selector.order"), r] }
        .sort

      select(name, @template.options_for_select(resources, selected: options[:selected]), options)
    end

    # Public: Generates a picker field for selection (either simple or multiselect).
    #
    # attribute     - The name of the object's attribute.
    # options       - A Hash with options:
    # - multiple: Multiple mode, to allow selection of multiple items.
    # - label: Show label?
    # - name: (optional) The name attribute of the input elements.
    # prompt_params - Hash with options:
    # - url: The url where the ajax endpoint that will fill the content of the selector popup (the prompt).
    # - text: Text in the button to open the Data Picker selector.
    #
    # Also it should receive a block that returns a Hash with :url and :text for each selected scope
    #
    # Returns an html String.
    def data_picker(attribute, options = {}, prompt_params = {})
      picker_options = {
        id: "#{@object_name}_#{attribute}",
        class: "picker-#{options[:multiple] ? "multiple" : "single"}",
        name: options[:name] || "#{@object_name}[#{attribute}]"
      }
      picker_options[:class] += " is-invalid-input" if error?(attribute)
      picker_options[:class] += " picker-autosort" if options[:autosort]

      items = object.send(attribute).collect { |item| [item, yield(item)] }

      template = ""
      template += label(attribute, label_for(attribute) + required_for_attribute(attribute)) unless options[:label] == false
      template += error_and_help_text(attribute, options)
      template += @template.render("decidim/widgets/data_picker", picker_options:, prompt_params:, items:)
      template.html_safe
    end

    # Public: Override so checkboxes are rendered before the label.
    def check_box(attribute, options = {}, checked_value = "1", unchecked_value = "0")
      custom_label(attribute, options[:label], options[:label_options], field_before_label: true) do
        options.delete(:label)
        options.delete(:label_options)
        super(attribute, options.except(:help_text), checked_value, unchecked_value)
      end + error_and_help_text(attribute, options)
    end

    # Public: Generates a file upload field for Decidim::Attachment type of attachment.
    # It is similar to upload method, but it changes some options so that attachment can
    # have title and different upload validations.
    #
    # attribute    - The String name of the attribute to build the field.
    # options      - A Hash with options to build the field. See upload method for
    # more detailed information.
    def attachment(attribute, options = {})
      object_attachment = object.respond_to?(:attachment) && object.attachment.present?
      record = object_attachment ? object.attachment : object
      options = {
        titled: options[:multiple],
        resource_class: "Decidim::Attachment",
        show_current: false,
        max_file_size: max_file_size(record, :file),
        label: I18n.t("decidim.forms.upload.labels.add_attachment"),
        button_edit_label: I18n.t("decidim.forms.upload.labels.edit_image"),
        extension_allowlist: Decidim.organization_settings(record).upload_allowed_file_extensions
      }.merge(options)

      # Upload help uses extension allowlist from the options so we need to call this AFTER setting the defaults.
      options[:help] = upload_help(record, attribute, options) if options[:help].blank?

      upload(attribute, options)
    end

    # Public: Generates a file upload field and sets the form as multipart.
    # If the file is an image it displays the default image if present or the current one.
    # By default it also generates a button to replace the file.
    #
    # attribute    - The String name of the attribute to build the field.
    # options      - A Hash with options to build the field.
    #              * max_file_size: Maximum size for the file (If you really want to change max
    #                 file size you should probably change it in validator).
    #              * resource_name: Name of the resource (e.g. user)
    #              * resource_class: Attribute's resource class (e.g. Decidim::User)
    #              * resource_class: Class of the resource (e.g. user)
    #              * required: Whether the file is required or not (false by default).
    #              * titled: Whether the file can have title or not.
    #              * show_current: Whether the current file is displayed next to the button.
    #              * help: Array of help messages which are displayed inside of the upload modal.
    #              * dimensions_info: Hash about resize dimensions (e.g. {:medium=>{:processor=>:resize_to_fit, :dimensions=>[600, 160]}})
    #                 produces 'Resized to fit 600 x 160 px.'
    #              * extension_allowlist: Array of allowed file extensions (e.g. %w(jpeg jpg png))
    #              * label: Label for the attribute
    #              * button_label: Label for the button
    #              * button_edit_label: Button label when file is already selected.
    def upload(attribute, options = {})
      self.multipart = true
      max_file_size = options[:max_file_size] || max_file_size(object, attribute)
      button_label = options[:button_label] || choose_button_label(attribute)
      help_messages = options[:help] || upload_help(object, attribute, options)

      options = {
        attribute:,
        resource_name: @object_name,
        resource_class: options[:resource_class]&.to_s || resource_class(attribute),
        required: false,
        titled: false,
        show_current: true,
        max_file_size:,
        help: help_messages,
        label: label_for(attribute),
        button_label:,
        button_edit_label: I18n.t("decidim.forms.upload.labels.replace")
      }.merge(options)

      upload_cell = ::Decidim::ViewModel.cell(
        "decidim/upload_modal",
        self,
        options
      ).call

      options_without_help = options.dup
      options_without_help.delete(:help)
      options_without_help.delete(:help_text)

      upload_cell + error_and_help_text(attribute, options_without_help) + (options[:required] ? abide_error_element(attribute, for: "#{attribute}_validation") : "")
    end

    def max_file_size(record, attribute)
      Decidim::FileValidatorHumanizer.new(record, attribute).max_file_size
    end

    def choose_button_label(attribute)
      @choose_button_label ||= begin
        if resource_class(attribute).attached_config[attribute].uploader <= Decidim::ImageUploader
          I18n.t("decidim.forms.upload.labels.add_image")
        else
          I18n.t("decidim.forms.upload.labels.add_file")
        end
      rescue NoMethodError
        I18n.t("decidim.forms.upload.labels.add_file")
      end
    end

    def upload_help(record, attribute, options = {})
      humanizer = FileValidatorHumanizer.new(record, attribute)

      help_scope = if options[:help_i18n_scope].present?
                     options[:help_i18n_scope]
                   elsif humanizer.uploader.is_a?(Decidim::ImageUploader)
                     "decidim.forms.file_help.image"
                   else
                     "decidim.forms.file_help.file"
                   end

      help_messages = if options[:help_i18n_messages].present?
                        Array(options[:help_i18n_messages])
                      else
                        %w(message_1 message_2)
                      end

      help_messages = help_messages.each.map { |msg| I18n.t(msg, scope: help_scope) } + humanizer.messages
      help_messages += extension_allowlist_help(options[:extension_allowlist]) if options[:extension_allowlist]
      help_messages += image_dimensions_help(options[:dimensions_info]) if options[:dimensions_info]
      help_messages
    end

    # Public: Returns the translated name for the given attribute.
    #
    # attribute    - The String name of the attribute to return the name.
    def label_for(attribute)
      if object.class.respond_to?(:human_attribute_name)
        object.class.human_attribute_name(attribute)
      else
        attribute.to_s.humanize
      end
    end

    def form_field_for(attribute, options = {})
      if attribute == :body
        text_area(attribute, options.merge(rows: 10))
      else
        text_field(attribute, options)
      end
    end

    # Discard the pattern attribute which is not allowed for textarea elements.
    def text_area(attribute, options = {})
      field(attribute, options) do |opts|
        opts.delete(:pattern)
        @template.send(
          :text_area,
          @object_name,
          attribute,
          objectify_options(opts)
        )
      end
    end

    private

    def translated_tabs(type, name, options, tabs_id, error_on_locale = nil)
      content_tag(:div, class: "tabs-content", data: { tabs_content: tabs_id }) do
        locales.each_with_index.inject("".html_safe) do |string, (locale, index)|
          tab_content_id = sanitize_tabs_selector "#{tabs_id}-#{name}-panel-#{index}"

          aria_hidden = (error_on_locale.present? ? !locale.eql?(error_on_locale) : index.positive?).to_s
          css_class = if error_on_locale.present?
                        tab_element_class_for("panel", locale.eql?(error_on_locale) ? 0 : 1)
                      else
                        tab_element_class_for("panel", index)
                      end

          string + content_tag(:div, class: css_class, id: tab_content_id, "aria-hidden": aria_hidden) do
            send(type, name_with_locale(name, locale), options.merge(label: false))
          end
        end
      end
    end

    def create_language_selector(locales, tabs_id, name, error_on_locale = nil)
      if locales.count > 4
        language_selector_select(locales, tabs_id, name, error_on_locale)
      else
        language_tabs(locales, tabs_id, name, error_on_locale)
      end
    end

    def translated_labels(name, options, tabs_id, error_on_locale = nil)
      content_tag(:div, class: "label--tabs") do
        field_label = label_i18n(name, options[:label] || label_for(name), required: options[:required])

        language_selector = "".html_safe
        language_selector = create_language_selector(locales, tabs_id, name, error_on_locale) if options[:label] != false

        safe_join [field_label, language_selector]
      end
    end

    def editor_hidden_options(name, options)
      hidden_options = extract_validations(name, options).merge(options)
      if hidden_options[:minlength] || hidden_options[:maxlength]
        hidden_options[:data] ||= {}
        hidden_options[:data][:controller] ||= ""
        hidden_options[:data][:controller] += " character-counter"
      end
      hidden_options
    end

    # Private: Render inputs inside the label and to automatically inject validations
    # from the object.
    #
    # attribute    - The String name of the attribute to build the field.
    # options      - A Hash with options to build the field.
    # html_options - An optional Hash with options to pass to the html element.
    #
    # Returns a String
    def field(attribute, options, html_options = nil, &)
      label = options.delete(:label)
      label_options = options.delete(:label_options) || {}
      custom_label(attribute, label, { required: options[:required] }.merge(label_options)) do
        field_with_validations(attribute, options, html_options, &)
      end
    end

    # Private: Builds a form field and detects validations from
    # the form object.
    #
    # attribute    - The String name of the attribute to build the field.
    # options      - A Hash with options to build the field.
    # html_options - An optional Hash with options to pass to the html element.
    #
    # Returns a String.
    def field_with_validations(attribute, options, html_options)
      class_options = html_options || options

      if error?(attribute)
        class_options[:class] = class_options[:class].to_s
        class_options[:class] += " is-invalid-input"
      end

      help_text = options.delete(:help_text)

      class_options = extract_validations(attribute, options).merge(class_options)

      content = yield(class_options)
      content += abide_error_element(attribute) if class_options[:pattern] || class_options[:required]
      content = content.html_safe

      html = error_and_help_text(attribute, options.merge(help_text:))
      html + content
    end

    # rubocop: disable Metrics/CyclomaticComplexity
    # rubocop: disable Metrics/PerceivedComplexity

    # Private: Builds a Hash of options to be injected at the HTML output as
    # HTML5 validations.
    #
    # attribute - The String name of the attribute to extract the validations.
    # options - A Hash of options to extract validations.
    #
    # Returns a Hash.
    def extract_validations(attribute, options)
      min_length = options.delete(:minlength) || length_for_attribute(attribute, :minimum) || 0
      max_length = options.delete(:maxlength) || length_for_attribute(attribute, :maximum)

      validation_options = {}
      validation_options[:pattern] = "^(.|[\n\r]){#{min_length},#{max_length}}$" if min_length.to_i.positive? || max_length.to_i.positive?
      validation_options[:required] = options[:required] || attribute_required?(attribute)
      validation_options[:minlength] ||= min_length if min_length.to_i.positive?
      validation_options[:maxlength] ||= max_length if max_length.to_i.positive?
      validation_options
    end
    # rubocop: enable Metrics/CyclomaticComplexity
    # rubocop: enable Metrics/PerceivedComplexity

    # Private: Tries to find if an attribute is required in the form object.
    #
    # Returns Boolean.
    def attribute_required?(attribute)
      validator = find_validator(attribute, ActiveModel::Validations::PresenceValidator) ||
                  find_validator(attribute, TranslatablePresenceValidator)

      return unless validator

      # Check if the if condition is present and it evaluates to true
      if_condition = validator.options[:if]
      validator_if_condition = if_condition.nil? ||
                               (string_or_symbol?(if_condition) ? object.send(if_condition) : if_condition.call(object))

      # Check if the unless condition is present and it evaluates to false
      unless_condition = validator.options[:unless]
      validator_unless_condition = unless_condition.nil? ||
                                   (string_or_symbol?(unless_condition) ? !object.send(unless_condition) : !unless_condition.call(object))

      validator_if_condition && validator_unless_condition
    end

    def string_or_symbol?(obj)
      obj.is_a?(String) || obj.is_a?(Symbol)
    end

    # Private: Tries to find a length validator in the form object.
    #
    # attribute - The attribute to look for the validations.
    # type      - A Symbol for the type of length to fetch. Currently only :minimum & :maximum are supported.
    #
    # Returns an Integer or Nil.
    def length_for_attribute(attribute, type)
      length_validator = find_validator(attribute, ActiveModel::Validations::LengthValidator)
      return length_validator.options[type] if length_validator

      length_validator = find_validator(attribute, ProposalLengthValidator) if Object.const_defined?("ProposalLengthValidator")
      if length_validator
        length = length_validator.options[type]
        return length.call(object) if length.respond_to?(:call)

        return length
      end

      nil
    end

    # Private: Finds a validator.
    #
    # attribute - The attribute to validate.
    # klass     - The Class of the validator to find.
    #
    # Returns a klass object.
    def find_validator(attribute, klass)
      return unless object.respond_to?(:_validators)

      object._validators[attribute.to_sym].find { |validator| validator.instance_of?(klass) }
    end

    # Private: Render the text of the label before the input, instead of after.
    #
    # attribute - The String name of the attribute we are build the label.
    # text      - The String text to use as label.
    # options   - A Hash to build the label.
    #
    # Returns a String.
    # rubocop:disable Metrics/CyclomaticComplexity
    # rubocop:disable Metrics/PerceivedComplexity
    def custom_label(attribute, text, options, field_before_label: false, show_required: true)
      return block_given? ? yield.html_safe : "".html_safe if text == false

      required = options.is_a?(Hash) && options.delete(:required)
      text = default_label_text(object, attribute) if text.nil? || text == true
      if show_required
        text +=
          if required
            required_indicator
          else
            required_for_attribute(attribute)
          end
      end

      text = if field_before_label && block_given?
               safe_join([yield, text.html_safe])
             elsif block_given?
               safe_join([text.html_safe, yield])
             else
               text
             end
      label(attribute, text, options || {})
    end

    # render p tag instead of label for proposals "add a document"
    def custom_paragraph(attribute, text, options, field_before_label: false, show_required: true)
      return "".html_safe if text == false

      required = options.is_a?(Hash) && options.delete(:required)
      text = default_label_text(object, attribute) if text.nil? || text == true
      if show_required
        text +=
          if required
            required_indicator
          else
            required_for_attribute(attribute)
          end
      end

      text = if field_before_label && block_given?
               safe_join([yield, text.html_safe])
             elsif block_given?
               safe_join([text.html_safe, yield])
             else
               text
             end
      content_tag(:p, text.html_safe, class: "text-lg font-semibold")
    end
    # rubocop:enable Metrics/PerceivedComplexity
    # rubocop:enable Metrics/CyclomaticComplexity

    # Private: Builds a span to be shown when there is a validation error in a field.
    # It looks for the text that will be the content in a similar way `human_attribute_name`
    # does it.
    #
    # attribute - The name of the attribute of the field.
    # options - A Hash of options:
    #           :for - The ID of the input field this error is for (adds data-form-error-for attribute)
    #
    # Returns a String.
    def abide_error_element(attribute, options = {})
      defaults = []
      defaults << :"decidim.forms.errors.#{object.class.model_name.i18n_key}.#{attribute}"
      defaults << :"decidim.forms.errors.#{attribute}"
      defaults << :"forms.errors.#{attribute}"
      defaults << :"decidim.forms.errors.error"

      i18n_options = { count: 1, default: defaults }

      text = I18n.t(defaults.shift, **i18n_options)
      tag_options = { class: "form-error" }
      tag_options[:"data-form-error-for"] = options[:for] if options[:for]
      content_tag(:span, text, tag_options)
    end

    def tab_element_class_for(type, index)
      element_class = "tabs-#{type}"
      element_class += " is-active" if index.zero?
      element_class
    end

    def tab_attr_aria_hidden_for(index)
      index.positive?.to_s
    end

    def locales
      @locales ||= if @template.respond_to?(:available_locales)
                     Set.new([@template.current_locale] + @template.available_locales).to_a
                   else
                     Decidim.available_locales
                   end
    end

    def name_with_locale(name, locale)
      "#{name}_#{locale.to_s.gsub("-", "__")}"
    end

    def label_i18n(attribute, text = nil, options = {})
      errored = error?(attribute) || locales.any? { |locale| error?(name_with_locale(attribute, locale)) }

      if errored
        options[:class] ||= ""
        options[:class] += " is-invalid-label"
      end
      text +=
        if options.delete(:required)
          required_indicator
        else
          required_for_attribute(attribute)
        end

      label(attribute, (text || "").html_safe, options)
    end

    def required_for_attribute(attribute)
      return required_indicator if attribute_required?(attribute)

      "".html_safe
    end

    def required_indicator
      visible_title = content_tag(:span, "*", "aria-hidden": true)
      screenreader_title = content_tag(
        :span,
        I18n.t("required", scope: "forms"),
        class: "sr-only"
      )
      with_tooltip(I18n.t("required", scope: "forms"), options.merge(class: "top")) do
        content_tag(
          :span,
          visible_title + screenreader_title,
          class: "label-required"
        )
      end.html_safe
    end

    # Private: Returns the help text and error tags at the end of the field.
    # Modified to change the tag to a valid HTML tag inside the <label> element.
    def error_and_help_text(attribute, options = {})
      html = ""
      html += content_tag(:span, options[:help_text], class: "help-text") if options[:help_text]
      html += error_for(attribute, options) || ""
      html.html_safe
    end

    def ruby_format_to_datepicker(ruby_date_format)
      ruby_date_format.gsub("%d", "dd").gsub("%m", "mm").gsub("%Y", "yyyy").gsub("%H", "hh").gsub("%M", "ii")
    end

    def sanitize_tabs_selector(id)
      id.tr("[", "-").tr("]", "-")
    end

    def sanitize_for_dom_selector(name)
      name.to_s.parameterize.underscore
    end

    def extension_allowlist_help(extension_allowlist)
      [I18n.t("extension_allowlist", scope: "decidim.forms.files", extensions: extension_allowlist.map { |ext| ext }.join(", "))]
    end

    def image_dimensions_help(dimensions_info)
      sorted_info = dimensions_info.values.sort do |infoa, infob|
        texta, textb = [infoa[:processor], infob[:processor]].map do |processor|
          I18n.t("processors.#{processor}", scope: "decidim.forms.images", dimensions: "")
        end
        widtha, heighta = infoa[:dimensions]
        widthb, heightb = infob[:dimensions]

        [
          texta <=> textb,
          widtha <=> widthb,
          heighta <=> heightb
        ].find { |cmp| !cmp.zero? } || 0
      end
      sorted_info.map do |info|
        dimensions = I18n.t("dimensions", scope: "decidim.forms.images", width: info[:dimensions].first, height: info[:dimensions].last)
        I18n.t(
          "processors.#{info[:processor]}",
          scope: "decidim.forms.images",
          dimensions:
        ).html_safe
      end
    end

    # Private: Creates a tag from the given options for the field prefix and
    # suffix. Make the generated HTML valid since these elements are printed
    # within <label> elements and <div>'s are not allowed there.
    def tag_from_options(name, options)
      return "".html_safe unless options && options[:value].present?

      content_tag(:span,
                  content_tag(:span, options[:value], class: name),
                  class: "columns")
    end

    # i18n-tasks-use t('locale.name_with_error')
    # i18n-tasks-use t('locale.name')
    def language_selector_select(locales, tabs_id, name, error_on_locale = nil)
      content_tag(:div) do
        content_tag(:select, id: tabs_id, class: "language-change", data: { controller: "language-change" }) do
          locales.each_with_index.inject("".html_safe) do |string, (locale, index)|
            title = locale.eql?(error_on_locale) ? "name_with_error" : "name"
            title = I18n.with_locale(locale) { I18n.t(title, scope: "locale") }
            tab_content_id = sanitize_tabs_selector "#{tabs_id}-#{name}-panel-#{index}"
            string + content_tag(:option, title, value: "##{tab_content_id}", selected: locale.eql?(error_on_locale))
          end
        end
      end
    end

    def language_tabs(locales, tabs_id, name, error_on_locale = nil)
      content_tag(:ul, class: "tabs tabs--lang", role: "tablist", id: tabs_id, data: { controller: "tabs" }) do
        locales.each_with_index.inject("".html_safe) do |string, (locale, index)|
          display = if error_on_locale.nil?
                      index
                    else
                      locale.eql?(error_on_locale) ? 0 : 1
                    end

          css_class = tab_element_class_for("title", display)
          string + content_tag(:li, class: css_class, role: "presentation") do
            title = I18n.with_locale(locale) { I18n.t("name", scope: "locale") }
            element_class = nil
            element_class = "is-tab-error" if locale.eql?(error_on_locale)
            tab_content_id = sanitize_tabs_selector "#{tabs_id}-#{name}-panel-#{index}"
            content_tag(:a, title, href: "##{tab_content_id}", class: element_class, role: "tab", aria: { selected: display.zero? ? "true" : "false", controls: tab_content_id },
                                   tabindex: display.zero? ? 0 : -1)
          end
        end
      end
    end

    # Private: Determines the correct resource class for validators from the
    # object or its PassthruValidator.
    def resource_class(attribute)
      if object._validators[attribute].is_a?(Array) && object._validators[attribute].size.positive?
        passthru = object._validators[attribute].find { |v| v.is_a?(PassthruValidator) }
        return passthru.options[:to] if passthru && passthru.options[:to].present?
      end
      klass = object.send(attribute)
      return object.send(attribute).record.class if klass.respond_to?(:record) && klass.record.present?

      object.class
    end

    # Private: creates a lightweight preview for the editor content. The actual
    # editor is initialized later by JavaScript when the field becomes visible.
    # The preview is focusable so keyboard users can reach editors that are
    # outside the viewport. Disabled editors are initialized later as read-only
    # editors, so their preview must show the whole content while it is the only
    # representation of the field, and must not add a tab stop.
    def editor_preview(value, lines, context, disabled: false)
      preview = if value.present?
                  context == "participant" ? @template.decidim_sanitize_editor(value) : @template.decidim_sanitize_editor_admin(value)
                end

      style = "min-height: #{lines}rem"
      style += "; max-height: #{lines}rem" unless disabled

      attributes = { class: "editor-preview", style: }
      attributes[:tabindex] = 0 unless disabled

      content_tag(:div, preview, **attributes)
    end

    # Private: creates the options to pass to the view editor and its attached
    # upload modal.
    def editor_options(editor_image, options)
      upload_options = options.delete(:image_upload) || {}
      upload_options[:modal_id] ||= EDITOR_IMAGE_UPLOAD_MODAL_ID

      resource_mentionable = options.delete(:resource_mentionable)

      editor_classes = ["editor-container"]
      editor_classes << "js-resource-mentions" if resource_mentionable

      editor_options = {
        class: editor_classes,
        context: options.delete(:context) || "admin",
        content_types: {
          image: editor_image.attached_uploader(:file).content_type_allowlist
        },
        upload_images_path: Decidim::Core::Engine.routes.url_helpers.editor_images_path,
        drag_and_drop_help_text: I18n.t("drag_and_drop_help", scope: "decidim.editor_images"),
        upload_dialog_selector: "##{upload_options[:modal_id]}"
      }.transform_keys { |key| key.to_s.camelize(:lower) }

      mentionable = options.delete(:mentionable)
      editor_options[:mention] = mention_options(mentionable) if mentionable
      editor_options[:emoji] = options.delete(:emojiable)
      @template.append_javascript_pack_tag("decidim_emoji", defer: true) if editor_options[:emoji]

      { editor: editor_options, upload: upload_options }
    end

    def mention_options(mentionable)
      mention_options = mentionable.is_a?(Hash) ? mentionable.dup : {}
      mention_options[:searchPromptMessage] ||= I18n.t("decidim.shared.mentions.search_prompt")

      mention_options
    end

    # Private: creates a shared upload modal for the editors on the page. The
    # modal is added as a page-level snippet when possible so it is not cloned
    # with dynamic-field templates. Modals are rendered once per modal ID so
    # editors with custom IDs still get their own dialog.
    def editor_upload(editor_image, options = {})
      upload_options = {
        titled: true,
        modal_only: true,
        modal_id: EDITOR_IMAGE_UPLOAD_MODAL_ID,
        resource_class: "Decidim::EditorImage",
        show_current: false,
        max_file_size: max_file_size(editor_image, :file),
        label: I18n.t("decidim.forms.upload.labels.add_image"),
        button_edit_label: I18n.t("decidim.forms.upload.labels.edit_image")
      }.merge(options || {})

      return "" if editor_upload_rendered?(upload_options[:modal_id])

      if upload_options[:help].blank?
        # Upload help uses extension allowlist from the options so we need to call this AFTER setting the defaults.
        upload_options[:help] = upload_help(
          editor_image,
          :file,
          help_i18n_scope: "decidim.forms.file_help.image"
        )
      end

      field = nil
      @template.form_for(editor_image, url: "") do |form|
        field = capture { form.upload(:file, upload_options) }
      end

      record_editor_upload_rendered(upload_options[:modal_id])
      if @template.respond_to?(:snippets)
        @template.snippets.add(EDITOR_IMAGE_UPLOAD_SNIPPET, field)
        ""
      else
        field
      end
    end

    def editor_upload_rendered?(modal_id)
      rendered_modal_ids.include?(modal_id)
    end

    def record_editor_upload_rendered(modal_id)
      rendered_modal_ids << modal_id
    end

    def rendered_modal_ids
      @template.instance_variable_get(:@decidim_editor_image_upload_modal_ids) ||
        @template.instance_variable_set(:@decidim_editor_image_upload_modal_ids, [])
    end
  end
end

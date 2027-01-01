# frozen_string_literal: true

require "spec_helper"

describe "Editor" do
  include Decidim::FrontEndDataTestHelpers
  include Decidim::FrontEndFileTestHelpers

  let!(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:context_current_participatory_space) { "" }

  # Which features to enable for the toolbar: basic|full
  let(:features) { "basic" }

  let(:editor_content) { "" }
  let(:editor_options) { {} }
  let(:record) { OpenStruct.new(body: editor_content) }
  let(:form) { Decidim::FormBuilder.new(:record, record, template, {}) }
  let(:template_class) do
    Class.new(ActionView::Base) do
      include Decidim::SanitizeHelper

      def protect_against_forgery?
        false
      end

      def snippets
        @snippets ||= Decidim::Snippets.new
      end
    end
  end
  let(:editor_fields) { form.editor(:body, toolbar: features, **editor_options) }
  let(:template) { template_class.new(ActionView::LookupContext.new(ActionController::Base.view_paths), {}, []) }

  let(:html_document) do
    js_configs = {
      api_path: "/api",
      messages: {
        editor: I18n.t("editor"),
        selfxssWarning: I18n.t("decidim.security.selfxss_warning"),
        characterCounter: {
          charactersAtLeast: {
            one: I18n.t("forms.length_validator.minimum.one", count: "%count%", default: "forms.length_validator.minimum.other"),
            other: I18n.t("forms.length_validator.minimum.other", count: "%count%")
          },
          charactersLeft: {
            one: I18n.t("decidim.components.add_comment_form.remaining_characters_1", count: "%count%"),
            other: I18n.t("decidim.components.add_comment_form.remaining_characters", count: "%count%")
          }
        }
      }
    }
    editor_wrapper = editor_fields
    meta_context = "<meta name='context-current-participatory-space' content='#{context_current_participatory_space}'>"
    content_wrapper = <<~HTML
      <div data-content>
        <main>
          <div>
            <div class="text-center py-12">
              <h1 class="h1 decorator inline-block text-left">Editor test</h1>
            </div>
            <div class="page__container">
              <form action="/form_action" method="post" data-controller="test">
                #{editor_wrapper}
              </form>
            </div>
          </div>
        </main>
      </div>
    HTML
    template.instance_eval do
      <<~HTML.strip
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <title>Editor Test</title>
          <!--
            The CSRF token has to exist on the page for the image uploads to
            work but the value does not matter as we are disabling the forgery
            protection.
          -->
          <meta name="csrf-token" content="abcdef0123456789">
          #{meta_context}
          #{stylesheet_pack_tag "decidim_core", media: "all"}
          #{javascript_pack_tag "decidim_core", "decidim_controllers", defer: false}
        </head>
        <body>
          <header>
            <a href="#content">Skip to main content</a>
          </header>
          #{content_wrapper}
          #{snippets.display(:foot)}
          <footer>Decidim</footer>
          <script>
            Decidim.config.set(#{js_configs.to_json});
            window.isTestEnvironment = true;
          </script>
        </body>
        </html>
      HTML
    end
  end

  # Element helpers for the tests
  let(:prosemirror_selector) { ".editor .editor-input .ProseMirror" }
  let(:toolbar) { find(".editor .editor-toolbar") }
  let(:prosemirror) { find(prosemirror_selector) }

  before do
    # Create a temporary route to display the generated HTML in a correct site
    # context.
    final_html = html_document
    Rails.application.routes.draw do
      # Core routes for the image uploads and API
      mount Decidim::Core::Engine => "/"

      # Necessary ActiveStorage routes for the image uploads and displaying user
      # avatars through the API
      scope ActiveStorage.routes_prefix do
        get "/blobs/redirect/:signed_id/*filename" => "active_storage/blobs/redirect#show", :as => :rails_service_blob
        get "/representations/redirect/:signed_blob_id/:variation_key/*filename" => "active_storage/representations/redirect#show", :as => :rails_blob_representation
        get "/disk/:encoded_key/*filename" => "active_storage/disk#show", :as => :rails_disk_service
        post "/direct_uploads" => "active_storage/direct_uploads#create", :as => :rails_direct_uploads
      end
      direct :rails_representation do |representation, options|
        signed_blob_id = representation.blob.signed_id
        variation_key = representation.variation.key
        filename = representation.blob.filename

        route_for(:rails_blob_representation, signed_blob_id, variation_key, filename, options)
      end
      direct :rails_blob do |blob, options|
        route_for(ActiveStorage.resolve_model_to_route, blob, options)
      end
      direct :rails_storage_redirect do |model, options|
        route_for(:rails_service_blob, model.signed_id, model.filename, options)
      end

      # The actual editor testing route for these specs
      get "test_editor", to: ->(_) { [200, {}, [final_html]] }
    end

    # Login needed for uploading the images
    switch_to_host(organization.host)
    login_as user, scope: :user

    visit "/test_editor"

    wait_for_editor_initialization
  end

  after do
    expect_no_js_errors

    # Reset the routes back to original
    Rails.application.reload_routes!
  end

  it_behaves_like "accessible page"

  context "with basic toolbar controls" do
    before do
      prosemirror.native.send_keys "Hello, world!", [:enter], "Another paragraph."
      prosemirror.native.send_keys [:shift, *Array.new(10).map { :left }]
    end

    it "bold" do
      click_toggle("bold")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <strong>paragraph.</strong></p>
        HTML
      )

      click_toggle("bold")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "italic" do
      click_toggle("italic")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <em>paragraph.</em></p>
        HTML
      )

      click_toggle("italic")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "underline" do
      click_toggle("underline")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <u>paragraph.</u></p>
        HTML
      )

      click_toggle("underline")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "hardBreak" do
      click_toggle("hardBreak")
      prosemirror.native.send_keys "New line"
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <br>New line</p>
        HTML
      )
    end

    it "orderedList" do
      click_toggle("orderedList")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <ol><li><p>Another paragraph.</p></li></ol>
        HTML
      )

      click_toggle("orderedList")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "bulletList" do
      click_toggle("bulletList")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <ul><li><p>Another paragraph.</p></li></ul>
        HTML
      )

      click_toggle("bulletList")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "link" do # rubocop:disable RSpec/ExampleLength
      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://decidim.org"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <a href="https://decidim.org" target="_blank">paragraph.</a></p>
        HTML
      )

      within prosemirror_selector do
        find("a").double_click
      end
      sleep 0.5
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://docs.decidim.org"
        select "Default (same tab)", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.2
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <a href="https://docs.decidim.org">paragraph.</a></p>
        HTML
      )

      # Test that editing works also when re-clicking the link toolbar button
      click_toggle("link")
      sleep 0.5
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://try.decidim.org"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another <a href="https://try.decidim.org" target="_blank">paragraph.</a></p>
        HTML
      )

      click_toggle("common:eraseStyles")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "common:eraseStyles" do
      click_toggle("bold")
      click_toggle("italic")
      click_toggle("underline")
      click_toggle("orderedList")
      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://decidim.org"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end

      click_toggle("common:eraseStyles")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "codeBlock" do
      click_toggle("codeBlock")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <pre><code>Another paragraph.</code></pre>
        HTML
      )

      click_toggle("codeBlock")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "blockquote" do
      click_toggle("blockquote")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <blockquote><p>Another paragraph.</p></blockquote>
        HTML
      )

      click_toggle("blockquote")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end

    it "indent:indent and indent:outdent" do
      click_toggle("indent:indent")
      click_toggle("indent:indent")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p class="editor-indent-2">Another paragraph.</p>
        HTML
      )

      click_toggle("indent:outdent")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p class="editor-indent-1">Another paragraph.</p>
        HTML
      )

      click_toggle("indent:outdent")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end
  end

  context "with content toolbar controls" do
    let(:features) { "content" }

    before do
      prosemirror.native.send_keys "Hello, world!", [:enter], "Another paragraph."
      prosemirror.native.send_keys [:shift, *Array.new(15).map { :left }]
    end

    it "heading" do
      prosemirror.native.send_keys :up
      %w(2 3 4 5 6).each do |level|
        tag = "h#{level}"
        select_control("heading", level)
        expect_value(
          <<~HTML
            <#{tag}>Hello, world!</#{tag}>
            <p>Another paragraph.</p>
          HTML
        )
      end

      select_control("heading", "normal")
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <p>Another paragraph.</p>
        HTML
      )
    end
  end

  context "with full toolbar controls" do
    let(:features) { "full" }

    before do
      prosemirror.native.send_keys "Hello, world!"
    end

    it "videoEmbed" do # rubocop:disable RSpec/ExampleLength
      click_toggle("videoEmbed")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Video URL", with: "https://www.youtube.com/watch?v=f6JMgJAQ2tc"
        fill_in "Title", with: "Decidim"
        find("button[data-action='save']").click
      end

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-videoEmbed" data-video-embed="https://www.youtube.com/watch?v=f6JMgJAQ2tc">
            <div>
              <iframe src="https://www.youtube-nocookie.com/embed/f6JMgJAQ2tc?cc_load_policy=1&amp;modestbranding=1" title="Decidim" frameborder="0" allowfullscreen="true"></iframe>
            </div>
          </div>
        HTML
      )

      click_toggle("videoEmbed")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Video URL", with: "https://www.youtube.com/watch?v=zhMMW0TENNA"
        fill_in "Title", with: "Free Open-Source"
        find("button[data-action='save']").click
      end

      sleep 0.5

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-videoEmbed" data-video-embed="https://www.youtube.com/watch?v=zhMMW0TENNA">
            <div>
              <iframe src="https://www.youtube-nocookie.com/embed/zhMMW0TENNA?cc_load_policy=1&amp;modestbranding=1" title="Free Open-Source" frameborder="0" allowfullscreen="true"></iframe>
            </div>
          </div>
        HTML
      )

      # Test that updating the video works using ENTER
      click_toggle("videoEmbed")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Video URL", with: "https://www.youtube.com/watch?v=ahVZLOlE3GE"
        fill_in "Title", with: "La plataforma digital"
        find("[data-input='src'] input").native.send_keys [:enter]
      end

      sleep 0.5

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-videoEmbed" data-video-embed="https://www.youtube.com/watch?v=ahVZLOlE3GE">
            <div>
              <iframe src="https://www.youtube-nocookie.com/embed/ahVZLOlE3GE?cc_load_policy=1&amp;modestbranding=1" title="La plataforma digital" frameborder="0" allowfullscreen="true"></iframe>
            </div>
          </div>
        HTML
      )
    end

    it "image" do
      click_toggle("image")
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "City landscape"

        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-image" data-image="">
            <img src="#{src}" alt="City landscape">
          </div>
        HTML
      )
    end

    it "allows adding images through clicking the dropzone" do
      click_toggle("image")
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "select")
        fill_in "Alternative text for the image", with: "City landscape"

        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path
      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-image" data-image="">
            <img src="#{src}" alt="City landscape">
          </div>
        HTML
      )
    end

    it "allows adding a link to an image" do
      click_toggle("image")
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "City landscape"

        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path

      # Select the image and add a link
      within prosemirror_selector do
        find("img").click
      end

      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://example.com"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <a href="https://example.com" target="_blank" rel="noopener noreferrer">
            <div class="editor-content-image" data-image="">
              <img src="#{src}" alt="City landscape">
            </div>
          </a>
        HTML
      )
    end

    it "allows editing an image link" do
      click_toggle("image")
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "City landscape"

        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path

      # Select the image and add a link
      within prosemirror_selector do
        find("img").click
      end

      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://example.com"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5

      # Edit the link
      within prosemirror_selector do
        find("img").click
      end

      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        expect(page).to have_field("Link URL", with: "https://example.com")
        fill_in "Link URL", with: "https://docs.example.com"
        select "Default (same tab)", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <a href="https://docs.example.com">
            <div class="editor-content-image" data-image="">
              <img src="#{src}" alt="City landscape">
            </div>
          </a>
        HTML
      )
    end

    it "allows removing a link from an image" do
      click_toggle("image")
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "City landscape"

        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path

      # Select the image and add a link
      within prosemirror_selector do
        find("img").click
      end

      click_toggle("link")
      within "[data-dialog][aria-hidden='false']" do
        fill_in "Link URL", with: "https://example.com"
        select "New tab", from: "Target"
        find("button[data-action='save']").click
      end
      sleep 0.5

      # Remove the link using the bubble menu
      within prosemirror_selector do
        find("img").click
      end

      within ".editor [data-bubble-menu] [data-linkbubble]" do
        click_on "Remove"
      end

      expect_value(
        <<~HTML
          <p>Hello, world!</p>
          <div class="editor-content-image" data-image="">
            <img src="#{src}" alt="City landscape">
          </div>
        HTML
      )
    end
  end

  context "with multiple editors sharing the image upload modal" do
    let(:features) { "full" }
    let(:record) { OpenStruct.new(body: editor_content, title: "") }
    let(:editor_fields) do
      form.editor(:body, toolbar: features) + form.editor(:title, toolbar: features)
    end

    it "uploads the image into the editor that opened the dialog" do
      expect(page).to have_css("[data-dialog='#{Decidim::FormBuilder::EDITOR_IMAGE_UPLOAD_MODAL_ID}']", count: 1, visible: :all)
      expect(page).to have_css(".upload-modal", count: 1, visible: :all)

      editors = page.all(".editor", visible: :all)
      editors.each { |editor| reveal_editor(editor[:id]) }

      within editors[0] do
        find("button[data-editor-type='image']").click
      end
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "First image"
        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end

      expect(page).to have_field("record[body]", with: /First image/, type: "hidden", visible: :hidden)
      expect(page).to have_field("record[title]", with: "", type: "hidden", visible: :hidden)

      within editors[1] do
        find("button[data-editor-type='image']").click
      end
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "Second image"
        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end

      expect(page).to have_field("record[title]", with: /Second image/, type: "hidden", visible: :hidden)
      expect(page).to have_field("record[body]", with: /First image/, type: "hidden", visible: :hidden)
      expect(page).to have_css(".upload-modal", count: 1, visible: :all)
    end
  end

  context "when the first editor is inside a template" do
    let(:features) { "full" }
    let(:record) { OpenStruct.new(body: editor_content, title: "") }
    let(:editor_fields) do
      template.content_tag(:template, form.editor(:body, toolbar: features)) + form.editor(:title, toolbar: features)
    end

    it "renders the shared modal at page level and uploads into an existing editor" do
      expect(page).to have_css("template .upload-modal", count: 0, visible: :all)
      expect(page).to have_css("[data-dialog='#{Decidim::FormBuilder::EDITOR_IMAGE_UPLOAD_MODAL_ID}']", count: 1, visible: :all)

      editor = page.find(".editor", visible: :all)
      reveal_editor(editor[:id])
      within editor do
        find("button[data-editor-type='image']").click
      end
      within "[data-dialog][aria-hidden='false']" do
        add_file("city.jpeg", "[data-dropzone]", "drop")
        fill_in "Alternative text for the image", with: "Template image"
        within "[data-dialog-actions]" do
          find("button[data-dropzone-save]").click
        end
      end

      expect(page).to have_field("record[title]", with: /Template image/, type: "hidden", visible: :hidden)
      template_html = page.evaluate_script("document.querySelector('template').innerHTML")
      expect(template_html).not_to include("Template image")
    end
  end

  context "with keyboard" do
    context "with tab" do
      it "indents the content at the beginning of the line" do
        prosemirror.native.send_keys "Hello, world!"
        prosemirror.native.send_keys(*Array.new(13).map { :left })
        prosemirror.native.send_keys :tab, :tab
        expect_value('<p class="editor-indent-2">Hello, world!</p>')

        prosemirror.native.send_keys [:shift, :tab]
        expect_value('<p class="editor-indent-1">Hello, world!</p>')

        prosemirror.native.send_keys [:shift, :tab]
        expect_value("<p>Hello, world!</p>")
      end
    end

    context "when managing an ordered list" do
      let(:editor_content) { "<ol><li><p>Item</p></li></ol>" }

      it "allows changing the list type with ALT+SHIFT+DOWN" do
        %w(a A i I).each do |type|
          prosemirror.native.send_keys [:alt, :shift, :down]
          expect_value(%(<ol type="#{type}" data-type="#{type}"><li><p>Item</p></li></ol>))
        end

        prosemirror.native.send_keys [:alt, :shift, :down]
        expect_value(editor_content)
      end

      it "allows changing the list type with ALT+SHIFT+UP" do
        %w(I i A a).each do |type|
          prosemirror.native.send_keys [:alt, :shift, :up]
          expect_value(%(<ol type="#{type}" data-type="#{type}"><li><p>Item</p></li></ol>))
        end

        prosemirror.native.send_keys [:alt, :shift, :up]
        expect_value(editor_content)
      end
    end

    context "when managing a link" do
      before do
        prosemirror.native.send_keys "Hello, world!", [:enter], "Another paragraph."
        prosemirror.native.send_keys [:shift, *Array.new(10).map { :left }]
      end

      it "allows saving the link using ENTER" do
        # Test that updating the link works using ENTER
        click_toggle("link")
        within "[data-dialog][aria-hidden='false']" do
          fill_in "Link URL", with: "https://demo.decidim.org"
          find("[data-input='href'] input").native.send_keys [:enter]
        end
        sleep 0.5
        expect_value(
          <<~HTML
            <p>Hello, world!</p>
            <p>Another <a href="https://demo.decidim.org">paragraph.</a></p>
          HTML
        )
      end
    end
  end

  context "with clipboard" do
    let(:features) { "full" }

    it "accepts a YouTube video" do
      paste_content("https://www.youtube.com/watch?v=f6JMgJAQ2tc", prosemirror_selector)

      expect_value(
        <<~HTML
          <div class="editor-content-videoEmbed" data-video-embed="https://www.youtube.com/watch?v=f6JMgJAQ2tc">
            <div>
              <iframe src="https://www.youtube-nocookie.com/embed/f6JMgJAQ2tc?cc_load_policy=1&amp;modestbranding=1" title="" frameborder="0" allowfullscreen="true"></iframe>
            </div>
          </div>
        HTML
      )
    end

    it "accepts a Vimeo video" do
      paste_content("https://vimeo.com/312909656", prosemirror_selector)

      expect_value(
        <<~HTML
          <div class="editor-content-videoEmbed" data-video-embed="https://vimeo.com/312909656">
            <div>
              <iframe src="https://player.vimeo.com/video/312909656" title="" frameborder="0" allowfullscreen="true"></iframe>
            </div>
          </div>
        HTML
      )
    end

    it "accepts an image" do
      paste_file("city.jpeg", prosemirror_selector)
      expect(Decidim::EditorImage.count).to be(1)

      src = Decidim::EditorImage.last.attached_uploader(:file).path
      expect_value(
        <<~HTML
          <div class="editor-content-image" data-image="">
            <img src="#{src}" alt="city">
          </div>
        HTML
      )
    end

    context "when pasting ordered lists" do
      let(:properly_formatted) do
        <<~HTML
          <ol>
            <li>
              <p><strong>Item 1</strong></p>
              <ol type="a" data-type="a">
                <li><p>Subitem 1.1</p></li>
                <li><p>Subitem 1.2</p></li>
              </ol>
            </li>
            <li>
              <p>Item 2</p>
              <ol type="A" data-type="A">
                <li><p>Subitem 2.1</p></li>
                <li><p>Subitem 2.2</p></li>
              </ol>
            </li>
            <li>
              <p><strong>Item 3</strong></p>
              <ol type="i" data-type="i">
                <li><p>Subitem 3.1</p></li>
                <li><p>Subitem 3.2</p></li>
              </ol>
            </li>
            <li>
              <p>Item 4</p>
              <ol type="I" data-type="I">
                <li><p>Subitem 4.1</p></li>
                <li><p>Subitem 4.2</p></li>
              </ol>
            </li>
          </ol>
        HTML
      end

      # This is to test that the list elements preserve the `type` attribute as
      # this carries information about the ordered list styling and is used by
      # several desktop editors.
      #
      # See: https://github.com/ueberdosis/tiptap/issues/3726
      it "preserves ordered list type and marks inside list elements" do
        paste_content(properly_formatted, prosemirror_selector)
        expect_value(properly_formatted)
      end

      # This is to test the weird markup produced by Google Docs that it is
      # handled properly in the editor.
      #
      # See:
      # https://github.com/ueberdosis/tiptap/issues/3726
      # https://github.com/ueberdosis/tiptap/issues/3735
      it "preserves CSS styled ordered list type and marks" do
        content = <<~HTML
          <b style="font-weight:normal;">
            <ol>
              <li style="list-style-type:decimal;">
                <p><span style="font-weight:700;">Item 1</span></p>
              </li>
              <ol>
                <li style="list-style-type:lower-alpha;font-weight:400;"><p>Subitem 1.1</p></li>
                <li style="list-style-type:lower-alpha;font-weight:normal;"><p>Subitem 1.2</p></li>
              </ol>
              <li style="list-style-type:decimal;">
                <p>Item 2</p>
              </li>
              <ol>
                <li style="list-style-type:upper-alpha;font-weight:400;"><p>Subitem 2.1</p></li>
                <li style="list-style-type:upper-alpha;font-weight:normal;"><p>Subitem 2.2</p></li>
              </ol>
              <li style="list-style-type:decimal;">
                <p><span style="font-weight:bold;">Item 3</span></p>
              </li>
              <ol>
                <li style="list-style-type:lower-roman;font-weight:400;"><p>Subitem 3.1</p></li>
                <li style="list-style-type:lower-roman;font-weight:normal;"><p>Subitem 3.2</p></li>
              </ol>
              <li style="list-style-type:decimal;">
                <p>Item 4</p>
              </li>
              <ol>
                <li style="list-style-type:upper-roman;font-weight:400;"><p>Subitem 4.1</p></li>
                <li style="list-style-type:upper-roman;font-weight:normal;"><p>Subitem 4.2</p></li>
              </ol>
            </ol>
          </b>
        HTML
        paste_content(content, prosemirror_selector)
        expect_value(properly_formatted)
      end

      # This is to test the weird markup produced by desktop Word that it is
      # handled properly in the editor.
      #
      # See:
      # https://github.com/ueberdosis/tiptap/issues/3756
      # https://github.com/ueberdosis/tiptap/issues/3735
      # rubocop:disable-next RSpec/ExampleLength
      it "preserves CSS styled ordered list type and marks from desktop Word" do
        content = <<~MARKUP
          <html>
            <head>
              <style>
              <!--
              @list l0
                {mso-list-id:534201830;
                mso-list-type:hybrid;
                mso-list-template-ids:-1039500658 -1 536870939 -1 -1 -1 -1 -1 -1 -1;}
              @list l0:level1
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l0:level2
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-18.0pt;}
              @list l0:level3
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l0:level4
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l0:level5
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l0:level6
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l0:level7
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l0:level8
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l0:level9
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l1
                {mso-list-id:1183862692;
                mso-list-type:hybrid;
                mso-list-template-ids:788409988 536870927 536870937 536870939 536870927 536870937 536870939 536870927 536870937 536870939;}
              @list l1:level1
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level2
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level3
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l1:level4
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level5
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level6
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l1:level7
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level8
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l1:level9
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l2
                {mso-list-id:1811559425;
                mso-list-type:hybrid;
                mso-list-template-ids:1456757414 -1 536870933 -1 -1 -1 -1 -1 -1 -1;}
              @list l2:level1
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level2
                {mso-level-number-format:alpha-upper;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level3
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l2:level4
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level5
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level6
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l2:level7
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level8
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l2:level9
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l3
                {mso-list-id:1846362746;
                mso-list-type:hybrid;
                mso-list-template-ids:1432260902 -1 536870931 -1 -1 -1 -1 -1 -1 -1;}
              @list l3:level1
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l3:level2
                {mso-level-number-format:roman-upper;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-18.0pt;}
              @list l3:level3
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l3:level4
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l3:level5
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l3:level6
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              @list l3:level7
                {mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l3:level8
                {mso-level-number-format:alpha-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:left;
                text-indent:-18.0pt;}
              @list l3:level9
                {mso-level-number-format:roman-lower;
                mso-level-tab-stop:none;
                mso-level-number-position:right;
                text-indent:-9.0pt;}
              -->
              </style>
            </head>
            <body lang=en-FI style='tab-interval:36.0pt;word-wrap:break-word'>
              <p class=MsoListParagraphCxSpFirst style='text-indent:-18.0pt;mso-list:l1 level1 lfo1'><![if !supportLists]><b><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>1.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span></b><![endif]><b><span
              lang=EN-US style='mso-ansi-language:EN-US'>Item 1<o:p></o:p></span></b></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-18.0pt;mso-list:l1 level2 lfo1'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>a.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Subitem 1.1<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-18.0pt;mso-list:l1 level2 lfo1'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>b.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Subitem 1.2<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='text-indent:-18.0pt;mso-list:l1 level1 lfo1'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>2.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Item 2<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-18.0pt;mso-list:l2 level2 lfo2'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>A.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Subitem 2.1<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-18.0pt;mso-list:l2 level2 lfo2'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>B.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Subitem 2.2<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='text-indent:-18.0pt;mso-list:l1 level1 lfo1'><![if !supportLists]><b><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>3.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span></b><![endif]><b><span
              lang=EN-US style='mso-ansi-language:EN-US'>Item 3<o:p></o:p></span></b></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-72.0pt;mso-text-indent-alt:-18.0pt;mso-list:l0 level2 lfo3'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'><span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span>i.<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span></span></span><![endif]><span lang=EN-US style='mso-ansi-language:EN-US'>Subitem
              3.1<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-72.0pt;mso-text-indent-alt:-18.0pt;mso-list:l0 level2 lfo3'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'><span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span>ii.<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span></span></span><![endif]><span lang=EN-US style='mso-ansi-language:EN-US'>Subitem
              3.2<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='text-indent:-18.0pt;mso-list:l1 level1 lfo1'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'>4.<span
              style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]><span
              lang=EN-US style='mso-ansi-language:EN-US'>Item 4<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpMiddle style='margin-left:72.0pt;mso-add-space:
              auto;text-indent:-72.0pt;mso-text-indent-alt:-18.0pt;mso-list:l3 level2 lfo4'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'><span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span>I.<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span></span></span><![endif]><span lang=EN-US style='mso-ansi-language:EN-US'>Subitem
              4.1<o:p></o:p></span></p>

              <p class=MsoListParagraphCxSpLast style='margin-left:72.0pt;mso-add-space:auto;
              text-indent:-72.0pt;mso-text-indent-alt:-18.0pt;mso-list:l3 level2 lfo4'><![if !supportLists]><span
              lang=EN-US style='mso-bidi-font-family:Calibri;mso-bidi-theme-font:minor-latin;
              mso-ansi-language:EN-US'><span style='mso-list:Ignore'><span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span>II.<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
              </span></span></span><![endif]><span lang=EN-US style='mso-ansi-language:EN-US'>Subitem
              4.2<o:p></o:p></span></p>
            </body>
          </html>
        MARKUP
        paste_content(content, prosemirror_selector)
        expect_value(properly_formatted)
      end

      # This is to test the weird markup produced by Office 365 that it is
      # handled properly in the editor.
      #
      # See:
      # https://github.com/ueberdosis/tiptap/issues/3751
      # https://github.com/ueberdosis/tiptap/issues/3735
      # rubocop:disable-next RSpec/ExampleLength
      it "preserves CSS styled ordered list type and marks from Office 365" do
        content = <<~HTML
          <div class="ListContainerWrapper">
            <ol style="list-style-type:decimal;">
              <li data-listid="1" data-aria-level="1"><p><span style="font-weight:700;">Item 1</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:lower-alpha;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:400;">Subitem 1.1</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:lower-alpha;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:normal;">Subitem 1.2</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:decimal;">
              <li data-listid="1" data-aria-level="1"><p><span>Item 2</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:upper-alpha;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:400;">Subitem 2.1</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:upper-alpha;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:normal;">Subitem 2.2</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:decimal;">
              <li data-listid="1" data-aria-level="1"><p><span style="font-weight:bold;">Item 3</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:lower-roman;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:400;">Subitem 3.1</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:lower-roman;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:normal;">Subitem 3.2</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:decimal;">
              <li data-listid="1" data-aria-level="1"><p><span>Item 4</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:upper-roman;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:400;">Subitem 4.1</span></p></li>
            </ol>
          </div>
          <div class="ListContainerWrapper">
            <ol style="list-style-type:upper-roman;">
              <li data-listid="1" data-aria-level="2"><p><span style="font-weight:normal;">Subitem 4.2</span></p></li>
            </ol>
          </div>
        HTML
        paste_content(content, prosemirror_selector)
        expect_value(properly_formatted)
      end
    end
  end

  context "with pointer device" do
    include Decidim::FrontEndPointerTestHelpers

    let(:features) { "full" }

    context "when resizing an image" do
      let(:image) { create(:editor_image, organization:) }
      let(:image_src) { image.attached_uploader(:file).path }
      let(:vips_image) { Vips::Image.new_from_buffer(image.file.blob.download, "") }
      let(:width) { vips_image.width }
      let(:height) { vips_image.height }
      let(:editor_content) do
        <<~HTML
          <div class="editor-content-image" data-image="">
            <img src="#{image_src}" alt="Test">
          </div>
        HTML
      end

      before do
        wait_for_image_resizer
        select_image_node
      end

      shared_examples "resize controls" do |mode|
        context "with right side controls" do
          it "allows resizing the image" do
            resize_image("top-right", mode:, direction: "left", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("bottom-right", mode:, direction: "right", amount: 50) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 50}"></div>))
            end
          end

          it "removes the width attribute when resizing back to original width or above it" do
            resize_image("top-right", mode:, direction: "left", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("bottom-right", mode:, direction: "right", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test"></div>))
            end

            resize_image("top-right", mode:, direction: "left", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("bottom-right", mode:, direction: "right", amount: 500) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test"></div>))
            end
          end

          it "shows and updates image sizes" do
            expect(page).to have_css("[data-image-resizer-dimension-value='#{width}']", visible: :all)
            expect(page).to have_css("[data-image-resizer-dimension-value='#{height}']", visible: :all)

            resize_image("top-right", mode:, direction: "left", amount: 100) do
              expect(page).to have_css("[data-image-resizer-dimension-value='#{width - 100}']", visible: :all)
              expect(page).to have_css("[data-image-resizer-dimension-value='#{height - 67}']", visible: :all)
            end
          end
        end

        context "with left side controls" do
          it "allows resizing the image" do
            resize_image("bottom-left", mode:, direction: "right", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("top-left", mode:, direction: "left", amount: 50) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 50}"></div>))
            end
          end

          it "removes the width attribute when resizing back to original width or above it" do
            resize_image("bottom-left", mode:, direction: "right", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("top-left", mode:, direction: "left", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test"></div>))
            end

            resize_image("bottom-left", mode:, direction: "right", amount: 100) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test" width="#{width - 100}"></div>))
            end

            resize_image("top-left", mode:, direction: "left", amount: 500) do
              expect_value(%(<div class="editor-content-image" data-image=""><img src="#{image_src}" alt="Test"></div>))
            end
          end
        end
      end

      context "when mouse" do
        it_behaves_like "resize controls", "mouse"
      end

      context "when touch" do
        it_behaves_like "resize controls", "touch"
      end

      context "when the resize controls receive a click event" do
        it "does not submit the form when resizing the image" do
          page.find("[data-image-resizer-control='top-left']").click
          page.find("[data-image-resizer-control='top-right']").click
          page.find("[data-image-resizer-control='bottom-right']").click
          page.find("[data-image-resizer-control='bottom-left']").click

          expect(page).to have_current_path("/test_editor")
        end
      end
    end
  end

  context "with markdown shortcuts" do
    it "creates a bold text" do
      prosemirror.native.send_keys "**Hello, world!**"
      expect_value("<p><strong>Hello, world!</strong></p>")
    end

    it "creates an italic text" do
      prosemirror.native.send_keys "*Hello, world!*"
      expect_value("<p><em>Hello, world!</em></p>")
    end

    it "creates a blockquote" do
      prosemirror.native.send_keys "> Hello, world!"
      expect_value("<blockquote><p>Hello, world!</p></blockquote>")
    end

    context "with content toolbar controls" do
      let(:features) { "content" }

      [2, 3, 4, 5, 6].each do |level|
        it "creates a heading level #{level}" do
          tag = "h#{level}"

          prosemirror.native.send_keys "#{"#" * level} Hello, world!"
          expect_value("<#{tag}>Hello, world!</#{tag}>")
        end
      end
    end
  end

  context "with mentions" do
    let(:editor_options) { { mentionable: true } }

    let!(:user1) { create(:user, :confirmed, name: "John Doe", nickname: "doe_john", organization:) }
    let!(:user2) { create(:user, :confirmed, name: "Jon Doe", nickname: "doe_jon", organization:) }
    let!(:user3) { create(:user, :confirmed, name: "Jane Doe", nickname: "doe_jane", organization:) }

    it "allows selecting mentions" do
      prosemirror.native.send_keys "@doe"

      expect(page).to have_css(".editor-suggestions-item", text: "@doe_john (John Doe)")
      expect(page).to have_css(".editor-suggestions-item", text: "@doe_jon (Jon Doe)")
      expect(page).to have_css(".editor-suggestions-item", text: "@doe_jane (Jane Doe)")

      prosemirror.native.send_keys [:enter]

      expect_value(%(<p><span data-type="mention" data-id="@doe_jane" data-label="@doe_jane">@doe_jane</span> </p>))
    end

    it "allows selecting mentions by clicking" do
      prosemirror.native.send_keys "@doe"

      expect(page).to have_css(".editor-suggestions-item", text: "@doe_john (John Doe)")

      find(".editor-suggestions-item", text: "@doe_john (John Doe)").click

      expect_value(%(<p><span data-type="mention" data-id="@doe_john" data-label="@doe_john">@doe_john</span> </p>))
    end

    it "shows a help message for the first character" do
      prosemirror.native.send_keys "@d"

      expect(page).to have_css(".editor-suggestions-item", text: "Type to search participants")
    end
  end

  context "with resource mentions" do
    let(:editor_options) { { resource_mentionable: true } }
    let!(:participatory_space) { create(:participatory_process, organization:) }
    let(:context_current_participatory_space) { participatory_space.to_global_id }

    it "allows selecting resource mentions with a slash" do
      allow(Decidim::SearchableResource).to receive(:where).with(
        resource_type: %w(Decidim::Proposals::Proposal),
        organization:,
        decidim_participatory_space: participatory_space,
        locale: I18n.locale
      ).and_return(double(
                     autocomplete_search: double(
                       limit: [
                         double(resource_global_id: "gid://decidim.org/Proposal/1", content_a: "Proposal 1"),
                         double(resource_global_id: "gid://decidim.org/Proposal/2", content_a: "Proposal 2"),
                         double(resource_global_id: "gid://decidim.org/Proposal/3", content_a: "Proposal 3")
                       ]
                     )
                   ))

      prosemirror.native.send_keys "/pro"

      expect(page).to have_css(".editor-suggestions-item", text: "Proposal 1")
      expect(page).to have_css(".editor-suggestions-item", text: "Proposal 2")
      expect(page).to have_css(".editor-suggestions-item", text: "Proposal 3")

      prosemirror.native.send_keys [:enter]

      expect_value(%(<p><span data-type="mentionResource" data-id="gid://decidim.org/Proposal/1" data-label="Proposal 1">Proposal 1</span> </p>))
    end
  end

  context "with emojis" do
    let(:editor_options) { { emojiable: true } }

    it "allows selecting emojis" do
      within ".editor-container .editor-input" do
        expect(page).to have_css(".emoji__container")
        expect(page).to have_css(".emoji__trigger .emoji__button")
        find(".emoji__trigger .emoji__button").click
      end

      within ".emoji__decidim" do
        # Since emoji-mart is a React component, we need to use JS to click on an emoji icon
        # as the emoji picker is a shadow DOM element.
        # The script below is trying to find the first emoji in the "Smileys & People" category and simulate
        # a click from the user on it.
        script = <<~JS
          var emoji_picker = document.getElementsByTagName("em-emoji-picker")[0];
          var category = emoji_picker.shadowRoot.querySelectorAll("div.category")[1]
          category.querySelectorAll("button")[0].click();
        JS
        execute_script(script)
      end

      expect_value("<p> 😀 </p>")
    end
  end

  context "with character counter" do
    let(:editor_options) { { maxlength: 13 } }

    it "counts the characters" do
      prosemirror.native.send_keys "Hello, w"

      within ".input-character-counter__text" do
        expect(page).to have_text("5 characters left")
      end
    end

    context "when the character limit is reached" do
      before do
        prosemirror.native.send_keys "Hello, world!"
      end

      it "does not allow new paragraph breaks" do
        prosemirror.native.send_keys [:enter]
        expect_value("<p>Hello, world!</p>")
      end
    end
  end

  context "with bubble menu" do
    context "when link is active" do
      let(:editor_content) { %(<p>Hello, <a href="https://decidim.org">world</a>!</p>) }

      before do
        place_cursor_in_link
      end

      it "shows the bubble menu" do
        within ".editor" do
          expect(page).to have_css("[data-bubble-menu] [data-linkbubble]")

          within "[data-bubble-menu] [data-linkbubble]" do
            expect(page).to have_text("URL:\nhttps://decidim.org")
            expect(page).to have_button(text: "Edit")
            expect(page).to have_button(text: "Remove")
          end
        end
      end

      it "opens the link editing dialog from the edit button" do
        within ".editor [data-bubble-menu] [data-linkbubble]" do
          click_on "Edit"
        end
        within "[data-dialog][aria-hidden='false']" do
          fill_in "Link URL", with: "https://docs.decidim.org"
          select "New tab", from: "Target"
          find("button[data-action='save']").click
        end
        expect_value(%(<p>Hello, <a href="https://docs.decidim.org" target="_blank">world</a>!</p>))

        # Should show the bubble menu after the link is closed
        within ".editor" do
          expect(page).to have_css("[data-bubble-menu] [data-linkbubble]")
        end
      end

      it "opens the bubble menu in case the link editing dialog is cancelled" do
        within ".editor [data-bubble-menu] [data-linkbubble]" do
          click_on "Edit"
        end
        within "[data-dialog][aria-hidden='false']" do
          find("button[data-action='cancel']").click
        end
        within ".editor" do
          expect(page).to have_css("[data-bubble-menu] [data-linkbubble]")
        end
      end

      it "removes the link from the remove button" do
        within ".editor [data-bubble-menu] [data-linkbubble]" do
          click_on "Remove"
        end

        sleep 0.5

        expect_value(%(<p>Hello, world!</p>))

        within ".editor" do
          expect(page).to have_no_css("[data-bubble-menu] [data-linkbubble]")
        end
      end
    end
  end

  # Waits for the editor and its extensions to be fully initialized. Tiptap
  # defers the editor creation (and therefore the extensions' `onCreate` hooks,
  # such as the one registering the link bubble menu) to a separate task, so
  # the presence of the editor element alone does not guarantee that the editor
  # is ready to be interacted with.
  def wait_for_editor_initialization
    expect(page).to have_css(prosemirror_selector)

    page.document.synchronize do
      initialized = page.execute_script(
        "return !!document.querySelector(arguments[0])?.editor?.isInitialized",
        prosemirror_selector
      )

      raise Capybara::ExpectationNotMet, "The editor is not initialized yet" unless initialized
    end
  end

  # Moves the cursor inside the first link of the editor content. Moving the
  # cursor with native key events is racy because the DOM selection and the
  # editor state are synchronized asynchronously, which can make some key
  # presses get lost and leave the cursor outside the link.
  def place_cursor_in_link
    page.execute_script(<<~JS, prosemirror_selector)
      const editor = document.querySelector(arguments[0]).editor;
      let linkStart = null;

      editor.state.doc.descendants((node, pos) => {
        if (linkStart === null && node.isText && node.marks.some((mark) => mark.type.name === "link")) {
          linkStart = pos;
        }
      });

      editor.chain().focus().setTextSelection(linkStart + 1).run();
    JS
  end

  # Wait for the image to load and the resizer to be initialized before
  # interacting with it. Otherwise, the drag events may be processed
  # before the natural dimensions are known, and the pending node view
  # initialization updates may reset the width set by the drag.
  def wait_for_image_resizer
    wait_for_editor_initialization

    page.document.synchronize do
      ready = page.evaluate_async_script(<<~JS, prosemirror_selector)
        const done = arguments[arguments.length - 1];
        const editor = document.querySelector(arguments[0])?.editor;

        if (!editor?.isInitialized) {
          return done(false);
        }

        const img = editor.view.dom.querySelector(".editor-content-image img");
        if (!img || !img.complete || img.naturalWidth === 0) {
          return done(false);
        }

        const resizer = img.closest("[data-image-resizer]");
        if (!resizer) {
          return done(false);
        }

        // Make sure the node view is not going to be re-rendered while the
        // frame is drawn, i.e. no node update is still queued.
        const snapshot = () => resizer.outerHTML;
        const before = snapshot();
        requestAnimationFrame(() => {
          requestAnimationFrame(() => done(before === snapshot()));
        });
      JS

      raise Capybara::ExpectationNotMet, "The image resizer is not ready yet" unless ready
    end

    # The pending node view initialization updates first apply a temporary
    # width and then restore the original attributes, so both need to run
    # before the dimensions and the width attribute are stable.
    expect(page).to have_css("[data-image-resizer-dimension-value='#{width}']", visible: :all)
    expect(page).to have_css("[data-image-resizer-dimension-value='#{height}']", visible: :all)
    expect(page).to have_no_css("#{prosemirror_selector} .editor-content-image img[width]", visible: :all)

    wait_for_dom_settled
  end

  # Selects the image node again and makes sure the resize controls are
  # available. The editor selection can be lost while its state is being
  # updated, which hides the controls and makes the resize commands no-ops.
  def select_image_node
    page.execute_script(<<~JS, prosemirror_selector)
      const editor = document.querySelector(arguments[0]).editor;
      let imagePosition = null;

      editor.state.doc.descendants((node, pos) => {
        if (imagePosition === null && node.type.name === "image") {
          imagePosition = pos;
        }
      });

      if (imagePosition === null) {
        throw new Error("Cannot select the image node because it is not in the document");
      }

      editor.chain().focus().setNodeSelection(imagePosition).run();
    JS

    expect(page).to have_css("#{prosemirror_selector}.ProseMirror-focused", visible: :all)
    expect(page).to have_css("#{prosemirror_selector} .ProseMirror-selectednode .editor-content-image", visible: :all)
    expect(page).to have_css("[data-image-resizer-control]", count: 4)
  end

  # Reads the width attribute of the image node from the editor state.
  def image_width
    page.execute_script(<<~JS, prosemirror_selector)
      const editor = document.querySelector(arguments[0]).editor;
      let width = null;
      let found = false;

      editor.state.doc.descendants((node) => {
        if (!found && node.type.name === "image") {
          found = true;
          width = node.attrs.width;
        }
      });

      if (!found) {
        throw new Error("Cannot read the image width because the image is not in the document");
      }

      return width;
    JS
  end

  # Restores the width attribute of the image node through the editor so that
  # a retried drag starts from the same state as the first attempt.
  def restore_image_width(width)
    page.execute_script(<<~JS, prosemirror_selector, width)
      const editor = document.querySelector(arguments[0]).editor;
      editor.chain().focus().updateAttributes("image", { width: arguments[1] }).run();
    JS

    expect(image_width).to eq(width)
  end

  # Drags one of the image resize controls and retries it until the given
  # expectation passes. Before every attempt, the image node is re-selected
  # and its width is restored, so repeated drags cannot accumulate resizes.
  def resize_image(control, mode:, direction:, amount:, &expectation)
    starting_width = image_width

    drag(
      "[data-image-resizer-control='#{control}']",
      mode:,
      direction:,
      amount:,
      prepare: lambda {
        select_image_node
        restore_image_width(starting_width)
      },
      &expectation
    )
  end

  def expect_value(html)
    expect(page).to have_field("record[body]", with: html.strip.gsub(/\n\s*/, ""), type: "hidden", visible: :hidden)
  end

  def click_toggle(type)
    within toolbar do
      find("button[data-editor-type='#{type}']").click
    end
  end

  def select_control(type, value)
    within toolbar do
      find("select[data-editor-type='#{type}'] option[value='#{value}']").select_option
    end
  end
end

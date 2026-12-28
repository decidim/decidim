import { Editor } from "@tiptap/core";

import DecidimKit from "src/decidim/editor/extensions/decidim_kit";

import { createEditorContainer } from "src/decidim/editor/test/helpers";

describe("DecidimKit", () => {
  const createEditor = (config = {}) => {
    const editorElement = document.querySelector(".editor .editor-input");
    return new Editor({
      element: editorElement,
      content: "",
      extensions: [DecidimKit.configure(config)]
    });
  };
  const getCurrentExtensions = (editor) => {
    return editor.extensionManager.extensions.map((ext) => ext.name);
  };

  beforeEach(() => {
    document.body.innerHTML = "";
    createEditorContainer({});
  });

  describe("with default configuration", () => {
    it("adds the starter kit extensions", () => {
      const editor = createEditor();
      const extensions = getCurrentExtensions(editor);
      [
        "blockquote",
        "bulletList",
        "code",
        "doc",
        "dropCursor",
        "hardBreak",
        "paragraph",
        "link",
        "decidimKit",
        "starterKit",
        "horizontalRule",
        "italic",
        "listItem",
        "strike",
        "text",
        "characterCount",
        "bold",
        "dialog",
        "indent",
        "orderedList",
        "codeBlock",
        "underline",
        "heading"
      ].forEach((name) => expect(extensions).toContain(name));
    });

    it("adds the custom editing extensions", () => {
      const editor = createEditor();
      const extensions = getCurrentExtensions(editor);
      [
        "characterCount",
        "heading",
        "link",
        "bold",
        "dialog",
        "indent",
        "orderedList",
        "codeBlock",
        "underline"
      ].forEach((name) => expect(extensions).toContain(name));
    });

    it("does not add the configurable extensions", () => {
      const editor = createEditor();
      const extensions = getCurrentExtensions(editor);
      [
        "videoEmbed",
        "image",
        "mention",
        "emoji"
      ].forEach((name) => expect(extensions).not.toContain(name));
    });
  });

  describe("with a link to a Global ID", () => {
    const content = '<p>Read the <a href="gid://decidim/ActiveStorage::Blob/1">document</a></p>';

    it("keeps the link when the content is edited", () => {
      const editor = createEditor();
      editor.commands.setContent(content);
      editor.commands.insertContentAt(1, "Please. ");

      expect(editor.getHTML()).toContain('<a href="gid://decidim/ActiveStorage::Blob/1">document</a>');
      expect(editor.getText()).toEqual("Please. Read the document");
    });
  });

  describe("with a link to a disallowed protocol", () => {
    it("removes the link", () => {
      const editor = createEditor();
      editor.commands.setContent('<p>Read the <a href="javascript:alert(1)">document</a></p>');

      expect(editor.getHTML()).toEqual("<p>Read the document</p>");
    });
  });

  const extensionSettings = {
    videoEmbed: true,
    image: { uploadDialogSelector: "#upload_dialog", uploadImagesPath: "/upload" },
    mention: true,
    mentionResource: true,
    emoji: true
  };
  Object.keys(extensionSettings).forEach((extensionKey) => {
    const settings = extensionSettings[extensionKey];

    describe(`with ${extensionKey}`, () => {
      it("adds the extension", () => {
        const editor = createEditor({ [extensionKey]: settings });
        const extensions = getCurrentExtensions(editor);
        expect(extensions).toContain(extensionKey)
      });
    });
  });
});

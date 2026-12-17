/* global jest, global */

import { createBasicEditor, sleep } from "src/decidim/editor/test/helpers";

import Dialog from "src/decidim/editor/extensions/dialog";
import Image from "src/decidim/editor/extensions/image";
import uploadTemplates from "src/decidim/editor/test/fixtures/upload_templates";

class DummyDialog {
  constructor(element) { this.element = element; }

  open() { this.element.dataset.dialogOpen = true; }

  close() { this.element.dataset.dialogOpen = null; }
}

describe("Image shared upload dialog", () => {
  let editorOne = null;
  let editorTwo = null;
  let uploadDialogElement = null;
  let uploadFilePath = "/path/to/image.jpg";

  const createEditor = () => createBasicEditor({
    extensions: [Dialog, Image.configure({
      uploadDialogSelector: "#upload_dialog",
      uploadImagesPath: "/editor_images",
      contentTypes: ["image/png"]
    })]
  });

  const openImageDialog = (editor) => {
    editor.commands.imageDialog();
  };

  const updateFile = async (path, alt) => {
    uploadFilePath = path;
    const dropZone = uploadDialogElement.querySelector("[data-dropzone]");
    dropZone.files = [{ name: "image.jpg" }];
    dropZone.dispatchEvent(new CustomEvent("change"));
    await sleep(0);

    uploadDialogElement.querySelector("input[name='alt']").value = alt;
    uploadDialogElement.querySelector("[data-dropzone-save]").click();
    uploadDialogElement.dispatchEvent(new CustomEvent("close.dialog"));
    await sleep(0);
  };

  beforeEach(() => {
    document.body.innerHTML = "";

    const dialogWrapper = document.createElement("div");
    dialogWrapper.innerHTML = uploadTemplates.redesign;
    uploadDialogElement = dialogWrapper.firstElementChild;
    uploadDialogElement.dataset.dialog = "testDialog";
    uploadDialogElement.dialog = new DummyDialog(uploadDialogElement);
    window.Decidim.currentDialogs = { testDialog: uploadDialogElement.dialog };
    document.body.append(uploadDialogElement);

    editorOne = createEditor();
    editorTwo = createEditor();

    const csrf = document.createElement("meta");
    csrf.setAttribute("name", "csrf-token");
    csrf.setAttribute("content", "abcdef0123456789");
    document.head.append(csrf);

    global.fetch = jest.fn(() => Promise.resolve({
      ok: true,
      json: () => Promise.resolve({ url: uploadFilePath })
    }));
  });

  afterEach(() => {
    uploadFilePath = "/path/to/image.jpg";
    document.body.innerHTML = "";
    document.dispatchEvent(new Event("turbo:load"));
    jest.restoreAllMocks();
  });

  it("shares one upload dialog between multiple editors", async () => {
    editorOne.view.dom.focus();
    openImageDialog(editorOne);
    await updateFile("/path/to/first.jpg", "First image");

    editorTwo.view.dom.focus();
    openImageDialog(editorTwo);

    expect(uploadDialogElement.querySelectorAll("input[name='alt']")).toHaveLength(1);
    expect(uploadDialogElement.querySelector("input[name='alt']").value).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-items]").innerHTML).toEqual("");

    await updateFile("/path/to/second.jpg", "Second image");

    expect(editorOne.getHTML()).toMatchHtml(`
      <div class="editor-content-image" data-image="">
        <img src="/path/to/first.jpg" alt="First image">
      </div>
    `);
    expect(editorTwo.getHTML()).toMatchHtml(`
      <div class="editor-content-image" data-image="">
        <img src="/path/to/second.jpg" alt="Second image">
      </div>
    `);
    expect(uploadDialogElement.querySelectorAll("input[name='alt']")).toHaveLength(0);
  });

  it("cleans up dialog state and listeners on close", async () => {
    editorOne.view.dom.focus();
    openImageDialog(editorOne);
    await updateFile("/path/to/first.jpg", "First image");

    expect(uploadDialogElement.querySelector("input[name='alt']")).toBeNull();
    expect(uploadDialogElement.querySelector("[data-dropzone-items]").innerHTML).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-save]").disabled).toBe(true);

    editorTwo.view.dom.focus();
    openImageDialog(editorTwo);
    expect(uploadDialogElement.querySelector("input[name='alt']").value).toEqual("");
  });

  it("cleans up listeners on page teardown", async () => {
    const removeListenerSpy = jest.spyOn(HTMLElement.prototype, "removeEventListener");

    openImageDialog(editorOne);
    window.dispatchEvent(new Event("pagehide"));

    expect(removeListenerSpy).toHaveBeenCalled();
  });

  it("uses one dialog instance for a reused modal element", async () => {
    editorOne.view.dom.focus();
    openImageDialog(editorOne);
    await updateFile("/path/to/first.jpg", "First image");

    editorTwo.view.dom.focus();
    openImageDialog(editorTwo);
    await updateFile("/path/to/second.jpg", "Second image");

    expect(uploadDialogElement.querySelectorAll("[data-dropzone]")).toHaveLength(1);
    expect(uploadDialogElement.querySelectorAll(".upload-modal__text")).toHaveLength(1);
  });

  const startPendingUpload = () => {
    let resolveUpload = null;
    global.fetch = jest.fn(() => new Promise((resolve) => {
      resolveUpload = resolve;
    }));

    editorOne.view.dom.focus();
    openImageDialog(editorOne);

    const dropZone = uploadDialogElement.querySelector("[data-dropzone]");
    dropZone.files = [{ name: "stale.jpg" }];
    dropZone.dispatchEvent(new CustomEvent("change"));

    return resolveUpload;
  };

  const closeAndReopenInSecondEditor = async () => {
    uploadDialogElement.dispatchEvent(new CustomEvent("close.dialog"));
    await sleep(0);

    editorTwo.view.dom.focus();
    openImageDialog(editorTwo);
  };

  it("ignores a pending upload from a closed session when reopened for another editor", async () => {
    const resolveUpload = startPendingUpload();
    await closeAndReopenInSecondEditor();

    resolveUpload({
      ok: true,
      json: () => Promise.resolve({ url: "/path/to/stale.jpg" })
    });
    await sleep(0);

    expect(uploadDialogElement.querySelector("input[name='alt']").value).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-items]").innerHTML).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-save]").disabled).toBe(true);
  });

  it("ignores a failed upload from a closed session when reopened for another editor", async () => {
    const resolveUpload = startPendingUpload();
    await closeAndReopenInSecondEditor();

    resolveUpload({ ok: false });
    await sleep(0);

    expect(uploadDialogElement.querySelector("input[name='alt']").value).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-items]").innerHTML).toEqual("");
    expect(uploadDialogElement.querySelector("[data-dropzone-save]").disabled).toBe(true);
  });
});

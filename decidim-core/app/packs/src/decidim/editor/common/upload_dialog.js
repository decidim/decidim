import icon from "src/decidim/refactor/moved/icon";
import { fileNameToTitle } from "src/decidim/editor/utilities/file";

const createElement = (template) => {
  const el = document.createElement("div");
  el.innerHTML = template;
  return el.firstElementChild;
}

/**
 * This is a simplified version of the normal upload dialog, uses the same
 * markup as the normal upload dialog to maintain consistency.
 *
 * The functionality differs from the original dialog as this only handles the
 * file uploads for the editor and the purpose is to simply provide the same
 * upload functionality and ability to update the alternative texts for the
 * images within the editor.
 *
 * This works only for the editor and does not store the files in the view
 * inputs as they are only used.
 */
export default class UploadDialog {
  constructor(element, { i18n, onOpen, onClose, onDestroy } = {}) {
    this.element = element;
    this.i18n = i18n;
    this.defaultOnOpen = onOpen;
    this.defaultOnClose = onClose;
    this.onDestroy = onDestroy;
    this.activeOnOpen = null;
    this.activeOnClose = null;
    this.listeners = [];
    this.destroyed = false;
    this.values = { src: null, alt: null };
    this.result = null;
    this.dropZoneEnabled = true;
    this.exitMode = "cancel";
    this.closeTimer = null;
    const listen = (target, type, handler) => {
      target.addEventListener(type, handler);
      this.listeners.push([target, type, handler]);
    };

    this.messageSection = document.createElement("div");
    this.currentFileSection = document.createElement("div");
    this.inputSection = document.createElement("div");
    this.saveButton = this.element.querySelector("button[data-dropzone-save]");
    this.cancelButton = this.element.querySelector("button[data-dropzone-cancel]");
    this.dropZone = this.element.querySelector("[data-dropzone]");

    this.extra = document.createElement("div");
    this.dropZone.parentNode.insertBefore(this.extra, this.dropZone.nextSibling);

    this.extra.append(this.messageSection);
    this.extra.append(this.currentFileSection);

    this.textSection = this.dropZone.parentNode.querySelector(".upload-modal__text");
    this.hadTextSectionMargin = this.textSection.classList.contains("mb-0");
    this.textSection.classList.add("mb-0");
    this.dropZone.parentNode.append(this.inputSection);

    listen(this.saveButton, "click", () => {
      this.exitMode = "save";
    });
    listen(this.cancelButton, "click", () => {
      this.exitMode = "cancel";
    });

    listen(this.dropZone, "change", (event) => {
      event.preventDefault();
      const files = event.target.files;
      if (files.length < 1) {
        return;
      }
      this.uploadFile(files[0]);
    });

    const toggleDragover = (active) => {
      if (active) {
        this.dropZone.classList.add("is-dragover");
        this.dropZone.querySelectorAll(".upload-modal__dropzone").forEach((el) => el.classList.add("is-dragover"));
      } else {
        this.dropZone.classList.remove("is-dragover");
        this.dropZone.querySelectorAll(".upload-modal__dropzone").forEach((el) => el.classList.remove("is-dragover"));
      }
    };
    const dropEvents = {
      dragenter: (event) => event.preventDefault(),
      dragleave: () => toggleDragover(false),
      dragover: (event) => {
        event.preventDefault();
        toggleDragover(true);
      },
      drop: (event) => {
        event.preventDefault();
        toggleDragover(false);
        this.messageSection.innerHTML = "";

        const files = event.dataTransfer.files;
        if (files.length < 1) {
          return;
        }
        this.uploadFile(files[0]);
      }
    };
    Object.keys(dropEvents).forEach((key) => listen(this.dropZone, key, dropEvents[key]));
    listen(this.element, "close.dialog", () => {
      this.closeTimer = setTimeout(() => this.handleClose(), 0);
    });
  }

  getValue(key) {
    if (this.result) {
      return this.result[key];
    }
    return this.values[key];
  }

  toggle(values = {}, options = {}) {
    this.exitMode = "cancel";
    if (this.closeTimer) {
      clearTimeout(this.closeTimer);
      this.closeTimer = null;
    }

    return new Promise((resolve) => {
      this.saveButton.disabled = true;
      this.result = null;
      this.values = { src: values.src, alt: values.alt };
      this.resetDropZone();
      this.updateCurrentFile();
      const titleEl = this.element.querySelector("[data-dialog-title]");

      if (values.src && values.src.length > 0) {
        titleEl.textContent = titleEl.dataset.editlabel;
      } else {
        titleEl.textContent = titleEl.dataset.addlabel;
      }
      const titleInputHtml = `
        <form class="form-defaults form">
          <label>
            ${options.inputLabel}
            <input class="attachment-title" type="text" name="alt">
          </label>
        </form>
      `;

      const titleSection = createElement(`<div class="form__wrapper">${titleInputHtml}</div>`);
      titleSection.querySelector(".attachment-title").value = values.alt || "";
      this.inputSection.innerHTML = "";
      this.inputSection.append(titleSection);
      this.uploadHandler = options.uploadHandler;
      this.activeOnOpen = options.onOpen || this.defaultOnOpen;
      this.activeOnClose = options.onClose || this.defaultOnClose;
      const dialogId = this.element.dataset.dialog;
      const dialog = window.Decidim.currentDialogs[dialogId];
      if (dialog) {
        dialog.open();
      } else {
        console.error(`Upload dialog not initialized for: ${dialogId}`);
      }

      this.session = this.callback = resolve;
      if (this.activeOnOpen) {
        this.activeOnOpen(this);
      }
    });
  }

  resetDropZone() {
    this.messageSection.innerHTML = "";
    const items = this.dropZone.querySelector("[data-dropzone-items]");
    items.setAttribute("hidden", "hidden");
    items.innerHTML = "";
    const fileInput = this.dropZone.querySelector("input[type='file']");
    if (fileInput) {
      fileInput.value = "";
    }
  }

  updateCurrentFile(file) {
    const items = this.dropZone.querySelector("[data-dropzone-items]");
    if (!this.values.src || this.values.src.length < 1) {
      items.setAttribute("hidden", "hidden");
      items.innerHTML = "";
      return;
    }

    this.saveButton.disabled = false;
    if (file) {
      items.removeAttribute("hidden");
      items.innerHTML = `
        <li data-filename="${file.name}" data-state="validated">
          <div data-template="ok">
            <div><img src="${this.values.src}" alt="${this.i18n.uploadedFile}"></div>
            <span>${file.name}</span>
          </div>
        </li>
      `;
    }
  }

  async uploadFile(file) {
    if (!this.uploadHandler) {
      return;
    }
    const session = this.session;
    const response = await this.uploadHandler(file);
    if (session !== this.session) {
      return;
    }
    if (!response.url) {
      const items = this.dropZone.querySelector("[data-dropzone-items]");
      const locales = JSON.parse(items.dataset.locales);
      items.removeAttribute("hidden");
      items.innerHTML = `
        <li data-filename="${file.name}" data-state="validated">
          <div data-template="error">
            <div>${icon("error-warning-line")}</div>
            <div>
              <span>${file.name}</span>
              <span>${locales.validation_error}</span>
              <ul><li>${response.message}</li></ul>
            </div>
          </div>
        </li>
      `;
      return;
    }
    this.values.src = response.url;
    const titleInput = this.inputSection.querySelector(".attachment-title");
    if (titleInput && (!titleInput.value || titleInput.value.length < 1)) {
      titleInput.value = fileNameToTitle(file.name);
    }
    this.updateCurrentFile(file);
  }

  handleClose() {
    this.closeTimer = null;
    const titleInput = this.inputSection.querySelector(".attachment-title");
    if (titleInput) {
      this.values.alt = titleInput.value;
    }
    this.result = { ...this.values };
    this.values = { src: null, alt: null };

    const onClose = this.activeOnClose;
    this.activeOnClose = null;
    this.activeOnOpen = null;
    this.uploadHandler = null;
    if (onClose) {
      onClose(this);
    }

    const resolve = this.callback;
    this.session = this.callback = null;
    if (resolve) {
      resolve(this.exitMode);
    }

    this.inputSection.innerHTML = "";
    this.resetDropZone();
    this.saveButton.disabled = true;
  }

  destroy() {
    if (this.destroyed) {
      return;
    }
    this.destroyed = true;
    if (this.closeTimer) {
      clearTimeout(this.closeTimer);
      this.closeTimer = null;
    }
    this.listeners.forEach(([target, type, handler]) => {
      target.removeEventListener(type, handler);
    });
    this.listeners = [];

    const resolve = this.callback;
    this.session = this.callback = null;
    this.uploadHandler = null;
    this.activeOnOpen = null;
    this.activeOnClose = null;
    if (resolve) {
      resolve("cancel");
    }

    this.extra?.remove();
    this.inputSection?.remove();
    if (this.textSection && !this.hadTextSectionMargin) {
      this.textSection.classList.remove("mb-0");
    }

    const onDestroy = this.onDestroy;
    this.onDestroy = null;
    if (onDestroy) {
      onDestroy();
    }
  }
}

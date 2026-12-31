/**
 * Should the user navigate away from the page with unsaved changes in the form,
 * this controller will prompt the user for unsaved changes confirmation before closing.
 * Changes that do not fire `input` or `change` events, such as adding, removing
 * or reordering questions, are tracked as well, and remote forms are only saved on success.
 **/

import { Controller } from "@hotwired/stimulus"
import confirmAction from "src/decidim/confirm"
import { getMessages } from "src/decidim/refactor/moved/i18n"

const sameWindowTargets = ["_self", "_top", "_parent"]
const isRemote = (element) => {
  const value = element.getAttribute("data-remote");

  return value !== null && value !== "false";
}

const structureControls = "[data-unsaved-form-structure]"

let navigationApproved = false;

export default class extends Controller {
  connect() {
    this.dirty = false;
    this.confirming = false;
    this.remote = isRemote(this.element);
    this.edits = 0;
    this.sentEdits = new Map();

    this.markDirty = (event) => {
      // Changing the visible locale tab is not a change to the form data.
      if (event?.target?.closest?.(".language-change")) {
        return;
      }

      if (this.element.hasAttribute("data-unsaved-form-ignore")) {
        return;
      }

      this.edits += 1;
      this.dirty = true;
      window.addEventListener("beforeunload", this.preventBeforeUnload);
    };

    this.markSaved = () => {
      this.dirty = false;
      window.removeEventListener("beforeunload", this.preventBeforeUnload);
    };

    this.resetNavigationApproval = () => {
      navigationApproved = false;
    };

    this.belongsToForm = (control) => {
      const owner = control.form || control.closest("form");

      return !owner || owner === this.element;
    };

    this.markStructureChanged = (event) => {
      const control = event.target?.closest?.(structureControls);

      if (!control || !this.belongsToForm(control)) {
        return;
      }

      // Rails confirm re-dispatches the click after removing `data-confirm`,
      // so only a confirmed change marks the form as dirty.
      if (control.hasAttribute("data-confirm")) {
        return;
      }

      this.markDirty();
    };

    this.markSubmitting = (event) => {
      if (event.defaultPrevented) {
        return;
      }

      if (this.remote) {
        return;
      }

      queueMicrotask(() => {
        if (event.defaultPrevented) {
          return;
        }
        this.markSaved();
      });
    };

    this.markSending = (event) => {
      if (event.target !== this.element) {
        return;
      }

      const [xhr] = event.detail || [];

      if (xhr) {
        this.sentEdits.set(xhr, this.edits);
      }
    };

    this.markSavedOnSuccess = (event) => {
      if (event.target !== this.element) {
        return;
      }

      const [xhr] = event.detail || [];
      const sentEdits = this.sentEdits.get(xhr);
      this.sentEdits.delete(xhr);

      // A failed request leaves the form, and its unsaved contents, in place.
      if (!xhr || !(xhr.status >= 200 && xhr.status < 300)) {
        return;
      }

      // Changes made after the request was sent were not part of what it saved.
      if (this.edits !== sentEdits) {
        return;
      }

      this.markSaved();
    };

    this.preventBeforeUnload = (event) => {
      if (!this.dirty || navigationApproved) {
        return;
      }

      event.preventDefault();
      event.returnValue = true;
    };

    this.confirmNavigation = (event) => {
      const link = event.target?.closest("a[href]");

      if (!this.dirty || event.defaultPrevented || !link) {
        return;
      }

      const href = link.getAttribute("href");
      const target = link.getAttribute("target");
      const opensAnotherWindow = target && !sameWindowTargets.includes(target);
      const opensWithModifier = event.altKey || event.ctrlKey || event.metaKey || event.shiftKey;

      if (href.startsWith("#") || link.hasAttribute("download") || link.hasAttribute("data-unsaved-form-ignore") || isRemote(link) || opensAnotherWindow || opensWithModifier) {
        return;
      }

      if (navigationApproved) {
        return;
      }

      if (this.confirming) {
        event.preventDefault();
        return;
      }

      this.confirming = true;
      event.preventDefault();
      event.stopPropagation();

      const message = getMessages("confirmUnload") || "Are you sure you want to leave this page?";
      confirmAction(message, link, { iconName: "alert-line" }).then((confirmed) => {
        this.confirming = false;
        if (!confirmed) {
          return;
        }

        navigationApproved = true;

        const approvedClick = new MouseEvent("click", { bubbles: true, cancelable: true });

        if (!link.dispatchEvent(approvedClick)) {
          navigationApproved = false;
        }
      });
    };

    this.element.addEventListener("input", this.markDirty);
    this.element.addEventListener("change", this.markDirty);
    this.element.addEventListener("update", this.markDirty);
    this.element.addEventListener("sortupdate", this.markDirty, true);
    this.element.addEventListener("submit", this.markSubmitting);
    this.element.addEventListener("ajax:send", this.markSending);
    this.element.addEventListener("ajax:complete", this.markSavedOnSuccess);
    document.addEventListener("click", this.confirmNavigation);
    document.addEventListener("click", this.markStructureChanged, true);
    document.addEventListener("turbo:load", this.resetNavigationApproval);
    window.addEventListener("pageshow", this.resetNavigationApproval);
  }

  disconnect() {
    this.dirty = false;
    window.removeEventListener("beforeunload", this.preventBeforeUnload);
    this.element.removeEventListener("input", this.markDirty);
    this.element.removeEventListener("change", this.markDirty);
    this.element.removeEventListener("update", this.markDirty);
    this.element.removeEventListener("sortupdate", this.markDirty, true);
    this.element.removeEventListener("submit", this.markSubmitting);
    this.element.removeEventListener("ajax:send", this.markSending);
    this.element.removeEventListener("ajax:complete", this.markSavedOnSuccess);
    document.removeEventListener("click", this.confirmNavigation);
    document.removeEventListener("click", this.markStructureChanged, true);
    document.removeEventListener("turbo:load", this.resetNavigationApproval);
    window.removeEventListener("pageshow", this.resetNavigationApproval);
  }
}

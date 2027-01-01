import UploadDialog from "src/decidim/editor/common/upload_dialog";

const uploadDialogs = new WeakMap();
const activeUploadDialogs = new Set();
let cleanupListenersBound = false;

const cleanupUploadDialogs = (event) => {
  const pageHidden = event.type === "pagehide" && !event.persisted;

  activeUploadDialogs.forEach((dialog) => {
    if (pageHidden || !dialog.element.isConnected) {
      dialog.destroy();
    }
  });
};

const bindGlobalCleanup = () => {
  if (cleanupListenersBound) {
    return;
  }

  cleanupListenersBound = true;
  document.addEventListener("turbo:load", cleanupUploadDialogs);
  window.addEventListener("pagehide", cleanupUploadDialogs);
};

export const getUploadDialog = (element, options = {}) => {
  bindGlobalCleanup();

  let dialog = uploadDialogs.get(element);
  if (!dialog || dialog.destroyed) {
    dialog = new UploadDialog(element, {
      ...options,
      onDestroy: () => {
        activeUploadDialogs.delete(dialog);
        if (uploadDialogs.get(element) === dialog) {
          uploadDialogs.delete(element);
        }
      }
    });
    uploadDialogs.set(element, dialog);
    activeUploadDialogs.add(dialog);
  }

  return dialog;
};

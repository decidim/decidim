import Document from "src/decidim/collaborative_texts/document";
import Toc from "src/decidim/collaborative_texts/toc";
import { openLinkedComment } from "src/decidim/collaborative_texts/linked_comments";
import { renderSuggestionDiffs } from "src/decidim/collaborative_texts/snippet";

// Keep the comments mobile modal scoped to the section that was clicked, without
// changing the shared comments module (several comment sections can coexist here).
document.addEventListener("click", (event) => {
  if (!(event.target instanceof Element)) {
    return;
  }

  const addButton = event.target.closest(".add-comment-mobile");
  const closeButton = event.target.closest(".close-add-comment-fullscreen");
  if (!addButton && !closeButton) {
    return;
  }

  let card = null;
  if (addButton) {
    const section = addButton.closest("[data-decidim-comments]");
    card = section && section.querySelector(".add-comment");
  } else {
    card = closeButton.closest(".add-comment");
  }
  if (!card) {
    return;
  }

  if (addButton) {
    card.classList.remove("hidden");
    card.classList.add("fullscreen");
  } else {
    card.classList.add("hidden");
    card.classList.remove("fullscreen");
  }
  event.stopPropagation();
}, true);

window.CollaborativeTextsDocuments = window.CollaborativeTextsDocuments || {};
window.CollaborativeTextsToc = window.CollaborativeTextsToc || {};
document.addEventListener("turbo:load", () => {
  openLinkedComment();
  renderSuggestionDiffs();

  const documents = window.document.querySelectorAll("[data-collaborative-texts-document]");
  const tableOfContents = window.document.querySelectorAll("[data-collaborative-texts-toc]");
  documents.forEach((doc) => {
    let document = new Document(doc);
    document.fetchSuggestions();
    if (document.active) {
      document.enableSuggestions();
    }

    window.CollaborativeTextsDocuments[doc.id] = document;
  });

  tableOfContents.forEach((tocEl) => {
    let document = window.CollaborativeTextsDocuments[tocEl.dataset.collaborativeTextsToc];
    if (document) {
      let toc = new Toc(tocEl, document.doc);
      toc.render();
      window.CollaborativeTextsToc[tocEl.id] = toc;
    }
  });
});

import { renderDiff } from "src/decidim/collaborative_texts/diff";

export const renderSuggestionDiffs = (root = window.document) => {
  root.querySelectorAll("[data-collaborative-texts-changeset]").forEach((element) => {
    const wrapper = element.querySelector(".collaborative-texts-snippet-change");
    if (!wrapper) {
      return;
    }
    const changeset = JSON.parse(element.dataset.collaborativeTextsChangeset);
    wrapper.innerHTML = "";
    renderDiff(wrapper, changeset.original, changeset.replace);
  });
};

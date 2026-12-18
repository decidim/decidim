import { diffWordsWithSpace } from "diff";

const text = (nodes) => {
  const wrapper = window.document.createElement("div");
  wrapper.innerHTML = nodes.join("\n");
  wrapper.querySelectorAll("br").forEach((element) => element.replaceWith("\uE000"));
  wrapper.querySelectorAll("p, div, li, h1, h2, h3, h4, h5, h6, blockquote, pre").forEach((element) => {
    element.after(window.document.createTextNode("\n"));
  });
  return wrapper.textContent.replace(/\n{2,}/g, "\n").trim().replace(/\uE000/g, "\n");
};

export const renderDiff = (wrapper, originalNodes = [], replaceNodes = []) => {
  const original = originalNodes || [];
  const replace = replaceNodes || [];
  const before = text(original);
  const after = text(replace);
  // A markup-only change has no words to diff, show both versions instead
  if (before === after && original.join("") !== replace.join("")) {
    [["del", original], ["ins", replace]].forEach(([tag, nodes]) => {
      const version = window.document.createElement(tag);
      nodes.forEach((node) => version.insertAdjacentHTML("beforeend", node));
      wrapper.appendChild(version);
    });
    return;
  }
  // Very long selections are not word-diffed, they are marked as fully removed and added
  const changes = before.length + after.length > 10000
    ? [{ removed: true, value: before }, { added: true, value: after }]
    : diffWordsWithSpace(before, after);
  let paragraph = window.document.createElement("p");
  wrapper.appendChild(paragraph);
  let previous = null;
  changes.forEach((change) => {
    change.value.split("\n").forEach((value, index) => {
      if (index > 0) {
        paragraph = window.document.createElement("p");
        wrapper.appendChild(paragraph);
      }
      if (!value) {
        return;
      }
      const flipped = previous && ((previous.added && change.removed) || (previous.removed && change.added));
      if (flipped && !(/\s$/).test(previous.value) && !(/^\s/).test(value)) {
        paragraph.appendChild(window.document.createTextNode(" "));
      }
      if (!change.added && !change.removed) {
        paragraph.appendChild(window.document.createTextNode(value));
        return;
      }
      const tag = change.added
        ? "ins"
        : "del";
      const mark = window.document.createElement(tag);
      mark.textContent = value;
      paragraph.appendChild(mark);
    });
    previous = change;
  });
};

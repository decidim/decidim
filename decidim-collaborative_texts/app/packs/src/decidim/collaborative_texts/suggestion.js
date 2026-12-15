import { diffWordsWithSpace } from "diff";

/* eslint-disable max-lines */

const COMMENTS_PAGE_THRESHOLD = 3;

export default class Suggestion {
  constructor(suggestionsList, entry) {
    this.id = entry.id;
    this.authorCell = entry.profileHtml;
    this.suggestionsList = suggestionsList;
    this.selection = suggestionsList.document.selection;
    this.templates = suggestionsList.document.templates;
    this.doc = suggestionsList.doc;
    this.entry = entry;
    this.votesUrl = entry.votesUrl;
    this.voteWeight = entry.voteWeight;
    this.nodes = [];
    for (const node of suggestionsList.nodes) {
      if (node.id === `ct-node-${entry.changeset.firstNode}`) {
        this.firstNode = node;
      }
      if (node.id === `ct-node-${entry.changeset.lastNode}`) {
        this.lastNode = node;
      }
      if (this.firstNode) {
        this.nodes.push(node);
      }
      if (this.lastNode) {
        break;
      }
    }
    this.original = entry.changeset.original || [];
    this.replace = entry.changeset.replace;
    this.summary = entry.summary;
    this.createdAtLabel = entry.createdAtLabel;
    this.applicable = entry.applicable !== false;
    this.error = entry.error;
    this.item = null;
    this.boxWrapper = null;
    this.highlightWrapper = null;
    this.changesWrapper = null;
    this.commentsLoaded = false;
    this.commentsLoading = false;
    this.commentsRequestId = 0;
    this.commentsUrl = entry.commentsUrl;
    this.url = entry.suggestionUrl;
    this.commentsCount = entry.commentsCount || 0;
    this.commentsComponent = null;
    this.applied = false;
    this.isFirst = false;
    this.valid = this.nodes.length > 0 && this.firstNode && this.lastNode && Array.isArray(this.replace);
    if (this.valid) {
      this._createBoxWrapper();
      this._createBoxItem();
      this._bindVoteEvents();
      if (this.applicable) {
        this._bindEvents();
      }
    }
  }

  // Get the nodes that are affected by the suggestion
  siblingSuggestions() {
    return this.suggestionsList.suggestions.filter((suggestion) => {
      return suggestion.id !== this.id && suggestion.nodes.some((node) => this.nodes.includes(node));
    });
  }

  // Wrap affected nodes in a div to temporarily highlight or replace them on hover
  highlight() {
    // Only one preview can be shown for the same text
    this.siblingSuggestions().forEach((suggestion) => suggestion.blur());
    // If applied, just add the style to the changesWrapper
    if (this.applied) {
      this.changesWrapper.classList.add("collaborative-texts-highlight");
      return;
    }
    // Browsers can fire mouseenter after touchstart, avoid duplicating the preview
    if (this.highlightWrapper) {
      return;
    }
    this.highlightWrapper = window.document.createElement("div");
    this.highlightWrapper.classList.add("collaborative-texts-highlight");
    this.firstNode.before(this.highlightWrapper);
    this._hideOriginalNodes("collaborative-texts-highlight-hidden");
    this.siblingSuggestions().filter((suggestion) => suggestion.applied).forEach((suggestion) => {
      suggestion.changesWrapper.classList.add("collaborative-texts-highlight-hidden");
      suggestion.nodes.forEach((node) => node.classList.add("collaborative-texts-highlight-shown"));
    });
    this._renderDiff(this.highlightWrapper);
  }

  // Restore the highlighted nodes when leaving the suggestion
  blur() {
    // If applied, just remove the style from the changesWrapper
    if (this.applied && this.changesWrapper) {
      this.changesWrapper.classList.remove("collaborative-texts-highlight");
    }
    if (this.highlightWrapper) {
      this.highlightWrapper.remove();
      this.highlightWrapper = null;
      this._showOriginalNodes("collaborative-texts-highlight-hidden");
      this.siblingSuggestions().filter((suggestion) => suggestion.applied).forEach((suggestion) => {
        suggestion.changesWrapper.classList.remove("collaborative-texts-highlight-hidden");
        suggestion.nodes.forEach((node) => node.classList.remove("collaborative-texts-highlight-shown"));
      });
    }
  }

  // Apply the suggestion by replacing the nodes with the replace content
  apply() {
    if (!this.applicable) {
      return this;
    }
    if (!this.applied && !this.selection || !this.selection.blocked) {
      this.applied = true;
      if (this.highlightWrapper) {
        this.blur();
      }
      // restore any other changes affecting the same nodes
      this.suggestionsList.restore(this.nodes, [this]);
      this._createChangesWrapper();
      this._hideOriginalNodes();
      this._applyTo(this.changesWrapper);
      this.item.classList.add("applied");
      this._resetAccordion();
      let event = new CustomEvent("collaborative-texts:applied", { detail: { suggestion: this } });
      this.doc.dispatchEvent(event);
    }
    return this;
  }

  // Restore the suggestion by removing the replace content and showing the original nodes
  restore() {
    if (this.applied) {
      this.applied = false;
      this.item.classList.remove("applied");
      this._showOriginalNodes();
      this.changesWrapper.remove();
      this.changesWrapper = null;
      this._resetAccordion();
      let event = new CustomEvent("collaborative-texts:restored", { detail: { suggestion: this } });
      this.doc.dispatchEvent(event);
    }
    return this;
  }

  // Apply the changes to the wrapper passed as argument
  _applyTo(wrapper) {
    this.replace.forEach((text) => wrapper.insertAdjacentHTML("beforeend", text));
    // wrap in <p> any text nodes
    wrapper.childNodes.forEach((node) => {
      if (node.nodeType === Node.TEXT_NODE) {
        let paragraph = window.document.createElement("p");
        paragraph.textContent = node.textContent;
        node.replaceWith(paragraph);
      }
    });
  }

  // Highlight the removed text and the added text when hovering the suggestion
  _renderDiff(wrapper) {
    const before = this._text(this.original);
    const after = this._text(this.replace);
    // A markup-only change has no words to diff, show both versions instead
    if (before === after && this.original.join("") !== this.replace.join("")) {
      [["del", this.original], ["ins", this.replace]].forEach(([tag, nodes]) => {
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
  }

  // Preserve block and <br> breaks, textContent does not add them
  _text(nodes) {
    const wrapper = window.document.createElement("div");
    wrapper.innerHTML = nodes.join("\n");
    wrapper.querySelectorAll("br").forEach((element) => element.replaceWith("\uE000"));
    wrapper.querySelectorAll("p, div, li, h1, h2, h3, h4, h5, h6, blockquote, pre").forEach((element) => {
      element.after(window.document.createTextNode("\n"));
    });
    return wrapper.textContent.replace(/\n{2,}/g, "\n").trim().replace(/\uE000/g, "\n");
  }

  _hideOriginalNodes(className = "collaborative-texts-hidden") {
    this.nodes.forEach((node) => node.classList.add(className));
  }

  _showOriginalNodes(className = "collaborative-texts-hidden") {
    this.nodes.forEach((node) => node.classList.remove(className));
  }

  getPosition() {
    let node = this.changesWrapper || this.highlightWrapper || this.firstNode;

    while (node.classList.contains("collaborative-texts-hidden") || node.classList.contains("hidden")) {
      node = node.previousSibling;
    }

    return node.offsetTop;
  }

  // Reset the position of the suggestion boxWrapper using the current position of the first node
  setPosition(position) {
    if (!this.boxWrapper) {
      return this;
    }
    this.boxWrapper.style.top = `${position}px`;
    return this;
  }

  destroy() {
    this.closeComments();
    if (this.item) {
      this.item.remove();
      this.item = null;
    }
    if (this.boxWrapper) {
      this.boxWrapper.remove();
      this.boxWrapper = null;
    }
    if (this.highlightWrapper) {
      this.highlightWrapper.remove();
      this.highlightWrapper = null;
    }
    if (this.changesWrapper) {
      this.changesWrapper.remove();
      this.changesWrapper = null;
    }
  }

  // Create a wrapper where to put the changes when applying the suggestion
  // Replaced nodes will be hidden, and the changes will be inserted in the wrapper
  _createChangesWrapper() {
    this.changesWrapper = window.document.createElement("div");
    this.changesWrapper.classList.add("collaborative-texts-changes");
    this.firstNode.before(this.changesWrapper);
  }

  // Because the A11y accordion has not an API to programmatically toggle the
  // accordion, we need to destroy and recreate it to reset the state
  _resetAccordion() {
    let accordion = this.boxWrapper.querySelector('[data-controller="accordion"]');

    accordion.dispatchEvent(new CustomEvent("accordion:reconnect", { detail: { collapse: true } }));
  }

  // Create a wrapper for all the suggestions applying to the same nodes
  _createBoxWrapper() {
    if (this.firstNode.previousSibling &&
        this.firstNode.previousSibling.nodeType === Node.ELEMENT_NODE &&
        this.firstNode.previousSibling.classList.contains("collaborative-texts-suggestions-box")) {
      this.boxWrapper = this.firstNode.previousSibling;
      return;
    }
    this.isFirst = true;
    this.boxWrapper = window.document.createElement("div");
    this.boxWrapper.id = `suggestion-box-wrapper-${this.id}`;
    this.boxWrapper.classList.add("collaborative-texts-suggestions-box");
    this.boxWrapper.innerHTML = this.templates.suggestionsBox.innerHTML.replaceAll("{{ID}}", this.id);
    this.firstNode.before(this.boxWrapper);
    this._resetAccordion();
  }

  // Create the box item for the suggestion inside the wrapper
  _createBoxItem() {
    this.boxItems = this.boxWrapper.querySelector(".collaborative-texts-suggestions-box-items");
    this.itemsCounts = this.boxWrapper.querySelectorAll(".collaborative-texts-suggestions-box-items-count");
    this.commentsCounts = this.boxWrapper.querySelectorAll(".collaborative-texts-suggestions-box-comments-count");
    this.item = window.document.createElement("div");
    this.item.classList.add("collaborative-texts-suggestions-box-item");
    this.item.innerHTML = this.templates.suggestionsBoxItem.innerHTML.replaceAll("{{ID}}", this.id).replaceAll("{{PROFILE}}", this.authorCell);
    this.text = this.item.querySelector(".collaborative-texts-suggestions-box-item-text");
    this.text.innerHTML = this.summary;
    this.time = this.item.querySelector(".collaborative-texts-suggestions-box-item-time");
    if (this.time) {
      this.time.textContent = this.createdAtLabel || "";
    }
    this.content = this.item.querySelector(".collaborative-texts-suggestions-box-item-content");
    this.commentsButton = this.item.querySelector(".collaborative-texts-suggestions-box-item-comments-button");
    this.commentsContainer = this.item.querySelector(".collaborative-texts-suggestions-box-item-comments");
    this.voteUpButton = this.item.querySelector(".js-collaborative-texts-vote-up");
    this.voteDownButton = this.item.querySelector(".js-collaborative-texts-vote-down");
    this.voteUpCount = this.item.querySelector(".js-collaborative-texts-vote-up-count");
    this.voteDownCount = this.item.querySelector(".js-collaborative-texts-vote-down-count");
    if (this.voteUpButton && this.voteDownButton) {
      this._updateVotes(this.entry.upVotesCount, this.entry.downVotesCount, this.voteWeight);
    }
    if (!this.applicable && this.error) {
      this.errorElement = window.document.createElement("div");
      this.errorElement.classList.add("collaborative-texts-suggestions-box-item-error");
      this.errorElement.textContent = this.error;
      this.item.appendChild(this.errorElement);
    }
    this.boxItems.appendChild(this.item);
    if (!this.applicable) {
      this.item.querySelectorAll(".collaborative-texts-suggestions-box-item-dropdown, .collaborative-texts-suggestions-box-header-menu").forEach((element) => element.remove());
    } else if (!this.doc.dataset.collaborativeTextsRolloutUrl) {
      this.dropdown = this.item.querySelector('[data-controller="dropdown"]');
      if (this.dropdown) {
        this.dropdown.remove();
      }
    }
    this.itemsCounts.forEach((item) => {
      item.textContent = this._suggestionsCount();
    });
    this.commentsCounts.forEach((item) => {
      item.textContent = this._boxCommentsCount();
    });
    this._updateBoxCommentsLink();
  }

  _suggestionsCount() {
    return this.boxItems.querySelectorAll(".collaborative-texts-suggestions-box-item").length;
  }

  _boxCommentsCount() {
    return this.suggestionsList.suggestions.
      filter((suggestion) => suggestion !== this && suggestion.boxWrapper === this.boxWrapper).
      reduce((total, suggestion) => total + Number(suggestion.commentsCount || 0), Number(this.commentsCount || 0));
  }

  // Link to the dedicated snippet page once the section has too many comments for inline comments
  _updateBoxCommentsLink() {
    const existing = this.boxItems.querySelector(".collaborative-texts-suggestions-box-comments-link");
    if (!this.url || this._boxCommentsCount() < COMMENTS_PAGE_THRESHOLD) {
      if (existing) {
        existing.remove();
      }
      return;
    }

    const link = existing || window.document.createElement("a");
    link.className = "collaborative-texts-suggestions-box-comments-link button button__sm button__text-secondary";
    link.href = `${this.url}?tab=comments`;
    link.textContent = this.suggestionsList.i18n.commentsPage;
    this.boxItems.appendChild(link);
  }

  // Only one suggestion can show its comments at a time
  toggleComments() {
    if (this.commentsButton.getAttribute("aria-expanded") === "true") {
      return this.closeComments();
    }

    if (this.url && this._boxCommentsCount() >= COMMENTS_PAGE_THRESHOLD) {
      window.location.href = `${this.url}?tab=comments`;
      return this;
    }

    this.suggestionsList.suggestions.forEach((suggestion) => {
      if (suggestion !== this) {
        suggestion.closeComments();
      }
    });

    this.commentsButton.setAttribute("aria-expanded", "true");
    this.commentsContainer.classList.remove("hidden");
    this._loadComments();
    return this;
  }

  closeComments() {
    if (!this.commentsButton || !this.commentsContainer) {
      return this;
    }

    this.commentsButton.setAttribute("aria-expanded", "false");
    this.commentsContainer.classList.add("hidden");
    this.commentsRequestId += 1;
    this.commentsLoading = false;
    this.commentsLoaded = false;
    this._unmountComments();
    this.commentsContainer.innerHTML = "";
    return this;
  }

  // Load and mount the comments cell on first use
  _loadComments() {
    if (this.commentsLoaded || this.commentsLoading || !this.commentsUrl) {
      return;
    }

    this.commentsLoading = true;
    const requestId = this.commentsRequestId;

    fetch(this.commentsUrl, {
      headers: {
        "X-Requested-With": "XMLHttpRequest"
      }
    }).
      then((response) => {
        if (!response.ok) {
          throw new Error(response.statusText);
        }
        return response.text();
      }).
      then((html) => {
        if (requestId !== this.commentsRequestId) {
          return;
        }
        this.commentsContainer.innerHTML = html;
        this._mountComments();
        this.commentsLoaded = true;
      }).
      catch((error) => {
        if (requestId === this.commentsRequestId) {
          console.error("Error loading comments:", error);
        }
      }).
      finally(() => {
        if (requestId === this.commentsRequestId) {
          this.commentsLoading = false;
        }
      });
  }

  _mountComments() {
    const element = this.commentsContainer.querySelector("[data-decidim-comments]");
    if (!element || !window.$ || !window.Decidim || !window.Decidim.CommentsComponent) {
      return;
    }

    const $element = window.$(element);
    this.commentsComponent = new window.Decidim.CommentsComponent($element, $element.data("decidim-comments"));
    this.commentsComponent.mountComponent();
    $element.data("comments", this.commentsComponent);
  }

  _unmountComments() {
    if (!this.commentsComponent) {
      return;
    }

    this.commentsComponent.unmountComponent();
    this.commentsComponent = null;
  }

  _bindEvents() {
    if (this.content) {
      this.content.addEventListener("mouseenter", this.highlight.bind(this));
      this.content.addEventListener("mouseleave", this.blur.bind(this));
    }
    this.item.addEventListener("touchstart", this._onTouchStart.bind(this));
    this.item.querySelector(".button-apply").addEventListener("click", this.apply.bind(this));
    this.item.querySelector(".button-restore").addEventListener("click", this.restore.bind(this));
    if (this.commentsButton && this.commentsContainer) {
      this.commentsButton.addEventListener("click", this.toggleComments.bind(this));
    }
  }

  _bindVoteEvents() {
    if (!this.voteUpButton || !this.voteDownButton) {
      return;
    }
    if (!this.votesUrl) {
      this.voteUpButton.disabled = true;
      this.voteDownButton.disabled = true;
      return;
    }
    if (this.suggestionsList.document.signedIn) {
      this.voteUpButton.addEventListener("click", () => this.vote(1));
      this.voteDownButton.addEventListener("click", () => this.vote(-1));
    } else {
      this.voteUpButton.dataset.dialogOpen = "loginModal";
      this.voteDownButton.dataset.dialogOpen = "loginModal";
    }
  }

  // Add, change or remove the current user's vote
  vote(weight) {
    if (!this.votesUrl || this.votePending) {
      return;
    }
    const remove = this.voteWeight === weight;
    this.votePending = true;
    this.voteUpButton.disabled = true;
    this.voteDownButton.disabled = true;

    fetch(this.votesUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Requested-With": "XMLHttpRequest",
        "X-CSRF-Token": this.suggestionsList.document.csrfToken
      },
      body: JSON.stringify({ weight, remove })
    }).
      then(async (response) => {
        const data = await response.json();
        if (!response.ok) {
          throw new Error(data.message || data);
        }
        return data;
      }).
      then((data) => {
        this._updateVotes(data.upVotesCount, data.downVotesCount, data.voteWeight);
      }).
      catch((error) => {
        console.error("Error voting suggestion:", error);
        this.suggestionsList.document.alert(error.message);
      }).
      finally(() => {
        this.votePending = false;
        this.voteUpButton.disabled = false;
        this.voteDownButton.disabled = false;
      });
  }

  _updateVotes(upVotesCount, downVotesCount, voteWeight) {
    this.voteWeight = voteWeight || 0;
    this.voteUpCount.textContent = upVotesCount || 0;
    this.voteDownCount.textContent = downVotesCount || 0;

    const upVoted = this.voteWeight === 1;
    const downVoted = this.voteWeight === -1;
    this.voteUpButton.classList.toggle("is-vote-selected", upVoted);
    this.voteDownButton.classList.toggle("is-vote-selected", downVoted);
    this.voteUpButton.setAttribute("aria-pressed", upVoted);
    this.voteDownButton.setAttribute("aria-pressed", downVoted);
  }

  // An event handler for touchstart for mobile devices
  _onTouchStart(event) {
    if (event.target.closest(".button-apply, .button-restore")) {
      return;
    }
    let isShown = this.highlightWrapper;
    if (this.applied) {
      isShown = this.changesWrapper.classList.contains("collaborative-texts-highlight");
    }
    if (isShown) {
      this.blur();
    } else {
      this.highlight();
    }
  }
}

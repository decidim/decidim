import Editor from "src/decidim/collaborative_texts/editor";

class Selection {
  constructor(doc) {
    this.doc = doc;
    this.selection = window.document.getSelection();
    this.nodes = [];
    this.firstNode = null;
    this.lastNode = null;
    this.wrapper = null;
    this.editor = null;
    this.tooltipTrigger = null;
    this.tooltipController = null;
    this.blocked = false;
  }

  getRanges() {
    const ranges = [];
    for (let idx = 0; idx < this.selection.rangeCount; idx++) { // eslint-disable-line no-plusplus
      ranges.push(this.selection.getRangeAt(idx));
    }
    return ranges;
  }

  isEditing() {
    if (!this.blocked) {
      return false;
    }
    if (this.changed()) {
      return true;
    }
    return false;
  }

  isValid() {
    if (this.selection.rangeCount === 0 || this.selection.isCollapsed) {
      return false;
    }
    this.detectNodes();
    if (this.nodes.length === 0) {
      return false;
    }
    return true;
  }

  detectNodes() {
    this.nodes = [];
    this.firstNode = null;
    this.lastNode = null;
    this.getRanges().forEach((range) => {
      this.doc.nodes.forEach((node, index) => {
        if (range.intersectsNode(node)) {
          this.nodes[index] = node;
          this.firstNode = this.firstNode || node;
          this.lastNode = node;
        }
      });
    });
    return this;
  }

  changed() {
    return this.editor && !this.editor.saveButton.disabled;
  }

  scrollIntoView() {
    if (this.editor) {
      this.editor.editor.scrollIntoView({ behavior: "smooth", block: "nearest" });
    }
    return this;
  }

  wrap() {
    this.blocked = true;
    this.wrapper = window.document.createElement("div");
    this.wrapper.classList.add("collaborative-texts-selection");
    this.firstNode.before(this.wrapper);
    this.nodes.forEach((node) => this.wrapper.appendChild(node));
    return this;
  }

  unWrap() {
    if (this.wrapper) {
      while (this.wrapper.firstChild) {
        this.wrapper.parentNode.insertBefore(this.wrapper.firstChild, this.wrapper);
      }
      this.wrapper.remove();
    }
    return this;
  }


  showEditor() {
    this.editor = new Editor(this);
    return this;
  }

  // Tooltip shown before creating a suggestion, so participants can also comment on the selected section
  showTooltip() {
    this.removeTooltip();
    if (!this.doc.templates.tooltip || !window.Stimulus) {
      return this.wrap().showEditor();
    }

    const range = this.getRanges()[0];
    if (!range || !range.getBoundingClientRect) {
      return this.wrap().showEditor();
    }
    const rect = range.getBoundingClientRect();

    this.tooltipTrigger = window.document.createElement("div");
    this.tooltipTrigger.style.cssText = `position: absolute; top: ${rect.bottom + window.scrollY}px; left: ${rect.left + window.scrollX + (rect.width / 2)}px; width: 0; height: 0;`;
    this.tooltipTrigger.dataset.controller = "tooltip";
    this.tooltipTrigger.dataset.tooltipTooltipValue = `<div class="tooltip bottom" role="tooltip">${this.doc.templates.tooltip.innerHTML}</div>`;
    window.document.body.appendChild(this.tooltipTrigger);

    const trigger = this.tooltipTrigger;
    window.requestAnimationFrame(() => {
      if (this.tooltipTrigger !== trigger) {
        return;
      }
      this.tooltipController = window.Stimulus.getControllerForElementAndIdentifier(trigger, "tooltip");
      if (!this.tooltipController) {
        return;
      }
      this._bindTooltipActions(this.tooltipController.tooltip);
      this.tooltipController.showTooltip();
    });

    return this;
  }

  _bindTooltipActions(tooltip) {
    const suggestionButton = tooltip.querySelector(".collaborative-texts-tooltip-suggestion");
    const commentButton = tooltip.querySelector(".collaborative-texts-tooltip-comment");
    if (!suggestionButton || !commentButton) {
      return;
    }

    if (this._relatedSuggestion()) {
      suggestionButton.remove();
      const separator = tooltip.querySelector(".collaborative-texts-tooltip-separator");
      if (separator) {
        separator.remove();
      }
    }

    suggestionButton.addEventListener("click", () => {
      this.removeTooltip().wrap().showEditor();
    });

    commentButton.addEventListener("click", () => {
      const target = this._relatedSuggestion();
      this.removeTooltip();
      if (target) {
        if (target.commentsButton.getAttribute("aria-expanded") !== "true") {
          target.toggleComments();
        }
        target.commentsContainer.scrollIntoView({ behavior: "smooth", block: "center" });
      } else {
        this._createCommentThread();
      }
    });
  }

  removeTooltip() {
    if (this.tooltipController) {
      this.tooltipController.hideTooltip();
      if (this.tooltipController.tooltip && this.tooltipController.tooltip.parentNode) {
        this.tooltipController.tooltip.remove();
      }
      this.tooltipController = null;
    }
    if (this.tooltipTrigger) {
      this.tooltipTrigger.remove();
      this.tooltipTrigger = null;
    }
    return this;
  }

  _relatedSuggestion() {
    const suggestions = (this.doc.suggestionsList && this.doc.suggestionsList.suggestions) || [];
    return suggestions.find((suggestion) => suggestion.nodes.some((node) => this.nodes.includes(node)));
  }

  // Create a comment-only thread attached to the selected section
  _createCommentThread() {
    fetch(this.doc.doc.dataset.collaborativeTextsSuggestionsUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Requested-With": "XMLHttpRequest",
        "X-CSRF-Token": this.doc.csrfToken
      },
      body: JSON.stringify({
        firstNode: this.firstNode.id.replace(/^ct-node-/, ""),
        lastNode: this.lastNode.id.replace(/^ct-node-/, ""),
        original: this.doc._sanitizeNodes(this.nodes),
        replace: this.doc._sanitizeNodes(this.nodes),
        // eslint-disable-next-line camelcase
        render_format: this.doc.renderFormat,
        // eslint-disable-next-line camelcase
        comment_only: true
      })
    }).
      then(async (response) => {
        const data = await response.json();
        if (!response.ok) {
          throw new Error(data.message
            ? data.message
            : data);
        }
        window.location.href = `${data.url}?full=true&tab=comments`;
      }).
      catch((error) => {
        console.error("Error creating comment thread:", error);
        this.doc.alert(error);
      });
  }

  clear() {
    this.removeTooltip();
    this.unWrap();
    if (this.editor) {
      this.editor.destroy();
    }
    this.blocked = false;
    return this;
  }
}

export default Selection;

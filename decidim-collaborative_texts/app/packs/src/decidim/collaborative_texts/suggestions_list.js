import Suggestion from "src/decidim/collaborative_texts/suggestion";

export default class SuggestionsList {
  constructor(document) {
    this.document = document;
    this.nodes = document.nodes;
    this.doc = document.doc;
    this.i18n = document.i18n || {};
    this.suggestions = [];
    this.commentThreads = [];
    this.linkedCommentId = null;
    this.linkedCommentsContainer = null;
    this.linkedCommentsTimeout = null;
    this._fetchSuggestions();
    this._bindEvents();
  }

  resetPositions() {
    if (this.restoreTimeout) {
      clearTimeout(this.restoreTimeout);
      this.restoreTimeout = null;
    }
    // Restore the positions after a timeout to allow the DOM to update
    // and avoid flickering
    this.restoreTimeout = setTimeout(() => {
      const offset = 58;
      const positions = this.defaultSuggestions().map((suggestion) => [suggestion, suggestion.getPosition()]);
      positions.sort((one, two) => one[1] - two[1]);
      for (let i = 0; i < positions.length - 1; i++) { // eslint-disable-line
        if (positions[i + 1][1] < positions[i][1] + offset) {
          positions[i + 1][1] += offset - (positions[i + 1][1] - positions[i][1]);
        }
      }
      positions.forEach(([suggestion, position]) => suggestion.setPosition(position));
    }, 100);
    return this;
  }

  // restore changes for any suggestion affecting the specified nodes
  restore(nodes, except = []) {
    this.suggestions.forEach((suggestion) => {
      if (!except.includes(suggestion) && suggestion.nodes.some((node) => nodes.includes(node))) {
        suggestion.restore();
      }
    });
  }

  // The applied suggestion for each boxWrapper or the first suggestion if none is applied
  defaultSuggestions() {
    let suggestions = {};
    this.suggestions.forEach((suggestion) => {
      if (suggestion.applied) {
        suggestions[suggestion.boxWrapper.id] = suggestion;
      } else if (!suggestions[suggestion.boxWrapper.id] && suggestion.isFirst) {
        suggestions[suggestion.boxWrapper.id] = suggestion;
      }
    });
    return Object.values(suggestions);
  }

  getApplied() {
    return this.suggestions.filter((suggestion) => suggestion.applied);
  }

  getPending() {
    return this.suggestions.filter((suggestion) => !suggestion.applied);
  }

  // destroy all suggestions
  destroy() {
    this.suggestions.forEach((suggestion) => suggestion.destroy());
    this.suggestions = [];
    return this;
  }

  _fetchSuggestions() {
    fetch(this.doc.dataset.collaborativeTextsSuggestionsUrl, {
      headers: {
        "Content-Type": "application/json",
        "X-Requested-With": "XMLHttpRequest"
      }
    }).
      then((response) => response.json()).
      then((data) => {
        let suggestions = data;
        let commentThreads = [];
        if (!Array.isArray(data)) {
          suggestions = data.suggestions || [];
          commentThreads = data.commentThreads || [];
        }
        this.commentThreads = commentThreads;

        suggestions.forEach((item) => {
          let suggestion = new Suggestion(this, item);
          if (suggestion.valid) {
            this.suggestions.push(suggestion);
          }
        });
        this.resetPositions();
        this._openLinkedComments();
      });
  }

  // Open the comments panel targeted by a shared link or notification
  _openLinkedComments() {
    const params = new URLSearchParams(window.location.search);
    const suggestionId = params.get("suggestionId");
    if (!suggestionId) {
      return;
    }

    const suggestion = this.suggestions.find((item) => `${item.id}` === suggestionId);
    if (!suggestion) {
      const commentThread = this.commentThreads.find((item) => `${item.id}` === suggestionId);
      if (commentThread) {
        const query = new URLSearchParams({ full: "true", tab: "comments" });
        const commentId = params.get("commentId");
        if (commentId) {
          query.set("commentId", commentId);
        }
        window.location.href = `${commentThread.suggestionUrl}?${query.toString()}`;
      }
      return;
    }

    this.linkedCommentId = params.get("commentId");
    this.linkedCommentsContainer = suggestion.commentsContainer;
    suggestion.toggleComments();
  }

  _onCommentsLoaded() {
    if (!this.linkedCommentId) {
      return;
    }

    // Wait for the burst of comment insertions before deciding whether the target is available
    clearTimeout(this.linkedCommentsTimeout);
    this.linkedCommentsTimeout = setTimeout(() => {
      if (!this.linkedCommentId) {
        return;
      }

      const target = window.document.getElementById(`comment_${this.linkedCommentId}`) || this.linkedCommentsContainer;
      if (!target) {
        return;
      }

      target.scrollIntoView({ behavior: "smooth", block: "center" });
      this.linkedCommentId = null;
      this.linkedCommentsContainer = null;
    }, 100);
  }

  _bindEvents() {
    this.doc.addEventListener("collaborative-texts:applied", this._onSuggestionApplied.bind(this));
    this.doc.addEventListener("collaborative-texts:restored", this._onSuggestionRestored.bind(this));
    window.document.addEventListener("comments:loaded", this._onCommentsLoaded.bind(this));
  }

  _onSuggestionApplied() {
    this.resetPositions();
  }

  _onSuggestionRestored() {
    this.resetPositions();
  }
}

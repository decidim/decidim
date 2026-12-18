/* eslint-disable max-lines */
/* eslint-disable prefer-reflect */
/* global global, jest, process */

import Document from "src/decidim/collaborative_texts/document";
import SuggestionsList from "src/decidim/collaborative_texts/suggestions_list";
import Suggestion from "src/decidim/collaborative_texts/suggestion";

describe("SuggestionsList", () => {
  let i18n = {test: "test"};
  let suggestionsUrl = "http://example.com/suggestions";
  let rolloutUrl = "http://example.com/rollout";

  const content = `
    <body>
      <div class="collaborative-texts-alert hidden">
        <div></div>
      </div>

      <div data-collaborative-texts-document="true"
         data-collaborative-texts-suggestions-editor-template="#collaborative-texts-editor-template"
         data-collaborative-texts-suggestions-box-template="#collaborative-texts-suggestions-box-template"
         data-collaborative-texts-suggestions-box-item-template="#collaborative-texts-suggestions-box-item-template"
         data-collaborative-texts-i18n='${JSON.stringify(i18n)}'
         data-collaborative-texts-signed-in="true"
         data-collaborative-texts-suggestions-url="${suggestionsUrl}"
         data-collaborative-texts-rollout-url="${rolloutUrl}">
        <h2>This is a collaborative text</h2>
        <p>Some content</p>
        <h2>This is another title</h2>
        <ul><li>More content</li><li>Event more content</li></ul>
      </div>

      <div class="collaborative-texts-manager hidden">
        <div>
          <button data-collaborative-texts-manager-rollout="true">Rollout</button>
          <button data-collaborative-texts-manager-consolidate="true">Consolidate</button>
          <button data-collaborative-texts-manager-cancel="true">Cancel</button>
        </div>
        <div class="collaborative-texts-manager-counters">
          Applied: <span class="collaborative-texts-manager-applied"></span>
          Pending: <span class="collaborative-texts-manager-pending"></span>
        </div>
      </div>

      <script type="text/template" class="decidim-template" id="collaborative-texts-suggestions-box-template">
        <div data-controller="accordion" id="collaborative-texts-box-{{ID}}">
          <button data-controls="panel-box-{{ID}}" aria-label="<%= t("decidim.collaborative_texts.document.toggle") %>" aria-expanded="false">
            <span>
            </span>
            <span>
              <span class="collaborative-texts-suggestions-box-items-count"></span>
            </span>
          </button>
          <div class="collaborative-texts-suggestions-box-items" id="panel-box-{{ID}}" aria-hidden="true"></div>
        </div>
      </script>

      <script type="text/template" class="decidim-template" id="collaborative-texts-suggestions-box-item-template">
        <div class="collaborative-texts-suggestions-box-item-content">
          <div class="collaborative-texts-suggestions-box-item-header">
            <div>{{PROFILE}}</div>
            <div class="relative">
              <button class="collaborative-texts-suggestions-box-item-dropdown"
                      id="dropdown-trigger-{{ID}}"
                      data-controller="dropdown"
                      data-target="dropdown-menu-{{ID}}"
                      data-auto-close="true">
              </button>

              <div class="collaborative-texts-suggestions-box-header-menu" id="dropdown-menu-{{ID}}" role="menu" aria-labelledby="dropdown-trigger-{{ID}}" aria-hidden="true">
                <ul role="menu">
                  <li role="menuitem">
                    <button class="button-apply">Apply</button>
                    <button class="button-restore">Restore</button>
                  </li>
                </ul>
              </div>
            </div>
          </div>
          <div class="collaborative-texts-suggestions-box-item-text"></div>
          <div class="collaborative-texts-suggestions-box-item-votes">
            <button class="js-collaborative-texts-vote-up">
              <span class="js-collaborative-texts-vote-up-count">0</span>
            </button>
            <button class="js-collaborative-texts-vote-down">
              <span class="js-collaborative-texts-vote-down-count">0</span>
            </button>
          </div>
          <div class="collaborative-texts-suggestions-box-item-actions">
            <button type="button" class="collaborative-texts-suggestions-box-item-comments-button" aria-expanded="false"></button>
          </div>
        </div>
        <div class="collaborative-texts-suggestions-box-item-comments hidden"></div>
      </script>
    </body>
  `;

  let suggestionsList = null;
  let doc = null;
  let suggestion = null;
  let firstSuggestion = null;
  let fetchResult = [
    {
      "id": 101,
      "changeset": {
        "original": ["some content"],
        "replace": ["This is another replacement"],
        "firstNode": 2,
        "lastNode": 2
      },
      "status": "pending",
      "profileHtml": "<div>Profile</div>",
      "summary": "This is another summary",
      "commentsUrl": "http://example.com/comments",
      "upVotesCount": 0,
      "downVotesCount": 0,
      "voteWeight": 0,
      "votesUrl": "http://example.com/suggestions/1/votes"
    }, {
      "id": 102,
      "changeset": {
        "original": ["some content"],
        "replace": ["This is a replacement"],
        "firstNode": 2,
        "lastNode": 2
      },
      "status": "pending",
      "profileHtml": "<div>Profile</div>",
      "summary": "This is a summary",
      "commentsUrl": "http://example.com/comments",
      "upVotesCount": 0,
      "downVotesCount": 0,
      "voteWeight": 0,
      "votesUrl": "http://example.com/suggestions/2/votes"
    }

  ];

  const commentsHtml = "<div data-decidim-comments='{\"commentableGid\":\"commentable-gid\",\"commentsUrl\":\"/comments\"}'></div>";

  global.fetch = jest.fn((url) => {
    if (`${url}`.includes("/comments")) {
      return Promise.resolve({
        ok: true,
        text: () => Promise.resolve(commentsHtml)
      });
    }
    return Promise.resolve({
      ok: true,
      json: () => Promise.resolve(fetchResult)
    });
  });

  global.matchMedia = jest.fn(() => ({
    matches: false,
    addListener: jest.fn(),
    removeListener: jest.fn()
  }));

  global.setTimeout = jest.fn((fn) => {
    fn();
    return 1;
  });
  global.clearTimeout = jest.fn(() => {
    return 1;
  });

  beforeEach(async () => {
    window.history.pushState({}, "", "/");
    window.Decidim = window.Decidim || {};
    window.Decidim.CommentsComponent = jest.fn(() => ({
      mountComponent: jest.fn(),
      unmountComponent: jest.fn()
    }));
    document.body.innerHTML = content;
    doc = new Document(document.querySelector("[data-collaborative-texts-document]"));
    suggestionsList = new SuggestionsList(doc);
    doc.suggestionsList = suggestionsList;
    await new Promise(process.nextTick);
    firstSuggestion = suggestionsList.suggestions[0];
    suggestion = suggestionsList.suggestions[1];
    jest.spyOn(suggestion, "setPosition");
  });

  it("fetches suggestions", () => {
    expect(suggestionsList.nodes).toBe(suggestionsList.document.nodes);
    expect(suggestionsList.doc.innerHTML).toContain("collaborative-texts-suggestions-box");
    expect(suggestionsList.doc.innerHTML).toContain("This is a summary");
    expect(suggestionsList.suggestions.length).toBe(2);
    expect(suggestion).toBeInstanceOf(Suggestion);
    expect(suggestion.valid).toBe(true);
    expect(suggestion.nodes.length).toBe(1);
    expect(suggestion.firstNode).toBe(suggestionsList.nodes[1]);
    expect(suggestion.lastNode).toBe(suggestionsList.nodes[1]);
    expect(suggestion.replace).toEqual(["This is a replacement"]);
    expect(suggestion.applicable).toBe(true);
    expect(suggestion.applied).toBe(false);
    expect(suggestion.nodes[0].classList.contains("collaborative-texts-hidden")).toBe(false);
    expect(suggestionsList.defaultSuggestions()).not.toContain(suggestion);
    expect(suggestionsList.defaultSuggestions()).toContain(firstSuggestion);
  });

  it("toggles the comments of a suggestion", async () => {
    const button = suggestion.item.querySelector(".collaborative-texts-suggestions-box-item-comments-button");
    const container = suggestion.item.querySelector(".collaborative-texts-suggestions-box-item-comments");

    expect(container.classList.contains("hidden")).toBe(true);

    button.click();
    await new Promise(process.nextTick);
    expect(button.getAttribute("aria-expanded")).toBe("true");
    expect(container.classList.contains("hidden")).toBe(false);
    expect(container.querySelector("[data-decidim-comments]")).not.toBe(null);
    expect(window.Decidim.CommentsComponent).toHaveBeenCalledTimes(1);

    button.click();
    expect(button.getAttribute("aria-expanded")).toBe("false");
    expect(container.classList.contains("hidden")).toBe(true);
    expect(container.innerHTML).toBe("");

    button.click();
    await new Promise(process.nextTick);
    expect(window.Decidim.CommentsComponent).toHaveBeenCalledTimes(2);
  });

  it("only shows comments for one suggestion at a time", async () => {
    const firstButton = firstSuggestion.item.querySelector(".collaborative-texts-suggestions-box-item-comments-button");
    const secondButton = suggestion.item.querySelector(".collaborative-texts-suggestions-box-item-comments-button");

    firstButton.click();
    await new Promise(process.nextTick);
    expect(firstSuggestion.commentsContainer.querySelector("[data-decidim-comments]")).not.toBe(null);

    secondButton.click();
    await new Promise(process.nextTick);

    expect(firstSuggestion.commentsButton.getAttribute("aria-expanded")).toBe("false");
    expect(firstSuggestion.commentsContainer.innerHTML).toBe("");
    expect(suggestion.commentsButton.getAttribute("aria-expanded")).toBe("true");
    expect(suggestion.commentsContainer.querySelector("[data-decidim-comments]")).not.toBe(null);
  });

  it("scrolls to the linked comment when present", async () => {
    window.history.pushState({}, "", "/?suggestionId=102&commentId=456");
    const containerScroll = jest.fn();
    suggestion.commentsContainer.scrollIntoView = containerScroll;

    suggestionsList._openLinkedComments();
    await new Promise(process.nextTick);

    expect(suggestion.commentsButton.getAttribute("aria-expanded")).toBe("true");
    expect(suggestion.commentsContainer.querySelector("[data-decidim-comments]")).not.toBe(null);

    const target = document.createElement("div");
    target.id = "comment_456";
    const targetScroll = jest.fn();
    target.scrollIntoView = targetScroll;
    suggestion.commentsContainer.appendChild(target);

    window.document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [999, 456] } }));
    expect(targetScroll).toHaveBeenCalled();
    expect(containerScroll).not.toHaveBeenCalled();
    expect(suggestionsList.linkedCommentId).toBe(null);
  });

  it("falls back to the comments panel when the linked comment is not loaded", async () => {
    window.history.pushState({}, "", "/?suggestionId=102&commentId=456");
    const scrollIntoView = jest.fn();
    suggestion.commentsContainer.scrollIntoView = scrollIntoView;

    suggestionsList._openLinkedComments();
    await new Promise(process.nextTick);

    window.document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [999] } }));
    expect(scrollIntoView).toHaveBeenCalled();
    expect(suggestionsList.linkedCommentId).toBe(null);
  });

  it("navigates to the linked comment-only thread", () => {
    suggestionsList.commentThreads = [{ id: 999, suggestionUrl: "http://example.com/suggestions/999" }];
    window.history.pushState({}, "", "/?suggestionId=999&commentId=456");
    suggestionsList._openLinkedComments();

    expect(window.location.href).toBe("http://example.com/suggestions/999?full=true&tab=comments&commentId=456");
  });

  it("does not highlight the suggestion when hovering its comments", () => {
    suggestion.commentsContainer.dispatchEvent(new MouseEvent("mouseenter"));
    expect(suggestion.highlightWrapper).toBe(null);

    suggestion.content.dispatchEvent(new MouseEvent("mouseenter"));
    expect(suggestion.highlightWrapper).toBeInstanceOf(HTMLElement);

    suggestion.content.dispatchEvent(new MouseEvent("mouseleave"));
    expect(suggestion.highlightWrapper).toBe(null);

    suggestion.commentsContainer.dispatchEvent(new MouseEvent("mouseenter"));
    expect(suggestion.highlightWrapper).toBe(null);
  });

  it("applies a suggestion", () => {
    const spy = jest.spyOn(doc.doc, "dispatchEvent");
    suggestion.apply();
    expect(spy.mock.calls[0][0].type).toBe("collaborative-texts:applied");
    expect(spy.mock.calls[0][0].detail.suggestion).toBe(suggestion);
    expect(suggestion.setPosition).toHaveBeenCalled();

    expect(suggestion.applied).toBe(true);
    expect(suggestion.changesWrapper).toBeInstanceOf(HTMLElement);
    expect(suggestion.item.classList.contains("applied")).toBe(true);
    expect(suggestion.nodes[0].classList.contains("collaborative-texts-hidden")).toBe(true);
    expect(suggestion.changesWrapper.textContent).toBe("This is a replacement");
    expect(suggestionsList.getApplied().length).toBe(1);
    expect(suggestionsList.getPending().length).toBe(1);
    expect(doc.doc.innerHTML).toContain("This is a replacement");
    expect(doc.doc.querySelector(".collaborative-texts-hidden").innerHTML).toContain("Some content");
    expect(suggestionsList.defaultSuggestions()).toContain(suggestion);
    expect(suggestionsList.defaultSuggestions()).not.toContain(firstSuggestion);
  });

  it("does not apply a suggestion marked as not applicable", () => {
    const nonApplicable = new Suggestion(suggestionsList, {
      "id": 3,
      "changeset": {
        "original": ["some content"],
        "replace": ["This is a replacement"],
        "firstNode": 2,
        "lastNode": 2
      },
      "status": "pending",
      "profileHtml": "<div>Profile</div>",
      "summary": "This is a summary",
      "applicable": false,
      "error": "This suggestion is too large to apply."
    });
    suggestionsList.suggestions.push(nonApplicable);

    expect(nonApplicable.valid).toBe(true);
    expect(nonApplicable.applicable).toBe(false);
    expect(nonApplicable.item.textContent).toContain("This suggestion is too large to apply.");
    expect(nonApplicable.item.querySelector(".button-apply")).toBe(null);
    expect(nonApplicable.item.querySelector(".button-restore")).toBe(null);

    nonApplicable.apply();

    expect(nonApplicable.applied).toBe(false);
    expect(nonApplicable.changesWrapper).toBe(null);
    expect(suggestionsList.getApplied()).not.toContain(nonApplicable);
    expect(suggestionsList.getPending()).toContain(nonApplicable);
    expect(doc.doc.querySelector(".collaborative-texts-changes")).toBe(null);
  });

  it("restores a suggestion", () => {
    const spy = jest.spyOn(doc.doc, "dispatchEvent");
    suggestion.apply();
    expect(spy.mock.calls[0][0].type).toBe("collaborative-texts:applied");
    expect(spy.mock.calls[0][0].detail.suggestion).toBe(suggestion);
    expect(suggestion.setPosition).toHaveBeenCalled();

    suggestion.restore();
    expect(spy.mock.calls[1][0].type).toBe("collaborative-texts:restored");
    expect(spy.mock.calls[1][0].detail.suggestion).toBe(suggestion);
    expect(suggestion.setPosition).toHaveBeenCalled();


    expect(suggestion.applied).toBe(false);
    expect(suggestion.changesWrapper).toBe(null);
    expect(suggestion.item.classList.contains("applied")).toBe(false);
    expect(suggestion.nodes[0].classList.contains("collaborative-texts-hidden")).toBe(false);
    expect(suggestion.nodes[0].textContent).toBe("Some content");
    expect(suggestionsList.getApplied().length).toBe(0);
    expect(suggestionsList.getPending().length).toBe(2);
    expect(doc.doc.innerHTML).toContain("Some content");
    expect(doc.doc.innerHTML).not.toContain("This is a replacement");
    expect(suggestionsList.defaultSuggestions()).not.toContain(suggestion);
    expect(suggestionsList.defaultSuggestions()).toContain(firstSuggestion);
  });

  it("restores a suggestion and removes the changes wrapper", () => {
    suggestion.apply();
    suggestionsList.restore([]);
    expect(suggestion.applied).toBe(true);
    suggestionsList.restore([suggestion.nodes[0]], [suggestion]);
    expect(suggestion.applied).toBe(true);
    suggestionsList.restore([suggestion.nodes[0]]);
    expect(suggestion.applied).toBe(false);
    expect(suggestionsList.defaultSuggestions()).not.toContain(suggestion);
    expect(suggestionsList.defaultSuggestions()).toContain(firstSuggestion);
  });

  it("highlights a suggestion on mouseover", () => {
    suggestion.highlight();
    expect(suggestion.highlightWrapper).toBeInstanceOf(HTMLElement);
    expect([...suggestion.highlightWrapper.querySelectorAll("del")].map((node) => node.textContent).join(" ")).toBe("some content");
    expect([...suggestion.highlightWrapper.querySelectorAll("ins")].map((node) => node.textContent).join(" ")).toBe("This is a replacement");
    expect(doc.doc.querySelector(".collaborative-texts-highlight-hidden").innerHTML).toContain("Some content");
  });

  it("only marks the changed words on mouseover", () => {
    suggestion.replace = ["some updated text"];
    suggestion.highlight();
    expect(suggestion.highlightWrapper.textContent).toBe("some content updated text");
    expect(suggestion.highlightWrapper.querySelector("del").textContent).toBe("content");
    expect(suggestion.highlightWrapper.querySelector("ins").textContent).toBe("updated text");
    suggestion.blur();
    suggestion.original = ["<p>First <b>paragraph</b></p>"];
    suggestion.replace = ["<p>First paragraph</p>"];
    suggestion.highlight();
    expect(suggestion.highlightWrapper.querySelector("del b")).toBeInstanceOf(HTMLElement);
    expect(suggestion.highlightWrapper.querySelector("ins b")).toBe(null);
  });

  it("keeps literal markup and line breaks on mouseover", () => {
    suggestion.original = [""];
    suggestion.replace = ["&lt;b&gt;literal&lt;/b&gt;"];
    suggestion.highlight();
    expect(suggestion.highlightWrapper.textContent).toBe("<b>literal</b>");
    suggestion.blur();
    suggestion.replace = ["<ul><li>First</li><li>Second</li></ul>"];
    suggestion.highlight();
    expect([...suggestion.highlightWrapper.querySelectorAll("p")].map((node) => node.textContent)).toEqual(["First", "Second"]);
    suggestion.blur();
    suggestion.replace = ["<p>First<br>Second<br><br>Third</p>"];
    suggestion.highlight();
    expect([...suggestion.highlightWrapper.querySelectorAll("p")].map((node) => node.textContent)).toEqual(["First", "Second", "", "Third"]);
  });

  it("blurs a suggestion on mouseout", () => {
    suggestion.highlight();
    suggestion.blur();
    expect(suggestion.highlightWrapper).toBe(null);
    expect(doc.doc.querySelector(".collaborative-texts-hidden")).toBe(null);
    expect(doc.doc.querySelector(".collaborative-texts-highlight")).toBe(null);
  });

  it("votes a suggestion", async () => {
    global.fetch.mockImplementationOnce(() => Promise.resolve({
      ok: true,
      json: () => Promise.resolve({ upVotesCount: 1, downVotesCount: 0, voteWeight: 1 })
    }));

    const button = suggestion.item.querySelector(".js-collaborative-texts-vote-up");
    button.click();
    await new Promise(process.nextTick);

    expect(button.querySelector(".js-collaborative-texts-vote-up-count").textContent).toBe("1");
    expect(button.classList.contains("is-vote-selected")).toBe(true);
    expect(button.getAttribute("aria-pressed")).toBe("true");
    expect(global.fetch).toHaveBeenCalledWith(suggestion.votesUrl, expect.objectContaining({
      method: "POST",
      body: JSON.stringify({ weight: 1, remove: false })
    }));
  });

  it("removes the vote when voting the same option again", async () => {
    suggestion.voteWeight = 1;
    global.fetch.mockImplementationOnce(() => Promise.resolve({
      ok: true,
      json: () => Promise.resolve({ upVotesCount: 0, downVotesCount: 0, voteWeight: 0 })
    }));

    const button = suggestion.item.querySelector(".js-collaborative-texts-vote-up");
    button.click();
    await new Promise(process.nextTick);

    expect(button.querySelector(".js-collaborative-texts-vote-up-count").textContent).toBe("0");
    expect(global.fetch).toHaveBeenCalledWith(suggestion.votesUrl, expect.objectContaining({
      method: "POST",
      body: JSON.stringify({ weight: 1, remove: true })
    }));
  });

  it("votes a suggestion that is not applicable", async () => {
    global.fetch.mockImplementationOnce(() => Promise.resolve({
      ok: true,
      json: () => Promise.resolve({ upVotesCount: 1, downVotesCount: 0, voteWeight: 1 })
    }));

    const notApplicable = new Suggestion(suggestionsList, { ...fetchResult[0], applicable: false, error: "Document changed" });
    const button = notApplicable.item.querySelector(".js-collaborative-texts-vote-up");
    button.click();
    await new Promise(process.nextTick);

    expect(button.querySelector(".js-collaborative-texts-vote-up-count").textContent).toBe("1");
    expect(global.fetch).toHaveBeenCalledWith(notApplicable.votesUrl, expect.objectContaining({
      method: "POST",
      body: JSON.stringify({ weight: 1, remove: false })
    }));
  });

  it("disables voting when there is no votes URL but keeps the counts", () => {
    const unvotable = new Suggestion(suggestionsList, { ...fetchResult[0], votesUrl: null, upVotesCount: 3, downVotesCount: 1 });

    expect(unvotable.voteUpButton.disabled).toBe(true);
    expect(unvotable.voteDownButton.disabled).toBe(true);
    expect(unvotable.voteUpCount.textContent).toBe("3");
    expect(unvotable.voteDownCount.textContent).toBe("1");
  });

  it("reveals applied changes when a sibling preview is blurred", () => {
    suggestion.apply();
    firstSuggestion.highlight();
    expect(suggestion.changesWrapper.classList.contains("collaborative-texts-highlight-hidden")).toBe(true);
    firstSuggestion.blur();
    expect(suggestion.changesWrapper.classList.contains("collaborative-texts-highlight-hidden")).toBe(false);
  });

  it("does not duplicate the highlight when triggered twice", () => {
    suggestion.highlight();
    suggestion.highlight();
    expect(doc.doc.querySelectorAll(".collaborative-texts-highlight").length).toBe(1);
    suggestion.blur();
    expect(doc.doc.querySelector(".collaborative-texts-highlight")).toBe(null);
    expect(doc.doc.querySelector(".collaborative-texts-highlight-hidden")).toBe(null);
  });

  it("toggles the highlight on touchstart", () => {
    suggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.highlightWrapper).toBeInstanceOf(HTMLElement);
    suggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.highlightWrapper).toBe(null);
    suggestion.apply();
    suggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.changesWrapper.classList.contains("collaborative-texts-highlight")).toBe(true);
    suggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.changesWrapper.classList.contains("collaborative-texts-highlight")).toBe(false);
  });

  it("closes the previous preview when touching another suggestion for the same text", () => {
    suggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.highlightWrapper).toBeInstanceOf(HTMLElement);
    firstSuggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.highlightWrapper).toBe(null);
    expect(firstSuggestion.highlightWrapper).toBeInstanceOf(HTMLElement);
    expect(doc.doc.querySelector(".collaborative-texts-highlight-hidden")).not.toBe(null);
    firstSuggestion.item.dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(doc.doc.querySelector(".collaborative-texts-highlight-hidden")).toBe(null);
  });

  it("does not toggle the highlight when touching the suggestion actions", () => {
    suggestion.item.querySelector(".button-apply").dispatchEvent(new Event("touchstart", { bubbles: true }));
    suggestion.item.querySelector(".button-restore").dispatchEvent(new Event("touchstart", { bubbles: true }));
    expect(suggestion.highlightWrapper).toBe(null);
  });
});

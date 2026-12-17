/* global jest */

import { openLinkedComment } from "src/decidim/collaborative_texts/linked_comments";

describe("openLinkedComment", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    window.history.pushState({}, "", "/?commentId=456");
    document.body.innerHTML = '<div id="panel-comments"></div>';
  });

  afterEach(() => {
    jest.useRealTimers();
    document.body.innerHTML = "";
    window.history.pushState({}, "", "/");
  });

  it("scrolls to the loaded comment", () => {
    const comment = document.createElement("div");
    comment.id = "comment_456";
    comment.scrollIntoView = jest.fn();
    document.body.appendChild(comment);

    openLinkedComment();
    jest.runAllTimers();

    expect(comment.scrollIntoView).toHaveBeenCalledWith({ behavior: "smooth", block: "center" });
  });

  it("waits for comments to load and falls back to the comments panel", () => {
    const panel = document.getElementById("panel-comments");
    panel.scrollIntoView = jest.fn();

    openLinkedComment();
    document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [123] } }));
    jest.runAllTimers();

    expect(panel.scrollIntoView).toHaveBeenCalledWith({ behavior: "smooth", block: "center" });
  });

  it("waits for pending comment cells before falling back to the comments panel", () => {
    const panel = document.getElementById("panel-comments");
    panel.scrollIntoView = jest.fn();
    const cell = document.createElement("div");
    cell.setAttribute("data-decidim-comments", "");
    cell.innerHTML = '<div class="loading-comments"></div>';
    document.body.appendChild(cell);

    openLinkedComment();
    document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [123] } }));
    jest.advanceTimersByTime(500);

    expect(panel.scrollIntoView).not.toHaveBeenCalled();

    cell.querySelector(".loading-comments").classList.add("hidden");
    const comment = document.createElement("div");
    comment.id = "comment_456";
    comment.scrollIntoView = jest.fn();
    document.body.appendChild(comment);
    document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [456] } }));
    jest.runAllTimers();

    expect(comment.scrollIntoView).toHaveBeenCalledWith({ behavior: "smooth", block: "center" });
    expect(panel.scrollIntoView).not.toHaveBeenCalled();
  });

  it("scrolls to a comment inserted by the comments load event", () => {
    const panel = document.getElementById("panel-comments");
    panel.scrollIntoView = jest.fn();
    const comment = document.createElement("div");
    comment.id = "comment_456";
    comment.scrollIntoView = jest.fn();

    openLinkedComment();
    document.body.appendChild(comment);
    document.dispatchEvent(new CustomEvent("comments:loaded", { detail: { commentsIds: [456] } }));
    jest.runAllTimers();

    expect(comment.scrollIntoView).toHaveBeenCalledWith({ behavior: "smooth", block: "center" });
    expect(panel.scrollIntoView).not.toHaveBeenCalled();
  });
});

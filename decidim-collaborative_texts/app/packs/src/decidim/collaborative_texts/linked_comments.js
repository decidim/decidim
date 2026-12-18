// Scroll to the comment linked from a shared URL once the detail page comments
// have loaded, falling back to the comments panel when the target is not there.
export const openLinkedComment = () => {
  const commentId = new URLSearchParams(window.location.search).get("commentId");
  const fallback = window.document.getElementById("panel-comments");
  if (!commentId || !fallback) {
    return;
  }

  let timeout = null;
  let done = false;
  const scroll = () => {
    if (done) {
      return;
    }
    clearTimeout(timeout);
    timeout = setTimeout(() => {
      const target = window.document.getElementById(`comment_${commentId}`);
      if (!target && window.document.querySelector("[data-decidim-comments] .loading-comments:not(.hidden)")) {
        scroll();
        return;
      }
      (target || fallback).scrollIntoView({ behavior: "smooth", block: "center" });
      done = true;
      window.document.removeEventListener("comments:loaded", scroll);
    }, 100);
  };

  window.document.addEventListener("comments:loaded", scroll);
  if (window.document.getElementById(`comment_${commentId}`)) {
    scroll();
  }
};

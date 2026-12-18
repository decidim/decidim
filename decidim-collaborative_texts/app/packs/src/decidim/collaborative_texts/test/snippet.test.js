import { renderSuggestionDiffs } from "src/decidim/collaborative_texts/snippet";

describe("renderSuggestionDiffs", () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div data-collaborative-texts-changeset='{"original":["<p>some content</p>"],"replace":["<p>some updated text</p>"]}'>
        <div class="collaborative-texts-snippet-change"><p>some updated text</p></div>
      </div>
    `;
  });

  it("renders the diff without requiring hover", () => {
    renderSuggestionDiffs();

    const wrapper = document.querySelector(".collaborative-texts-snippet-change");
    expect(wrapper.textContent).toBe("some content updated text");
    expect(wrapper.querySelector("del").textContent).toBe("content");
    expect(wrapper.querySelector("ins").textContent).toBe("updated text");
  });

  it("highlights a deletion", () => {
    document.body.innerHTML = `
      <div data-collaborative-texts-changeset='{"original":["<p>Removed</p>"],"replace":[]}'>
        <div class="collaborative-texts-snippet-change"></div>
      </div>
    `;
    renderSuggestionDiffs();

    const wrapper = document.querySelector(".collaborative-texts-snippet-change");
    expect(wrapper.querySelector("del").textContent).toBe("Removed");
    expect(wrapper.querySelector("ins")).toBe(null);
  });
});

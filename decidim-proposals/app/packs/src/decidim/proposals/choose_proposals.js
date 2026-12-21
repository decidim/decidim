import TomSelect from "tom-select/dist/cjs/tom-select.popular";

document.addEventListener("turbo:load", () => {
  const tagContainers = document.querySelectorAll("#proposals_list");
  tagContainers.forEach((container) => {
    const { tmName, tmItems, tmNoResults, tmUrl } = container.dataset
    const config = {
      plugins: ["remove_button", "dropdown_input"],
      allowEmptyOption: true,
      items: JSON.parse(tmItems),
      async load(query, callback) {
        const url = new URL(tmUrl, window.location.origin);
        url.searchParams.set("q", query);
        // Keep the initial options and selected items across searches.
        this.clearOptions((option, value) => option.$option || this.items.includes(value));
        let results = [];
        try {
          const response = await fetch(url, { headers: { Accept: "application/json" } });
          if (response.ok) {
            results = await response.json();
          }
        } catch {
          callback();
          return;
        }
        if (query !== this.lastValue) {
          callback();
          return;
        }
        callback(results);
      },
      render: {
        item: (data, escape) => `<div>${escape(data.text)}<input type="hidden" name="${tmName}[]" value="${data.value}" /></div>`,
        // eslint-disable-next-line camelcase
        ...(tmNoResults && { no_results: () => `<div class="no-results">${tmNoResults}</div>` })
      }
    };

    return new TomSelect(container, config)
  })
});

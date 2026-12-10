import "src/decidim/map/provider/default";
import MapMarkersController from "src/decidim/map/controller/markers";

describe("MapMarkersController", () => {
  const icon = '<svg class="fill-current"></svg>';
  const marker = {
    latitude: 41.385063,
    longitude: 2.173404,
    title: "Fix the <b>streets</b>",
    link: "/processes/test/f/1/proposals/1",
    items: JSON.stringify([
      { icon, text: "Jane Doe" },
      { icon: null, text: '<span class="label success">Accepted</span>' },
      { icon, text: "Parks &lt;b&gt;and&lt;/b&gt; gardens" }
    ])
  };

  const popupOf = (controller) => controller.markerClusters.getLayers()[0].getPopup().getContent();

  const startMap = (template, config = {}) => {
    document.body.innerHTML = `<div id="map"></div>${template}`;

    const controller = new MapMarkersController("map", { markers: [marker], ...config });
    // The marker clusters need the maximum zoom that the tile layer provides.
    controller.load().setMaxZoom(18);
    controller.start();

    return controller;
  };

  describe("with the default popup template", () => {
    const template = `
      <template id="marker-popup">
        <a class="card__list" data-popup-link>
          <h3 data-popup-title></h3>
          <div data-popup-items></div>
        </a>
      </template>
    `;

    it("sets the link and the title of the marker", () => {
      const popup = popupOf(startMap(template));

      expect(popup.querySelector("a").getAttribute("href")).toEqual(marker.link);
      expect(popup.querySelector("h3").textContent).toEqual(marker.title);
      expect(popup.querySelector("h3 b")).toBeNull();
    });

    it("renders the icon and the text of each item as HTML", () => {
      const items = popupOf(startMap(template)).querySelectorAll("[data-popup-items] > span");

      expect(items).toHaveLength(3);
      expect(items[0].innerHTML).toEqual(`${icon}Jane Doe`);
      expect(items[1].querySelector("span.label.success").textContent).toEqual("Accepted");
      expect(items[2].textContent).toEqual("Parks <b>and</b> gardens");
      expect(items[2].querySelector("b")).toBeNull();
    });

    it("leaves empty the values that the marker does not have", () => {
      const markers = [{ latitude: marker.latitude, longitude: marker.longitude, items: JSON.stringify([{ icon }, { text: "Jane Doe" }]) }];
      const popup = popupOf(startMap(template, { markers }));

      expect(popup.querySelector("a").getAttribute("href")).toEqual("");
      expect(popup.querySelector("h3").textContent).toEqual("");
      expect(Array.from(popup.querySelectorAll("[data-popup-items] > span")).map((item) => item.innerHTML)).toEqual([icon, "Jane Doe"]);
    });

    it("adds the marker that has no items", () => {
      const markers = [{ latitude: marker.latitude, longitude: marker.longitude, title: marker.title }];
      const popup = popupOf(startMap(template, { markers }));

      expect(popup.querySelector("h3").textContent).toEqual(marker.title);
      expect(popup.querySelector("[data-popup-items]").children).toHaveLength(0);
    });

    it("leaves the template untouched", () => {
      startMap(template);

      expect(document.querySelector("#marker-popup").content.querySelector("h3").textContent).toEqual("");
    });
  });

  describe("with a custom popup template", () => {
    const template = '<template id="custom-popup"><div><h3 data-popup-title></h3></div></template>';

    it("fills only the elements that the template has", () => {
      const popup = popupOf(startMap(template, { popupTemplateId: "custom-popup" }));

      expect(popup.querySelector("h3").textContent).toEqual(marker.title);
    });
  });

  describe("without a popup template", () => {
    it("adds the marker with an empty popup", () => {
      expect(popupOf(startMap("")).innerHTML).toEqual("");
    });
  });
});

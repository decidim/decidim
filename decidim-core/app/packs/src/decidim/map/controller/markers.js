import MapController from "src/decidim/map/controller"
import "leaflet.markercluster";

export default class MapMarkersController extends MapController {
  start() {
    this.markerClusters = null;

    if (Array.isArray(this.config.markers) && this.config.markers.length > 0) {
      this.addMarkers(this.config.markers);
    } else {
      this.map.fitWorld();
    }
  }

  addMarkers(markersData) {
    if (this.markerClusters === null) {
      this.markerClusters = new L.MarkerClusterGroup();
      this.map.addLayer(this.markerClusters);
    }

    const template = document.getElementById(this.config.popupTemplateId);

    const bounds = new L.LatLngBounds(
      markersData.map(
        (markerData) => [markerData.latitude, markerData.longitude]
      )
    );

    markersData.forEach((markerData) => {
      let marker = new L.Marker([markerData.latitude, markerData.longitude], {
        icon: this.createIcon(),
        keyboard: true,
        title: markerData.title
      });

      let node = document.createElement("div");

      if (template) {
        node.appendChild(this.createPopupContent(template, markerData));
      }
      marker.bindPopup(node, {
        // The popup width is equal to 80% of the map width
        maxWidth: this.map.getSize().x * 0.8,
        keepInView: true,
        closeButton: false
      }).openPopup();

      this.markerClusters.addLayer(marker);
    });

    // Make sure there is enough space in the map for the padding to be
    // applied. Otherwise the map will automatically zoom out (test it on
    // mobile). Make sure there is at least the same amount of width and
    // height available on both sides + the padding (i.e. 4x padding in
    // total).
    const size = this.map.getSize();
    if (size.y >= 400 && size.x >= 400) {
      this.map.fitBounds(bounds, { padding: [100, 100] });
    } else if (size.y >= 120 && size.x >= 120) {
      this.map.fitBounds(bounds, { padding: [30, 30] });
    } else {
      this.map.fitBounds(bounds);
    }
  }

  /**
   * Fills a copy of the popup template with the data of the marker.
   *
   * @param {HTMLTemplateElement} template The popup template.
   * @param {Object} markerData The link, the title and the items of the marker.
   * @returns {DocumentFragment} The content of the popup.
   */
  createPopupContent(template, markerData) {
    const content = template.content.cloneNode(true);
    const link = content.querySelector("[data-popup-link]");
    const title = content.querySelector("[data-popup-title]");
    const items = content.querySelector("[data-popup-items]");

    if (link) {
      link.href = markerData.link ?? "";
    }
    if (title) {
      title.textContent = markerData.title;
    }
    if (items) {
      JSON.parse(markerData.items ?? "[]").forEach((item) => items.append(this.createPopupItem(item)));
    }

    return content;
  }

  /**
   * Creates an item of the popup. Only the icon is HTML, the text is always escaped.
   *
   * @param {Object} item The data of the item.
   * @param {String} item.icon The HTML of the icon.
   * @param {String} item.text The text.
   * @param {Object} item.label The class and the style of the label that wraps the text, if any.
   * @returns {HTMLSpanElement} The element of the item.
   */
  createPopupItem({ icon, text, label }) {
    const element = document.createElement("span");
    element.innerHTML = icon ?? "";

    if (label) {
      const labelElement = document.createElement("span");
      labelElement.className = label.class ?? "";
      labelElement.style.cssText = label.style ?? "";
      labelElement.textContent = text;
      element.append(labelElement);
    } else {
      element.append(text ?? "");
    }

    return element;
  }

  clearMarkers() {
    if (this.markerClusters !== null) {
      this.map.removeLayer(this.markerClusters);
    }
    this.markerClusters = new L.MarkerClusterGroup();
    this.map.addLayer(this.markerClusters);
  }
}

import {
  imageCache,
  staticResourceCache,
  offlineFallback
} from "workbox-recipes";
import { registerRoute } from "workbox-routing";
import { NetworkFirst, NetworkOnly } from "workbox-strategies";
import { CacheableResponsePlugin } from "workbox-cacheable-response";
import { ExpirationPlugin } from "workbox-expiration";

// https://developers.google.com/web/tools/workbox/guides/troubleshoot-and-debug#debugging_workbox
self.__WB_DISABLE_DEV_LOGS = true;

/**
 * This is a workaround to bypass a webpack compilation error
 *
 * The InjectManifest function requires the __WB_MANIFEST somewhere in this file,
 * however, we cannot add precacheAndRoute as the issue suggests,
 * as the other workbox-recipes will not work properly
 *
 * See more: https://github.com/GoogleChrome/workbox/issues/2519#issuecomment-634164566
 */
// eslint-disable-next-line no-unused-vars
const dummy = self.__WB_MANIFEST;

self.addEventListener("push", (event) => {
  const { title, ...opts } = event.data.json();
  event.waitUntil(self.registration.showNotification(title, { ...opts }));
});

// Event handler for click on the notification event
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  // Get all the Window clients
  event.waitUntil(
    self.clients.matchAll({ type: "window" }).then((clientsArr) => {
      const windowToFocus = clientsArr.find(
        (windowClient) => windowClient.url === event.notification.data.url
      );
      if (windowToFocus) {
        // If a Window tab matching the targeted URL already exists, focus that
        windowToFocus.focus();
      } else {
        // Otherwise, open a new tab to the applicable URL and focus it
        self.clients.
          openWindow(event.notification.data.url).
          then((windowClient) => windowClient && windowClient.focus());
      }
    })
  );
});

// avoid caching admin or users paths
registerRoute(
  ({ url }) =>
    ["admin", "users"].some((pathSegment) => url.pathname.split("/").includes(pathSegment)),
  new NetworkOnly()
);

// Pages displaying flash messages are not stored, as the messages only make
// sense for the request that generated them (see FlashHelperExtensions)
const skipFlashPagesPlugin = {
  cacheWillUpdate: async ({ response }) => {
    if (response.headers.get("X-Decidim-Flash")) {
      return null;
    }
    return response;
  }
};

// Pages are always requested to the server, the cached copy is only used
// when the network fails (for example, when the user is offline)
registerRoute(
  ({ request }) => request.mode === "navigate",
  new NetworkFirst({
    cacheName: "pages",
    plugins: [
      new CacheableResponsePlugin({
        statuses: [0, 200]
      }),
      new ExpirationPlugin({
        maxAgeSeconds: 60 * 60
      }),
      skipFlashPagesPlugin
    ]
  })
);

// common recipes
staticResourceCache();

imageCache();

offlineFallback({ pageFallback: "/offline" });

// The Cadex Web's service worker (plan 41 F, ADR 0044): it shows the notices the Mac sends (already
// decrypted by the phone) and, on a tap, brings the page up on that agent's terminal. It also keeps
// the page's own files (plan 43 D, ADR 0049), so the icon opens at once even with the Mac away; the
// page drops them when the Mac's hello says its files changed (saved.js). Nothing else is kept:
// the socket, the shared files and the local servers always go to the Mac.
"use strict";

const PAGE_FILES = ["/", "/tokens.css", "/app.css", "/account.css", "/home.css", "/icons.js", "/app.js", "/home.js",
  "/cards.js", "/new.js", "/swipe.js", "/saved.js", "/term.js", "/touch.js", "/past.js", "/read.js", "/compose.js", "/read.css",
  "/flow.css", "/glass.css", "/theme.js", "/markdown.js", "/flow.js", "/subagents.js", "/keys.js", "/menu.js", "/account.js", "/viewer.js", "/push.js",
  "/manifest.webmanifest", "/icon-180.png", "/icon-192.png"];

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

// The kept copy first; without one, from the Mac, kept for next time.
self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== location.origin || !PAGE_FILES.includes(url.pathname)) return;
  const key = url.pathname;
  event.respondWith(caches.open("cadex-page").then((cache) => cache.match(key).then((kept) => kept || fetch(event.request).then((fresh) => {
    if (fresh.ok) cache.put(key, fresh.clone());
    return fresh;
  }))));
});

self.addEventListener("push", (event) => {
  let notice = {};
  try { notice = event.data ? event.data.json() : {}; } catch (_) { notice = { title: "Cadex", body: event.data.text() }; }
  // The number on the icon: how many wait on the owner (plan 43 G; Safari 16.4, installed).
  const badge = typeof notice.waiting === "number" && self.navigator.setAppBadge
    ? (notice.waiting > 0 ? self.navigator.setAppBadge(notice.waiting) : self.navigator.clearAppBadge()).catch(() => {}) : Promise.resolve();
  event.waitUntil(Promise.all([badge, self.registration.showNotification(notice.title || "Cadex", {
    body: notice.body || "",
    icon: "/icon-192.png",
    tag: notice.terminal || undefined,
    data: { terminal: notice.terminal || null, kept: notice.kept || null },
  })]));
});

// A tap goes to the terminal, always (the owner, 2026-12-24; a request opened its card on Início
// before). iOS freezes a page in the background and may load it again as it comes back: a message
// alone was lost then, and the page came up where it was. So the tap is also written down, and the
// page reads it when it comes into view (push.js); `at` tells the two apart from another tap.
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  const notice = { terminal: data.terminal || null, kept: data.kept || null, at: Date.now() };
  const written = notice.terminal
    ? caches.open("cadex-notice").then((cache) => cache.put("/notice", new Response(JSON.stringify(notice)))).catch(() => {}) : Promise.resolve();
  const url = "/" + (notice.terminal ? "?t=" + encodeURIComponent(notice.terminal) + (notice.kept ? "&k=" + encodeURIComponent(notice.kept) : "") + "&at=" + notice.at : "");
  const shown = self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((open) => {
    const client = open.find((one) => one.visibilityState === "visible") || open[0];
    if (!client) return self.clients.openWindow(url);
    const tell = () => { if (notice.terminal) client.postMessage({ type: "open-terminal", notice }); };
    tell();
    // Again once it is in front: a frozen page may not have heard the first.
    return client.focus().then(tell, () => self.clients.openWindow(url));
  });
  event.waitUntil(Promise.all([written, shown]));
});

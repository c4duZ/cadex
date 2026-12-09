// The Cadex Web's service worker (plan 41 F, ADR 0044): it only shows the
// notices the Mac sends (already decrypted by the phone) and, on a tap,
// brings the page up on that agent's terminal. Nothing is cached: the page
// always comes from the Mac.
"use strict";

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

self.addEventListener("push", (event) => {
  let notice = {};
  try { notice = event.data ? event.data.json() : {}; } catch (_) { notice = { title: "Cadex", body: event.data.text() }; }
  event.waitUntil(self.registration.showNotification(notice.title || "Cadex", {
    body: notice.body || "",
    icon: "/icon-192.png",
    tag: notice.terminal || undefined,
    data: { terminal: notice.terminal || null },
  }));
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const terminal = event.notification.data && event.notification.data.terminal;
  const url = "/" + (terminal ? "?t=" + encodeURIComponent(terminal) : "");
  event.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((open) => {
    for (const client of open) {
      client.postMessage({ type: "open-terminal", terminal });
      return client.focus();
    }
    return self.clients.openWindow(url);
  }));
});

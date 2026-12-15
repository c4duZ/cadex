// Opening at once (plan 43 D, docs/adr/0049-cadex-web-inbox.md): on HTTPS the service worker keeps
// the page's own files, so the icon opens without waiting for the Mac, and the page keeps the last
// home's names and states, drawn dimmed until the Mac answers. Never a conversation, a command, an
// agent's words or a terminal's screen: only what the sidebar of the Mac shows.
"use strict";

const SAVED_HOME = "cadex.home";
const SAVED_PAGE = "cadex.page";

// The last home, cut to names and states.
function saveHome(home) {
  const projects = home.projects.map((project) => ({
    id: project.id, name: project.name, tint: project.tint, emoji: project.emoji,
    terminals: project.terminals.map((t) => ({ id: t.id, name: t.name, state: t.state, since: t.since, unseen: t.unseen })),
  }));
  try { localStorage.setItem(SAVED_HOME, JSON.stringify({ projects, mac: state.mac })); } catch (_) { /* private mode */ }
}

function restoreHome() {
  let saved = null;
  try { saved = JSON.parse(localStorage.getItem(SAVED_HOME) || "null"); } catch (_) { saved = null; }
  if (!saved || !Array.isArray(saved.projects)) return;
  state.mac = saved.mac || "";
  $("mac").textContent = state.mac;
  drawHome({ projects: saved.projects, waiting: [], accounts: [] });
  setOffline(true);
}

// The page files the Mac serves now, by the hello's hash: other than the ones kept, the kept ones
// go and the page loads again from the Mac. True when it reloads.
function checkPageFiles(stamp) {
  let kept = null;
  try { kept = localStorage.getItem(SAVED_PAGE); } catch (_) { kept = null; }
  try { localStorage.setItem(SAVED_PAGE, stamp); } catch (_) { /* private mode */ }
  if (!kept || kept === stamp || !("caches" in window)) return false;
  caches.delete("cadex-page").finally(() => location.reload());
  return true;
}

function registerWorker() {
  if (location.protocol !== "https:" || !("serviceWorker" in navigator)) return;
  navigator.serviceWorker.register("/sw.js").catch(() => {});
}

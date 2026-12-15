// The Cadex Web's page (docs/spec/web.md, plan 41). One WebSocket to the
// Mac at the address the page came from; it reconnects by itself when the
// phone comes back from the background or changes network, and pings every
// 20 s so the Mac knows a phone that left (it lets go after a minute).
"use strict";

const PAGE_VERSION = 1;
const PING_EVERY = 20000;
const RETRY_MAX = 10000;

const state = { socket: null, retry: 500, pingTimer: null, retryTimer: null, mac: "", lastPong: 0, offlineTimer: null, lostToast: 0 };
// What the owner does that must reach the Mac: without the socket, said instead of dropped.
const OWNER_ACTIONS = new Set(["key", "text", "ctrl", "scroll", "run", "account", "open"]);

function $(id) { return document.getElementById(id); }

// One of the page's screens: "status", "home", "term" or "viewer". Going deeper (home to a terminal,
// a terminal to a file) the new screen comes in from the right, back the other way (View
// Transitions, Safari 18); with "reduce motion", or the browser without them, it just changes.
// Resolves once the new screen is in place: with a transition that is a moment later, and a screen
// still hidden measures nothing (the terminal opened without telling the Mac its size, 2026-12-15).
const DEPTH = { status: 0, home: 0, term: 1, viewer: 2 };

function show(view) {
  const before = state.view;
  const swap = () => {
    for (const name of ["status", "home", "term", "viewer"]) $(name).hidden = name !== view;
    state.view = view;
    document.body.classList.toggle("in-term", view === "term");
  };
  if (state.view === view) return Promise.resolve();
  const moving = before && before !== view && DEPTH[before] !== DEPTH[view] && !state.instant;
  if (!moving || !document.startViewTransition || matchMedia("(prefers-reduced-motion: reduce)").matches
      || document.visibilityState === "hidden") { swap(); return Promise.resolve(); }
  document.documentElement.dataset.go = DEPTH[view] > DEPTH[before] ? "in" : "out";
  return document.startViewTransition(swap).updateCallbackDone.catch(() => {});
}

function showStatus(title, detail) {
  // A terminal open stays on screen while the socket comes back; only the dot says so.
  if ((state.view === "term" || state.view === "viewer") && term.id) return;
  show("status");
  $("status-title").textContent = title;
  $("status-detail").textContent = detail || "";
}

function setLink(value) { $("link").dataset.state = value; }

function connect() {
  clearTimeout(state.retryTimer);
  if (state.socket && state.socket.readyState <= 1) return;
  setLink("connecting");
  const scheme = location.protocol === "https:" ? "wss:" : "ws:";
  const socket = new WebSocket(scheme + "//" + location.host + "/ws");
  state.socket = socket;
  socket.onopen = () => {
    state.retry = 500;
    setLink("open");
    setOffline(false);
    clearInterval(state.pingTimer);
    state.pingTimer = setInterval(() => send({ type: "ping" }), PING_EVERY);
  };
  socket.onmessage = (event) => {
    let message;
    try { message = JSON.parse(event.data); } catch (_) { return; }
    received(message);
  };
  socket.onclose = () => {
    clearInterval(state.pingTimer);
    if (state.socket !== socket) return;
    setLink("closed");
    // Once the home was drawn it stays, dimmed, with a line saying so: the whole screen went blank for
    // "Sem conexão com o Mac" at every drop, and in a terminal nothing said it (2026-12-15).
    if (state.home || term.id) setOffline(true);
    else showStatus("Sem conexão com o Mac", "O Cadex fechado, o Mac dormindo ou o Tailscale desligado. Tentando de novo…");
    state.retryTimer = setTimeout(connect, state.retry);
    state.retry = Math.min(state.retry * 2, RETRY_MAX);
  };
}

function send(message) {
  if (state.socket && state.socket.readyState === 1) { state.socket.send(JSON.stringify(message)); return true; }
  // A key typed into a dead socket vanished without a word (2026-12-15). Not queued: keys arriving
  // late, in another state of the program, could do what the owner no longer meant.
  if (OWNER_ACTIONS.has(message.type) && Date.now() - state.lostToast > 3000) {
    state.lostToast = Date.now();
    toast("Sem conexão com o Mac: isso não foi enviado");
  }
  return false;
}

// A drop under a second (a network change) shows nothing; past that, the screen dims and a line says
// it is reconnecting; past eight seconds, why it may be.
function setOffline(on) {
  const line = $("offline");
  if (!on) {
    clearTimeout(state.offlineTimer);
    state.offline = false;
    line.hidden = true;
    $("conn-state").textContent = "";
    document.body.classList.remove("offline");
    return;
  }
  // Each failed retry says it again: the clock runs from the first.
  if (state.offline) return;
  state.offline = true;
  state.offlineTimer = setTimeout(() => {
    $("offline-words").textContent = "Reconectando ao Mac…";
    $("conn-state").textContent = "· reconectando…";
    line.hidden = false;
    document.body.classList.add("offline");
    state.offlineTimer = setTimeout(() => {
      $("offline-words").textContent = "Sem conexão: o Cadex fechado, o Mac dormindo ou o Tailscale desligado";
      $("conn-state").textContent = "· sem conexão";
    }, 7000);
  }, 1000);
}

function received(message) {
  switch (message.type) {
    case "hello":
      // A new Cadex on the Mac speaks a newer page: take it.
      if (message.version !== PAGE_VERSION) { location.reload(); return; }
      // The same Cadex with other page files (a new build): take them too, the kept ones dropped
      // first (the service worker would serve the old ones again).
      if (checkPageFiles(message.page)) return;
      state.page = message.page;
      account.pending = null;
      state.mac = message.mac || "";
      state.pushKey = message.push || "";
      pushOnHello();
      $("mac").textContent = state.mac;
      document.title = "Cadex · " + state.mac;
      if (term.id) { if (state.view !== "viewer") show("term"); resumePane(); }
      else if (!state.home) showStatus("Conectado ao " + state.mac, "");
      flushOutbox();
      break;
    case "screen":
      drawScreen(message);
      break;
    case "history":
      drawHistory(message);
      break;
    case "opened":
      opened(message);
      break;
    case "gone":
      if (message.terminal === term.id) { closeTerminal(); toast("O terminal fechou no Mac"); }
      break;
    case "home":
      drawHome(message);
      saveHome(message);
      break;
    case "push-ok":
      break;
    case "ran":
      ran(message);
      break;
    case "switched":
      switched(message);
      break;
    case "answered":
      answered(message);
      break;
    case "transcript":
      drawTranscript(message);
      break;
    case "prompted":
      prompted(message);
      break;
    case "started":
      started(message);
      break;
    case "pong":
      state.lastPong = Date.now();
      break;
  }
}

// iOS freezes a page in the background and its socket dies quietly: coming
// back, check at once instead of waiting for the next ping.
// A socket iOS killed can still say OPEN: ping, and with no pong in 3 s
// drop it and open another.
function checkAlive() {
  const socket = state.socket;
  if (!socket || socket.readyState > 1) return connect();
  if (socket.readyState === 0) return;
  const asked = Date.now();
  send({ type: "ping" });
  setTimeout(() => {
    if (state.socket === socket && state.lastPong < asked) {
      state.socket = null;
      socket.close();
      connect();
    }
  }, 3000);
}

// The Mac's terminal has the phone's size only while the phone looks: leaving the page (another
// app, the phone locked) gives it back at once. Unsaid, the Mac kept the narrow terminal until the
// silent socket was let go, a minute later (2026-12-15).
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "hidden") {
    if (term.id) send({ type: reader.pane === "read" ? "unread" : "leave" });
    return;
  }
  checkAlive();
  resumePane();
});
window.addEventListener("online", checkAlive);

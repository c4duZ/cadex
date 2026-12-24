// The Cadex Web's page (docs/spec/web.md, plan 41). One WebSocket to the
// Mac at the address the page came from; it reconnects by itself when the
// phone comes back from the background or changes network, and pings every
// 20 s so the Mac knows a phone that left (it lets go after a minute).
"use strict";

const PAGE_VERSION = 1;
const PING_EVERY = 20000;
const RETRY_MAX = 10000;

const state = { socket: null, retry: 500, pingTimer: null, retryTimer: null, mac: "", lastPong: 0, lostToast: 0,
  link: "busy", failedAt: 0, linkTimer: null, live: false };
// What the owner does that must reach the Mac: without the socket, said instead of dropped.
const OWNER_ACTIONS = new Set(["key", "text", "ctrl", "scroll", "run", "account", "open"]);

function $(id) { return document.getElementById(id); }

// One of the page's screens: "home", "term" or "viewer". Going deeper (home to a terminal,
// a terminal to a file) the new screen comes in from the right, back the other way (View
// Transitions, Safari 18); with "reduce motion", or the browser without them, it just changes.
// Resolves once the new screen is in place: with a transition that is a moment later, and a screen
// still hidden measures nothing (the terminal opened without telling the Mac its size, 2026-12-15).
const DEPTH = { home: 0, term: 1, viewer: 2 };

function show(view) {
  const before = state.view;
  const swap = () => {
    for (const name of ["home", "term", "viewer"]) $(name).hidden = name !== view;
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

// How the link to the Mac is, for Início's title line and the line over a terminal (plan 44 C, the
// approved design): "atualizando" while it connects, the Mac's name once it said hello, and "Sem o Mac
// há N s" only after a real failure (a socket that closed or never opened) past a second. Opening the
// page flashed "Reconectando ao Mac…" before any failure (the owner, 2026-12-24).
function setLink(value) {
  state.link = value;
  if (value === "open") state.failedAt = 0;
  if (value === "off" && !state.failedAt) state.failedAt = Date.now();
  clearInterval(state.linkTimer);
  if (state.failedAt) state.linkTimer = setInterval(drawLink, 1000);
  drawLink();
}

function linkWords() {
  if (state.link === "open") return { kind: "on", text: state.mac || "Mac" };
  const lost = state.failedAt ? (Date.now() - state.failedAt) / 1000 : 0;
  if (lost < 1) return { kind: "busy", text: "atualizando" };
  return { kind: "off", text: "Sem o Mac há " + (lost < 60 ? Math.floor(lost) + " s" : Math.floor(lost / 60) + " min") };
}

// Início says it beside the title; a terminal, in the small amber line under its header, the screen
// not dimmed (the approved design). What needs the Mac waits meanwhile (the buttons go faint).
function drawLink() {
  const words = linkWords();
  const off = words.kind === "off";
  document.body.classList.toggle("offline", off);
  $("offline").hidden = !off;
  if (off) $("offline-words").textContent = words.text;
  drawConn();
}

function connect() {
  clearTimeout(state.retryTimer);
  if (state.socket && state.socket.readyState <= 1) return;
  if (state.link !== "open") drawLink();
  const scheme = location.protocol === "https:" ? "wss:" : "ws:";
  const socket = new WebSocket(scheme + "//" + location.host + "/ws");
  state.socket = socket;
  socket.onopen = () => {
    state.retry = 500;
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
    // The last screen stays as it was; only the words at the top say the Mac is away.
    setLink("off");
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
      setLink("open");
      document.title = "Cadex · " + state.mac;
      if (term.id) { if (state.view !== "viewer") show("term"); resumePane(); }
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
      drawHome(message, false, true);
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
    case "subagents":
      drawSubagents(message);
      break;
    case "theme":
      applyTheme(message, true);
      break;
    case "dropped":
      toast(message.error || "Não foi enviado");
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

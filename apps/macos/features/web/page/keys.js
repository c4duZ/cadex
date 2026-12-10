// Typing on the phone (docs/spec/web.md, Um terminal): what the iPhone's
// keyboard types goes straight into the terminal, as on the Mac, with no
// field of its own on screen (the owner, 2026-12-09: "a gente não consegue
// desenhar o clique igual a gente faz por aqui?"). A hidden field holds the
// word being typed so the corrector and dictation work: when the iPhone
// changes it, the terminal gets backspaces and the new text.
//
// The row of keys is one and never changes (the owner, 2026-12-10, after
// testing on his iPhone: a row that changed with the keyboard or the agent's
// state made him miss keys): Esc | ◀ ▲ ▼ ▶ | ⋯ ⏎. ⏎ is the only way to send;
// the iPhone's own return inserts a new line (^J, a newline in Claude Code's
// prompt, checked on the test instance on 2026-12-10). The rest is in ⋯ (menu.js).
"use strict";

const keys = { typed: "", ctrl: false, open: false, repeat: null };

function sendText(text) {
  if (!text || !term.id) return;
  if (keys.ctrl) {
    const letter = text[0];
    if (/[a-z]/i.test(letter)) { setCtrl(false); sendControl(letter); }
    return sendText(text.slice(1));
  }
  send({ type: "text", terminal: term.id, text });
}

function sendKey(key, shift) { if (term.id) send({ type: "key", terminal: term.id, key, shift: !!shift }); }

function sendControl(letter) { if (term.id) send({ type: "ctrl", terminal: term.id, letter }); }

// The field changed: as many backspaces as the iPhone took away from the end, then what it added.
function typed() {
  const field = $("typing");
  const now = field.value;
  let same = 0;
  while (same < keys.typed.length && same < now.length && keys.typed[same] === now[same]) same++;
  for (let i = same; i < keys.typed.length; i++) sendKey("backspace");
  sendText(now.slice(same));
  keys.typed = now;
  // A long line is not kept: the corrector only needs the last words.
  if (now.length > 200) clearField();
}

function clearField() { $("typing").value = ""; keys.typed = ""; }

function keyDown(event) {
  const field = $("typing");
  if (event.key === "Enter") {
    // The iPhone's return is a new line, not "send" (the owner, 2026-12-10): ^J is LF, a newline
    // in Claude Code's prompt and Enter in a plain shell. A Bluetooth keyboard's Enter, too.
    event.preventDefault();
    typed();
    sendControl("j");
    clearField();
  } else if (event.key === "Backspace" && field.value === "") {
    // An empty field sends no input event for Delete: the terminal still has text before it.
    event.preventDefault();
    sendKey("backspace");
  } else if (event.key === "Tab") {
    event.preventDefault();
    sendKey("tab", event.shiftKey);
  } else if (event.key.startsWith("Arrow")) {
    event.preventDefault();
    sendKey(event.key.slice(5).toLowerCase());
  } else if (event.key === "Escape") {
    event.preventDefault();
    if (menuOpen()) closeMenu(); else sendKey("escape");
  } else if (event.ctrlKey && event.key.length === 1) {
    event.preventDefault();
    sendControl(event.key);
  }
}

// ⏎: the only way to send (the owner, 2026-12-10). What the corrector still holds goes first.
function submit() {
  typed();
  sendKey("enter");
  clearField();
}

function showKeyboard() {
  clearField();
  $("typing").focus();
}

function hideKeyboard() { $("typing").blur(); }

// Ctrl armed for the next letter typed, from the ⋯ menu; the pill says so and a tap cancels it.
function setCtrl(on) {
  keys.ctrl = on;
  $("ctrl-pill").hidden = !on;
}

// An arrow held repeats, as on a hardware keyboard: after 400 ms, every 80 ms (the owner,
// 2026-12-10: he walks the prompt with ← → a lot).
function startRepeat(act) {
  stopRepeat();
  act();
  keys.repeat = setTimeout(() => { keys.repeat = setInterval(act, 80); }, 400);
}

function stopRepeat() {
  clearTimeout(keys.repeat);
  clearInterval(keys.repeat);
  keys.repeat = null;
}

// Drawn, not characters: the system font's arrows and return differ in size and weight.
const SVG = (path) => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' + path + "</svg>";
const ICONS = {
  left: SVG('<path d="M15 5l-7 7 7 7"/>'),
  up: SVG('<path d="M5 15l7-7 7 7"/>'),
  down: SVG('<path d="M5 9l7 7 7-7"/>'),
  right: SVG('<path d="M9 5l7 7-7 7"/>'),
  more: SVG('<circle cx="5" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="19" cy="12" r="1.3" fill="currentColor"/>'),
  enter: SVG('<path d="M19 5v7a3 3 0 0 1-3 3H6"/><path d="M10 11l-4 4 4 4"/>'),
};

// [id, label (text or icon), name for VoiceOver, class, what it does, repeats when held].
const ROW = [
  ["esc", "esc", "Esc", "", () => sendKey("escape")],
  ["left", ICONS.left, "Seta para a esquerda", "arrow group", () => sendKey("left"), true],
  ["up", ICONS.up, "Seta para cima", "arrow", () => sendKey("up"), true],
  ["down", ICONS.down, "Seta para baixo", "arrow", () => sendKey("down"), true],
  ["right", ICONS.right, "Seta para a direita", "arrow", () => sendKey("right"), true],
  ["more", ICONS.more, "Mais teclas", "group", () => toggleMenu()],
  ["enter", ICONS.enter, "Enviar", "go", submit],
];

// Built once: no key ever changes size, place or set. Each acts on pointerdown and never takes
// the focus, so the iPhone's keyboard stays open.
function buildRow() {
  const row = $("key-row");
  for (const [id, label, name, kind, act, repeats] of ROW) {
    const button = el("button", "key" + (kind ? " " + kind : ""));
    button.type = "button";
    button.dataset.key = id;
    button.setAttribute("aria-label", name);
    if (label.startsWith("<svg")) button.innerHTML = label; else button.textContent = label;
    button.addEventListener("pointerdown", (event) => {
      event.preventDefault();
      if (repeats) startRepeat(act); else act();
    });
    if (repeats) for (const end of ["pointerup", "pointercancel", "pointerleave"]) button.addEventListener(end, stopRepeat);
    row.append(button);
  }
  const pill = $("ctrl-pill");
  pill.addEventListener("pointerdown", (event) => { event.preventDefault(); setCtrl(false); });
}

// The terminal and its row sit in what the keyboard leaves: glued above it when open, at the
// bottom (safe area) when closed. iOS 26 leaves visualViewport.offsetTop above 0 after the
// keyboard closes (the owner's brief, 2026-12-10), so closed uses the window's height.
function placeTerminal() {
  const box = $("term");
  const viewport = window.visualViewport;
  if (keys.open && viewport) {
    box.style.height = viewport.height + "px";
    box.style.top = viewport.offsetTop + "px";
  } else {
    box.style.height = window.innerHeight + "px";
    box.style.top = "0";
  }
  if (term.id) sendView(false);
}

function setKeyboard(open) {
  keys.open = open;
  document.body.classList.toggle("keyboard", open);
  if (!open) { setCtrl(false); stopRepeat(); window.scrollTo(0, 0); }
  placeTerminal();
  // iOS moves the viewport after the event: once more when it settles.
  setTimeout(placeTerminal, 300);
}

function setupKeys() {
  const field = $("typing");
  field.setAttribute("enterkeyhint", "enter");
  field.addEventListener("input", typed);
  field.addEventListener("keydown", keyDown);
  field.addEventListener("focus", () => setKeyboard(true));
  field.addEventListener("focusout", () => setKeyboard(false));
  buildRow();
  setupMenu();
  const viewport = window.visualViewport || window;
  viewport.addEventListener("resize", placeTerminal);
  viewport.addEventListener("scroll", placeTerminal);
  document.addEventListener("visibilitychange", stopRepeat);
  placeTerminal();
}

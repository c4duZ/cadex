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

// A tap outside any field (the header, Leitura's text) closes the keyboard, the terminal's or the
// message field's; a button there still does its own thing. iOS keeps a field focused when the
// tap lands on something that cannot take the focus (the owner, 2026-12-15).
function closeKeyboardOnTap(area) {
  area.addEventListener("click", (event) => {
    if (event.target.closest("button, a, input, textarea, select, summary, [data-tap]")) return;
    if (getSelection().toString()) return;
    hideKeyboard();
    $("msg").blur();
    $("bait").blur();
  });
}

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

// [id, label: text, or a Phosphor icon as "icon:name", name for VoiceOver, class, what it does,
// repeats when held]. The icons are Phosphor's, as everywhere in Cadex (they were drawn here).
const ROW = [
  ["esc", "esc", "Esc", "", () => sendKey("escape")],
  ["left", "icon:arrow-left", "Seta para a esquerda", "arrow group", () => sendKey("left"), true],
  ["up", "icon:arrow-up", "Seta para cima", "arrow", () => sendKey("up"), true],
  ["down", "icon:arrow-down", "Seta para baixo", "arrow", () => sendKey("down"), true],
  ["right", "icon:arrow-right", "Seta para a direita", "arrow", () => sendKey("right"), true],
  ["more", "icon:dots-three", "Mais teclas", "group", () => toggleMenu()],
  ["enter", "icon:arrow-elbow-down-left", "Enviar", "go", submit],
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
    if (label.startsWith("icon:")) button.append(icon(label.slice(5))); else button.textContent = label;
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
// Measured once a frame, on every keyboard event: placing it at the focus, again during the keyboard's
// animation and again 300 ms later made the field jump (the owner, iPhone, 2026-12-15: "dá uma
// piscada"). iOS 26 also moves the visual viewport late and leaves stale offsets (WebKit 297779), so
// every event measures afresh rather than once.
let placeFrame = 0;
function schedulePlace() {
  if (placeFrame) return;
  placeFrame = requestAnimationFrame(() => { placeFrame = 0; placeTerminal(); });
}

// With the keyboard open the visible area is smaller than the page, and iOS lets a drag pan it: a
// drag on the header or the field (nothing there scrolls) moved the whole screen, the field left
// floating mid-screen (the owner's screenshots, 2026-12-15). In a terminal only what scrolls moves.
function holdThePage(event) {
  if (!document.body.classList.contains("in-term")) return;
  if (event.target.closest("#read, #screen, textarea, .out, .tbl, .sub-sheet, .key-menu, .viewer, .sheet, .new-sheet")) return;
  event.preventDefault();
}

function placeTerminal() {
  const box = $("term");
  const viewport = window.visualViewport;
  // The Leitura's field brings the keyboard up too: the field goes above it (compose.js).
  const typing = keys.open || document.activeElement === $("msg") || document.activeElement === $("bait");
  if (typing && viewport) {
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
  schedulePlace();
}

function setupKeys() {
  for (const head of document.querySelectorAll(".term-head")) closeKeyboardOnTap(head);
  closeKeyboardOnTap($("read"));
  const field = $("typing");
  field.setAttribute("enterkeyhint", "enter");
  field.addEventListener("input", typed);
  field.addEventListener("keydown", keyDown);
  field.addEventListener("focus", () => setKeyboard(true));
  field.addEventListener("focusout", () => setKeyboard(false));
  buildRow();
  setupMenu();
  const viewport = window.visualViewport || window;
  viewport.addEventListener("resize", schedulePlace);
  viewport.addEventListener("scroll", schedulePlace);
  document.addEventListener("focusin", schedulePlace);
  document.addEventListener("focusout", schedulePlace);
  document.addEventListener("touchmove", holdThePage, { passive: false });
  document.addEventListener("visibilitychange", stopRepeat);
  placeTerminal();
}

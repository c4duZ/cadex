// Typing on the phone (docs/spec/web.md, Um terminal): what the iPhone's
// keyboard types goes straight into the terminal, as on the Mac, with no
// field of its own on screen (the owner, 2026-12-09: "a gente não consegue
// desenhar o clique igual a gente faz por aqui?"). A hidden field holds the
// word being typed so the corrector and dictation work: when the iPhone
// changes it, the terminal gets backspaces and the new text. The row of keys
// is what the iPhone lacks; while the agent waits, it turns to big 1 2 3 ↑ ↓
// Enter, to answer Claude's own menus.
"use strict";

const keys = { typed: "", ctrl: false, open: false };

function sendText(text) {
  if (!text || !term.id) return;
  if (keys.ctrl) {
    keys.ctrl = false;
    drawBar();
    const letter = text[0];
    if (/[a-z]/i.test(letter)) send({ type: "ctrl", terminal: term.id, letter });
    return sendText(text.slice(1));
  }
  send({ type: "text", terminal: term.id, text });
}

function sendKey(key, shift) { if (term.id) send({ type: "key", terminal: term.id, key, shift: !!shift }); }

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
  if (now.length > 200) { field.value = ""; keys.typed = ""; }
}

function keyDown(event) {
  const field = $("typing");
  if (event.key === "Enter") {
    event.preventDefault();
    typed();
    sendKey("enter");
    field.value = "";
    keys.typed = "";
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
    sendKey("escape");
  } else if (event.ctrlKey && event.key.length === 1) {
    event.preventDefault();
    send({ type: "ctrl", terminal: term.id, letter: event.key });
  }
}

function showKeyboard() {
  const field = $("typing");
  field.value = "";
  keys.typed = "";
  field.focus();
}

function hideKeyboard() { $("typing").blur(); }

// Drawn, not a character: the system font has no keyboard glyph.
const KEYBOARD_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="2" y="6" width="20" height="12" rx="2"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"/></svg>';
const HIDE_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>';

// Each key: [label, what it does, class]. The buttons keep the keyboard open: they act on
// pointerdown and never take the focus.
const BAR = {
  waiting: [["1", () => sendText("1"), "big"], ["2", () => sendText("2"), "big"], ["3", () => sendText("3"), "big"],
            ["↑", () => sendKey("up"), "big"], ["↓", () => sendKey("down"), "big"], ["Enter", () => sendKey("enter"), "big go"]],
  closed: [["Esc", () => sendKey("escape")], ["⇧Tab", () => sendKey("tab", true)], ["↑", () => sendKey("up")],
           ["↓", () => sendKey("down")], ["^C", () => send({ type: "ctrl", terminal: term.id, letter: "c" }), "stop"],
           [KEYBOARD_ICON, showKeyboard, "icon"]],
  open: [["Esc", () => sendKey("escape")], ["Tab", () => sendKey("tab")], ["Ctrl", () => { keys.ctrl = !keys.ctrl; drawBar(); }, "toggle"],
         ["↑", () => sendKey("up")], ["↓", () => sendKey("down")], ["←", () => sendKey("left")], ["→", () => sendKey("right")],
         ["^C", () => send({ type: "ctrl", terminal: term.id, letter: "c" }), "stop"], [HIDE_ICON, hideKeyboard, "icon"]],
};

function drawBar() {
  const bar = $("keys");
  bar.replaceChildren();
  const rows = keys.open ? [BAR.open] : term.waiting ? [BAR.waiting, BAR.closed] : [BAR.closed];
  for (const row of rows) {
    const line = el("div", "key-row");
    for (const [label, act, kind] of row) {
      const button = el("button", "key" + (kind ? " " + kind : ""));
      if (kind === "icon") button.innerHTML = label; else button.textContent = label;
      button.setAttribute("aria-label", label === KEYBOARD_ICON ? "Abrir o teclado" : label === HIDE_ICON ? "Esconder o teclado" : label);
      button.type = "button";
      if (label === "Ctrl" && keys.ctrl) button.classList.add("on");
      button.addEventListener("pointerdown", (event) => { event.preventDefault(); act(); });
      line.append(button);
    }
    bar.append(line);
  }
}

function setupKeys() {
  const field = $("typing");
  field.addEventListener("input", typed);
  field.addEventListener("keydown", keyDown);
  field.addEventListener("focus", () => { keys.open = true; document.body.classList.add("keyboard"); drawBar(); });
  field.addEventListener("blur", () => { keys.open = false; keys.ctrl = false; document.body.classList.remove("keyboard"); drawBar(); });
}

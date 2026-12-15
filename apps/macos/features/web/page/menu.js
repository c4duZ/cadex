// The ⋯ menu above the row of keys and the Modo chip in the terminal's header
// (docs/spec/web.md, Um terminal). The owner, 2026-12-10, after testing on
// his iPhone: the row keeps only Esc, the arrows, ⋯ and ⏎; ^C, ^D, ^R, ^L,
// Ctrl with any letter and Colar go in here (no keyboard item: a tap on the screen opens it,
// the owner, 2026-12-10), and Shift-Tab
// (Claude Code's mode) goes to a chip by the title, shown only with an agent.
"use strict";

// [what it does, icon, the key in gray, the act]. No "Continuar em outra conta" here: the account in
// the header already is that with a Claude running (the owner, 2026-12-10). Each item says what it
// does, the key after it ("^D Sair" read as terminal talk, plan 43 C); Parar first, in red.
function menuItems() {
  return [
    ["Parar o agente", "stop", "^C ^C", stopAgent],
    ["Buscar no histórico", "magnifying-glass", "^R", () => sendControl("r")],
    ["Limpar a tela", "broom", "^L", () => sendControl("l")],
    ["Sair", "sign-out", "^D", () => sendControl("d")],
    ["Ctrl + uma letra…", "command", "^", armCtrl],
    ["Colar", "clipboard-text", "", paste],
  ];
}

// Claude Code stops (or exits, at an empty prompt) on the second ^C: two, 150 ms apart.
function stopAgent() {
  sendControl("c");
  setTimeout(() => sendControl("c"), 150);
}

// The next letter typed goes with Ctrl; the keyboard comes up to type it.
function armCtrl() {
  setCtrl(true);
  if (!keys.open) showKeyboard();
}

// The iPhone asks before handing the clipboard over, and only to a secure page (the HTTPS address).
async function paste() {
  if (!navigator.clipboard || !navigator.clipboard.readText) {
    toast("Colar só funciona pelo endereço HTTPS");
    return;
  }
  try {
    const text = await navigator.clipboard.readText();
    if (!text) return toast("Nada para colar");
    // The Mac takes up to 4 KB a message.
    for (let at = 0; at < text.length; at += 1000) sendText(text.slice(at, at + 1000));
  } catch {
    toast("O iPhone não deixou colar");
  }
}

function menuOpen() { return !$("key-menu").hidden; }

function toggleMenu() { if (menuOpen()) closeMenu(); else openMenu(); }

function openMenu() {
  const menu = $("key-menu");
  menu.replaceChildren();
  for (const [label, iconName, key, act] of menuItems()) {
    // Parar in red: it ends the Claude's turn (or the Claude, at an empty prompt).
    const item = el("button", act === stopAgent ? "menu-item stop" : "menu-item");
    item.append(icon(iconName), el("span", "menu-label", label), el("span", "menu-key", key));
    item.type = "button";
    item.setAttribute("role", "menuitem");
    // pointerdown keeps the focus (and the keyboard) where it is; the click acts, so "Ctrl +
    // letra" can bring the keyboard up inside a tap, as iOS needs.
    item.addEventListener("pointerdown", (event) => event.preventDefault());
    item.addEventListener("click", () => { closeMenu(); act(); });
    menu.append(item);
  }
  menu.hidden = false;
  document.querySelector('[data-key="more"]').classList.add("on");
}

function closeMenu() {
  $("key-menu").hidden = true;
  const more = document.querySelector('[data-key="more"]');
  if (more) more.classList.remove("on");
}

// Claude Code's footer says the mode ("⏵⏵ accept edits on", "⏸ plan mode on"); the chip shows it.
const MODE_WORDS = { "manual mode": "Manual", "accept edits": "Editar", "plan mode": "Plano", "auto mode": "Auto",
                     "bypass permissions": "Livre" };

// The last 8 lines with text: a fresh Claude draws at the top, with blank rows under its footer.
function readMode() {
  let seen = 0;
  for (let row = term.lines.length - 1; row >= 0 && seen < 8; row--) {
    const text = term.lines[row].textContent;
    if (!text.trim()) continue;
    seen++;
    const found = /(?:⏵⏵|⏸)\s*(.+?) on\b/.exec(text);
    if (found) return MODE_WORDS[found[1].trim()] || found[1].trim();
  }
  return null;
}

// Shown while the terminal runs an agent: its state in the home, or a mode on its footer.
function drawMode() {
  const chip = $("mode");
  const mode = readMode();
  chip.hidden = !(term.agent || mode);
  const words = mode || "Modo";
  if (chip.dataset.words === words) return;
  chip.dataset.words = words;
  chip.firstElementChild.textContent = words;
  chip.setAttribute("aria-label", "Trocar o modo do Claude" + (mode ? ", agora " + mode : ""));
}

function setupMenu() {
  // A tap anywhere but the menu and ⋯ closes it.
  document.addEventListener("pointerdown", (event) => {
    if (!menuOpen()) return;
    if (event.target.closest("#key-menu") || event.target.closest('[data-key="more"]')) return;
    closeMenu();
  }, true);
  document.addEventListener("keydown", (event) => { if (event.key === "Escape" && menuOpen()) closeMenu(); });
  const chip = $("mode");
  chip.addEventListener("pointerdown", (event) => { event.preventDefault(); sendKey("tab", true); });
}

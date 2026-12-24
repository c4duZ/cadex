// One terminal on the phone (docs/spec/web.md, Um terminal; plan 41 D). The
// page says which terminal and how many columns and rows fit at 13 px; the
// Mac gives the terminal that size, so Claude redraws at the phone's width,
// and sends the lines that changed. This draws them as text: no emulator.
// The history above is kept on the phone and scrolls natively (past.js).
"use strict";

const term = { id: null, name: "", project: "", lines: [], links: [], bg: 0, fg: 0, charW: 8, lineH: 17, sizeTimer: null, cols: 0, rows: 0, cursorRow: 0, drag: null };

function hex(color) { return "#" + color.toString(16).padStart(6, "0"); }

function openTerminal(terminal, project) {
  term.id = terminal.id;
  term.name = terminal.name;
  term.project = project;
  term.lines = [];
  $("live").querySelectorAll(".line").forEach((node) => node.remove());
  clearPast();
  $("cursor").hidden = true;
  $("term-name").textContent = terminal.name;
  drawTermState();
  if (location.hash !== "#t") history.pushState({ terminal: terminal.id }, "", "#t");
  const id = terminal.id;
  reader.agent = null;
  $("term").classList.remove("sub");
  clearReading();
  forgetSubagents();
  $("read-none").hidden = true;
  reader.pane = "term";
  show("term").then(() => {
    if (term.id !== id) return;
    enterPane(paneFor(id));
  });
}

function closeTerminal() {
  if (!term.id) return;
  leaveReading();
  term.id = null;
  clearPast();
  hideKeyboard();
  closeAccountSheet();
  send({ type: "leave" });
  show("home");
}

// The state in the header and the Modo chip, from the latest home: the title centered, under it the
// project and the state after its knot (the approved design). A subagent's page has its own.
function drawTermState() {
  const found = findTerminal(term.id);
  const words = found && found.state ? STATE_WORDS[found.state] : "shell";
  if (reader.agent) drawSubHead();
  else {
    $("term-name").textContent = term.name;
    // No "46 col": a terminal's width says nothing to the owner (plan 43 C).
    const sub = $("term-sub");
    sub.replaceChildren(...(found && found.state ? [el("span", "k " + found.state)] : []), el("span", null, term.project + " · " + words));
    sub.dataset.state = (found && found.state) || "";
  }
  term.agent = !!found && !!found.state;
  drawMode();
  drawAccount();
  if (reader.pane === "read") drawReadState();
  $("seg").hidden = !(found && found.claude);
}

function findTerminal(id) {
  for (const project of (state.home ? state.home.projects : [])) {
    for (const terminal of project.terminals) if (terminal.id === id) return terminal;
  }
  return null;
}

// The cell's size in the screen's font, from a probe of 40 characters.
function measure() {
  const probe = document.createElement("span");
  probe.className = "probe";
  probe.textContent = "M".repeat(40);
  $("screen").append(probe);
  const box = probe.getBoundingClientRect();
  probe.remove();
  if (box.width > 0) { term.charW = box.width / 40; term.lineH = box.height; }
}

function fitSize() {
  const area = $("screen").getBoundingClientRect();
  // Behind the viewer the screen measures nothing, and the least size went to the Mac: a file
  // opened from the terminal left it at 20 columns by 5 rows (2026-12-15).
  if (!area.width) return { cols: term.cols, rows: term.rows };
  const style = getComputedStyle($("screen"));
  const width = area.width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
  const height = area.height - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
  return { cols: Math.max(20, Math.floor(width / term.charW)), rows: Math.max(5, Math.floor(height / term.lineH)) };
}

// The phone turning changes what fits: tell the Mac, once it settles. The keyboard does not: it
// covers the top rows (showCursor) and the terminal keeps its size. Told each time it opened and
// closed, Claude printed the conversation again into the history at every tap (the owner,
// 2026-12-15: "celular quebra totalmente o terminal").
function sendView(now) {
  clearTimeout(term.sizeTimer);
  const go = () => {
    // A page in the background looks at nothing: the Mac has its own size back (app.js). Reading,
    // the terminal keeps the Mac's size (read.js).
    if (!term.id || document.visibilityState === "hidden" || reader.pane === "read") return;
    const size = fitSize();
    if (!size.cols) return;
    const rows = keys.open && size.cols === term.cols ? Math.max(term.rows, size.rows) : size.rows;
    if (!now && size.cols === term.cols && rows === term.rows) return showCursor();
    term.cols = size.cols;
    term.rows = rows;
    send({ type: "view", terminal: term.id, cols: term.cols, rows: term.rows });
    drawTermState();
    showCursor();
  };
  if (now) go(); else term.sizeTimer = setTimeout(go, 200);
}

// At the end, the view stays at the end as rows come. With the keyboard open fewer rows fit than
// the terminal has: the cursor's row stays in sight when it is above the last ones (a menu's search
// field, vim).
function showCursor() {
  const screen = $("screen");
  if (keys.open && !$("cursor").hidden) {
    const cursorY = $("live").offsetTop + term.cursorRow * term.lineH;
    if (cursorY < screen.scrollTop || cursorY > screen.scrollTop + screen.clientHeight - term.lineH) {
      screen.scrollTop = Math.min(screen.scrollHeight - screen.clientHeight, cursorY - 8);
      return;
    }
  }
  if (past.pinned) toEnd(false);
}

function drawScreen(message) {
  if (message.terminal !== term.id) return;
  const screen = $("screen");
  term.bg = message.bg;
  term.fg = message.fg;
  screen.style.background = hex(message.bg);
  screen.style.color = hex(message.fg);
  if (message.full) {
    term.lines = [];
    term.links = [];
    $("live").querySelectorAll(".line").forEach((node) => node.remove());
    for (let row = 0; row < message.rows; row++) {
      const line = el("div", "line");
      term.lines.push(line);
      $("live").insertBefore(line, $("cursor"));
    }
  }
  for (const [index, runs] of Object.entries(message.lines)) {
    const line = term.lines[Number(index)];
    if (line) line.replaceChildren(...runs.map(drawRun));
    term.links[Number(index)] = (message.links || {})[index] || [];
  }
  drawLinks();
  drawMode();
  const cursor = $("cursor");
  if (message.cursor) {
    cursor.hidden = false;
    term.cursorRow = message.cursor[1];
    cursor.style.transform = "translate(" + message.cursor[0] * term.charW + "px," + message.cursor[1] * term.lineH + "px)";
  } else cursor.hidden = true;
  noteLiveTop(message);
  showCursor();
}

// Each link underlined where its columns are, over the text: the columns are the Mac's, and a wide
// character in the line would move a link drawn inside the text.
function drawLinks() {
  const layer = $("links");
  layer.replaceChildren();
  term.links.forEach((links, row) => {
    for (const [start, end, , target] of links || []) {
      // A button over the text, so VoiceOver finds it; the tap itself is the screen's (tapped).
      const mark = el("button", "link-mark");
      mark.type = "button";
      mark.setAttribute("aria-label", "Abrir " + target);
      const last = Math.min(end, term.cols - 1);
      mark.style.transform = "translate(" + start * term.charW + "px," + row * term.lineH + "px)";
      mark.style.width = (last - start + 1) * term.charW + "px";
      layer.append(mark);
    }
  });
}

// The cell under a point of the screen, and the link on it.
function linkAt(x, y) {
  const box = $("live").getBoundingClientRect();
  const col = Math.floor((x - box.left) / term.charW);
  const row = Math.floor((y - box.top) / term.lineH);
  const link = (term.links[row] || []).find(([start, end]) => col >= start && col <= end);
  return link ? { col, row, kind: link[2], target: link[3] } : null;
}

// A tap: a link opens, anywhere else the keyboard comes up.
// A tap opens the keyboard, and with it open closes it, as tapping outside the field does in the
// iPhone's own apps: only the ✓ closed it and the owner looked for the tap (2026-12-15).
function tapped(x, y) {
  const link = linkAt(x, y);
  if (link) openLink(link); else if (keys.open) hideKeyboard(); else showKeyboard();
}

// [text, fg, bg, style]: -1 is the screen's own color; style bits 1 bold, 2 italic, 4 faint,
// 8 underline, 16 strike.
function drawRun(run) {
  const span = el("span", null, run[0]);
  if (run[1] >= 0) span.style.color = hex(run[1]);
  if (run[2] >= 0) span.style.background = hex(run[2]);
  const style = run[3];
  if (style & 1) span.style.fontWeight = "600";
  if (style & 2) span.style.fontStyle = "italic";
  if (style & 4) span.style.opacity = "0.6";
  if (style & 24) span.style.textDecoration = (style & 8 ? "underline " : "") + (style & 16 ? "line-through" : "");
  return span;
}

function setupTerminal() {
  const screen = $("screen");
  setupTouch(screen);
  $("to-end-icon").replaceWith(icon("arrow-down"));
  $("back-icon").replaceWith(icon("caret-left"));
  $("viewer-back-icon").replaceWith(icon("caret-left"));
  screen.addEventListener("click", (event) => { if (!("ontouchstart" in window)) tapped(event.clientX, event.clientY); });
  screen.addEventListener("scroll", onScreenScroll, { passive: true });
  $("to-end").addEventListener("click", () => toEnd(true));
  $("back").addEventListener("click", () => history.back());
  window.addEventListener("popstate", (event) => {
    // The iPhone's own edge swipe already moved the screen: no second animation (Safari 18).
    state.instant = !!event.hasUAVisualTransition;
    if (state.view === "viewer") closeViewer(); else if (reader.agent) leaveSubagent(); else if (term.id) closeTerminal();
    state.instant = false;
  });
  // Where the terminal sits with the keyboard open or closed: placeTerminal in keys.js.
}

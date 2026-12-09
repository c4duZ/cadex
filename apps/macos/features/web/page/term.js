// One terminal on the phone (docs/spec/web.md, Um terminal; plan 41 D). The
// page says which terminal and how many columns and rows fit at 13 px; the
// Mac gives the terminal that size, so Claude redraws at the phone's width,
// and sends the lines that changed. This draws them as text: no emulator.
// Dragging the screen scrolls the history; "↓ fim" goes back to the end.
"use strict";

const term = { id: null, name: "", project: "", lines: [], links: [], bg: 0, fg: 0, charW: 8, lineH: 17, sizeTimer: null, cols: 0, rows: 0, drag: null };

function hex(color) { return "#" + color.toString(16).padStart(6, "0"); }

function openTerminal(terminal, project) {
  term.id = terminal.id;
  term.name = terminal.name;
  term.project = project;
  term.lines = [];
  $("screen").querySelectorAll(".line").forEach((node) => node.remove());
  $("cursor").hidden = true;
  $("term-name").textContent = terminal.name;
  drawTermState();
  show("term");
  if (location.hash !== "#t") history.pushState({ terminal: terminal.id }, "", "#t");
  measure();
  sendView(true);
  drawBar();
}

function closeTerminal() {
  if (!term.id) return;
  term.id = null;
  hideKeyboard();
  send({ type: "leave" });
  show("home");
}

// The state in the header and the bar's big answer keys, from the latest home.
function drawTermState() {
  const found = findTerminal(term.id);
  const words = found && found.state ? STATE_WORDS[found.state] : "shell";
  $("term-sub").textContent = term.project + " · " + words + (term.cols ? " · " + term.cols + " col" : "");
  $("term-sub").dataset.state = (found && found.state) || "";
  term.waiting = !!found && found.state === "needs";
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
  const style = getComputedStyle($("screen"));
  const width = area.width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
  const height = area.height - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
  return { cols: Math.max(20, Math.floor(width / term.charW)), rows: Math.max(5, Math.floor(height / term.lineH)) };
}

// The keyboard opening or the phone turning changes what fits: tell the Mac, once it settles.
function sendView(now) {
  clearTimeout(term.sizeTimer);
  const go = () => {
    if (!term.id) return;
    const size = fitSize();
    term.cols = size.cols;
    term.rows = size.rows;
    send({ type: "view", terminal: term.id, cols: size.cols, rows: size.rows });
    drawTermState();
  };
  if (now) go(); else term.sizeTimer = setTimeout(go, 200);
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
    screen.querySelectorAll(".line").forEach((node) => node.remove());
    for (let row = 0; row < message.rows; row++) {
      const line = el("div", "line");
      term.lines.push(line);
      screen.insertBefore(line, $("cursor"));
    }
  }
  for (const [index, runs] of Object.entries(message.lines)) {
    const line = term.lines[Number(index)];
    if (line) line.replaceChildren(...runs.map(drawRun));
    term.links[Number(index)] = (message.links || {})[index] || [];
  }
  drawLinks();
  const cursor = $("cursor");
  if (message.cursor) {
    cursor.hidden = false;
    cursor.style.transform = "translate(" + message.cursor[0] * term.charW + "px," + message.cursor[1] * term.lineH + "px)";
  } else cursor.hidden = true;
  $("to-end").hidden = message.bottom;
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
  const box = $("screen").getBoundingClientRect();
  const style = getComputedStyle($("screen"));
  const col = Math.floor((x - box.left - parseFloat(style.paddingLeft)) / term.charW);
  const row = Math.floor((y - box.top - parseFloat(style.paddingTop)) / term.lineH);
  const link = (term.links[row] || []).find(([start, end]) => col >= start && col <= end);
  return link ? { col, row, kind: link[2], target: link[3] } : null;
}

// A tap: a link opens, anywhere else the keyboard comes up.
function tapped(x, y) {
  const link = linkAt(x, y);
  if (link) openLink(link); else showKeyboard();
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

// Dragging scrolls the history by whole rows; a touch that does not move opens the keyboard.
function startDrag(event) {
  const touch = event.touches[0];
  term.drag = { y: touch.clientY, x0: touch.clientX, y0: touch.clientY, moved: false, rest: 0 };
}

function moveDrag(event) {
  if (!term.drag) return;
  event.preventDefault();
  const y = event.touches[0].clientY;
  const passed = y - term.drag.y + term.drag.rest;
  const rows = Math.trunc(passed / term.lineH);
  if (Math.abs(y - term.drag.y) > 6) term.drag.moved = true;
  if (rows !== 0) {
    send({ type: "scroll", terminal: term.id, rows: -rows });
    term.drag.y = y;
    term.drag.rest = passed - rows * term.lineH;
  }
}

function endDrag() {
  const drag = term.drag;
  term.drag = null;
  if (drag && !drag.moved) tapped(drag.x0, drag.y0);
}

function setupTerminal() {
  const screen = $("screen");
  screen.addEventListener("touchstart", startDrag, { passive: true });
  screen.addEventListener("touchmove", moveDrag, { passive: false });
  screen.addEventListener("touchend", endDrag);
  screen.addEventListener("click", (event) => { if (!("ontouchstart" in window)) tapped(event.clientX, event.clientY); });
  screen.addEventListener("wheel", (event) => {
    event.preventDefault();
    const rows = Math.round(event.deltaY / term.lineH);
    if (rows) send({ type: "scroll", terminal: term.id, rows });
  }, { passive: false });
  $("to-end").addEventListener("click", () => send({ type: "scroll", terminal: term.id }));
  $("back").addEventListener("click", () => history.back());
  window.addEventListener("popstate", () => {
    if (state.view === "viewer") closeViewer(); else if (term.id) closeTerminal();
  });
  // With the iPhone's keyboard open the visual viewport is the part above it: the terminal and
  // its row of keys sit there, and the Mac gets the rows that still fit.
  const resized = () => {
    const viewport = window.visualViewport;
    $("term").style.height = viewport ? viewport.height + "px" : "";
    $("term").style.top = viewport ? viewport.offsetTop + "px" : "0";
    if (term.id) sendView(false);
  };
  (window.visualViewport || window).addEventListener("resize", resized);
}

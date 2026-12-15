// The history above the terminal's screen, kept on the phone (plan 43 F, docs/adr/0049-cadex-web-inbox.md):
// the screen scrolls like any iPhone page, with momentum and the bounce, and the Mac's view never
// moves. The Mac sends a screenful of rows by the index of the first (0 is the oldest it keeps,
// `history`); this keeps them in order above the live rows, asks for more when the owner nears the
// top, and fills the gap the output pushed up. Rows are text, never HTML.
"use strict";

const past = { start: 0, end: 0, liveTop: 0, cols: 0, asking: false, pinned: true, leftAt: null };
// Rows kept at most: a long session's history would weigh on the phone.
const PAST_MAX = 3000;

function clearPast() {
  $("past").replaceChildren();
  Object.assign(past, { start: 0, end: 0, liveTop: 0, cols: 0, asking: false, pinned: true, leftAt: null });
}

// Each screen message: where the live rows start in the history, and what to ask for.
function noteLiveTop(message) {
  if (message.full && message.cols !== past.cols) {
    // Another width reflows the history: what was kept is not what the Mac has now.
    clearPast();
    past.cols = message.cols;
    past.start = past.end = message.top || 0;
  }
  past.liveTop = message.top || 0;
  // The history got shorter (a clear, the full-screen of a program): rows from there on go.
  if (past.end > past.liveTop) {
    const lines = $("past");
    while (past.end > Math.max(past.start, past.liveTop)) { lines.lastElementChild && lines.lastElementChild.remove(); past.end--; }
    if (past.start > past.end) past.start = past.end;
  }
  askMore();
  drawPill();
}

function nearTop() { return $("screen").scrollTop < 2 * $("screen").clientHeight; }

// One request at a time: first the gap under what is kept (rows the output pushed up), then the
// rows above, while the owner is within two screens of the top.
function askMore() {
  if (past.asking || !term.id || reader.pane === "read") return;
  let top = null;
  if (past.end < past.liveTop) top = past.end;
  else if (past.start > 0 && nearTop()) top = Math.max(0, past.start - term.rows);
  if (top === null) return;
  past.asking = true;
  if (!send({ type: "history", terminal: term.id, top })) past.asking = false;
}

function drawHistory(message) {
  past.asking = false;
  if (message.terminal !== term.id || message.cols !== past.cols) return;
  const lines = $("past");
  const screen = $("screen");
  const top = message.top;
  if (top < past.start) {
    // Rows above: put in without moving what the owner reads.
    const before = screen.scrollHeight;
    const nodes = [];
    for (let i = 0; i < message.lines.length && top + i < past.start; i++) nodes.push(pastLine(message.lines[i]));
    lines.prepend(...nodes);
    past.start = top;
    screen.scrollTop += screen.scrollHeight - before;
  } else if (top <= past.end) {
    for (let i = 0; i < message.lines.length; i++) {
      const index = top + i;
      if (index < past.end) continue;
      if (index >= past.liveTop) break;
      lines.append(pastLine(message.lines[i]));
      past.end = index + 1;
    }
  }
  trimPast();
  if (past.pinned) toEnd(false);
  askMore();
}

function pastLine(runs) {
  const line = el("div", "line");
  line.replaceChildren(...runs.map(drawRun));
  return line;
}

// Past the most kept, the oldest go, and what the owner reads stays where it is.
function trimPast() {
  const lines = $("past");
  const screen = $("screen");
  let extra = past.end - past.start - PAST_MAX;
  if (extra <= 0) return;
  const before = screen.scrollHeight;
  while (extra-- > 0 && lines.firstElementChild) { lines.firstElementChild.remove(); past.start++; }
  screen.scrollTop -= before - screen.scrollHeight;
}

function onScreenScroll() {
  const screen = $("screen");
  past.pinned = screen.scrollHeight - screen.scrollTop - screen.clientHeight < term.lineH;
  if (past.pinned) past.leftAt = null; else if (past.leftAt === null) past.leftAt = past.liveTop;
  askMore();
  drawPill();
}

// Away from the end, the pill says how many rows came meanwhile; a tap goes down.
function drawPill() {
  const pill = $("to-end");
  pill.hidden = past.pinned;
  if (past.pinned) return;
  const fresh = past.leftAt === null ? 0 : past.liveTop - past.leftAt;
  $("to-end-words").textContent = fresh > 0 ? fresh + (fresh > 1 ? " linhas novas" : " linha nova") : "Voltar ao fim";
}

function toEnd(smooth) {
  const screen = $("screen");
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  screen.scrollTo({ top: screen.scrollHeight, behavior: smooth && !reduce ? "smooth" : "auto" });
  past.pinned = true;
  past.leftAt = null;
  drawPill();
}

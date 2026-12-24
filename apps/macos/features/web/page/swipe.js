// Sliding sideways on an agent turns its page, Leitura to the left of Terminal, as the control above
// shows them: it went to the next agent instead, which the owner did not expect (iPhone, 2026-12-15).
// On a shell, with no pages, it goes to the next terminal (plan 43 G), in the order of Início: who
// needs you, who works, who finished, then the projects' terminals. The gesture starts only when the finger
// moves more across than down, and never in the 24 px at the screen's edges, which are the iPhone's
// (the left one goes back). Code and diffs that scroll sideways keep the gesture for themselves.
"use strict";

const swipe = { start: null };
const SWIPE_EDGE = 24;
const SWIPE_DISTANCE = 80;

function setupSwipe() {
  const box = $("term");
  box.addEventListener("touchstart", (event) => {
    const point = event.touches[0];
    const edge = point.clientX < SWIPE_EDGE || point.clientX > window.innerWidth - SWIPE_EDGE;
    const own = event.target.closest(".out, .tbl, pre, .key-row, .composer, .key-menu, textarea");
    swipe.start = edge || own || keys.open ? null : { x: point.clientX, y: point.clientY, across: false };
  }, { passive: true });
  box.addEventListener("touchmove", (event) => {
    const start = swipe.start;
    if (!start) return;
    const point = event.touches[0];
    const dx = point.clientX - start.x, dy = point.clientY - start.y;
    if (!start.across && Math.abs(dx) > 10 && Math.abs(dx) > Math.abs(dy) * 1.5) start.across = true;
    if (!start.across && Math.abs(dy) > 10) swipe.start = null;
  }, { passive: true });
  box.addEventListener("touchend", (event) => {
    const start = swipe.start;
    swipe.start = null;
    if (!start || !start.across || reader.agent) return;
    const dx = (event.changedTouches[0] || {}).clientX - start.x;
    if (Math.abs(dx) < SWIPE_DISTANCE) return;
    if (!$("seg").hidden) return turnPage(dx < 0 ? "term" : "read");
    goNeighbor(dx < 0 ? 1 : -1);
  });
}

// Leitura or Terminal by the finger; already there, nothing.
function turnPage(pane) {
  if (reader.pane === pane) return;
  reader.choice.set(term.id, pane);
  enterPane(pane);
}

// Every terminal of the home in the order of Início.
function terminalOrder() {
  const home = state.home || { projects: [], waiting: [] };
  const all = home.projects.flatMap((project) => project.terminals.map((terminal) => ({ terminal, project: project.name })));
  const rank = ({ terminal }) => terminal.state === "needs" ? 0 : terminal.state === "working" ? 1 : terminal.state === "done" && terminal.unseen ? 2 : 3;
  return all.map((item, index) => ({ ...item, index })).sort((a, b) => rank(a) - rank(b) || a.index - b.index);
}

function goNeighbor(step) {
  const order = terminalOrder();
  const at = order.findIndex(({ terminal }) => terminal.id === term.id);
  const next = order[at + step];
  if (at < 0 || !next) return toast(step > 0 ? "Este é o último terminal" : "Este é o primeiro terminal");
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const go = () => { leaveForNeighbor(); openTerminal(next.terminal, next.project); };
  if (!document.startViewTransition || reduce) return go();
  document.documentElement.dataset.go = step > 0 ? "next" : "prev";
  document.startViewTransition(go);
}

// Leaving the terminal for its neighbor: the Mac gets this one's size back, as on going back.
function leaveForNeighbor() {
  leaveReading();
  send({ type: "leave" });
  term.id = null;
}

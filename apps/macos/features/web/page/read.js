// Leitura (plan 43 E and 44 C, docs/adr/0049-cadex-web-inbox.md; the approved design
// docs/design/web-v2/index.html): the agent's work as text, beside the terminal. The Mac reads the
// session's log and sends its entries (WebReading); this lays them out in turns, from the owner's
// message to the work's end, each opened by a thin line with the time and how long it took; the
// lines themselves are flow.js's. While reading, the terminal keeps its size on the Mac (no "view" is
// sent), so Claude never reprints the conversation for the phone.
"use strict";

const reader = { pane: "term", choice: new Map(), agent: null, calls: new Map(), lastTool: null, turn: null, mainTop: null,
  since: { edited: false, ranAfter: false, any: false } };

// An agent opens in Leitura, a shell in the terminal; the owner's last choice per terminal wins.
function paneFor(id) {
  const found = findTerminal(id);
  if (!found || !found.claude) return "term";
  return reader.choice.get(id) || "read";
}

// Shows a pane and tells the Mac: reading asks for the log and gives the terminal its size back;
// the terminal asks for its screen at the phone's size.
function enterPane(pane) {
  const before = reader.pane;
  reader.pane = pane;
  const seg = $("seg");
  seg.hidden = !(findTerminal(term.id) || {}).claude;
  seg.querySelectorAll("button").forEach((button) => button.classList.toggle("on", button.dataset.pane === pane));
  $("term").classList.toggle("reading", pane === "read");
  document.body.classList.toggle("reading", pane === "read");
  if (pane === "read") {
    if (before === "term") { hideKeyboard(); send({ type: "leave" }); }
    $("outbox").replaceChildren(...outbox.items.filter((item) => item.terminal === term.id).map((item) => item.node));
    askReading();
    drawReadState();
  } else {
    if (before === "read") send({ type: "unread" });
    measure();
    sendView(true);
  }
  drawSubsChip();
}

function askReading() {
  const message = { type: "read", terminal: term.id };
  if (reader.agent) message.agent = reader.agent;
  send(message);
}

// Coming back (a reconnect, the page in front again): ask again for what the pane shows.
function resumePane() {
  if (!term.id) return;
  if (reader.pane === "read") askReading(); else sendView(true);
}

function leaveReading() {
  if (reader.pane === "read") send({ type: "unread" });
  reader.pane = "term";
  reader.agent = null;
  $("term").classList.remove("reading", "sub");
  document.body.classList.remove("reading");
}

function clearReading() {
  $("read-list").replaceChildren();
  reader.calls.clear();
  reader.lastTool = null;
  reader.turn = null;
}

function drawTranscript(message) {
  // The page reads one log at a time: the conversation's, or the open subagent's.
  if (message.terminal !== term.id || (message.agent || null) !== reader.agent) return;
  const list = $("read-list");
  const pinned = atReadEnd();
  if (message.full) clearReading();
  $("read-none").hidden = !message.none;
  const fresh = !message.full;
  for (const entry of message.entries) drawEntry(list, entry, fresh);
  if (!working()) closeTurn(false);
  else drawTurnLine(reader.turn);
  if (!reader.agent) dropDelivered(message.entries);
  // Back from a subagent, the conversation where it was left.
  if (message.full && reader.mainTop !== null && !reader.agent) { $("read").scrollTop = reader.mainTop; reader.mainTop = null; }
  else if (pinned || message.full) toReadEnd();
}

function working() {
  if (reader.agent) { const one = subagentById(reader.agent); return !!(one && one.running); }
  const found = findTerminal(term.id);
  return !!found && (found.state === "working" || found.state === "needs");
}

function atReadEnd() {
  const box = $("read");
  return box.scrollHeight - box.scrollTop - box.clientHeight < 60;
}

function toReadEnd() { const box = $("read"); box.scrollTop = box.scrollHeight; }

function drawEntry(list, entry, fresh) {
  if (entry.k === "result") return resultFor(entry);
  if (entry.k === "turn") return endTurn(entry);
  if (entry.k === "me") return startTurn(list, entry, fresh);
  const turn = reader.turn || startTurn(list, null, fresh);
  if (entry.t) turn.end = entry.t;
  let node = null;
  if (entry.k === "say") { node = sayNode(entry.text || ""); turn.lastSay = node; }
  else if (entry.k === "tool" && SUBAGENT_TOOLS.has(entry.name)) { node = subCard(entry); drawSubCard(node); }
  else if (entry.k === "tool") {
    const last = list.lastElementChild;
    const kind = BUNCHES[entry.name];
    const host = last && (last.group || (last.tool && last.tool.kind ? last.tool : null));
    // Only what came in the same reply joins: the same `msg`, never a guess by kind alone.
    if (kind && entry.msg && host && host.kind === kind && host.msg === entry.msg) {
      const item = joinGroup(last, entry);
      turn.last = list.lastElementChild;
      return noteTool(item, entry, turn);
    }
    node = toolNode(entry);
  }
  if (!node) return;
  // The agent went on after it stopped: the words before are no longer its final answer.
  if (turn.lastSay && turn.lastSay !== node && turn.lastSay.classList.contains("fin")) {
    turn.lastSay.classList.remove("fin");
    turn.lastSay.querySelector(".say").classList.remove("final");
  }
  if (fresh && !matchMedia("(prefers-reduced-motion: reduce)").matches) node.classList.add("arrive");
  list.append(node);
  turn.last = node;
  if (node.tool) noteTool(node, entry, turn);
  else if (node.subagent) { if (entry.use) reader.calls.set(entry.use, node); reader.lastTool = node; }
  else reader.lastTool = null;
}

function noteTool(node, entry, turn) {
  if (entry.use) reader.calls.set(entry.use, node);
  reader.lastTool = node;
  turn.pending.add(node);
}

// By its call: with calls in parallel, the line before is another one's (plan 44 B).
function resultFor(entry) {
  const node = (entry.use && reader.calls.get(entry.use)) || reader.lastTool;
  reader.lastTool = null;
  if (!node) return;
  attachResult(node, entry);
  if (reader.turn) reader.turn.pending.delete(node);
}

// The owner's words open a turn: the line with the time, then the bubble. In a subagent's log the
// first words are the Claude's request: a box, not a bubble (the owner did not write them).
function startTurn(list, entry, fresh) {
  closeTurn(true);
  const at = entry && entry.t ? entry.t : null;
  const turn = { line: null, start: at, end: at, seconds: null, lastSay: null, last: null, pending: new Set(), closed: false };
  if (entry && reader.agent) {
    const brief = el("div", "brief");
    brief.append(el("small", null, "O pedido do Claude"), document.createTextNode(entry.text || ""));
    list.append(brief);
  } else if (entry) {
    turn.line = el("div", "turn");
    list.append(turn.line);
    const bubble = el("div", "me", entry.text || "");
    if (fresh && !matchMedia("(prefers-reduced-motion: reduce)").matches) bubble.classList.add("arrive");
    list.append(bubble);
  }
  reader.turn = turn;
  drawTurnLine(turn);
  return turn;
}

// Claude Code's own duration at the turn's end: the ✻ line goes before the final answer, which
// stands apart from the work above it (the approved design).
function endTurn(entry) {
  const turn = reader.turn;
  if (!turn || turn.closed) return;
  turn.seconds = entry.seconds;
  if (entry.t) turn.end = entry.t;
  placeStar(turn, entry.seconds);
  closeTurn(false);
}

function placeStar(turn, seconds) {
  if (turn.star || !(seconds >= 1)) return;
  turn.star = starNode(seconds);
  if (turn.lastSay && turn.lastSay === turn.last) turn.lastSay.before(turn.star);
  else (turn.last || $("read-list").lastElementChild || $("read-list")).after(turn.star);
}

// A turn ends: its last words, when they are its last line, are the final answer; a tool that never
// answered settles. Ended by the next message without Claude Code's duration (interrupted), the ✻
// line counts it from the entries' times. Not `next`: the agent stopped, and may go on.
function closeTurn(next) {
  const turn = reader.turn;
  if (!turn || turn.closed) return;
  if (turn.lastSay && turn.lastSay === turn.last) { turn.lastSay.classList.add("fin"); turn.lastSay.querySelector(".say").classList.add("final"); }
  for (const node of turn.pending) settleTool(node);
  turn.pending.clear();
  if (next || turn.seconds !== null) {
    turn.closed = true;
    if (turn.seconds === null && turn.start && turn.end > turn.start) placeStar(turn, turn.end - turn.start);
  }
  drawTurnLine(turn);
}

// "13:58 · 11 min", or "14:09 · agora" while the turn goes on.
function drawTurnLine(turn) {
  if (!turn || !turn.line) return;
  const clock = turn.start ? new Date(turn.start * 1000).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" }) : "";
  const live = !turn.closed && working();
  const seconds = turn.seconds !== null ? turn.seconds : turn.start && turn.end ? turn.end - turn.start : 0;
  const length = live ? "agora" : seconds >= 1 ? duration(seconds) : "";
  turn.line.textContent = [clock, length].filter(Boolean).join(" · ");
}

// What the agent does now, at the end of the text, from the home; and its field (compose.js).
function drawReadState() {
  if (!term.id) return;
  const found = findTerminal(term.id) || {};
  const live = $("read-live");
  if (reader.agent) {
    live.hidden = !working();
    $("read-live-words").textContent = "Trabalhando…";
    return;
  }
  live.hidden = found.state !== "working";
  $("read-live-words").textContent = (found.doing || "Trabalhando") + "…";
  drawComposer(found);
}

function setupReading() {
  $("seg").querySelectorAll("button").forEach((button) => button.addEventListener("click", () => {
    if (!term.id || reader.pane === button.dataset.pane) return;
    reader.choice.set(term.id, button.dataset.pane);
    enterPane(button.dataset.pane);
  }));
  $("read-live").prepend(knot("run"));
  // A line opens to its output; a group to its commands, each opening its own.
  $("read-list").addEventListener("click", (event) => {
    const line = event.target.closest(".tl");
    if (!line) return;
    const holder = line.parentElement;
    if (!holder.classList.contains("empty")) holder.classList.toggle("open");
  });
  setupSubagents();
  setupComposer();
}

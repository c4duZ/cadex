// The subagents of the conversation in Leitura (plan 44 B and C; the approved design,
// docs/design/web-v2/index.html). The Mac sends their list (`subagents`, the newest first) with the
// conversation and when it changes. Each is a card in the flow (flow.js), "N subagentes rodando · M
// terminou" sits under the switch and opens the list in a sheet, and a tap opens that subagent's own
// Leitura ({type: "read", terminal, agent}): only to read, a back arrow, the title cut with "…", no
// message field (a subagent answers the Claude, not the owner; the owner, 2026-12-24).
"use strict";

const subs = { terminal: null, agents: [] };

function drawSubagents(message) {
  if (message.terminal !== term.id) return;
  subs.terminal = message.terminal;
  subs.agents = Array.isArray(message.agents) ? message.agents : [];
  document.querySelectorAll("#read-list .f.sb").forEach(drawSubCard);
  drawSubsChip();
  if (!$("sub-sheet").hidden) drawSubSheet();
  if (reader.agent) { drawSubHead(); drawReadState(); }
}

function forgetSubagents() {
  subs.terminal = null;
  subs.agents = [];
  closeSubSheet();
  drawSubsChip();
}

function subagentByUse(use) { return use ? subs.agents.find((one) => one.toolUseId === use) || null : null; }
function subagentById(id) { return subs.agents.find((one) => one.id === id) || null; }

// "rodando · 32 s · 5 ferramentas", "terminou · 48 s · 9 ferramentas".
function subagentMeta(one, state) {
  const seconds = one.running ? (one.started ? Date.now() / 1000 - one.started : 0) : one.duration || 0;
  const tools = one.tools || 0;
  const words = [{ run: "rodando", done: "terminou", failed: "falhou" }[state || (one.running ? "run" : "done")]];
  if (seconds >= 1) words.push(duration(seconds));
  if (tools) words.push(tools + (tools > 1 ? " ferramentas" : " ferramenta"));
  return words.join(" · ");
}

// Under the switch, only while one runs: how many run and how many ended.
function drawSubsChip() {
  const chip = $("subs");
  const running = subs.agents.filter((one) => one.running).length;
  const ended = subs.agents.length - running;
  chip.hidden = !running || reader.pane !== "read" || !!reader.agent || subs.terminal !== term.id;
  if (chip.hidden) return;
  const words = el("span");
  words.append(el("b", null, running + (running > 1 ? " subagentes" : " subagente")),
               document.createTextNode(" rodando" + (ended ? " · " + ended + (ended > 1 ? " terminaram" : " terminou") : "")));
  chip.replaceChildren(knot("run"), words, icon("caret-right", "car"));
}

function openSubSheet() {
  drawSubSheet();
  $("sub-scrim").hidden = false;
  $("sub-sheet").hidden = false;
  void $("sub-sheet").offsetHeight;
  document.body.classList.add("sub-open");
}

function closeSubSheet() {
  document.body.classList.remove("sub-open");
  setTimeout(() => {
    if (document.body.classList.contains("sub-open")) return;
    $("sub-scrim").hidden = true;
    $("sub-sheet").hidden = true;
  }, 400);
}

// The running ones first, each a row on the thread: what it does, its type, how long and how much.
function drawSubSheet() {
  const sorted = [...subs.agents].sort((a, b) => (b.running ? 1 : 0) - (a.running ? 1 : 0));
  syncList($("sub-list"), sorted, (one) => one.id, () => makeRow(), (row, one) => {
    row.onOpen = () => openSubagent(one.id);
    fillRow(row, { knot: one.running ? "run" : "done", name: one.description || one.type, parts: [subagentMeta(one)],
                   project: { id: "", name: one.type || "", face: false } });
  });
}

function openSubagentByUse(use) {
  const one = subagentByUse(use);
  if (!one) return toast("A Leitura deste subagente ainda não chegou do Mac");
  openSubagent(one.id);
}

// Its Leitura in place of the conversation's; the conversation's place is kept for the way back.
function openSubagent(id) {
  if (!term.id || !subagentById(id)) return;
  closeSubSheet();
  if (!reader.agent) reader.mainTop = $("read").scrollTop;
  reader.agent = id;
  if (location.hash !== "#s") history.pushState({ subagent: id }, "", "#s");
  $("term").classList.add("sub");
  clearReading();
  $("read-none").hidden = true;
  drawSubHead();
  drawSubsChip();
  askReading();
  drawReadState();
}

// The arrow or the iPhone's edge swipe (popstate in term.js): back to the conversation.
function leaveSubagent() {
  if (!reader.agent) return;
  reader.agent = null;
  $("term").classList.remove("sub");
  clearReading();
  drawTermState();
  askReading();
  drawReadState();
}

// The header of a subagent: its description cut with "…", and "subagente · tipo · rodando".
function drawSubHead() {
  const one = subagentById(reader.agent);
  if (!one) return;
  const state = one.running ? "run" : "done";
  $("term-name").textContent = one.description || one.type || "Subagente";
  const sub = $("term-sub");
  sub.replaceChildren(knot(state), el("span", null, ["subagente", one.type, one.running ? "rodando" : "terminou"].filter(Boolean).join(" · ")));
}

function setupSubagents() {
  $("subs").addEventListener("click", openSubSheet);
  $("sub-scrim").addEventListener("click", closeSubSheet);
}

// The running ones' seconds go on while their cards are in view.
setInterval(() => {
  if (reader.pane !== "read" || !subs.agents.some((one) => one.running)) return;
  document.querySelectorAll("#read-list .f.sb").forEach(drawSubCard);
}, 5000);

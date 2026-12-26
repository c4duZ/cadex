// Leitura's lines (plan 44 C; the approved design, docs/design/web-v2/index.html): a column of dots as
// in Claude Code's terminal. A dot in the text's color is what the agent says; a tool's dot is green
// once it worked, red when it failed, a ring while it runs. Only tools of the same reply (`msg`) join
// one line ("Leu 3 arquivos", "Rodou 2 comandos"), and each command in it opens its own output, its
// result found by its call (`use`): the page grouped every read in a row, of any reply (the owner,
// 2026-12-24). Text only: words go in with textContent, the agent's Markdown by markdown.js.
"use strict";

// Tools of one kind that one reply sends together become a line.
const BUNCHES = { Read: "look", Grep: "look", Glob: "look", Bash: "run" };
// Tools whose line says it all: the subject would repeat it.
const WHOLE = new Set(["TodoWrite", "AskUserQuestion", "ExitPlanMode"]);
const SUBAGENT_TOOLS = new Set(["Task", "Agent"]);
const TOOL_LOOK = {
  Bash: ["terminal-window", ""], Read: ["file-text", "Leu "], Edit: ["pencil-simple", "Editou "], Write: ["pencil-simple", "Escreveu "],
  MultiEdit: ["pencil-simple", "Editou "], NotebookEdit: ["pencil-simple", "Editou "], Grep: ["magnifying-glass", "Buscou "],
  Glob: ["magnifying-glass", "Procurou "], WebFetch: ["globe", "Abriu "], WebSearch: ["globe", "Pesquisou "],
  TodoWrite: ["list-checks", "Atualizou a lista de tarefas"], AskUserQuestion: ["list-checks", "Perguntou a você"],
  ExitPlanMode: ["list-checks", "Mostrou o plano"],
};
// A command that tests or checks says "passou" without opening.
const CHECKS = /\b(test|tests|check|lint|build|pytest|vitest|jest)\b/;

function knot(kind) { return el("span", "k " + kind); }

// What the agent says. `fin` marks a turn's final answer later (read.js): full text, the rest quieter.
function sayNode(text) {
  const box = el("div", "f");
  const words = el("div", "say");
  words.append(renderMarkdown(text));
  box.append(knot("say"), words);
  box.say = true;
  return box;
}

// ✻ "Trabalhou por 6 min 12 s", in gray (Claude Code's own line at a turn's end).
function starNode(seconds) {
  const box = el("div", "f st");
  box.append(el("span", "star", "✻"), el("span", "say", "Trabalhou por " + duration(seconds)));
  return box;
}

function duration(seconds) {
  const s = Math.max(0, Math.round(seconds));
  if (s < 60) return s + " s";
  const m = Math.floor(s / 60);
  if (m < 60) return m + " min" + (s % 60 ? " " + (s % 60) + " s" : "");
  return Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : "");
}

// One tool: its dot, its line, and the output that opens under it. In a group it is a `g1`.
function toolNode(entry) {
  const [iconName, words] = TOOL_LOOK[entry.name] || ["cursor-click", entry.name + " "];
  const box = el("div", "f tli");
  const line = el("button", "tl");
  line.type = "button";
  // A command with its description reads as words; the command itself shows when it opens.
  const described = entry.name === "Bash" && entry.note;
  const label = described ? entry.note : WHOLE.has(entry.name) ? words.trim() : words + (entry.subject || "");
  line.append(el("span", "ti", ""), el("span", entry.name === "Bash" && !described ? "lb mono" : "lb", label));
  line.firstChild.append(icon(iconName));
  if (entry.added || entry.removed) line.append(el("span", "add", "+" + (entry.added || 0)), el("span", "del", "−" + (entry.removed || 0)));
  line.append(el("span", "st"), icon("caret-right", "car"));
  const out = el("div", "out");
  if (entry.name === "Bash" && entry.subject) out.append(el("span", "c", "$ " + entry.subject));
  for (const [added, text] of entry.diff || []) out.append(el("span", added ? "a" : "d", (added ? "+ " : "- ") + text));
  box.append(knot("run"), line, out);
  box.tool = { entry, state: "run", kind: BUNCHES[entry.name] || null, msg: entry.msg || null };
  box.classList.toggle("empty", !out.childNodes.length);
  return box;
}

// A second tool of the same reply and kind: the line becomes a group, the first tool its first item.
function joinGroup(last, entry) {
  let group = last;
  if (!last.group) {
    group = el("div", "f tli");
    const line = el("button", "tl");
    line.type = "button";
    line.append(el("span", "ti"), el("span", "lb"), el("span", "st"), icon("caret-right", "car"));
    group.append(knot("run"), line, el("div", "grp"));
    group.group = { kind: last.tool.kind, msg: last.tool.msg, items: [] };
    last.replaceWith(group);
    addToGroup(group, last);
  }
  const node = toolNode(entry);
  addToGroup(group, node);
  return node;
}

function addToGroup(group, node) {
  node.className = "g1" + (node.classList.contains("empty") ? " empty" : "");
  node.parentGroup = group;
  group.group.items.push(node);
  group.querySelector(".grp").append(node);
  drawGroup(group);
}

// The group's line: how many, what it did, and its dot from its items (a ring while one runs, red
// when one failed).
function drawGroup(group) {
  const items = group.group.items;
  const entries = items.map((node) => node.tool.entry);
  let words;
  if (group.group.kind === "run") words = "Rodou " + entries.length + " comandos";
  else {
    const reads = entries.filter((one) => one.name === "Read").length;
    const searches = entries.length - reads;
    words = [reads ? "Leu " + reads + (reads > 1 ? " arquivos" : " arquivo") : "",
             searches ? (reads ? "buscou " : "Buscou ") + searches + (searches > 1 ? " vezes" : " vez") : ""].filter(Boolean).join(" e ");
  }
  group.querySelector(":scope > .tl .lb").textContent = words;
  const iconName = group.group.kind === "run" ? "terminal-window" : entries.every((one) => one.name === "Read") ? "file-text" : "magnifying-glass";
  const slot = group.querySelector(":scope > .tl .ti");
  if (slot.dataset.icon !== iconName) { slot.dataset.icon = iconName; slot.replaceChildren(icon(iconName)); }
  const failed = items.filter((node) => node.tool.state === "failed").length;
  const running = items.some((node) => node.tool.state === "run");
  const state = running ? "run" : failed ? "failed" : items.some((node) => node.tool.state === "idle") ? "idle" : "done";
  group.querySelector(":scope > .k").className = "k " + state;
  const status = group.querySelector(":scope > .tl .st");
  status.className = failed ? "st bad" : "st";
  status.textContent = failed ? failed + (failed > 1 ? " falharam" : " falhou") : "";
}

// A tool's output under its line: the diff stays if it had one; the dot and the word say how it ended.
function attachResult(node, entry) {
  if (node.subagent) return endSubCard(node, entry);
  const tool = node.tool;
  tool.state = entry.failed ? "failed" : "done";
  node.querySelector(":scope > .k").className = "k " + tool.state;
  const status = node.querySelector(":scope > .tl .st");
  const checks = tool.entry.name === "Bash" && CHECKS.test(tool.entry.subject || "");
  status.className = entry.failed ? "st bad" : checks ? "st good" : "st";
  status.textContent = entry.failed ? "falhou" : checks ? "passou" : "";
  const out = node.querySelector(":scope > .out");
  if (!(tool.entry.diff || []).length) {
    for (const line of entry.lines || []) out.append(el("span", null, line));
    if (entry.more) out.append(el("span", "more", "+ " + entry.more + " linhas no Mac"));
  }
  node.classList.toggle("empty", !out.childNodes.length);
  if (node.parentGroup) drawGroup(node.parentGroup);
}

// A tool whose result never came (the turn ended, the log cut): neither green nor red.
function settleTool(node) {
  if (!node.tool || node.tool.state !== "run") return;
  node.tool.state = "idle";
  node.querySelector(":scope > .k").className = "k idle";
  if (node.parentGroup) drawGroup(node.parentGroup);
}

// A subagent: a card in the flow with its state inside, where Claude Code draws its star (blue ring
// running, green done, red failed), and no dot outside it (the owner, 2026-12-24).
function subCard(entry) {
  const box = el("div", "f sb");
  const card = el("button", "sa");
  card.type = "button";
  const state = el("span", "ic st");
  state.append(knot("run"));
  const words = el("span", "tx");
  // What it does on the first line, its type with the state on the second: the gray type before the
  // words read as a label stuck on the card (the owner, 2026-12-24: "ficou meio escroto").
  const top = el("span", "a1");
  top.append(el("span", "ad", entry.subject || ""));
  words.append(top, el("span", "a2", "subagente · rodando"));
  card.append(state, words, icon("caret-right", "car"));
  card.addEventListener("click", () => openSubagentByUse(entry.use));
  box.append(card);
  box.subagent = { use: entry.use || null, description: entry.subject || "", ended: null };
  return box;
}

function endSubCard(node, entry) {
  node.subagent.ended = entry.failed ? "failed" : "done";
  drawSubCard(node);
}

// The card from the list the Mac sends (subagents.js) when it has this call, else from the log.
function drawSubCard(node) {
  const known = subagentByUse(node.subagent.use);
  const ended = node.subagent.ended;
  const running = known ? known.running : !ended;
  const state = running ? "run" : ended === "failed" ? "failed" : "done";
  node.querySelector(".ic .k").className = "k " + state;
  node.querySelector(".a1 .ad").textContent = (known && known.description) || node.subagent.description;
  const meta = known ? subagentMeta(known, state) : { run: "rodando", done: "terminou", failed: "falhou" }[state];
  node.querySelector(".a2").textContent = ((known && known.type) || "subagente") + " · " + meta;
}

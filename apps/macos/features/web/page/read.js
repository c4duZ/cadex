// Leitura (plan 43 E, docs/adr/0049-cadex-web-inbox.md): the work of the agent in a terminal as text,
// beside the terminal itself. The Mac reads the session's log and sends its entries (WebReading);
// this draws them: the owner's words as bubbles, the agent's as paragraphs, each tool a line that
// opens to its diff or its output. While reading, the terminal keeps its size on the Mac (no "view"
// is sent), so Claude never reprints the conversation for the phone. Text only, never HTML.
"use strict";

const reader = { pane: "term", choice: new Map(), lastTool: null, since: { edited: false, ranAfter: false, any: false } };

// Tools of a kind that follow one another become one line, "Leu 6 arquivos" or "Rodou 4 comandos",
// as in the approved design: a long session was a wall of single reads and of `sed -i …`
// (a real 25 MB log in the preview, 2026-12-15).
const BUNCHES = { Read: "look", Grep: "look", Glob: "look", Bash: "run" };
// Tools whose line says it all: the subject would repeat it.
const WHOLE = new Set(["TodoWrite", "AskUserQuestion", "ExitPlanMode"]);
const EDITING = new Set(["Edit", "Write", "MultiEdit", "NotebookEdit"]);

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
  seg.dataset.on = pane;
  seg.querySelectorAll("button").forEach((button) => button.classList.toggle("on", button.dataset.pane === pane));
  $("term").classList.toggle("reading", pane === "read");
  if (pane === "read") {
    if (before === "term") { hideKeyboard(); send({ type: "leave" }); }
    $("outbox").replaceChildren(...outbox.items.filter((item) => item.terminal === term.id).map((item) => item.node));
    send({ type: "read", terminal: term.id });
    drawReadState();
  } else {
    if (before === "read") send({ type: "unread" });
    measure();
    sendView(true);
  }
}

// Coming back (a reconnect, the page in front again): ask again for what the pane shows.
function resumePane() {
  if (!term.id) return;
  if (reader.pane === "read") send({ type: "read", terminal: term.id }); else sendView(true);
}

function leaveReading() {
  if (reader.pane === "read") send({ type: "unread" });
  reader.pane = "term";
  $("term").classList.remove("reading");
}

function drawTranscript(message) {
  if (message.terminal !== term.id) return;
  const list = $("read-list");
  const pinned = atReadEnd();
  if (message.full) { list.replaceChildren(); reader.lastTool = null; reader.since = { edited: false, ranAfter: false, any: false }; }
  $("read-none").hidden = !message.none;
  const fresh = !message.full;
  for (const entry of message.entries) drawEntry(list, entry, fresh);
  dropDelivered(message.entries);
  drawSuggestions(findTerminal(term.id) || {});
  if (pinned || message.full) toReadEnd();
}

function atReadEnd() {
  const box = $("read");
  return box.scrollHeight - box.scrollTop - box.clientHeight < 60;
}

function toReadEnd() { const box = $("read"); box.scrollTop = box.scrollHeight; }

function drawEntry(list, entry, fresh) {
  noteSince(entry);
  const kind = entry.k === "tool" && BUNCHES[entry.name];
  if (kind) {
    const last = list.lastElementChild;
    if (last && last.bunch && last.bunchKind === kind) return addToBunch(last, entry);
  }
  let node = null;
  if (entry.k === "me") node = el("div", "me", entry.text);
  else if (entry.k === "say") node = sayNode(entry.text);
  else if (entry.k === "tool") node = toolNode(entry);
  else if (entry.k === "result") return attachResult(entry);
  if (!node) return;
  reader.lastTool = entry.k === "tool" ? node : null;
  if (kind) { node.bunch = [entry]; node.bunchKind = kind; }
  if (fresh && !matchMedia("(prefers-reduced-motion: reduce)").matches) node.classList.add("arrive");
  list.append(node);
}

// The agent's words: paragraphs, lists and code blocks, `code` and **bold** inline, all as text.
function sayNode(text) {
  const box = el("div", "say");
  const lines = text.split("\n");
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    if (line.startsWith("```")) {
      const code = [];
      for (i++; i < lines.length && !lines[i].startsWith("```"); i++) code.push(lines[i]);
      box.append(el("pre", "code", code.join("\n")));
      i++;
    } else if (/^\s*([-*]|\d+\.)\s/.test(line)) {
      const list = el("ul");
      for (; i < lines.length && /^\s*([-*]|\d+\.)\s/.test(lines[i]); i++) {
        const item = el("li");
        inline(item, lines[i].replace(/^\s*([-*]|\d+\.)\s/, ""));
        list.append(item);
      }
      box.append(list);
    } else if (line.trim()) {
      const para = [];
      for (; i < lines.length && lines[i].trim() && !lines[i].startsWith("```") && !/^\s*([-*]|\d+\.)\s/.test(lines[i]); i++) para.push(lines[i]);
      const p = el("p");
      inline(p, para.join(" ").replace(/^#+\s*/, ""));
      box.append(p);
    } else i++;
  }
  return box;
}

function inline(node, text) {
  for (const part of text.split(/(`[^`]+`|\*\*[^*]+\*\*)/)) {
    if (!part) continue;
    if (part.startsWith("`") && part.endsWith("`") && part.length > 2) node.append(el("code", null, part.slice(1, -1)));
    else if (part.startsWith("**") && part.endsWith("**") && part.length > 4) node.append(el("strong", null, part.slice(2, -2)));
    else node.append(document.createTextNode(part));
  }
}

const TOOL_LOOK = {
  Bash: ["terminal-window", ""], Read: ["file-text", "Leu "], Edit: ["pencil-simple", ""], Write: ["pencil-simple", "Escreveu "],
  MultiEdit: ["pencil-simple", ""], NotebookEdit: ["pencil-simple", ""], Grep: ["magnifying-glass", "Buscou "],
  Glob: ["magnifying-glass", "Procurou "], WebFetch: ["globe", "Abriu "], WebSearch: ["globe", "Pesquisou "],
  TodoWrite: ["list-checks", "Atualizou a lista de tarefas"], AskUserQuestion: ["list-checks", "Perguntou a você"], ExitPlanMode: ["list-checks", "Mostrou o plano"], Task: ["sparkle", "Subagente: "], Agent: ["sparkle", "Subagente: "],
};

// One line per tool, closed: what it did; open: the diff, or what it gave back.
function toolNode(entry) {
  const [iconName, words] = TOOL_LOOK[entry.name] || ["sparkle", entry.name + " "];
  const box = el("div", "tool");
  box.dataset.name = entry.name;
  box.dataset.subject = entry.subject || "";
  const head = el("button", "tool-head");
  head.type = "button";
  // A command with its description reads as words; the command itself shows when it opens.
  const described = entry.name === "Bash" && entry.note;
  const label = el("span", entry.name === "Bash" && !described ? "tool-label mono" : "tool-label",
                   described ? entry.note : WHOLE.has(entry.name) ? words : words + (entry.subject || ""));
  head.append(icon(iconName), label);
  if (entry.added || entry.removed) head.append(el("span", "added", "+" + entry.added), el("span", "removed", "−" + entry.removed));
  head.append(icon("caret-right", "chevron"));
  const body = el("div", "tool-body");
  const inner = el("div", "tool-inner");
  if (described) inner.append(el("p", "cmd", "$ " + entry.subject));
  for (const [added, text] of entry.diff || []) inner.append(el("p", added ? "plus" : "minus", (added ? "+ " : "- ") + text));
  body.append(inner);
  head.addEventListener("click", () => box.classList.toggle("open"));
  box.append(head, body);
  return box;
}

// The next tool of the same kind joins the line before: it says how many, and opens to the list.
function addToBunch(box, entry) {
  box.bunch.push(entry);
  box.dataset.subject = entry.subject || "";
  reader.lastTool = box;
  const all = box.bunch;
  let words;
  if (box.bunchKind === "run") words = "Rodou " + all.length + " comandos";
  else {
    const reads = all.filter((one) => one.name === "Read").length;
    const searches = all.length - reads;
    words = [reads ? "Leu " + reads + (reads > 1 ? " arquivos" : " arquivo") : "",
             searches ? (reads ? "buscou " : "Buscou ") + searches + (searches > 1 ? " vezes" : " vez") : ""].filter(Boolean).join(" e ");
  }
  const label = box.querySelector(".tool-label");
  label.textContent = words;
  label.classList.remove("mono");
  box.querySelector(".tool-head > .icon").replaceWith(icon(box.bunchKind === "run" ? "terminal-window" : "magnifying-glass"));
  box.classList.remove("empty");
  box.querySelector(".tool-inner").replaceChildren(...all.map((one) => el("p", one.note ? "item" : "out", one.note || one.subject || one.name)));
}

// What the agent did since the owner last wrote, for the suggestions (compose.js).
function noteSince(entry) {
  const since = reader.since;
  if (entry.k === "me") { reader.since = { edited: false, ranAfter: false, any: false }; return; }
  since.any = true;
  if (entry.k !== "tool") return;
  if (EDITING.has(entry.name)) { since.edited = true; since.ranAfter = false; }
  else if (entry.name === "Bash" && since.edited) since.ranAfter = true;
}

// A tool's output goes under its line: the diff stays if it had one; a failure marks the line. A
// command says how it ended, "passou" or "falhou", without opening (the approved design).
function attachResult(entry) {
  const tool = reader.lastTool;
  reader.lastTool = null;
  if (!tool) return;
  if (entry.failed) tool.classList.add("failed");
  const checks = tool.dataset.name === "Bash" && /\b(test|tests|check|lint|build|pytest|vitest|jest)\b/.test(tool.dataset.subject || "");
  // One word per line: a failure anywhere in a bunch wins over a check that passed before it.
  const had = tool.querySelector(".status");
  if (entry.failed || (checks && !had)) {
    if (had) had.remove();
    const status = el("span", entry.failed ? "status bad" : "status good", entry.failed ? "falhou" : "passou");
    tool.querySelector(".tool-head .chevron").before(status);
  }
  if (tool.bunch && tool.bunch.length > 1) return;
  const inner = tool.querySelector(".tool-inner");
  if (inner.querySelector(":scope > :not(.cmd)")) return;
  for (const line of entry.lines || []) inner.append(el("p", "out", line));
  if (entry.more) inner.append(el("p", "more", "+ " + entry.more + " linhas no Mac"));
  if (!inner.children.length) tool.classList.add("empty");
}

// What the agent does now, at the end of the text, from the home; and its field (compose.js).
function drawReadState() {
  if (!term.id) return;
  const found = findTerminal(term.id) || {};
  const live = $("read-live");
  live.hidden = found.state !== "working";
  $("read-live-words").textContent = found.doing || "Trabalhando…";
  drawComposer(found);
}

function setupReading() {
  $("seg").querySelectorAll("button").forEach((button) => button.addEventListener("click", () => {
    if (!term.id || reader.pane === button.dataset.pane) return;
    reader.choice.set(term.id, button.dataset.pane);
    enterPane(button.dataset.pane);
  }));
  const ring = el("span", "ring small");
  ring.dataset.state = "working";
  $("read-live").prepend(ring);
  setupComposer();
}

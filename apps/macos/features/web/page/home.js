// Início (docs/spec/web.md; plan 43 B, docs/adr/0049-cadex-web-inbox.md): the inbox of the agents'
// work. On top what needs the owner (cards.js), then the agents working and the ones that finished
// unseen, each saying what it does and for how long, then the projects. The Mac sends the whole
// screen ("home") when something changed; the rows already drawn are kept and updated in place, so a
// tap is never lost to a redraw and a row can move to its new place. Every name is set as text,
// never as HTML: a terminal's title is whatever the program in it chose.
"use strict";

const STATE_WORDS = { working: "trabalhando", needs: "esperando você", done: "terminou", failed: "falhou", idle: "parado" };

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function ago(seconds) {
  const passed = Math.max(0, Date.now() / 1000 - seconds);
  if (passed < 60) return "agora";
  if (passed < 3600) return Math.floor(passed / 60) + " min";
  if (passed < 86400) return Math.floor(passed / 3600) + " h";
  return Math.floor(passed / 86400) + " d";
}

function drawHome(home) {
  state.home = home;
  const calmIcon = $("needs-calm-icon");
  if (calmIcon) calmIcon.replaceWith(icon("check"));
  if (term.id) drawTermState();
  const push = pushCard();
  $("push-slot").replaceChildren(...(push ? [push] : []));
  drawCards(home.waiting);
  const agents = home.projects.flatMap((project) => project.terminals.map((terminal) => ({ terminal, project })));
  const working = agents.filter(({ terminal }) => terminal.state === "working");
  const finished = agents.filter(({ terminal }) => terminal.state === "done" && terminal.unseen);
  drawSection("working", working);
  drawSection("finished", finished);
  drawProjects(home.projects);
  $("home-empty").hidden = home.projects.length > 0;
  drawBadge(home.waiting.length);
  if (state.openAfterHome && openById(state.openAfterHome)) { state.openAfterHome = null; return; }
  if (state.focusRequest) { focusRequest(state.focusRequest); return; }
  if (state.view !== "term" && state.view !== "viewer") show("home");
}

// Keeps `box`'s children in step with `items`: a node per key, made once, updated after, moved only
// when its place changed, removed when its item went (unless it is still leaving, cards.js).
function syncList(box, items, keyOf, make, update) {
  const old = new Map([...box.children].map((node) => [node.dataset.key, node]));
  const keys = new Set(items.map(keyOf));
  let place = box.firstElementChild;
  for (const item of items) {
    const key = keyOf(item);
    // A node still leaving keeps its place while it goes.
    while (place && place.dataset.leaving && !keys.has(place.dataset.key)) place = place.nextElementSibling;
    let node = old.get(key);
    if (node) old.delete(key); else { node = make(item); node.dataset.key = key; }
    update(node, item);
    if (node !== place) box.insertBefore(node, place); else place = place.nextElementSibling;
  }
  for (const node of old.values()) if (!node.dataset.leaving) node.remove();
}

function drawSection(name, agents) {
  const section = $("home-" + name);
  section.hidden = agents.length === 0;
  syncList(section.querySelector(".rows"), agents, ({ terminal }) => terminal.id, makeAgentRow, updateAgentRow);
}

function makeAgentRow() {
  const row = el("button", "agent-row");
  row.type = "button";
  row.append(el("span", "ring"), el("span", "text"), icon("caret-right", "chevron"));
  row.querySelector(".text").append(el("span", "line1"), el("span", "line2"));
  row.querySelector(".line1").append(el("span", "name"), el("span", "where"));
  row.addEventListener("click", () => openTerminal(row.terminal, row.projectName));
  return row;
}

function updateAgentRow(row, { terminal, project }) {
  row.terminal = terminal;
  row.projectName = project.name;
  const ring = row.querySelector(".ring");
  // Only a new state redraws the ring: the redraw every 30 s replayed the check's entrance (2026-12-15).
  if (ring.dataset.state !== (terminal.state || "")) {
    ring.dataset.state = terminal.state || "";
    ring.replaceChildren(...(terminal.state === "done" ? [icon("check")] : []));
  }
  row.querySelector(".name").textContent = terminal.name;
  row.querySelector(".where").textContent = project.name;
  row.querySelector(".line2").textContent = doingWords(terminal);
  row.classList.toggle("unseen", !!terminal.unseen);
}

// "rodando os testes · 3 min": what the agent says it does, else its state, and since when.
function doingWords(terminal) {
  const words = terminal.doing || STATE_WORDS[terminal.state] || terminal.note || "shell";
  return terminal.since ? words + " · " + ago(terminal.since) : words;
}

// The projects, each a row that opens to its terminals and its two buttons. Open ones stay open
// across updates (state.openProjects); with a single project it starts open.
function drawProjects(projects) {
  if (!state.openProjects) state.openProjects = new Set(projects.length === 1 ? [projects[0].id] : []);
  syncList($("project-list"), projects, (project) => project.id, makeProject, updateProject);
}

function makeProject() {
  const box = el("section", "project");
  const head = el("button", "project-head");
  head.type = "button";
  head.append(el("span", "mark"), el("span", "text"), icon("caret-down", "chevron"));
  head.querySelector(".text").append(el("span", "line1"), el("span", "line2"));
  head.addEventListener("click", () => {
    const id = box.dataset.key;
    if (state.openProjects.has(id)) state.openProjects.delete(id); else state.openProjects.add(id);
    box.classList.toggle("open", state.openProjects.has(id));
  });
  const body = el("div", "project-body");
  const inner = el("div", "project-inner");
  inner.append(el("div", "terminals"), el("div", "project-actions"));
  body.append(inner);
  box.append(head, body);
  return box;
}

function updateProject(box, project) {
  box.classList.toggle("open", state.openProjects.has(project.id));
  const mark = box.querySelector(".mark");
  mark.textContent = project.emoji || (project.name[0] || "?").toUpperCase();
  mark.style.background = project.tint ? project.tint + "33" : "";
  mark.style.color = project.tint || "";
  box.querySelector(".project-head .line1").textContent = project.name;
  const agents = project.terminals.filter((terminal) => terminal.state).length;
  const waiting = project.terminals.filter((terminal) => terminal.state === "needs").length;
  const count = project.terminals.length;
  box.querySelector(".project-head .line2").textContent = !count ? "nenhum terminal aberto"
    : waiting ? waiting + (waiting > 1 ? " esperando você" : " esperando você") + " · " + count + (count > 1 ? " terminais" : " terminal")
    : count + (count > 1 ? " terminais" : " terminal") + (agents ? " · " + agents + (agents > 1 ? " agentes" : " agente") : "");
  syncList(box.querySelector(".terminals"), project.terminals, (terminal) => terminal.id, makeTerminalRow,
           (row, terminal) => updateTerminalRow(row, terminal, project));
  const actions = box.querySelector(".project-actions");
  if (!actions.children.length) {
    actions.append(newButton("Novo terminal", "terminal-window", "project.new-terminal", box),
                   newButton("Novo Claude", "sparkle", "project.new-claude", box));
  }
  box.project = project;
}

function makeTerminalRow() {
  const row = el("button", "terminal-row");
  row.type = "button";
  row.append(el("span", "dot"), el("span", "name"), el("span", "note"));
  row.addEventListener("click", () => openTerminal(row.terminal, row.projectName));
  return row;
}

function updateTerminalRow(row, terminal, project) {
  row.terminal = terminal;
  row.projectName = project.name;
  const dot = row.querySelector(".dot");
  dot.dataset.state = terminal.state || "";
  dot.setAttribute("aria-label", STATE_WORDS[terminal.state] || "shell");
  row.querySelector(".name").textContent = terminal.name;
  row.querySelector(".note").textContent = terminal.note || (terminal.state && terminal.since ? ago(terminal.since) : "");
}

function newButton(label, iconName, command, box) {
  const button = el("button", "new");
  button.type = "button";
  button.append(icon(iconName), el("span", null, label));
  button.addEventListener("click", () => {
    const project = box.project;
    button.disabled = true;
    state.pendingRun = { button, name: project.name, claude: command === "project.new-claude" };
    send({ type: "run", command, project: project.id });
  });
  return button;
}

function ran(message) {
  const pending = state.pendingRun;
  state.pendingRun = null;
  if (pending) pending.button.disabled = false;
  if (!message.ok) return toast("Não abriu: " + (message.error || "erro no Mac"));
  // The new tab, entered at once: it is what the owner asked for.
  if (message.terminal && pending) openTerminal({ id: message.terminal, name: pending.claude ? "claude" : "Terminal" }, pending.name);
  else toast((pending && pending.claude ? "Claude aberto" : "Terminal aberto") + " no Mac");
}

function toast(words) {
  const node = $("toast");
  node.textContent = words;
  node.hidden = false;
  clearTimeout(state.toastTimer);
  state.toastTimer = setTimeout(() => { node.hidden = true; }, 3000);
}

// The minutes in the rows go on while nothing else changes.
setInterval(() => { if (state.home && state.view === "home") drawHome(state.home); }, 30000);

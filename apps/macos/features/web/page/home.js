// Início (docs/spec/web.md; plan 44 C, the approved design docs/design/web-v2/index.html): the Mac
// sidebar's rows on the phone. Each row is a knot on a thread at the left (needs, working breathing,
// done, failed red), the name, the project in a column of its own, and under them what the agent
// does, asks or said last. On top what needs the owner (cards.js), then Trabalhando, Terminou (done
// and failed unseen, the most recent first) and the projects. The Mac sends the whole screen ("home")
// when something changed; the rows already drawn are kept and changed in place (syncList), so a tap
// is never lost to a redraw. Every name is set as text, never as HTML.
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

// "Terminou há 4 min", "Terminou agora".
function agoWords(prefix, seconds) {
  if (!seconds) return prefix;
  const words = ago(seconds);
  return words === "agora" ? prefix + " agora" : prefix + " há " + words;
}

// A live home from the Mac (`restored` false) or the one kept on the phone (saved.js).
function drawHome(home, restored) {
  state.home = home;
  if (!restored) state.live = true;
  if (term.id) drawTermState();
  const push = pushCard();
  $("push-slot").replaceChildren(...(push ? [push] : []));
  drawCards(home.waiting);
  const agents = home.projects.flatMap((project) => project.terminals.map((terminal) => ({ terminal, project })));
  const working = agents.filter(({ terminal }) => terminal.state === "working");
  // What ended and the owner has not opened, a failure too, the most recent first (plan 44, the owner, 2026-12-24).
  const finished = agents.filter(({ terminal }) => (terminal.state === "done" || terminal.state === "failed") && terminal.unseen)
    .sort((a, b) => (b.terminal.since || 0) - (a.terminal.since || 0));
  drawSection("working", working);
  drawSection("finished", finished);
  drawProjects(home.projects);
  $("home-empty").hidden = home.projects.length > 0 || !state.live;
  drawConn();
  if (restored) return;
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
  section.querySelector(".n").textContent = agents.length ? String(agents.length) : "";
  syncList(section.querySelector(".list"), agents, ({ terminal }) => terminal.id, () => makeRow(),
           (row, { terminal, project }) => fillAgentRow(row, terminal, project, true));
}

// One row: knot, name, project column, second line. Its parts are made once; `fillRow` changes them
// only when what they say changed (a row rebuilt under the finger lost the tap).
function makeRow(tag) {
  const row = el(tag || "button", "it");
  if (row.tagName === "BUTTON") row.type = "button";
  const line1 = el("span", "l1");
  line1.append(el("span", "nm"));
  row.append(el("span", "k"), line1, el("span", "l2"));
  row.addEventListener("click", () => { if (row.onOpen) row.onOpen(); });
  return row;
}

// parts: strings, or [className, text] for a piece in its own look (the command in mono, a failure).
function fillRow(row, { knot, name, project, parts, ask, unseen }) {
  const sign = JSON.stringify([knot, name, project && [project.id, project.name, project.picture ? 1 : 0, project.tint, project.emoji], parts, ask, unseen]);
  if (row.dataset.sign === sign) return;
  row.dataset.sign = sign;
  row.querySelector(".k").className = "k " + (knot || "nil");
  row.querySelector(".nm").textContent = name;
  row.classList.toggle("unseen", !!unseen);
  const line1 = row.querySelector(".l1");
  const column = line1.querySelector(".pj");
  if (column) column.remove();
  if (project) {
    const pj = el("span", "pj");
    // A subagent's row in the sheet has its type there, with no face.
    if (project.face !== false) pj.append(avatar(project));
    pj.append(el("span", null, project.name));
    line1.append(pj);
  }
  const line2 = row.querySelector(".l2");
  line2.className = ask ? "l2 ask" : "l2";
  line2.hidden = !parts || !parts.length;
  line2.replaceChildren(...(parts || []).map((part) => typeof part === "string" ? document.createTextNode(part) : el("span", part[0], part[1])));
}

function fillAgentRow(row, terminal, project, withProject) {
  row.onOpen = () => openTerminal(terminal, project.name);
  fillRow(row, { knot: terminal.state, name: terminal.name, project: withProject ? project : null, parts: rowWords(terminal),
                 ask: terminal.state === "needs", unseen: terminal.unseen });
}

// What a row says under its name, as the approved design: what it does and since when, the shell's
// command in mono, the last sentence of one that finished, why one failed.
function rowWords(t) {
  const since = t.since ? " · " + ago(t.since) : "";
  switch (t.state) {
    case "working":
      if (t.command && !t.claude) return [["mono", t.command], since];
      return [(t.doing || "Trabalhando") + since];
    case "needs": return [(t.ask || t.doing || "Esperando você") + since];
    case "done": return [agoWords("Terminou", t.since) + (t.last ? " · " + t.last : "")];
    case "failed": return [["bad", agoWords("Falhou", t.since)], (t.doing || t.last) ? " · " + (t.doing || t.last) : ""];
    case "idle": return [agoWords("Parado", t.since)];
    default: return t.command ? [["mono", t.command], since] : [];
  }
}

// A project's face: its picture, else its emoji or two letters on its color (WorkSidebar.initials).
function avatar(project, large) {
  const face = el("span", large ? "av large" : "av");
  face.setAttribute("aria-hidden", "true");
  if (typeof project.picture === "string" && /^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/.test(project.picture)) {
    face.style.backgroundImage = 'url("' + project.picture + '")';
    return face;
  }
  face.textContent = project.emoji || initials(project.name);
  if (themeColor(project.tint)) { face.style.background = project.tint; face.style.color = inkOn(project.tint); }
  return face;
}

function initials(name) {
  const words = String(name || "").split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  if (words.length >= 2) return (words[0][0] + words[1][0]).toUpperCase();
  const letters = String(name || "").replace(/[^\p{L}\p{N}]/gu, "");
  return letters ? letters.slice(0, 2).toUpperCase() : "•";
}

// The Mac's name and how the link is, at the title's right (the approved design): "atualizando" while
// it connects, "Sem o Mac há N s" in amber only after a real failure (app.js, linkWords).
function drawConn() {
  const box = $("conn");
  const words = linkWords();
  const sign = words.kind + words.text;
  if (box.dataset.sign === sign) return;
  box.dataset.sign = sign;
  box.className = "mac " + words.kind;
  box.replaceChildren(el("span", words.kind === "busy" ? "spin" : "d"), el("span", "mac-name", words.text));
  $("home-needs").classList.toggle("off", words.kind === "off");
}

// The projects, each a row that opens to its terminals and its two buttons. Open ones stay open
// across updates (state.openProjects); with a single project it starts open.
function drawProjects(projects) {
  if (!state.openProjects) state.openProjects = new Set(projects.length === 1 ? [projects[0].id] : []);
  syncList($("project-list"), projects, (project) => project.id, makeProject, updateProject);
}

function makeProject() {
  const box = el("div", "project");
  const head = el("button", "pr");
  head.type = "button";
  head.append(el("span", "av-slot"), el("span", "pn"), el("span", "beads"), icon("caret-right", "car"));
  head.addEventListener("click", () => {
    const id = box.dataset.key;
    if (!box.project || !box.project.terminals.length) return;
    if (state.openProjects.has(id)) state.openProjects.delete(id); else state.openProjects.add(id);
    updateProject(box, box.project);
  });
  const kids = el("div", "kids");
  const actions = el("div", "pacts");
  actions.append(newButton("Novo terminal", "terminal-window", "project.new-terminal", box),
                 newButton("Novo Claude", "sparkle", "project.new-claude", box));
  box.append(head, kids, actions);
  return box;
}

function updateProject(box, project) {
  box.project = project;
  const count = project.terminals.length;
  const open = count > 0 && state.openProjects.has(project.id);
  const head = box.querySelector(".pr");
  head.classList.toggle("open", open);
  head.classList.toggle("rest", count === 0);
  head.setAttribute("aria-expanded", String(open));
  const face = JSON.stringify([project.picture ? project.picture.length : 0, project.tint, project.emoji, project.name]);
  if (head.dataset.face !== face) { head.dataset.face = face; head.querySelector(".av-slot").replaceChildren(avatar(project, true)); }
  head.querySelector(".pn").textContent = project.name;
  // Folded, one knot per terminal (the Mac's beads); open, the terminals on the thread.
  const beads = open ? [] : project.terminals.slice(0, 6).map((t) => "k " + (t.state || "nil"));
  const holder = head.querySelector(".beads");
  if (holder.dataset.sign !== beads.join()) { holder.dataset.sign = beads.join(); holder.replaceChildren(...beads.map((c) => el("span", c))); }
  head.querySelector(".car").style.visibility = count ? "" : "hidden";
  const kids = box.querySelector(".kids");
  kids.hidden = !open;
  syncList(kids, open ? project.terminals : [], (terminal) => terminal.id, () => makeRow(),
           (row, terminal) => fillAgentRow(row, terminal, project, false));
  // Open, or a project with nothing open, the two buttons under it.
  box.querySelector(".pacts").hidden = !(open || count === 0);
}

function newButton(label, iconName, command, box) {
  const button = el("button", "np");
  button.type = "button";
  button.append(icon(iconName), el("span", null, label));
  button.addEventListener("click", () => {
    const project = box.project;
    button.disabled = true;
    state.pendingRun = { button, name: project.name, claude: command === "project.new-claude" };
    if (!send({ type: "run", command, project: project.id })) { button.disabled = false; state.pendingRun = null; }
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
setInterval(() => { if (state.home && state.view === "home") drawHome(state.home, !state.live); }, 30000);

// The page opens on Início at once, never a blank or a "Conectando" screen: the home kept on the
// phone, or the empty sections, with "Conferindo os pedidos no Mac…" until the Mac answers.
function startHome() {
  state.view = "home";
  if (!state.home) drawCards([]);
  drawLink();
}

// Projetos (docs/spec/web.md, plan 41 B): the projects in the Mac's order,
// each terminal open in them with its state, and who waits for the owner.
// The Mac sends the whole screen ("home") when something changed; this only
// draws it. Every name is set as text, never as HTML: a terminal's title is
// whatever the program in it chose.
"use strict";

const STATE_WORDS = { working: "trabalhando", needs: "esperando você", done: "pronto", failed: "falhou", idle: "parado" };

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
  return Math.floor(passed / 3600) + " h";
}

function drawHome(home) {
  state.home = home;
  if (term.id) drawTermState();
  const root = $("home");
  root.replaceChildren();
  const card = pushCard();
  if (card) root.append(card);
  if (home.waiting.length) {
    root.append(el("h2", "group-title", "Esperando você"));
    for (const item of home.waiting) {
      // A tap goes to the terminal where the agent asks (the spec's "chegar neles com um toque"): the
      // card was a plain box and did nothing (2026-12-15).
      const card = el(item.terminal ? "button" : "div", "waiting");
      if (item.terminal) {
        card.type = "button";
        card.addEventListener("click", () => { if (!openById(item.terminal)) toast("Esse terminal não está mais aberto no Mac"); });
      }
      const top = el("span", "who", item.who + " · " + item.project + " · " + ago(item.since));
      card.append(top, el("span", "ask", item.ask));
      root.append(card);
    }
  }
  root.append(el("h2", "group-title", "Projetos"));
  for (const project of home.projects) root.append(drawProject(project));
  if (!home.projects.length) root.append(el("p", "nothing", "Nenhum projeto aberto no Mac."));
  if (state.openAfterHome && openById(state.openAfterHome)) { state.openAfterHome = null; return; }
  if (state.view !== "term" && state.view !== "viewer") show("home");
}

function drawProject(project) {
  const box = el("section", "project");
  const head = el("div", "project-head");
  head.append(el("span", "project-name", project.name),
              newButton("+ Terminal", "project.new-terminal", project), newButton("+ Claude", "project.new-claude", project));
  box.append(head);
  for (const terminal of project.terminals) {
    const row = el("button", "terminal");
    row.type = "button";
    row.addEventListener("click", () => openTerminal(terminal, project.name));
    const dot = el("span", "dot");
    if (terminal.state) dot.dataset.state = terminal.state;
    dot.setAttribute("aria-label", STATE_WORDS[terminal.state] || "shell");
    row.append(dot, el("span", "name", terminal.name));
    if (terminal.note) row.append(el("span", "note", terminal.note));
    box.append(row);
  }
  if (!project.terminals.length) box.append(el("p", "nothing", "Nenhum terminal aberto."));
  return box;
}

function newButton(label, command, project) {
  const button = el("button", "new", label);
  button.type = "button";
  button.addEventListener("click", () => {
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

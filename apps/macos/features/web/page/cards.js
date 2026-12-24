// "Precisa de você" (plan 43 B and 44 C; docs/adr/0049-cadex-web-inbox.md, the approved design
// docs/design/web-v2/index.html): each request is a row on the thread, the agent's name and project,
// what it asks, and under it what answers it there. A permission whose hook waits shows the whole
// command and Negar | Permitir; a question its options and "Abrir a conversa"; a terminal that needs
// the owner with no card ("blocked") has Abrir, which goes to its terminal. Permitir is always a
// button, never a gesture. Answered, the request says so in its place, shrinks and goes.
"use strict";

// Answered here a moment ago: the Mac's next home may still list it (a question's card goes once the
// agent reports again). For 10 s it is not drawn back; a later request may reuse a terminal's id.
const answeredAt = new Map();

function drawCards(all) {
  const now = Date.now();
  const waiting = all.filter((item) => !(now - (answeredAt.get(item.id) || 0) < 10000));
  const leaving = [...$("card-list").querySelectorAll(".rq[data-leaving]")].length;
  // Before the first home of the Mac nothing is known: never "Nada esperando você" then, which said
  // something false at every opening (the owner, 2026-12-24), nor for the home kept on the phone.
  const calm = $("needs-calm");
  calm.hidden = waiting.length + leaving > 0 && state.live;
  if (!calm.hidden) {
    const sign = state.live ? "calm" : "busy";
    if (calm.dataset.sign !== sign) {
      calm.dataset.sign = sign;
      calm.replaceChildren(state.live ? icon("check") : el("span", "spin"),
                           el("span", null, state.live ? "Nada esperando você" : "Conferindo os pedidos no Mac…"));
    }
  }
  $("needs-count").textContent = state.live && waiting.length ? String(waiting.length) : "";
  syncList($("card-list"), state.live ? waiting : [], (item) => item.id || item.terminal || item.ask, makeCard, updateCard);
}

function makeCard() {
  const card = el("div", "rq");
  const head = makeRow("div");
  head.classList.add("rq-head");
  card.append(head, el("div", "req"));
  return card;
}

// The request's terminal and project in the home, for its name and face.
function requestPlace(item) {
  for (const project of (state.home ? state.home.projects : [])) {
    const terminal = project.terminals.find((t) => t.id === item.terminal);
    if (terminal) return { terminal, project };
  }
  return { terminal: null, project: { id: item.project, name: item.project } };
}

function updateCard(card, item) {
  card.item = item;
  const { terminal, project } = requestPlace(item);
  const blocked = item.kind === "blocked";
  const question = item.kind === "question";
  const head = card.querySelector(".rq-head");
  const words = (question ? item.title || item.ask : item.ask) + (item.since ? " · " + ago(item.since) : "");
  fillRow(head, { knot: "needs", name: terminal ? terminal.name : item.who, project, parts: [words], ask: true });
  card.classList.toggle("blocked", blocked);
  // A blocked terminal: the whole row opens it, with Abrir on its second line.
  if (blocked) {
    head.onOpen = () => openRequestTerminal(card, "term");
    if (!head.querySelector(".go")) head.append(el("span", "go", "Abrir"));
    head.setAttribute("role", "button");
    head.tabIndex = 0;
  }
  head.classList.toggle("has-go", blocked);
  const body = card.querySelector(".req");
  body.hidden = blocked;
  if (blocked || card.dataset.answering || card.dataset.leaving) return;
  const permission = !question;
  // Made once per shape: a home arriving mid-tap must not replace the buttons.
  const shape = permission ? (item.canAnswer ? "allow:" + item.detail : "open") : (item.options || []).join("\u0001") || "open";
  if (body.dataset.shape === shape) return;
  body.dataset.shape = shape;
  body.replaceChildren(...requestBody(card, item, permission));
}

function requestBody(card, item, permission) {
  const parts = [];
  if (permission) {
    const tag = el("span", "tag", permissionWords(item));
    const risk = riskWords(item.detail || "");
    parts.push(tag);
    if (risk) parts.push(el("span", "tag risk", risk));
    if (item.detail) parts.push(el("pre", "cmd", item.detail));
  }
  if (permission && item.canAnswer) {
    const pair = el("div", "pair");
    pair.append(answerButton(card, "Negar", "ans no", "deny", null, "Negado"),
                answerButton(card, "Permitir", "ans yes", "approve", null, "Permitido"));
    return [...parts, pair];
  }
  const options = permission ? [] : (item.options || []);
  if (options.length) {
    const list = el("div", "opts");
    list.append(...options.map((option, index) => answerButton(card, option, "opt", "answer", index, "Respondido: " + option)));
    parts.push(list);
  }
  // With options, leaving for the conversation is a link under them, never one of the answers.
  const open = el("button", options.length ? "open-link" : "open-solo");
  open.type = "button";
  open.append(el("span", null, options.length ? "Abrir a conversa" : "Abrir o terminal"));
  if (options.length) open.append(icon("caret-right"));
  open.addEventListener("click", () => openRequestTerminal(card, options.length ? null : "term"));
  return [...parts, open];
}

// Into the request's terminal: "term" opens its Terminal pane (Abrir), else the pane it opens in.
function openRequestTerminal(card, pane) {
  const id = card.item && card.item.terminal;
  if (pane && id) reader.choice.set(id, pane);
  if (!id || !openById({ terminal: id })) toast("Esse terminal não está mais aberto no Mac");
}

function permissionWords(item) {
  if (item.title === "Bash") return "Rodar no terminal";
  return item.title ? "Usar " + item.title : "Permitir";
}

// What a command does past this Mac or past undoing, said beside the title: Permitir goes from the
// phone for those too (ADR 0049), and the command alone asks for reading.
function riskWords(command) {
  if (/\brm\s+-\w*[rf]|\bgit\s+(reset\s+--hard|clean\s+-\w*f)|\bdrop\s+(table|database)\b/i.test(command)) return "Apaga";
  if (/\bgit\s+push\b|\bdeploy\b|\bnpm\s+publish\b|\bgh\s+(pr|release)\s+create\b/i.test(command)) return "Sai do Mac";
  if (/\bsudo\b|--force\b/.test(command)) return "Forçado";
  return "";
}

function answerButton(card, label, className, action, option, done) {
  const button = el("button", className);
  button.type = "button";
  button.append(el("span", null, label));
  button.addEventListener("click", () => {
    if (card.dataset.answering) return;
    card.dataset.answering = "1";
    card.done = done;
    card.querySelectorAll(".req button").forEach((b) => { b.disabled = true; });
    button.classList.add("pressed");
    const message = { type: "request", action, id: card.item.id };
    if (option !== null) message.option = option;
    if (!send(message)) { delete card.dataset.answering; card.querySelectorAll(".req button").forEach((b) => { b.disabled = false; }); }
  });
  return button;
}

// The Mac's word on an answer: done, the request confirms and leaves; refused, it says why and
// the buttons come back.
function answered(message) {
  const card = [...$("card-list").children].find((node) => node.item && node.item.id === message.id);
  if (!card) return;
  delete card.dataset.answering;
  if (!message.ok) {
    card.querySelectorAll(".req button").forEach((b) => { b.disabled = false; b.classList.remove("pressed"); });
    return toast(message.error || "Não deu para responder");
  }
  card.dataset.leaving = "1";
  answeredAt.set(message.id, Date.now());
  const denied = message.action === "deny";
  const note = el("div", denied ? "ok no" : "ok yes");
  note.append(...(denied ? [] : [icon("check")]), el("span", null, card.done));
  const body = card.querySelector(".req");
  body.dataset.shape = "";
  body.replaceChildren(note);
  setTimeout(() => leave(card), reducedMotion() ? 400 : 1100);
}

// Shrinks the request to nothing, then removes it: the rows under it move up with it.
function leave(card) {
  let gone = false;
  const done = () => {
    if (gone) return;
    gone = true;
    card.remove();
    drawCards(state.home ? state.home.waiting : []);
  };
  // iOS may hold an animation's end in a page it throttles: it goes anyway.
  setTimeout(done, 450);
  if (reducedMotion()) {
    card.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 150 }).onfinish = done;
    return;
  }
  const height = card.offsetHeight;
  card.animate([
    { height: height + "px", opacity: 1, transform: "scale(1)" },
    { height: "0px", opacity: 0, transform: "scale(0.97)" },
  ], { duration: 260, easing: "cubic-bezier(0.32, 0.72, 0, 1)" }).onfinish = done;
}

function reducedMotion() { return matchMedia("(prefers-reduced-motion: reduce)").matches; }

// "Precisa de você" (plan 43 B, docs/adr/0049-cadex-web-inbox.md): each request of an agent is a
// card that is answered where it is. A permission whose hook waits shows the whole command and
// Negar | Permitir; a question shows its options; what cannot be answered from here opens the
// terminal. Permitir is always a button, never a gesture. Answered, the card says so in its place,
// shrinks and goes; the ones under it move up.
"use strict";

// Answered here a moment ago: the Mac's next home may still list it (a question's card goes once the
// agent reports again). For 10 s it is not drawn back; a later request may reuse a terminal's id.
const answeredAt = new Map();

function drawCards(all) {
  const now = Date.now();
  const waiting = all.filter((item) => !(now - (answeredAt.get(item.id) || 0) < 10000));
  const section = $("home-needs");
  const live = waiting.length + [...section.querySelectorAll(".card[data-leaving]")].length;
  section.hidden = live === 0;
  $("needs-count").textContent = waiting.length > 1 ? String(waiting.length) : "";
  syncList($("card-list"), waiting, (item) => item.id || item.terminal || item.ask, makeCard, updateCard);
}

function makeCard() {
  const card = el("article", "card");
  const who = el("div", "who");
  who.append(el("span", "dot"), el("b", "who-name"), el("span", "who-where"), el("span", "who-when"));
  card.append(who, el("p", "ask"), el("pre", "cmd"), el("div", "acts"));
  return card;
}

function updateCard(card, item) {
  card.item = item;
  card.querySelector(".dot").dataset.state = "needs";
  card.querySelector(".who-name").textContent = item.who;
  card.querySelector(".who-where").textContent = item.project;
  card.querySelector(".who-when").textContent = ago(item.since);
  const permission = item.kind !== "question";
  card.querySelector(".ask").textContent = permission ? permissionWords(item) : item.title || item.ask;
  const cmd = card.querySelector(".cmd");
  cmd.hidden = !permission || !item.detail;
  cmd.textContent = item.detail || "";
  // The buttons are made once per card: a home arriving mid-tap must not replace them.
  const acts = card.querySelector(".acts");
  if (card.dataset.answering || card.dataset.leaving) return;
  const shape = permission ? (item.canAnswer ? "allow" : "open") : (item.options || []).join("\u0001") || "open";
  if (acts.dataset.shape === shape) return;
  acts.dataset.shape = shape;
  acts.className = permission && item.canAnswer ? "acts pair" : "acts stack";
  acts.replaceChildren(...cardButtons(card, item, permission));
}

function permissionWords(item) {
  if (item.title === "Bash") return "Quer rodar um comando";
  return item.title ? "Quer usar " + item.title : item.ask;
}

function cardButtons(card, item, permission) {
  if (permission && item.canAnswer) {
    return [answerButton(card, "Negar", "no", "deny", null, "Negado"),
            answerButton(card, "Permitir", "yes", "approve", null, "Permitido")];
  }
  const buttons = permission ? [] : (item.options || []).map((option, index) =>
    answerButton(card, option, "option", "answer", index, "Respondido: " + option));
  const open = el("button", "option open-terminal");
  open.type = "button";
  open.append(el("span", null, buttons.length ? "Abrir a conversa" : "Abrir o terminal"), icon("caret-right", "chevron"));
  open.addEventListener("click", () => {
    if (!card.item.terminal || !openById(card.item.terminal)) toast("Esse terminal não está mais aberto no Mac");
  });
  return [...buttons, open];
}

function answerButton(card, label, kind, action, option, done) {
  const button = el("button", "answer " + kind);
  button.type = "button";
  button.append(el("span", null, label));
  button.addEventListener("click", () => {
    if (card.dataset.answering) return;
    card.dataset.answering = "1";
    card.done = done;
    card.querySelectorAll(".acts button").forEach((b) => { b.disabled = true; });
    button.classList.add("pressed");
    const message = { type: "request", action, id: card.item.id };
    if (option !== null) message.option = option;
    if (!send(message)) delete card.dataset.answering;
  });
  return button;
}

// The Mac's word on an answer: done, the card confirms and leaves; refused, it says why and
// the buttons come back.
function answered(message) {
  const card = [...$("card-list").children].find((node) => node.item && node.item.id === message.id);
  if (!card) return;
  delete card.dataset.answering;
  if (!message.ok) {
    card.querySelectorAll(".acts button").forEach((b) => { b.disabled = false; b.classList.remove("pressed"); });
    return toast(message.error || "Não deu para responder");
  }
  card.dataset.leaving = "1";
  answeredAt.set(message.id, Date.now());
  const acts = card.querySelector(".acts");
  const note = el("div", "confirmed " + (message.action === "deny" ? "denied" : "allowed"));
  note.append(icon(message.action === "deny" ? "x" : "check"), el("span", null, card.done));
  acts.className = "acts";
  acts.dataset.shape = "";
  acts.replaceChildren(note);
  setTimeout(() => leave(card), reducedMotion() ? 400 : 650);
}

// Shrinks the card to nothing, then removes it: the cards under it move up with it.
function leave(card) {
  let gone = false;
  const done = () => {
    if (gone) return;
    gone = true;
    card.remove();
    drawCards(state.home ? state.home.waiting : []);
  };
  // iOS may hold an animation's end in a page it throttles: the card goes anyway.
  setTimeout(done, 450);
  if (reducedMotion()) {
    card.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 150 }).onfinish = done;
    return;
  }
  const height = card.offsetHeight;
  card.animate([
    { height: height + "px", opacity: 1, transform: "scale(1)" },
    { height: "0px", marginTop: "0px", marginBottom: "0px", paddingTop: "0px", paddingBottom: "0px", opacity: 0, transform: "scale(0.96)" },
  ], { duration: 300, easing: "cubic-bezier(0.32, 0.72, 0, 1)" }).onfinish = done;
}

function reducedMotion() { return matchMedia("(prefers-reduced-motion: reduce)").matches; }

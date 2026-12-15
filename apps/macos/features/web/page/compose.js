// The Leitura's field (plan 43 E, docs/adr/0049-cadex-web-inbox.md): write, dictate and correct, then
// send. The text goes to the agent's tab on the Mac as the owner's words (ADR 0036), pasted whole and
// entered. The iPhone's return breaks the line, as in the terminal; the round button sends, and while
// the agent works with nothing written it is Parar (Esc, which ends Claude's turn). Without the Mac a
// message waits, "Aguardando o Mac", and goes when it is back; it never goes twice.
"use strict";

const outbox = { items: [], drafts: new Map(), next: 1 };

function setupComposer() {
  const field = $("msg");
  field.addEventListener("input", () => { growField(); outbox.drafts.set(term.id, field.value); drawComposer(findTerminal(term.id) || {}); });
  // Placing it follows the keyboard's own events (schedulePlace in keys.js); the text's end comes into
  // view once the keyboard is up.
  field.addEventListener("focus", () => { schedulePlace(); setTimeout(toReadEnd, 350); });
  $("send").addEventListener("click", () => {
    const text = field.value;
    if (text.trim()) return queueMessage(text);
    if ((findTerminal(term.id) || {}).state === "working") sendKey("escape");
  });
  $("needs-open").addEventListener("click", () => { reader.choice.set(term.id, "term"); enterPane("term"); });
  $("send").replaceChildren(icon("arrow-up"));
}

// Up to six lines, then it scrolls inside (field-sizing where Safari has it, 26.2; here by height).
function growField() {
  const field = $("msg");
  field.style.height = "auto";
  field.style.height = Math.min(field.scrollHeight, 6 * 22 + 12) + "px";
}

// The field for this terminal: its draft, the button (send, Parar or nothing), and a line instead of
// it while the agent waits on the owner (the card on Início, or the terminal, answers it).
function drawComposer(found) {
  const field = $("msg");
  const draft = outbox.drafts.get(term.id) || "";
  if (document.activeElement !== field && field.value !== draft) { field.value = draft; growField(); }
  const needs = found.state === "needs";
  $("needs-bar").hidden = !needs;
  $("composer-field").hidden = needs;
  const typed = field.value.trim().length > 0;
  const stop = !typed && found.state === "working";
  const button = $("send");
  if (button.dataset.mode !== (stop ? "stop" : "send")) {
    button.dataset.mode = stop ? "stop" : "send";
    button.replaceChildren(icon(stop ? "stop" : "arrow-up"));
    button.setAttribute("aria-label", stop ? "Parar o agente" : "Enviar");
  }
  button.disabled = !typed && !stop;
  drawSuggestions(found);
}

// Suggestions above the field (the approved design), only when there is something to suggest: the
// agent stopped and the field is empty. Each is the owner's words, sent as a message on a tap.
// Continuar always; with files edited since the owner wrote, see the diff, and run the tests when
// nothing ran after the last edit.
function drawSuggestions(found) {
  const box = $("suggest");
  const idle = found.claude && found.state !== "working" && found.state !== "needs";
  const empty = !$("msg").value.trim();
  const words = idle && empty && reader.since.any
    ? ["Continuar", ...(reader.since.edited ? ["Mostra o diff"] : []), ...(reader.since.edited && !reader.since.ranAfter ? ["Roda os testes"] : [])]
    : [];
  if (box.dataset.words === words.join("|")) return;
  box.dataset.words = words.join("|");
  box.hidden = !words.length;
  box.replaceChildren(...words.map((text) => {
    const chip = el("button", "chip", text);
    chip.type = "button";
    chip.addEventListener("click", () => queueMessage(text));
    return chip;
  }));
}

function queueMessage(text) {
  const item = { id: "m" + outbox.next++, terminal: term.id, text, state: "waiting", node: el("div", "me pending") };
  item.node.append(el("span", null, text), el("span", "pending-note", "Enviando…"));
  outbox.items.push(item);
  $("outbox").append(item.node);
  $("msg").value = "";
  outbox.drafts.delete(term.id);
  growField();
  drawComposer(findTerminal(term.id) || {});
  toReadEnd();
  trySend(item);
}

function trySend(item) {
  item.state = "sending";
  if (!send({ type: "prompt", terminal: item.terminal, text: item.text, id: item.id })) {
    item.state = "waiting";
    noteItem(item, "Aguardando o Mac");
  }
}

// Back on line: what waited goes now, once each.
function flushOutbox() {
  for (const item of outbox.items) if (item.state === "waiting") trySend(item);
}

function noteItem(item, words, failed) {
  const label = item.node.querySelector(".pending-note");
  label.textContent = words;
  item.node.classList.toggle("failed", !!failed);
}

function prompted(message) {
  const item = outbox.items.find((one) => one.id === message.id);
  if (!item) return;
  if (!message.ok) {
    item.state = "failed";
    noteItem(item, (message.error || "Não foi enviado") + " · tocar para tentar de novo", true);
    item.node.onclick = () => { item.node.onclick = null; trySend(item); noteItem(item, "Enviando…"); };
    return;
  }
  item.state = "sent";
  noteItem(item, "Enviado");
  // The log shows it soon as the owner's words: then this copy goes (dropDelivered), or in 20 s.
  setTimeout(() => removeItem(item), 20000);
}

function dropDelivered(entries) {
  for (const entry of entries) {
    if (entry.k !== "me") continue;
    const item = outbox.items.find((one) => one.state === "sent" && one.text.trim() === entry.text.trim());
    if (item) removeItem(item);
  }
}

function removeItem(item) {
  item.node.remove();
  outbox.items = outbox.items.filter((one) => one !== item);
}

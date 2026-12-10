// The account chip in the terminal's header and its sheet (docs/spec/web.md, Um terminal). The
// owner, 2026-12-10: "what I missed on the phone is the switch-account button; it's very
// important". The chip says the account of the terminal on screen (its Claude's, else the one the
// next `claude` there opens in) and its usage; the sheet lists the Mac's Claude accounts. Choosing
// one does on the Mac what a click in the top bar's accounts card does, but in this terminal: its
// Claude goes on in the other account with the same conversation, or with no Claude the account
// becomes the next `claude`'s. With a Claude, each account also has "Terminal novo" (the owner,
// the same day: "the continue-in-another-account button is important too"): the conversation goes
// on in that account in a new terminal of the project, this one stays as it is, and the page goes
// into the new one. The Mac sends only names, ids and usage, never a login.
"use strict";

// carry: how a Claude goes on in the other account, the same conversation or a new one from the
// memory's briefing (the owner, 2026-12-10: "with the briefing and with the same conversation").
const account = { pending: null, carry: "conversation" };

// From 70 % the number turns amber, from 90 % red: the Mac's top bar (TitleBarAccount).
function usedState(used) { return used >= 90 ? "failed" : used >= 70 ? "needs" : "done"; }

function accountsOnMac() { return (state.home && state.home.accounts) || []; }

// The chip, from the latest home: hidden with no Claude account on the Mac.
function drawAccount() {
  const chip = $("account");
  const found = findTerminal(term.id);
  const accounts = accountsOnMac();
  const current = found && accounts.find((item) => item.id === found.account);
  chip.hidden = !term.id || !accounts.length;
  if (chip.hidden) return;
  const name = current ? current.name : "Conta";
  const used = current && current.used !== undefined ? current.used : null;
  chip.querySelector(".account-name").textContent = name;
  const number = chip.querySelector(".account-used");
  number.textContent = used === null ? "" : used + "%";
  number.dataset.state = used === null ? "" : usedState(used);
  chip.setAttribute("aria-label", "Conta: " + name + (used === null ? "" : ", " + used + "% do limite usado") + ". Trocar de conta");
  if (!$("account-sheet").hidden) drawAccountList();
}

// From the chip: "Continuar em outra conta" with a Claude here, else the next claude's account.
// It opens on the same conversation.
function openAccountSheet() {
  account.carry = "conversation";
  hideKeyboard();
  if (typeof closeMenu === "function") closeMenu();
  $("account-error").hidden = true;
  drawAccountList();
  $("account-sheet").hidden = false;
}

function closeAccountSheet() { $("account-sheet").hidden = true; }

function drawAccountList() {
  const found = findTerminal(term.id);
  const claude = !!found && !!found.claude;
  drawCarry(claude);
  $("account-title").textContent = claude ? "Continuar em outra conta" : "Contas";
  $("account-detail").textContent = !claude ? "Toque numa conta: o próximo claude deste terminal abre nela."
    : account.carry === "briefing" ? "Toque numa conta: o Claude daqui recomeça nela com o briefing da memória, numa conversa nova."
    : "Toque numa conta: o Claude daqui continua nela, com a mesma conversa.";
  const list = $("account-list");
  list.replaceChildren();
  for (const item of accountsOnMac()) list.append(accountCard(item, !!found && item.id === found.account, claude));
}

// One account: its name, the session's and the week's bars (the owner, 2026-12-10: "the bar,
// the session against the week"). The whole card is the switch (the owner, the same day: "any tap
// on the card already has to do it"); with a Claude, "Terminal novo" in its corner goes on in a new
// terminal instead.
function accountCard(item, chosen, claude) {
  const card = el("div", "account-card" + (chosen ? " current" : "") + (account.pending === item.id ? " busy" : ""));
  card.setAttribute("role", "button");
  card.tabIndex = 0;
  card.setAttribute("aria-label", item.name + (chosen ? ", a conta deste terminal" : claude ? ", continuar neste terminal" : ", usar neste terminal"));
  if (account.pending !== null) card.setAttribute("aria-disabled", "true");
  const choose = () => { if (account.pending === null) chooseAccount(item, chosen, false); };
  card.addEventListener("click", choose);
  card.addEventListener("keydown", (event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); choose(); } });
  const top = el("div", "account-top");
  top.append(el("span", "account-name", item.name));
  if (chosen) top.append(el("span", "account-badge", "Neste terminal"));
  else if (item.used >= 100) {
    const full = el("span", "account-badge", "No limite");
    full.dataset.state = "failed";
    top.append(full);
  }
  if (claude) {
    const fresh = el("button", "account-fresh", "Terminal novo");
    fresh.type = "button";
    fresh.disabled = account.pending !== null;
    fresh.setAttribute("aria-label", "Continuar em " + item.name + " num terminal novo");
    fresh.addEventListener("click", (event) => { event.stopPropagation(); chooseAccount(item, false, true); });
    top.append(fresh);
  }
  card.append(top);
  if (item.session) card.append(meter("Sessão", item.session, sessionReset));
  if (item.week) card.append(meter("Semana", item.week, weekReset));
  if (!item.session && !item.week) card.append(el("p", "account-unknown", "Uso ainda não lido: aparece depois que um Claude rodar nela."));
  return card;
}

// "Sessão  reinicia em 2 h 10 min  42%" over a bar filled to 42 %, green, amber from 70, red from 90.
function meter(label, window, resetText) {
  const box = el("div", "meter");
  const line = el("div", "meter-line");
  const value = el("span", "meter-value", window.used + "%");
  value.dataset.state = usedState(window.used);
  line.append(el("span", "meter-label", label), el("span", "meter-reset", window.resets ? resetText(window.resets * 1000) : ""), value);
  const track = el("div", "meter-track");
  track.setAttribute("role", "meter");
  track.setAttribute("aria-label", label + ": " + window.used + "% usado");
  track.setAttribute("aria-valuemin", "0");
  track.setAttribute("aria-valuemax", "100");
  track.setAttribute("aria-valuenow", String(window.used));
  const fill = el("div", "meter-fill");
  fill.dataset.state = usedState(window.used);
  fill.style.width = Math.max(0, Math.min(100, window.used)) + "%";
  track.append(fill);
  box.append(line, track);
  return box;
}

// The 5 hour window: "reinicia em 2 h 10 min", "em 25 min".
function sessionReset(at) {
  const minutes = Math.max(1, Math.round((at - Date.now()) / 60000));
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return "reinicia em " + (hours ? hours + " h" + (rest ? " " + rest + " min" : "") : rest + " min");
}

// The week: "reinicia sex., 14:00"; under a day away, as the session.
function weekReset(at) {
  if (at - Date.now() < 24 * 3600 * 1000) return sessionReset(at);
  const day = new Date(at);
  const weekday = day.toLocaleDateString("pt-BR", { weekday: "short" });
  const time = day.toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" });
  return "reinicia " + weekday + ", " + time;
}

// Mesma conversa | Com briefing, only with a Claude here: with none there is nothing to carry.
function drawCarry(claude) {
  const box = $("account-carry");
  box.hidden = !claude;
  if (!claude) return;
  box.replaceChildren();
  for (const [value, label] of [["conversation", "Mesma conversa"], ["briefing", "Com briefing"]]) {
    const option = el("button", "carry-option", label);
    option.type = "button";
    option.setAttribute("role", "radio");
    option.setAttribute("aria-checked", String(account.carry === value));
    option.addEventListener("click", () => { account.carry = value; drawAccountList(); });
    box.append(option);
  }
}

function chooseAccount(item, chosen, fresh) {
  if (chosen && !fresh) return closeAccountSheet();
  const found = findTerminal(term.id);
  const carry = found && found.claude ? account.carry : "conversation";
  account.pending = item.id;
  $("account-error").hidden = true;
  drawAccountList();
  send({ type: "account", terminal: term.id, account: item.id, new: fresh, carry });
}

// The Mac's answer: the sheet closes and a notice says what happened, or the error stays in it.
function switched(message) {
  account.pending = null;
  if (message.ok) {
    closeAccountSheet();
    // "Terminal novo": into the new terminal at once, as after + Claude.
    if (message.opened) openTerminal({ id: message.opened, name: "claude" }, term.project);
    toast(message.text || "Conta trocada");
    return;
  }
  const error = message.error || "Não trocou de conta";
  if ($("account-sheet").hidden) return toast(error);
  $("account-error").textContent = error;
  $("account-error").hidden = false;
  drawAccountList();
}

function setupAccount() {
  $("account").addEventListener("click", openAccountSheet);
  // A tap on the dimmed page closes it; one inside the sheet does not.
  $("account-sheet").addEventListener("click", (event) => { if (event.target.id === "account-sheet") closeAccountSheet(); });
  document.addEventListener("keydown", (event) => { if (event.key === "Escape") closeAccountSheet(); });
}

// Notices on the phone (docs/spec/web.md, Avisos no telefone; plan 41 F, ADR
// 0044). Only where the iPhone allows them: the page in HTTPS, opened from
// the home screen. The first time, a button asks (iOS asks only from a tap);
// the subscription goes to the Mac, which encrypts each notice for it. A tap
// on a notice opens the page on that agent's terminal (?t=, or a message from
// the service worker when the page is already open).
"use strict";

function pushPossible() {
  return location.protocol === "https:" && "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;
}

function standalone() {
  return navigator.standalone === true || matchMedia("(display-mode: standalone)").matches;
}

function keyBytes(base64url) {
  const plain = base64url.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((base64url.length + 3) % 4);
  return Uint8Array.from(atob(plain), (c) => c.charCodeAt(0));
}

// The card on top of Projetos: what the owner can do about notices here, or nothing.
function pushCard() {
  if (!state.pushKey || location.protocol !== "https:") return null;
  if (!standalone() && /iPhone|iPad/.test(navigator.userAgent)) {
    return pushNote("Para receber avisos", "No Safari: Compartilhar › Adicionar à Tela de Início, e abra o Cadex pelo ícone.");
  }
  if (!pushPossible()) return null;
  if (Notification.permission === "denied") {
    return pushNote("Avisos desligados", "Ligue em Ajustes › Notificações › Cadex.");
  }
  if (Notification.permission === "granted") return null;
  const card = pushNote("Avisos no telefone", "Quando um agente pede permissão, pergunta algo ou termina.");
  const button = el("button", "new", "Ativar avisos");
  button.type = "button";
  button.addEventListener("click", () => enablePush(button));
  card.append(button);
  return card;
}

function pushNote(title, words) {
  const card = el("div", "push-card");
  card.append(el("strong", null, title), el("span", null, words));
  return card;
}

async function enablePush(button) {
  button.disabled = true;
  try {
    const answer = await Notification.requestPermission();
    if (answer !== "granted") { toast("Sem avisos: o iPhone não deu a permissão"); return; }
    await subscribePush();
    toast("Avisos ligados");
  } catch (error) {
    toast("Não ligou os avisos: " + error.message);
  } finally {
    button.disabled = false;
    if (state.home) drawHome(state.home);
  }
}

// The subscription to the Mac: the first time, and again at each connection, so a Mac that lost
// it (a new key, a reinstall) gets it back.
async function subscribePush() {
  const registration = await navigator.serviceWorker.register("/sw.js");
  await navigator.serviceWorker.ready;
  let subscription = await registration.pushManager.getSubscription();
  if (!subscription) {
    subscription = await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: keyBytes(state.pushKey) });
  }
  const json = subscription.toJSON();
  send({ type: "push-subscribe", endpoint: json.endpoint, p256dh: json.keys.p256dh, auth: json.keys.auth });
}

function pushOnHello() {
  if (state.pushKey && pushPossible() && Notification.permission === "granted") subscribePush().catch(() => {});
}

// A notice tapped: the terminal it names, once the projects are known.
function terminalFromNotice() {
  const params = new URLSearchParams(location.search);
  const id = params.get("t");
  if (id) state.openAfterHome = id;
  if (params.get("r")) state.focusRequest = params.get("r");
  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.addEventListener("message", (event) => {
      if (event.data && event.data.type === "open-terminal" && event.data.terminal) openById(event.data.terminal);
      if (event.data && event.data.type === "open-request" && event.data.terminal) focusRequest(event.data.terminal);
    });
  }
}

function openById(id) {
  for (const project of (state.home ? state.home.projects : [])) {
    const terminal = project.terminals.find((t) => t.id === id);
    if (terminal) { openTerminal(terminal, project.name); history.replaceState(null, "", "/#t"); return true; }
  }
  return false;
}

// A notice of a request, tapped: Início with that agent's card in view, lit for a moment. If the card
// is gone (answered meanwhile), the terminal opens.
function focusRequest(terminal) {
  state.focusRequest = null;
  const card = [...document.querySelectorAll("#card-list .card")].find((node) => node.item && node.item.terminal === terminal);
  if (!card) { openById(terminal); return; }
  if (term.id) history.back();
  show("home");
  card.scrollIntoView({ block: "center", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  card.classList.add("lit");
  setTimeout(() => card.classList.remove("lit"), 1600);
}

// The icon's number, from the home: how many wait on the owner.
function drawBadge(waiting) {
  if (!navigator.setAppBadge) return;
  (waiting > 0 ? navigator.setAppBadge(waiting) : navigator.clearAppBadge()).catch(() => {});
}

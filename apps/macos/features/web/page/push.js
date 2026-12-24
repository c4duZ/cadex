// Notices on the phone (docs/spec/web.md, Avisos no telefone; plan 41 F, ADR
// 0044). Only where the iPhone allows them: the page in HTTPS, opened from
// the home screen. The first time, a button asks (iOS asks only from a tap);
// the subscription goes to the Mac, which encrypts each notice for it. A tap
// on a notice opens the page on that agent's terminal.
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

// A notice tapped: its terminal, always. The tap comes by the address (the page was closed), by the
// service worker's message, or, when iOS lost both (a frozen page, one loaded again), by what the
// worker wrote down, read whenever the page comes into view. It is forgotten only after a home the
// Mac just sent, so a page that loads again halfway still gets there.
const NOTICE_LIVES = 120000;

function terminalFromNotice() {
  const params = new URLSearchParams(location.search);
  if (params.get("t")) openNotice({ terminal: params.get("t"), kept: params.get("k"), at: Number(params.get("at")) || Date.now() });
  if (!("serviceWorker" in navigator)) return;
  navigator.serviceWorker.addEventListener("message", (event) => {
    if (event.data && event.data.type === "open-terminal" && event.data.notice) openNotice(event.data.notice);
  });
  // The page can be in view before the worker hears the tap: looked at again a few times.
  const look = () => { if (document.visibilityState === "visible") for (const wait of [0, 400, 1200, 3000]) setTimeout(readNotice, wait); };
  document.addEventListener("visibilitychange", look);
  window.addEventListener("pageshow", look);
  look();
}

async function readNotice() {
  if (!("caches" in window)) return;
  try {
    const kept = await (await caches.open("cadex-notice")).match("/notice");
    if (kept) openNotice(await kept.json());
  } catch (_) { /* nothing written */ }
}

function forgetNotice() {
  if ("caches" in window) caches.delete("cadex-notice").catch(() => {});
}

function openNotice(notice) {
  if (!notice.terminal || notice.at === state.noticeAt) return;
  if (Date.now() - notice.at > NOTICE_LIVES) { forgetNotice(); return; }
  state.noticeAt = notice.at;
  state.notice = notice;
  // At once, with the terminals the Mac last sent; else its next home finds it (landNotice).
  if (state.live) landNotice(false);
}

// Goes to the notice's terminal, once. `fresh`: with a home the Mac just sent, which settles it.
// True while the page is on its way there, so Início does not come over it.
function landNotice(fresh) {
  const notice = state.notice;
  if (!notice) return false;
  // Opened from an older home, and Cadex opened again since: that id is gone, its new one is here.
  if (fresh && notice.opened && !findTerminal(notice.opened)) notice.opened = null;
  const now = !notice.opened && openById(notice);
  if (now) notice.opened = term.id;
  if (fresh) {
    state.notice = null;
    forgetNotice();
    if (location.search) history.replaceState(history.state, "", "/" + location.hash);
    if (!notice.opened) toast("O terminal desse aviso já fechou no Mac");
  }
  return now;
}

function openById(notice) {
  const every = (state.home ? state.home.projects : []).flatMap((project) => project.terminals.map((terminal) => ({ terminal, project })));
  // The name that outlives Cadex first: an id is another terminal's after it opens again.
  const found = (notice.kept && every.find(({ terminal }) => terminal.kept === notice.kept))
    || every.find(({ terminal }) => terminal.id === notice.terminal && !(notice.kept && terminal.kept));
  if (!found) return false;
  if (term.id === found.terminal.id && state.view === "term") return true;
  openTerminal(found.terminal, found.project.name);
  return true;
}

// The icon's number, from the home: how many wait on the owner.
function drawBadge(waiting) {
  if (!navigator.setAppBadge) return;
  (waiting > 0 ? navigator.setAppBadge(waiting) : navigator.clearAppBadge()).catch(() => {});
}

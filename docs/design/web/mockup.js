/* The Cadex Web mockup the owner approved on 2026-12-15 (docs/adr/0049-cadex-web-inbox.md).
   A design reference, not the page: apps/macos/features/web/page/ is the page. */

const $ = id => document.getElementById(id);
const NOTES = {
  home: ["Início", ["Em cima, o que precisa de você, e se resolve no cartão: <b>Permitir</b> ou <b>Negar</b>, ou a opção da pergunta. Experimente: o cartão confirma, encolhe e sai.",
    "Cada agente diz o que está fazendo e há quanto tempo; terminou e você não viu, bolinha azul.",
    "Projetos com cor e emoji, como no Mac. Um botão <b>Novo</b> só, ao alcance do polegar.",
    "Toque numa linha de Trabalhando: a tela entra pela direita e o nome viaja para o título."], "hoje-inicio.png"],
  read: ["Agente · Leitura", ["O trabalho do agente como texto, com rolagem nativa. Comandos e edições recolhidos numa linha; toque para abrir o diff.",
    "Campo de mensagem de verdade, com ditado. Enquanto o agente trabalha, o botão é <b>Parar</b>; escrevendo, vira enviar.",
    "Sugestões acima do campo só quando há o que sugerir.",
    "Lendo, o terminal do Mac não muda de tamanho."]],
  term: ["Agente · Terminal", ["O terminal inteiro, com /model, /resume e os menus. Abre direto aqui quando é um shell.",
    "A fileira de 10/12 não muda: <b>esc ◀ ▲ ▼ ▶ ⋯ ⏎</b>, só redesenhada com Phosphor e 44 px. ⏎ continua o único envio.",
    "\"46 col\" sai do cabeçalho; o modo do Claude (Shift-Tab) fica no chip à direita, como hoje.",
    "Deslizar de lado passa ao terminal vizinho; a borda esquerda continua do iOS (voltar).",
    "Links e caminhos sublinhados: um toque abre no telefone ou no Mac."], "hoje-terminal.png"],
  "t-scroll": ["Rolar o histórico", ["O dedo arrasta a tela pixel a pixel, com inércia e o elástico do iPhone. Hoje cada linha arrastada vai ao Mac e volta.",
    "O telefone guarda o histórico; <b>o Mac não rola junto</b>.",
    "Longe do fim, a pílula conta o que chegou: <b>↓ 12 linhas novas</b>. Um toque desce animando. Role a tela e veja."]],
  "t-select": ["Segurar e copiar", ["Segurar uma linha seleciona como em qualquer texto do iPhone: alças para ajustar e o menu Copiar.",
    "\"Abrir no Mac\" leva a seleção para a aba do Mac.",
    "A spec já promete isso; hoje a página proíbe seleção."]],
  "t-kbd": ["Teclado aberto", ["Tocar na tela abre o teclado do iPhone; a fileira sobe colada nele e nunca muda.",
    "O terminal <b>não muda de tamanho</b>: as linhas de cima ficam cobertas e o cursor sempre à vista (a correção de hoje).",
    "O que se digita vai direto ao terminal, como no Mac; o retorno do iPhone pula linha, ⏎ envia."]],
  "t-menu": ["Menu ⋯", ["O mesmo menu de hoje, mas cada item diz o que faz, com o atalho em cinza à direita, em vez de \"^D Sair\".",
    "Cresce do botão ⋯ e some ao escolher, num toque fora ou no esc.",
    "Parar fica em vermelho, em cima: é o que mais se usa."]],
  "t-off": ["Terminal sem conexão", ["Hoje a queda é invisível no terminal e o que se digita some sem aviso.",
    "Agora: o aviso aparece, a tela esmaece e as teclas apagam. Tecla solta <b>não</b> entra em fila: chegar fora de hora seria perigoso."]],
  sheet: ["Novo trabalho", ["Folha de baixo: escrever ou ditar o pedido, escolher projeto, conta e agente. O agente já nasce trabalhando.",
    "Arraste a alça para baixo para fechar; o fundo clareia junto. \"Só abrir um terminal\" fica como opção."]],
  offline: ["Sem conexão", ["A tela não some: fica esmaecida, e um aviso discreto diz que está reconectando.",
    "Uma mensagem mandada agora fica \"Aguardando o Mac\" e sai sozinha quando a conexão volta."]],
};
function notes(key) {
  const [t, items, img] = NOTES[key];
  $("notes").innerHTML = "<h2>" + t.toUpperCase() + "</h2><ul>" + items.map(x => "<li>" + x + "</li>").join("") + "</ul>";
  $("today").innerHTML = img ? "Hoje:<img src='" + img + "'>" : "";
  document.querySelectorAll("#jump button, #jump2 button").forEach(b => b.classList.toggle("on", b.dataset.j === key));
}

let current = "home";
function go(to, instant) {
  if (to === current) return;
  const swap = () => { $("home").hidden = to !== "home"; $("agent").hidden = to !== "agent"; current = to; };
  const html = document.documentElement;
  html.classList.remove("fwd", "bwd"); html.classList.add(to === "agent" ? "fwd" : "bwd");
  if (!instant && document.startViewTransition) document.startViewTransition(swap); else swap();
  if (to === "home") notes("home"); else notes($("seg").dataset.on);
}
function pane(which) {
  $("seg").dataset.on = which;
  $("seg").querySelectorAll("button").forEach(b => b.classList.toggle("on", b.dataset.pane === which));
  $("read").classList.toggle("off", which !== "read");
  $("term").classList.toggle("off", which !== "term");
  $("composer").hidden = which !== "read";
  $("keys").hidden = which !== "term";
  $("agent").classList.toggle("termon", which === "term");
  if (which === "term") { $("title-sub").innerHTML = "<span class='dot' style='background:var(--state-working)'></span>cadex · trabalhando"; setTimeout(() => toBottom(false), 30); } else termState(null);
  notes(which);
}
function sheet(on) { $("sheet").style.transform = ""; $("sheet").classList.toggle("on", on); $("dim").classList.toggle("on", on); $("dim").style.opacity = ""; if (on) notes("sheet"); else notes(current === "home" ? "home" : $("seg").dataset.on); }
function offline(on) { $("phone").classList.toggle("offline", on); $("banner").classList.toggle("on", on); if (on) notes("offline"); }

document.addEventListener("click", e => {
  const t = e.target.closest("button, .row");
  if (!t) return;
  if (t.dataset.go) return go(t.dataset.go);
  if (t.dataset.pane) return pane(t.dataset.pane);
  if (t.dataset.sheet !== undefined) return sheet(true);
  if (t.dataset.close !== undefined) return sheet(false);
  if (t.dataset.open !== undefined) return go("agent");
  if (t.dataset.answer) return answer(t);
  if (t.parentElement.classList.contains("tool")) return t.parentElement.classList.toggle("open");
  if (t.dataset.j) return jump(t.dataset.j);
  if (t.id === "send" && !t.classList.contains("stop")) return send();
});
$("dim").onclick = () => sheet(false);

function answer(btn) {
  const card = btn.closest(".card");
  const acts = card.querySelector(".acts, .opts");
  acts.innerHTML = "<div class='btn done' style='flex:1'><i class='i'>&#xE182;</i>" + btn.dataset.answer + "</div>";
  acts.className = "acts";
  setTimeout(() => {
    card.style.height = card.offsetHeight + "px";
    card.classList.add("out");
    requestAnimationFrame(() => requestAnimationFrame(() => { card.style.height = "0px"; card.style.margin = "0 16px"; card.style.paddingTop = card.style.paddingBottom = "0"; }));
    setTimeout(() => { card.remove(); const n = document.querySelectorAll(".card").length; $("needcount").textContent = n || ""; if (!n) $("needcount").parentElement.querySelector("h2").textContent = "Nada esperando você"; }, 320);
  }, 650);
}

const msg = $("msg"), sendBtn = $("send");
msg.addEventListener("input", () => {
  const typing = msg.value.trim().length > 0;
  sendBtn.classList.toggle("stop", !typing);
  sendBtn.innerHTML = typing ? "<i class='i'>&#xE08E;</i>" : "<i class='i f'>&#xE46C;</i>";
});
function send() {
  const div = document.createElement("div");
  div.className = "me"; div.textContent = msg.value.trim();
  div.animate([{ transform: "translateY(8px)", opacity: 0 }, { transform: "none", opacity: 1 }], { duration: document.documentElement.classList.contains("reduce") ? 0 : 200, easing: "cubic-bezier(0.32,0.72,0,1)" });
  $("sent").append(div);
  if ($("phone").classList.contains("offline")) { const q = document.createElement("div"); q.className = "queued"; q.textContent = "Aguardando o Mac"; $("sent").append(q); }
  msg.value = ""; msg.dispatchEvent(new Event("input"));
  $("read").scrollTop = $("read").scrollHeight;
}

// drag the sheet down to close: follows the finger, then springs by distance or speed
let drag = null;
$("sheet").addEventListener("pointerdown", e => { if (e.target.closest("textarea, button")) return; drag = { y: e.clientY, t: e.timeStamp, v: 0 }; $("sheet").style.transition = "none"; $("sheet").setPointerCapture(e.pointerId); });
$("sheet").addEventListener("pointermove", e => {
  if (!drag) return;
  const dy = e.clientY - drag.y; drag.v = (e.clientY - (drag.last ?? drag.y)) / Math.max(1, e.timeStamp - (drag.lt ?? drag.t)); drag.last = e.clientY; drag.lt = e.timeStamp;
  const y = dy > 0 ? dy : -Math.sqrt(-dy) * 2;  // rubber band upward
  $("sheet").style.transform = "translateY(" + y + "px)";
  $("dim").style.opacity = Math.max(0, 1 - dy / 400);
});
$("sheet").addEventListener("pointerup", e => {
  if (!drag) return;
  const dy = e.clientY - drag.y; $("sheet").style.transition = "";
  const close = dy > 140 || drag.v > 0.5; drag = null;
  if (close) sheet(false); else { $("sheet").style.transform = ""; $("dim").style.opacity = ""; }
});

function termState(cls) {
  const ag = $("agent");
  ag.classList.remove("kbdup", "selecting"); $("menu").classList.remove("on"); $("term").classList.remove("kbd");
  if (cls === "kbdup") { ag.classList.add("kbdup"); $("term").classList.add("kbd"); typeDemo(); }
  if (cls === "selecting") placeSelection();
  if (cls === "menu") $("menu").classList.add("on");
}
function toBottom(smooth) { const t = $("term"); t.scrollTo({ top: t.scrollHeight, behavior: smooth ? "smooth" : "auto" }); }
function placeSelection() {
  const t = $("term"); const line = $("selline"); t.scrollTop = line.offsetTop - 300;
  setTimeout(() => {
    const ph = $("phone").getBoundingClientRect(); const sels = t.querySelectorAll(".sel");
    const a = sels[0].getBoundingClientRect(), b = sels[1].getBoundingClientRect();
    Object.assign($("ha").style, { left: (a.left - ph.left - 1) + "px", top: (a.top - ph.top) + "px", height: a.height + "px" });
    Object.assign($("hb").style, { left: (b.right - ph.left) + "px", top: (b.top - ph.top) + "px", height: b.height + "px" });
    Object.assign($("callout").style, { left: "40px", top: (a.top - ph.top - 58) + "px" });
    $("agent").classList.add("selecting");
  }, 30);
}
let typer = null;
function typeDemo() {
  clearInterval(typer); const text = "agora o modo escuro"; let n = 0; $("typed").textContent = "";
  typer = setInterval(() => { $("typed").textContent = text.slice(0, ++n); if (n >= text.length) clearInterval(typer); }, 90);
  setTimeout(() => toBottom(false), 40);
}
$("term").addEventListener("scroll", () => {
  const t = $("term"); const far = t.scrollHeight - t.scrollTop - t.clientHeight > 80;
  $("newpill").classList.toggle("on", far);
});
$("newpill").onclick = () => toBottom(!document.documentElement.classList.contains("reduce"));
$("more").onclick = e => { e.stopPropagation(); $("menu").classList.toggle("on"); notes("t-menu"); };
$("menu").onclick = () => $("menu").classList.remove("on");
$("term").addEventListener("click", () => { if (longPressed) { longPressed = false; return; } if (!$("agent").classList.contains("kbdup") && !$("agent").classList.contains("selecting")) { termState("kbdup"); notes("t-kbd"); } });
let pressTimer = null, longPressed = false;
$("term").addEventListener("pointerdown", () => { pressTimer = setTimeout(() => { longPressed = true; termState("selecting"); notes("t-select"); }, 500); });
["pointerup", "pointermove", "pointercancel"].forEach(ev => $("term").addEventListener(ev, () => clearTimeout(pressTimer)));

function jump(j) {
  if (j === "reset") return location.reload();
  sheet(false); offline(false); termState(null);
  if (j.startsWith("t-")) {
    go("agent"); pane("term"); notes(j);
    if (j === "t-scroll") { setTimeout(() => { $("term").scrollTop = 120; }, 60); }
    if (j === "t-select") termState("selecting");
    if (j === "t-kbd") termState("kbdup");
    if (j === "t-menu") { toBottom(false); termState("menu"); }
    if (j === "t-off") { toBottom(false); offline(true); notes("t-off"); }
    return;
  }
  if (j === "home") go("home");
  if (j === "read" || j === "term") { go("agent"); pane(j); if (j === "term") setTimeout(() => toBottom(false), 30); }
  if (j === "sheet") { go("home", true); sheet(true); }
  if (j === "offline") { go("agent"); pane("read"); offline(true); msg.value = "e o modo escuro?"; msg.dispatchEvent(new Event("input")); }
}
$("reduce").onchange = e => document.documentElement.classList.toggle("reduce", e.target.checked);
notes("home");

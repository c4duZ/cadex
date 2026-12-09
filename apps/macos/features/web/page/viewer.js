// What a tap on the terminal opens (docs/spec/web.md, Abrir o que o terminal
// mostra; plan 41 E). A file comes from the Mac's file server (`cadex share`):
// shown here when Safari can show it in a page, with Baixar, which saves it to
// the iPhone's Files. A local server (localhost:3000) comes through a port of
// the Mac's tailnet address. An address of the internet opens in Safari.
"use strict";

const LOCAL = /^(https?:\/\/)?(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])(:\d+)/i;

function openLink(link) {
  // Opened in the tap itself, or iOS blocks the new window.
  if (link.kind === "url" && !LOCAL.test(link.target)) {
    window.open(link.target, "_blank", "noopener");
    return;
  }
  hideKeyboard();
  $("viewer-name").textContent = link.target.split("/").pop() || link.target;
  $("viewer-sub").textContent = "Abrindo…";
  $("viewer-actions").replaceChildren();
  $("viewer-body").replaceChildren(el("p", "nothing", "Pedindo ao Mac…"));
  show("viewer");
  history.pushState({ viewer: true }, "", "#v");
  send({ type: "open", terminal: term.id, col: link.col, row: link.row });
}

function closeViewer() {
  $("viewer-body").replaceChildren();
  show(term.id ? "term" : "home");
}

function action(label, href, download) {
  const link = el("a", "new", label);
  link.href = href;
  link.target = "_blank";
  link.rel = "noopener";
  if (download) link.setAttribute("download", "");
  return link;
}

function opened(message) {
  if (state.view !== "viewer") return;
  const body = $("viewer-body");
  if (!message.ok) {
    $("viewer-sub").textContent = "Não abriu";
    body.replaceChildren(el("p", "nothing", message.error || "Erro no Mac"));
    return;
  }
  if (message.kind === "external") { closeViewer(); window.open(message.url, "_blank", "noopener"); return; }
  $("viewer-name").textContent = message.name || "";
  const actions = $("viewer-actions");
  if (message.kind === "local") {
    $("viewer-sub").textContent = "pelo Mac";
    actions.replaceChildren(action("Safari", message.url));
    body.replaceChildren(frame(message.url));
    return;
  }
  $("viewer-sub").textContent = KIND_WORDS[message.kind] || "arquivo";
  actions.replaceChildren(action("Abrir", message.raw), action("Baixar", message.download, true));
  body.replaceChildren(fileView(message));
}

const KIND_WORDS = { html: "página", image: "imagem", video: "vídeo", audio: "áudio", pdf: "PDF", office: "documento",
                     markdown: "Markdown", text: "texto", other: "arquivo" };

function frame(src) {
  const view = el("iframe", "viewer-frame");
  view.src = src;
  view.setAttribute("allow", "fullscreen; clipboard-write");
  return view;
}

// The file as Safari shows it in a page; Markdown and code go through the share's own page,
// which formats them; the rest (Word, Excel, a zip) only by Abrir and Baixar.
function fileView(message) {
  switch (message.kind) {
    case "html": case "pdf": return frame(message.raw);
    case "markdown": case "text": return frame(message.page);
    case "image": { const img = el("img", "viewer-media"); img.src = message.raw; img.alt = message.name; return img; }
    case "video": { const video = el("video", "viewer-media"); video.src = message.raw; video.controls = true; video.playsInline = true; return video; }
    case "audio": { const audio = el("audio", "viewer-audio"); audio.src = message.raw; audio.controls = true; return audio; }
    default: return el("p", "nothing", "O iPhone mostra este arquivo por Abrir (pré-visualização do sistema) ou salva por Baixar.");
  }
}

function setupViewer() {
  $("viewer-back").addEventListener("click", () => history.back());
}

// Novo (plan 43 G, docs/adr/0049-cadex-web-inbox.md): a sheet from the bottom to start work from the
// phone. Write or dictate the request, pick the project and the account, and Começar: the Mac opens
// the agent in a new terminal of the project with these words as its prompt, and the page goes into
// it. Only the button starts it (it spends the account). "Só abrir um terminal" opens a plain one.
// Dragging the handle down closes it; written words stay for next time.
"use strict";

const sheet = { pending: false, drag: null };

function setupNew() {
  $("new-open").replaceChildren(icon("plus"), el("span", null, "Novo"));
  $("new-open").addEventListener("click", openNew);
  $("new-scrim").addEventListener("click", closeNew);
  $("new-go").addEventListener("click", startNew);
  $("new-shell").replaceChildren(icon("terminal-window"), el("span", null, "Só abrir um terminal"));
  $("new-shell").addEventListener("click", openShell);
  $("new-text").addEventListener("input", () => { $("new-go").disabled = !$("new-text").value.trim(); });
  const grab = $("new-sheet");
  grab.addEventListener("touchstart", dragStart, { passive: true });
  grab.addEventListener("touchmove", dragMove, { passive: false });
  grab.addEventListener("touchend", dragEnd);
}

function openNew() {
  const home = state.home || { projects: [], accounts: [] };
  fillSelect($("new-project"), home.projects.map((project) => [project.id, project.name]), state.newProject);
  fillSelect($("new-account"), [["", "A do projeto"], ...home.accounts.map((account) => [account.id, account.name])], state.newAccount || "");
  $("new-go").disabled = !$("new-text").value.trim();
  $("new-scrim").hidden = false;
  $("new-sheet").hidden = false;
  // Laid out hidden first, so the sheet slides up from below instead of appearing.
  void $("new-sheet").offsetHeight;
  document.body.classList.add("new-open");
  setTimeout(() => $("new-text").focus(), 350);
}

function closeNew() {
  document.body.classList.remove("new-open");
  $("new-text").blur();
  $("new-sheet").style.transform = "";
  setTimeout(() => {
    if (document.body.classList.contains("new-open")) return;
    $("new-scrim").hidden = true;
    $("new-sheet").hidden = true;
  }, 450);
}

function fillSelect(select, options, chosen) {
  select.replaceChildren(...options.map(([value, label]) => {
    const option = el("option", null, label);
    option.value = value;
    return option;
  }));
  if (chosen !== undefined && options.some(([value]) => value === chosen)) select.value = chosen;
}

function startNew() {
  const text = $("new-text").value;
  if (!text.trim() || sheet.pending) return;
  state.newProject = $("new-project").value;
  state.newAccount = $("new-account").value;
  sheet.pending = true;
  $("new-go").disabled = true;
  $("new-go").textContent = "Abrindo…";
  if (!send({ type: "start", project: state.newProject, account: state.newAccount, text, id: "s" + Date.now() })) {
    sheet.pending = false;
    $("new-go").textContent = "Começar";
    $("new-go").disabled = false;
  }
}

// The Mac's answer: the new terminal, entered at once, in Leitura.
function started(message) {
  sheet.pending = false;
  $("new-go").textContent = "Começar";
  if (!message.ok) { $("new-go").disabled = false; return toast(message.error || "Não abriu"); }
  $("new-text").value = "";
  closeNew();
  const project = (state.home.projects.find((p) => p.id === state.newProject) || {}).name || "";
  reader.choice.set(message.terminal, "read");
  openTerminal({ id: message.terminal, name: "Claude" }, project);
}

function openShell() {
  const project = $("new-project").value;
  if (!project) return;
  closeNew();
  state.pendingRun = { button: $("new-shell"), name: (state.home.projects.find((p) => p.id === project) || {}).name || "", claude: false };
  send({ type: "run", command: "project.new-terminal", project });
}

// The sheet follows the finger down; let go far or fast, it closes; up, it resists.
function dragStart(event) {
  if (event.target.closest("textarea, select, button")) return;
  sheet.drag = { y: event.touches[0].clientY, at: event.timeStamp, speed: 0 };
  $("new-sheet").style.transition = "none";
}

function dragMove(event) {
  if (!sheet.drag) return;
  event.preventDefault();
  const y = event.touches[0].clientY;
  const dy = y - sheet.drag.y;
  sheet.drag.speed = dy / Math.max(1, event.timeStamp - sheet.drag.at);
  $("new-sheet").style.transform = "translateY(" + (dy > 0 ? dy : -Math.sqrt(-dy) * 2) + "px)";
}

function dragEnd(event) {
  if (!sheet.drag) return;
  const dy = (event.changedTouches[0] || {}).clientY - sheet.drag.y;
  const close = dy > 140 || sheet.drag.speed > 0.5;
  sheet.drag = null;
  $("new-sheet").style.transition = "";
  if (close) closeNew(); else $("new-sheet").style.transform = "";
}

// The finger on the terminal (plan 43 C): a drag scrolls the history, and let go fast it glides on
// and slows down, as an iPhone list does; a tap opens the keyboard or a link; holding still selects
// the line, to copy. The history still moves on the Mac by whole rows (the scroll message): the
// phone keeping its own history, without moving the Mac's view, is phase F.
"use strict";

const touch = { drag: null, glide: null, hold: null, selecting: false };
const HOLD_MS = 450;

function setupTouch(screen) {
  screen.addEventListener("touchstart", startDrag, { passive: true });
  screen.addEventListener("touchmove", moveDrag, { passive: false });
  screen.addEventListener("touchend", endDrag);
  screen.addEventListener("touchcancel", () => { clearTimeout(touch.hold); touch.drag = null; });
  $("select-copy").addEventListener("click", copySelection);
  $("select-all").addEventListener("click", selectScreen);
  $("select-done").addEventListener("click", endSelection);
}

function startDrag(event) {
  stopGlide();
  if (touch.selecting) return;
  const point = event.touches[0];
  touch.drag = { y: point.clientY, x0: point.clientX, y0: point.clientY, moved: false, rest: 0, speed: 0, at: event.timeStamp };
  clearTimeout(touch.hold);
  touch.hold = setTimeout(() => { if (touch.drag && !touch.drag.moved) beginSelection(touch.drag.x0, touch.drag.y0); }, HOLD_MS);
}

function moveDrag(event) {
  // While selecting, the finger moves the iPhone's own selection handles.
  if (touch.selecting || !touch.drag) return;
  event.preventDefault();
  const drag = touch.drag;
  const y = event.touches[0].clientY;
  if (Math.abs(y - drag.y0) > 6) { drag.moved = true; clearTimeout(touch.hold); }
  // Pixels per millisecond, smoothed: what the glide starts from.
  const passedMs = Math.max(1, event.timeStamp - drag.at);
  drag.speed = 0.8 * ((y - drag.y) / passedMs) + 0.2 * drag.speed;
  drag.at = event.timeStamp;
  scrollBy(y - drag.y);
  drag.y = y;
}

// A tap cancels the mouse events iOS makes after it: their mousedown on the screen, which cannot
// take the focus, took it from the field the tap had just focused, and the keyboard did not open
// (the owner, 2026-12-10: only "Mostrar teclado" opened it).
function endDrag(event) {
  clearTimeout(touch.hold);
  const drag = touch.drag;
  touch.drag = null;
  if (touch.selecting || !drag) return;
  if (drag.moved) return glide(drag.speed);
  event.preventDefault();
  tapped(drag.x0, drag.y0);
}

// Moves the history by `pixels` of finger, in whole rows to the Mac, keeping the fraction.
function scrollBy(pixels) {
  const passed = pixels + (touch.rest || 0);
  const rows = Math.trunc(passed / term.lineH);
  touch.rest = passed - rows * term.lineH;
  if (rows !== 0) send({ type: "scroll", terminal: term.id, rows: -rows });
}

// Let go fast, the history goes on and slows down (about 0.95 a frame, like a list on the iPhone);
// "reduce motion" stops where the finger left.
function glide(speed) {
  if (Math.abs(speed) < 0.3 || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  let last = performance.now();
  const step = (now) => {
    const ms = Math.min(48, now - last);
    last = now;
    scrollBy(speed * ms);
    speed *= Math.pow(0.95, ms / 16);
    touch.glide = Math.abs(speed) > 0.05 ? requestAnimationFrame(step) : null;
  };
  touch.glide = requestAnimationFrame(step);
}

function stopGlide() {
  if (touch.glide) cancelAnimationFrame(touch.glide);
  touch.glide = null;
  touch.rest = 0;
}

// Holding still on a line selects it, as text anywhere on the iPhone; the handles widen it and the
// bar copies it. The spec promised it from the start; the page forbade selecting (2026-12-15).
function beginSelection(x, y) {
  const row = Math.floor((y - $("screen").getBoundingClientRect().top - 8 + $("screen").scrollTop) / term.lineH);
  const line = term.lines[row];
  if (!line || !line.textContent.trim()) return;
  touch.selecting = true;
  touch.drag = null;
  document.body.classList.add("selecting");
  const range = document.createRange();
  range.selectNodeContents(line);
  const selection = getSelection();
  selection.removeAllRanges();
  selection.addRange(range);
  $("select-bar").hidden = false;
}

function selectScreen() {
  const range = document.createRange();
  range.setStartBefore(term.lines[0]);
  range.setEndAfter(term.lines[term.lines.length - 1]);
  getSelection().removeAllRanges();
  getSelection().addRange(range);
}

// Lines as the terminal has them: no trailing spaces, one per row.
function selectedText() {
  return getSelection().toString().split("\n").map((line) => line.replace(/\s+$/, "")).join("\n").replace(/\n+$/, "");
}

async function copySelection() {
  const text = selectedText();
  if (!text) return endSelection();
  try {
    if (navigator.clipboard && window.isSecureContext) await navigator.clipboard.writeText(text);
    else if (!document.execCommand("copy")) throw new Error("copy");
    toast("Copiado");
  } catch {
    toast("O iPhone não deixou copiar");
  }
  endSelection();
}

function endSelection() {
  touch.selecting = false;
  document.body.classList.remove("selecting");
  getSelection().removeAllRanges();
  $("select-bar").hidden = true;
}

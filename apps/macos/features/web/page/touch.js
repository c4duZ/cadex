// The finger on the terminal: the screen scrolls by itself, as any iPhone page, with the history
// kept on the phone (past.js, plan 43 F); a tap opens a link or the keyboard; holding a line selects
// it with the iPhone's own handles and Copiar. Phase C moved the Mac's view a row at a time and drew
// its own selection bar; neither is needed now that the rows are here.
"use strict";

const touch = { start: null };

function setupTouch(screen) {
  screen.addEventListener("touchstart", (event) => {
    const point = event.touches[0];
    touch.start = { x: point.clientX, y: point.clientY, at: event.timeStamp, moved: false };
  }, { passive: true });
  screen.addEventListener("touchmove", (event) => {
    const point = event.touches[0];
    if (touch.start && Math.hypot(point.clientX - touch.start.x, point.clientY - touch.start.y) > 6) touch.start.moved = true;
  }, { passive: true });
  screen.addEventListener("touchend", endTouch);
  screen.addEventListener("touchcancel", () => { touch.start = null; });
}

// A short touch that did not move is a tap. It cancels the mouse events iOS makes after it: their
// mousedown on the screen, which cannot take the focus, took it from the field the tap had just
// focused, and the keyboard did not open (the owner, 2026-12-10). A long one is the iPhone's
// selection, left alone.
function endTouch(event) {
  const start = touch.start;
  touch.start = null;
  if (!start || start.moved || event.timeStamp - start.at > 450 || getSelection().toString()) return;
  event.preventDefault();
  tapped(start.x, start.y);
}

// The Mac's theme on the phone (plan 44 C; the approved design, docs/design/web-v2/index.html). The Mac
// sends its frame color and text (`theme`); the page derives every other color with the Mac's own
// recipes (apps/macos/shared/looks/DesignTokens.swift, `recipes`): a neutral is a mix of the chrome
// toward the text, an ink a state color toward the text, a tint the chrome toward a state color.
// Cadex Night (`standard`) keeps tokens.css as it is, as the Mac keeps the mockups' values. Vidro
// (`glass`): the wallpaper the Mac already blurred, in a fixed layer behind the page, and the surfaces
// as colors with the Mac's alphas over it. Never backdrop-filter: a live blur weighs on the iPhone's
// scrolling (the owner, 2026-12-24).
"use strict";

const THEME_NEUTRAL = {
  "bg-window": -0.0298, "bg-inset": -0.0157, "bg-chrome": 0, "bg-sidebar": 0.0047, "bg-card": 0.0172, "bg-raised": 0.0266,
  "bg-button": 0.0423, "bg-user-message": 0.0564, "bg-chip": 0.0564, "bg-selected": 0.069, "bg-segment": 0.0846,
  "line-subtle": 0.0658, "line-popover": 0.094, "line-default": 0.0987, "line-control": 0.1238, "scroll-thumb": 0.2037,
  "text-strong": 1.0596, "text-terminal-strong": 1.0282, "text-primary": 1, "text-row": 0.9216, "text-terminal": 0.8699,
  "text-body": 0.8417, "text-secondary": 0.6645, "text-muted": 0.5893, "text-tertiary": 0.5235, "text-on-strong": -0.0063,
  // The phone's own steps (home.css: the card against the window measured 1.08:1, so a step lighter).
  "phone-surface": 0.0564, "phone-fill": 0.13, "phone-line": 0.15, "phone-pressed": 0.17, "phone-glyph": 0.36,
};
const THEME_INK = {
  "text-amber-note": ["#F2A93B", 0.5583], "accent-green-text": ["#3FB97A", 0.2873], "accent-red-text": ["#EF5B5B", 0.3302],
  "accent-live-text": ["#5B9CF5", 0.3681], "accent-link": ["#5B9CF5", 0.4574], "diff-add-text": ["#3FB97A", 0.7283],
  "diff-del-text": ["#EF5B5B", 0.6607],
};
const THEME_TINT = {
  "diff-add-bg": ["#3FB97A", 0.0983], "diff-del-bg": ["#EF5B5B", 0.0986], "tint-needs": ["#F2A93B", 0.0384], "line-amber": ["#F2A93B", 0.2514],
};
// The veils of DesignTokens.Opacity: veil 0.11, hover 0.06, press 0.14, track 0.07, thread 0.24.
const THEME_VEILS = { veil: 0.11, "veil-hover": 0.06, "veil-press": 0.14, "veil-track": 0.07, "veil-sheet": 0.055, thread: 0.24 };
// Vidro's quiet texts lifted toward the primary, as DesignTokensTheme.swift does over glass.
const GLASS_LIFT = { "text-muted": 0.45, "text-tertiary": 0.5, "text-secondary": 0.75 };
// Leitura is more glass than Início: the window's tint at the slider's floor (Glass.swift).
const GLASS_READ_TINT = 0.62;

const theme = { set: [] };

function themeRGB(color) { return [1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16)); }
function themeHex(rgb) {
  return "#" + rgb.map((v) => Math.round(Math.min(255, Math.max(0, v))).toString(16).padStart(2, "0")).join("");
}
function themeMix(a, b, f) { const x = themeRGB(a), y = themeRGB(b); return themeHex(x.map((v, i) => v + (y[i] - v) * f)); }
function themeAlpha(color, alpha) { return "rgba(" + themeRGB(color).join(",") + "," + alpha + ")"; }
function themeColor(value) { return typeof value === "string" && /^#[0-9a-fA-F]{6}$/.test(value); }
function themeLuminance(color) {
  return themeRGB(color).map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; })
    .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);
}

// Every color of a theme from its chrome and text.
function themeVars(chrome, text) {
  const v = {};
  for (const [name, f] of Object.entries(THEME_NEUTRAL)) v[name] = themeMix(chrome, text, f);
  for (const [name, [hue, g]] of Object.entries(THEME_INK)) v[name] = themeMix(hue, text, g);
  for (const [name, [hue, f]] of Object.entries(THEME_TINT)) v[name] = themeMix(chrome, hue, f);
  for (const [name, a] of Object.entries(THEME_VEILS)) v[name] = themeAlpha(text, a);
  return v;
}

// Vidro's colors: the window's tint over the wallpaper, Início's ground and cards as the Board's,
// Leitura's surfaces as the pages' cards, with no line; buttons stay solid.
function glassVars(base, glass) {
  const v = {};
  const alpha = (value, fallback) => (typeof value === "number" && value >= 0 && value <= 1 ? value : fallback);
  const tint = alpha(glass.tint, 0.75);
  v["glass-tint"] = themeAlpha(base["bg-chrome"], tint);
  v["glass-tint-read"] = themeAlpha(base["bg-chrome"], Math.min(tint, GLASS_READ_TINT));
  v["card-board"] = themeAlpha(base["bg-card"], alpha(glass.boardCard, 0.7));
  v["card-glass"] = themeAlpha(base["bg-card"], alpha(glass.card, 0.5));
  v["msg-glass"] = themeAlpha(base["bg-user-message"], 0.7);
  v["surface-solid"] = base["phone-surface"];
  v["phone-surface"] = v["card-glass"];
  v["frost-tint"] = themeAlpha(base["bg-raised"], 0.78);
  v["fade-glass"] = themeAlpha(base["bg-chrome"], 0.88);
  for (const [name, f] of Object.entries(GLASS_LIFT)) v[name] = themeMix(base[name], base["text-primary"], f);
  return v;
}

function applyTheme(message, saving) {
  if (!message || !themeColor(message.chrome) || !themeColor(message.text)) return;
  const root = document.documentElement;
  for (const name of theme.set) root.style.removeProperty("--" + name);
  const base = themeVars(message.chrome, message.text);
  const glass = message.glass && wallpaperURL(message.glass.wallpaper) ? message.glass : null;
  // Cadex Night is tokens.css as it is; another theme, every recipe; Vidro, its alphas on top.
  const vars = Object.assign({}, message.standard ? {} : base, glass ? glassVars(base, glass) : {});
  if (message.standard && glass) for (const name of Object.keys(GLASS_LIFT)) vars[name] = glassVars(base, glass)[name];
  for (const [name, value] of Object.entries(vars)) root.style.setProperty("--" + name, value);
  theme.set = Object.keys(vars);
  root.style.colorScheme = message.dark === false ? "light" : "dark";
  document.body.classList.toggle("light", message.dark === false);
  drawWall(glass);
  const color = document.querySelector('meta[name="theme-color"]');
  if (color) color.setAttribute("content", message.standard ? "#0C0D0F" : base["bg-window"]);
  if (saving) saveTheme(message);
}

// Only a data URL of a picture: the Mac's own JPEG, never a path or another site.
function wallpaperURL(value) {
  return typeof value === "string" && /^data:image\/(jpeg|png);base64,[A-Za-z0-9+/=]+$/.test(value) ? value : null;
}

function drawWall(glass) {
  const wall = $("wall");
  const url = glass && wallpaperURL(glass.wallpaper);
  document.body.classList.toggle("glass", !!url);
  wall.hidden = !url;
  wall.style.backgroundImage = url ? 'url("' + url + '")' : "";
  document.documentElement.style.setProperty("--wall-image", url ? 'url("' + url + '")' : "none");
  if (url) measureWall(url);
}

// The sheets and menus are frosted glass with no live blur: the same blurred picture inside them, at
// the size and place the fixed layer draws it, so it lines up (the owner, 2026-12-24: sheets, chips
// and fields stayed solid in Vidro). Measured once per picture and per screen size.
const wallSize = { w: 0, h: 0 };
function measureWall(url) {
  const picture = new Image();
  picture.onload = () => { wallSize.w = picture.naturalWidth; wallSize.h = picture.naturalHeight; placeWall(); };
  picture.src = url;
}
function placeWall() {
  if (!wallSize.w) return;
  const scale = Math.max(innerWidth / wallSize.w, innerHeight / wallSize.h);
  const w = wallSize.w * scale, h = wallSize.h * scale;
  const root = document.documentElement.style;
  root.setProperty("--wall-size", Math.ceil(w) + "px " + Math.ceil(h) + "px");
  root.setProperty("--wall-below", -Math.floor((h - innerHeight) / 2) + "px");
}
addEventListener("resize", placeWall);

// An avatar's letters dark on a light color, light on a dark one (the Mac's InkOn).
function inkOn(color) { return themeColor(color) && themeLuminance(color) > 0.4 ? "#111214" : "#F4F5F6"; }

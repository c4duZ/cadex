// The agent's Markdown in Leitura (plan 44 C; the approved design, docs/design/web-v2/index.html):
// paragraphs, headings, lists (numbered too), quotes, code blocks, tables that scroll sideways with the
// first column kept, and inline `code`, **bold**, *italics* and links. A table came as text full of
// bars (the owner, 2026-12-24). Every word is set with textContent: an agent's reply is whatever the
// model wrote, so no piece of it ever becomes HTML.
"use strict";

const MD_FENCE = /^\s*(```|~~~)/;
const MD_HEADING = /^(#{1,6})\s+(.*)$/;
const MD_ITEM = /^(\s*)([-*+]|\d+[.)])\s+(.*)$/;
const MD_QUOTE = /^\s*>\s?(.*)$/;
const MD_ROW = /^\s*\|.*\|\s*$/;
const MD_RULE = /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/;

function renderMarkdown(text) {
  const box = document.createDocumentFragment();
  const lines = String(text || "").split("\n");
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    if (MD_FENCE.test(line)) {
      const fence = line.trim().slice(0, 3);
      const code = [];
      for (i++; i < lines.length && !lines[i].trim().startsWith(fence); i++) code.push(lines[i]);
      box.append(mdElement("pre", "code", code.join("\n")));
      i++;
    } else if (MD_ROW.test(line) && i + 1 < lines.length && MD_RULE.test(lines[i + 1])) {
      const rows = [];
      for (; i < lines.length && MD_ROW.test(lines[i]); i++) if (!MD_RULE.test(lines[i])) rows.push(mdCells(lines[i]));
      box.append(mdTable(rows));
    } else if (MD_HEADING.test(line)) {
      const [, marks, words] = line.match(MD_HEADING);
      // A reply's headings are small on the phone: # and ## and ### one size, the rest another.
      const heading = mdElement(marks.length <= 3 ? "h3" : "h4");
      mdInline(heading, words.replace(/\s+#+\s*$/, ""));
      box.append(heading);
      i++;
    } else if (MD_ITEM.test(line)) {
      i = mdList(box, lines, i);
    } else if (MD_QUOTE.test(line)) {
      const quoted = [];
      for (; i < lines.length && MD_QUOTE.test(lines[i]); i++) quoted.push(lines[i].match(MD_QUOTE)[1]);
      const quote = mdElement("blockquote");
      quote.append(renderMarkdown(quoted.join("\n")));
      box.append(quote);
    } else if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) {
      box.append(mdElement("hr"));
      i++;
    } else if (line.trim()) {
      const words = [];
      for (; i < lines.length && lines[i].trim() && !mdStarts(lines, i); i++) words.push(lines[i].trim());
      const paragraph = mdElement("p");
      mdInline(paragraph, words.join(" "));
      box.append(paragraph);
    } else i++;
  }
  return box;
}

// A line that opens another block ends a paragraph.
function mdStarts(lines, i) {
  const line = lines[i];
  return MD_FENCE.test(line) || MD_HEADING.test(line) || MD_ITEM.test(line) || MD_QUOTE.test(line)
    || (MD_ROW.test(line) && i + 1 < lines.length && MD_RULE.test(lines[i + 1]));
}

// A list, numbered when its first item is ("1." or "1)"), its start kept; an indented item goes
// into the item above it.
function mdList(box, lines, start) {
  const first = lines[start].match(MD_ITEM);
  const numbered = /\d/.test(first[2]);
  const list = mdElement(numbered ? "ol" : "ul");
  if (numbered && parseInt(first[2], 10) !== 1) list.start = parseInt(first[2], 10);
  const indent = first[1].length;
  let i = start;
  let item = null;
  while (i < lines.length) {
    const match = lines[i].match(MD_ITEM);
    if (match && match[1].length > indent && item) { i = mdList(item, lines, i); continue; }
    if (!match || match[1].length < indent || /\d/.test(match[2]) !== numbered) {
      // A wrapped line of the item above.
      if (item && lines[i].trim() && /^\s{2,}/.test(lines[i]) && !mdStarts(lines, i)) { mdInline(item, " " + lines[i].trim()); i++; continue; }
      break;
    }
    item = mdElement("li");
    mdInline(item, match[3]);
    list.append(item);
    i++;
  }
  box.append(list);
  return i;
}

function mdCells(line) {
  // An escaped bar (\|) is a bar inside the cell. No lookbehind: Safari before 16.4 refused the whole file.
  const kept = line.trim().replace(/\\\|/g, "\u0000").replace(/^\|/, "").replace(/\|$/, "");
  return kept.split("|").map((cell) => cell.trim().replace(/\u0000/g, "|"));
}

// The table scrolls inside its own box; the first column stays (sticky in read.css).
function mdTable(rows) {
  const wrap = mdElement("div", "tbl");
  const table = mdElement("table");
  rows.forEach((cells, index) => {
    const row = mdElement("tr");
    for (const cell of cells) {
      const node = mdElement(index === 0 ? "th" : "td");
      mdInline(node, cell);
      row.append(node);
    }
    table.append(row);
  });
  wrap.append(table);
  return wrap;
}

// Inline marks, all as text nodes and elements: `code`, **bold**, *italics*, [links](url). Not
// _italics_: without lookbehind it would cut snake_case names.
const MD_INLINE = /(`[^`]+`|\*\*[^*]+\*\*|\[[^\]]+\]\([^)\s]+\)|\*[^*\s][^*]*[^*\s]\*|\*[^*\s]\*)/;

function mdInline(node, text) {
  for (const part of String(text).split(MD_INLINE)) {
    if (!part) continue;
    if (part.length > 2 && part.startsWith("`") && part.endsWith("`")) node.append(mdElement("code", null, part.slice(1, -1)));
    else if (part.length > 4 && part.startsWith("**") && part.endsWith("**")) {
      const strong = mdElement("strong");
      mdInline(strong, part.slice(2, -2));
      node.append(strong);
    } else if (/^\[[^\]]+\]\([^)\s]+\)$/.test(part)) node.append(mdLink(part));
    else if (part.length > 2 && /^\*[^*].*\*$/.test(part)) node.append(mdElement("em", null, part.slice(1, -1)));
    else node.append(document.createTextNode(part));
  }
}

// A link opens only what the web opens: http and https in the Safari; a path or anything else stays
// as its words (a file is opened from the terminal, as the ⌘+click does).
function mdLink(part) {
  const [, words, target] = part.match(/^\[([^\]]+)\]\(([^)\s]+)\)$/);
  if (!/^https?:\/\//i.test(target)) return mdElement("span", "md-path", words);
  const link = mdElement("a", null, words);
  link.href = target;
  link.target = "_blank";
  link.rel = "noopener noreferrer";
  return link;
}

function mdElement(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

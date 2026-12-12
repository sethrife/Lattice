// Pure helpers for the editor, with no CodeMirror or DOM, so `npm test` can check them.

/** The change that flips a task marker `[ ]` ↔ `[x]` starting at `from`. */
export function taskToggleChange(marker, from) {
  const done = /^\[[xX]\]$/.test(marker);
  return { from: from + 1, to: from + 2, insert: done ? " " : "x" };
}

/** `[[Title]]`, `[[Title|Alias]]`, `[[Title#Heading]]` links in a line of text. */
export function findWikiLinks(text) {
  const links = [];
  for (const m of text.matchAll(/\[\[([^\[\]\n]+?)\]\]/g)) {
    const inner = m[1];
    const pipe = inner.indexOf("|");
    const target = (pipe >= 0 ? inner.slice(0, pipe) : inner);
    const title = target.split("#")[0].trim();
    if (!title) continue;
    const from = m.index;
    const to = from + m[0].length;
    // What stays visible when the link is shown formatted: the alias, or the target.
    const shownFrom = pipe >= 0 ? from + 2 + pipe + 1 : from + 2;
    links.push({ from, to, title, shownFrom, shownTo: to - 2 });
  }
  return links;
}

/** What's typed after an unfinished `[[` at the end of `before`, or null. */
export function wikiQuery(before) {
  const m = /\[\[([^\[\]\n|#]*)$/.exec(before);
  return m ? m[1] : null;
}

/** Note titles for autocomplete: titles starting with the query first, then ones containing it. */
export function wikiCompletions(titles, query, limit = 50) {
  const q = query.trim().toLowerCase();
  const unique = [...new Set(titles)];
  const starts = [], contains = [];
  for (const title of unique) {
    const t = title.toLowerCase();
    if (!q || t.startsWith(q)) starts.push(title);
    else if (t.includes(q)) contains.push(title);
  }
  const byName = (a, b) => a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" });
  return [...starts.sort(byName), ...contains.sort(byName)].slice(0, limit);
}

/** The message a pasted or dropped image sends to Lattice, which saves it to `<Topic>/assets/`. */
export function imagePasteMessage(id, mime, base64) {
  return { type: "pasteImage", id, mime, data: base64 };
}

/** Markdown for a saved image; spaces and parentheses in the path are encoded so the link stays valid. */
export function imageMarkdown(path, alt = "") {
  const encoded = path.split("/").map((part) => encodeURIComponent(part).replace(/[()]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase())).join("/");
  return `![${alt}](${encoded})`;
}

/** An image source as a URL the web view can load: relative paths resolve against the note's folder. */
export function resolveAsset(baseURL, src) {
  if (/^[a-z][a-z0-9+.-]*:/i.test(src)) return src;
  try { return new URL(src, baseURL).href; } catch { return src; }
}

/** Splits a GFM table's lines into rows of cell text; the `|---|` delimiter row is dropped. */
export function parseTable(lines) {
  const rows = [];
  for (const line of lines) {
    let s = line.trim();
    if (s.startsWith("|")) s = s.slice(1);
    if (s.endsWith("|") && !s.endsWith("\\|")) s = s.slice(0, -1);
    const cells = s.split(/(?<!\\)\|/).map((c) => c.trim().replace(/\\\|/g, "|"));
    if (cells.every((c) => /^:?-{1,}:?$/.test(c))) continue;
    rows.push(cells);
  }
  return rows;
}

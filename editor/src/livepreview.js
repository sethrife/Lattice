// Obsidian-style live preview: Markdown symbols are hidden away from the
// cursor's line, checklists become checkboxes, images and tables render.
import { Decoration, ViewPlugin, WidgetType, EditorView } from "@codemirror/view";
import { StateField, StateEffect, RangeSet } from "@codemirror/state";
import { syntaxTree, ensureSyntaxTree } from "@codemirror/language";
import { taskToggleChange, findWikiLinks, resolveAsset, parseTable } from "./logic.js";

/** Settings the page changes from Swift: the note's base URL and the vault's note titles. */
export const context = { baseURL: "", titles: new Set() };
/** Sent to rebuild decorations after `context` changed. */
export const refresh = StateEffect.define();

/** Lines with a cursor or selection, while the editor has focus: their Markdown shows as typed. */
export function activeLines(state, hasFocus) {
  const lines = new Set();
  if (!hasFocus) return lines;
  for (const range of state.selection.ranges) {
    const first = state.doc.lineAt(range.from).number;
    const last = state.doc.lineAt(range.to).number;
    for (let n = first; n <= last; n++) lines.add(n);
  }
  return lines;
}

const hide = Decoration.replace({});

class CheckboxWidget extends WidgetType {
  constructor(checked, markerFrom) { super(); this.checked = checked; this.markerFrom = markerFrom; }
  eq(other) { return other.checked === this.checked && other.markerFrom === this.markerFrom; }
  toDOM(view) {
    const box = document.createElement("span");
    box.className = "cm-checkbox" + (this.checked ? " cm-checked" : "");
    box.setAttribute("role", "checkbox");
    box.setAttribute("aria-checked", String(this.checked));
    box.addEventListener("mousedown", (event) => {
      event.preventDefault();
      const marker = view.state.sliceDoc(this.markerFrom, this.markerFrom + 3);
      view.dispatch({ changes: taskToggleChange(marker, this.markerFrom) });
    });
    return box;
  }
}

class BulletWidget extends WidgetType {
  eq() { return true; }
  toDOM() {
    const dot = document.createElement("span");
    dot.className = "cm-bullet";
    dot.textContent = "•";
    return dot;
  }
}

class ImageWidget extends WidgetType {
  constructor(src, alt) { super(); this.src = src; this.alt = alt; }
  eq(other) { return other.src === this.src && other.alt === this.alt; }
  toDOM() {
    const img = document.createElement("img");
    img.className = "cm-image";
    img.src = this.src;
    img.alt = this.alt;
    img.title = this.alt;
    return img;
  }
}

class TableWidget extends WidgetType {
  constructor(rows, from) { super(); this.rows = rows; this.from = from; this.key = JSON.stringify(rows); }
  eq(other) { return other.key === this.key && other.from === this.from; }
  toDOM(view) {
    const table = document.createElement("table");
    table.className = "cm-table";
    this.rows.forEach((cells, i) => {
      const row = table.insertRow();
      for (const text of cells) {
        const cell = document.createElement(i === 0 ? "th" : "td");
        cell.innerHTML = inlineHTML(text);
        row.appendChild(cell);
      }
    });
    // Clicking a table puts the cursor in it, which shows its Markdown for editing.
    table.addEventListener("mousedown", (event) => {
      event.preventDefault();
      view.focus();
      view.dispatch({ selection: { anchor: this.from } });
    });
    return table;
  }
  ignoreEvent() { return true; }
}

function escapeHTML(text) {
  return text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
}

/** Table cells: inline code and bold; everything else as plain text. */
function inlineHTML(text) {
  return escapeHTML(text)
    .replace(/`([^`]+)`/g, '<code class="cm-inline-code">$1</code>')
    .replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
}

/** Inline decorations for the visible part of the note. */
function buildInline(view) {
  const { state } = view;
  const active = activeLines(state, view.hasFocus);
  const isActive = (pos) => active.has(state.doc.lineAt(pos).number);
  const decos = [];
  const tree = syntaxTree(state);

  for (const { from, to } of view.visibleRanges) {
    tree.iterate({
      from, to,
      enter(node) {
        const name = node.name;
        const heading = /^ATXHeading(\d)$/.exec(name);
        if (heading) {
          decos.push(Decoration.line({ class: `cm-h cm-h${heading[1]}` }).range(state.doc.lineAt(node.from).from));
          return;
        }
        switch (name) {
          case "HeaderMark": {
            if (isActive(node.from)) break;
            const end = state.sliceDoc(node.to, node.to + 1) === " " ? node.to + 1 : node.to;
            decos.push(hide.range(node.from, end));
            break;
          }
          case "EmphasisMark":
          case "StrikethroughMark":
            if (!isActive(node.from)) decos.push(hide.range(node.from, node.to));
            break;
          case "InlineCode": {
            decos.push(Decoration.mark({ class: "cm-inline-code" }).range(node.from, node.to));
            if (!isActive(node.from)) {
              const marks = node.node.getChildren("CodeMark");
              for (const mark of marks) decos.push(hide.range(mark.from, mark.to));
            }
            return false;
          }
          case "FencedCode": {
            const first = state.doc.lineAt(node.from).number;
            const last = state.doc.lineAt(node.to).number;
            for (let n = first; n <= last; n++) {
              const line = state.doc.line(n);
              const edge = (n === first ? " cm-codeblock-begin" : "") + (n === last ? " cm-codeblock-end" : "");
              decos.push(Decoration.line({ class: "cm-codeblock" + edge }).range(line.from));
            }
            // The ``` lines: dimmed on the cursor's line, otherwise hidden and shrunk to padding.
            for (const n of [first, last]) {
              const line = state.doc.line(n);
              if (!/^\s*(```|~~~)/.test(line.text)) continue;
              if (active.has(n)) {
                if (line.to > line.from) decos.push(Decoration.mark({ class: "cm-fence" }).range(line.from, line.to));
              } else {
                decos.push(Decoration.line({ class: "cm-fence-line" }).range(line.from));
                if (line.to > line.from) decos.push(hide.range(line.from, line.to));
              }
            }
            return false;
          }
          case "Blockquote": {
            const first = state.doc.lineAt(node.from).number;
            const last = state.doc.lineAt(node.to).number;
            for (let n = first; n <= last; n++) decos.push(Decoration.line({ class: "cm-quote" }).range(state.doc.line(n).from));
            break;
          }
          case "QuoteMark": {
            if (isActive(node.from)) break;
            const end = state.sliceDoc(node.to, node.to + 1) === " " ? node.to + 1 : node.to;
            decos.push(hide.range(node.from, end));
            break;
          }
          case "Task": {
            const marker = node.node.getChild("TaskMarker");
            const listMark = node.node.parent?.getChild("ListMark");
            if (!marker) break;
            const checked = /x/i.test(state.sliceDoc(marker.from, marker.to));
            decos.push(Decoration.line({ class: "cm-task-line" }).range(state.doc.lineAt(node.from).from));
            const textFrom = state.sliceDoc(marker.to, marker.to + 1) === " " ? marker.to + 1 : marker.to;
            if (checked && textFrom < node.to) {
              decos.push(Decoration.mark({ class: "cm-task-done" }).range(textFrom, node.to));
            }
            if (!isActive(marker.from)) {
              const start = listMark ? listMark.from : marker.from;
              decos.push(Decoration.replace({ widget: new CheckboxWidget(checked, marker.from) }).range(start, marker.to));
            }
            break;
          }
          case "ListMark": {
            const text = state.sliceDoc(node.from, node.to);
            const isTask = node.node.parent?.getChild("Task");
            if (!isTask && "-*+".includes(text) && !isActive(node.from)) {
              decos.push(Decoration.replace({ widget: new BulletWidget() }).range(node.from, node.to));
            }
            break;
          }
          case "Link": {
            const marks = node.node.getChildren("LinkMark");
            const url = node.node.getChild("URL");
            if (marks.length >= 2 && marks[0].to < marks[1].from) {
              const href = url ? state.sliceDoc(url.from, url.to) : "";
              decos.push(Decoration.mark({ class: "cm-link", attributes: { "data-url": href } }).range(marks[0].to, marks[1].from));
              if (!isActive(node.from)) {
                decos.push(hide.range(node.from, marks[0].to));
                decos.push(hide.range(marks[1].from, node.to));
              }
            }
            return false;
          }
          case "URL": {
            const href = state.sliceDoc(node.from, node.to);
            decos.push(Decoration.mark({ class: "cm-link", attributes: { "data-url": href } }).range(node.from, node.to));
            break;
          }
          case "Image": {
            if (isActive(node.from)) return false;
            const url = node.node.getChild("URL");
            const marks = node.node.getChildren("LinkMark");
            if (!url) return false;
            const alt = marks.length >= 2 ? state.sliceDoc(marks[0].to, marks[1].from) : "";
            const src = resolveAsset(context.baseURL, state.sliceDoc(url.from, url.to));
            decos.push(Decoration.replace({ widget: new ImageWidget(src, alt) }).range(node.from, node.to));
            return false;
          }
          case "HorizontalRule":
            decos.push(Decoration.line({ class: "cm-hr" }).range(state.doc.lineAt(node.from).from));
            break;
        }
      },
    });

    // [[wiki-links]]: not part of CommonMark, so found line by line, skipping code.
    let line = state.doc.lineAt(from);
    while (true) {
      for (const link of findWikiLinks(line.text)) {
        const start = line.from + link.from;
        const inCode = /Code/.test(tree.resolveInner(start, 1).name);
        if (inCode) continue;
        const resolved = context.titles.has(link.title.toLowerCase());
        decos.push(Decoration.mark({
          class: "cm-wikilink" + (resolved ? "" : " cm-unresolved"),
          attributes: { "data-title": link.title },
        }).range(line.from + link.shownFrom, line.from + link.shownTo));
        if (!active.has(line.number)) {
          decos.push(hide.range(start, line.from + link.shownFrom));
          decos.push(hide.range(line.from + link.shownTo, line.from + link.to));
        }
      }
      if (line.to >= to || line.number === state.doc.lines) break;
      line = state.doc.line(line.number + 1);
    }
  }
  return Decoration.set(decos, true);
}

export const inlinePreview = ViewPlugin.fromClass(class {
  constructor(view) { this.decorations = buildInline(view); }
  update(update) {
    if (update.docChanged || update.viewportChanged || update.selectionSet || update.focusChanged
        || syntaxTree(update.startState) !== syntaxTree(update.state)
        || update.transactions.some((tr) => tr.effects.some((e) => e.is(refresh)))) {
      this.decorations = buildInline(update.view);
    }
  }
}, { decorations: (plugin) => plugin.decorations });

/** Tables are block widgets, which CodeMirror only takes from a state field. */
const focusEffect = StateEffect.define();
export const tablePreview = StateField.define({
  create(state) { return { focused: false, decos: buildTables(state, false) }; },
  update(value, tr) {
    let focused = value.focused;
    for (const e of tr.effects) if (e.is(focusEffect)) focused = e.value;
    if (tr.docChanged || tr.selection || focused !== value.focused) {
      return { focused, decos: buildTables(tr.state, focused) };
    }
    return value;
  },
  provide: (field) => EditorView.decorations.from(field, (value) => value.decos),
});

/** Tells the table field when focus changes, since focus decides whether a table shows as Markdown. */
export const tableFocus = EditorView.focusChangeEffect.of((_state, focusing) => focusEffect.of(focusing));

function buildTables(state, focused) {
  const tree = ensureSyntaxTree(state, state.doc.length, 200) ?? syntaxTree(state);
  const active = activeLines(state, focused);
  const ranges = [];
  tree.iterate({
    enter(node) {
      if (node.name !== "Table") return;
      const first = state.doc.lineAt(node.from);
      const last = state.doc.lineAt(node.to);
      for (let n = first.number; n <= last.number; n++) if (active.has(n)) return false;
      const lines = [];
      for (let n = first.number; n <= last.number; n++) lines.push(state.doc.line(n).text);
      ranges.push(Decoration.replace({ widget: new TableWidget(parseTable(lines), first.from), block: true }).range(first.from, last.to));
      return false;
    },
  });
  return ranges.length ? Decoration.set(ranges) : RangeSet.empty;
}

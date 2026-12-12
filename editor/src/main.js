// Lattice's note editor: CodeMirror 6 with live formatting, in a WKWebView.
// Swift calls window.lattice.*; the page answers through the "lattice" message handler.
import { EditorState } from "@codemirror/state";
import { EditorView, keymap } from "@codemirror/view";
import { defaultKeymap, history, historyKeymap, indentWithTab } from "@codemirror/commands";
import { markdown, markdownLanguage } from "@codemirror/lang-markdown";
import { languages } from "@codemirror/language-data";
import { syntaxHighlighting, HighlightStyle, indentUnit } from "@codemirror/language";
import { autocompletion, completionKeymap, closeBrackets, closeBracketsKeymap } from "@codemirror/autocomplete";
import { search, searchKeymap } from "@codemirror/search";
import { tags } from "@lezer/highlight";
import { context, refresh, activeLines, inlinePreview, tablePreview, tableFocus } from "./livepreview.js";
import { wikiCompletions, imagePasteMessage, imageMarkdown } from "./logic.js";

const post = (message) => window.webkit?.messageHandlers?.lattice?.postMessage(message);

let noteId = null;
let titleList = [];
let quiet = false;
let nextImageID = 1;

const highlight = HighlightStyle.define([
  { tag: tags.strong, fontWeight: "bold" },
  { tag: tags.emphasis, fontStyle: "italic" },
  { tag: tags.strikethrough, textDecoration: "line-through" },
  { tag: [tags.keyword, tags.operatorKeyword, tags.modifier], class: "tok-keyword" },
  { tag: [tags.string, tags.special(tags.string), tags.regexp], class: "tok-string" },
  { tag: [tags.number, tags.bool, tags.null, tags.atom], class: "tok-number" },
  { tag: [tags.comment, tags.lineComment, tags.blockComment], class: "tok-comment" },
  { tag: [tags.function(tags.variableName), tags.function(tags.propertyName)], class: "tok-function" },
  { tag: [tags.typeName, tags.className, tags.namespace], class: "tok-type" },
  { tag: [tags.propertyName, tags.attributeName], class: "tok-property" },
  { tag: [tags.tagName], class: "tok-tag" },
  { tag: [tags.meta], class: "tok-meta" },
  // Markdown's own symbols (*, [, ](, #) on the cursor's line, and link URLs.
  { tag: [tags.processingInstruction, tags.contentSeparator], class: "cm-md-mark" },
  { tag: [tags.url], class: "cm-md-url" },
]);

function wikiSource(completion) {
  const before = completion.matchBefore(/\[\[[^\[\]\n|#]*/);
  if (!before) return null;
  return {
    from: before.from + 2,
    filter: false,
    options: wikiCompletions(titleList, before.text.slice(2)).map((title) => ({
      label: title,
      type: "text",
      apply(view, _option, from, to) {
        const closed = view.state.sliceDoc(to, to + 2) === "]]";
        const insert = title + (closed ? "" : "]]");
        view.dispatch({ changes: { from, to, insert }, selection: { anchor: from + insert.length + (closed ? 2 : 0) } });
      },
    })),
  };
}

/** Pasted or dropped images go to Swift, which saves them and answers with imageSaved(id, path). */
function sendImages(files) {
  const images = [...files].filter((file) => file.type.startsWith("image/"));
  for (const file of images) {
    const reader = new FileReader();
    reader.onload = () => {
      const base64 = String(reader.result).split(",")[1] ?? "";
      post(imagePasteMessage(nextImageID++, file.type, base64));
    };
    reader.readAsDataURL(file);
  }
  return images.length > 0;
}

/** Clicking a formatted link opens it; on the cursor's line it takes ⌘-click, so the text stays editable. */
function openOnClick(event, view) {
  const target = event.target.closest?.(".cm-wikilink, .cm-link");
  if (!target || event.button !== 0) return false;
  const pos = view.posAtDOM(target);
  const onActiveLine = activeLines(view.state, view.hasFocus).has(view.state.doc.lineAt(pos).number);
  if (onActiveLine && !event.metaKey) return false;
  event.preventDefault();
  if (target.classList.contains("cm-wikilink")) post({ type: "openWikiLink", title: target.dataset.title });
  else if (target.dataset.url) post({ type: "openURL", url: target.dataset.url });
  return true;
}

function makeState(text) {
  return EditorState.create({
    doc: text,
    extensions: [
      history(),
      closeBrackets(),
      search({ top: true }),
      autocompletion({ override: [wikiSource], icons: false, activateOnTyping: true }),
      keymap.of([...closeBracketsKeymap, ...completionKeymap, ...searchKeymap, ...historyKeymap, ...defaultKeymap, indentWithTab]),
      indentUnit.of("    "),
      markdown({ base: markdownLanguage, codeLanguages: languages }),
      syntaxHighlighting(highlight),
      EditorView.lineWrapping,
      EditorView.contentAttributes.of({ spellcheck: "true", autocorrect: "on", "aria-label": "Note" }),
      inlinePreview,
      tablePreview,
      tableFocus,
      EditorView.updateListener.of((update) => {
        if (update.docChanged && !quiet) post({ type: "changed", noteId, text: update.state.doc.toString() });
      }),
      EditorView.domEventHandlers({
        mousedown: openOnClick,
        paste(event) {
          if (!event.clipboardData || !sendImages(event.clipboardData.files)) return false;
          event.preventDefault();
          return true;
        },
        drop(event, view) {
          if (!event.dataTransfer || ![...event.dataTransfer.files].some((f) => f.type.startsWith("image/"))) return false;
          event.preventDefault();
          const pos = view.posAtCoords({ x: event.clientX, y: event.clientY });
          if (pos != null) view.dispatch({ selection: { anchor: pos } });
          sendImages(event.dataTransfer.files);
          return true;
        },
      }),
    ],
  });
}

const view = new EditorView({ parent: document.getElementById("editor"), state: makeState("") });

function setTitles(titles) {
  titleList = titles;
  context.titles = new Set(titles.map((t) => t.toLowerCase()));
}

window.lattice = {
  /** Shows a note. `baseURL` is the note's folder, for relative image paths. */
  load(text, id, baseURL, titles) {
    noteId = id;
    context.baseURL = baseURL;
    setTitles(titles ?? []);
    view.setState(makeState(text));
    view.scrollDOM.scrollTop = 0;
  },
  /** The note changed on disk with nothing unsaved here: take the new text, keeping the cursor nearby. */
  replaceText(text) {
    const head = view.state.selection.main.head;
    quiet = true;
    view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: text }, selection: { anchor: Math.min(head, text.length) } });
    quiet = false;
  },
  setTitles(titles) {
    setTitles(titles);
    view.dispatch({ effects: refresh.of(null) });
  },
  imageSaved(_id, path) {
    const insert = imageMarkdown(path) + "\n";
    const at = view.state.selection.main.head;
    view.dispatch({ changes: { from: at, insert }, selection: { anchor: at + insert.length } });
  },
  setAccent(color) {
    document.documentElement.style.setProperty("--accent", color);
  },
  focus() { view.focus(); },
  /** Self-test and snapshots: read the text, type, or put the cursor on a line. */
  getText() { return view.state.doc.toString(); },
  insert(text) {
    const at = view.state.doc.length;
    view.dispatch({ changes: { from: at, insert: text } });
  },
  setCursorLine(n) {
    const line = view.state.doc.line(Math.min(Math.max(n, 1), view.state.doc.lines));
    view.focus();
    view.dispatch({ selection: { anchor: line.to }, scrollIntoView: true });
  },
};

post({ type: "ready" });

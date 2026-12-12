import { test } from "node:test";
import assert from "node:assert/strict";
import { taskToggleChange, findWikiLinks, wikiQuery, wikiCompletions, imagePasteMessage, imageMarkdown, resolveAsset, parseTable } from "../src/logic.js";

test("checklist toggling flips the marker character", () => {
  assert.deepEqual(taskToggleChange("[ ]", 10), { from: 11, to: 12, insert: "x" });
  assert.deepEqual(taskToggleChange("[X]", 0), { from: 1, to: 2, insert: " " });
});

test("wiki-links with aliases and headings", () => {
  const links = findWikiLinks("See [[deploy-steps]] and [[Architecture#Data|the design]].");
  assert.deepEqual(links.map((l) => l.title), ["deploy-steps", "Architecture"]);
  assert.equal("See [[deploy-steps]] and [[Architecture#Data|the design]].".slice(links[1].shownFrom, links[1].shownTo), "the design");
  assert.deepEqual(findWikiLinks("[[ ]] and [[]]"), []);
});

test("wiki-link autocomplete", () => {
  assert.equal(wikiQuery("text [[dep"), "dep");
  assert.equal(wikiQuery("text [[done]] more"), null);
  assert.deepEqual(wikiCompletions(["architecture", "deploy-steps", "Redeploy", "first-week", "deploy-steps"], "dep"), ["deploy-steps", "Redeploy"]);
  assert.equal(wikiCompletions(["a", "b"], "").length, 2);
});

test("image paste message shape", () => {
  assert.deepEqual(imagePasteMessage(3, "image/png", "iVBO"), { type: "pasteImage", id: 3, mime: "image/png", data: "iVBO" });
  assert.equal(imageMarkdown("assets/Pasted image (1).png"), "![](assets/Pasted%20image%20%281%29.png)");
});

test("image sources resolve against the note's folder", () => {
  assert.equal(resolveAsset("lattice://vault/Lattice/", "assets/a%20b.png"), "lattice://vault/Lattice/assets/a%20b.png");
  assert.equal(resolveAsset("lattice://vault/Lattice/", "https://x.example/i.png"), "https://x.example/i.png");
});

test("tables split into rows without the delimiter", () => {
  assert.deepEqual(parseTable(["| Env | URL |", "|---|:---:|", "| Dev | a\\|b |"]), [["Env", "URL"], ["Dev", "a|b"]]);
});

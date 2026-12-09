import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const AppSearch = loadLib("AppSearch.js");

const SAMPLE_ENTRIES = [
  { id: "brave-browser", name: "Brave Web Browser", genericName: "Web Browser", comment: "Access the Internet", keywords: ["internet", "web"] },
  { id: "com.microsoft.VSCode", name: "Visual Studio Code", genericName: "Text Editor", comment: "Code Editing", keywords: ["ide", "editor"] },
  { id: "org.gnome.Calculator", name: "Calculator", genericName: "Calculator", comment: "Perform arithmetic", keywords: ["math"] },
  { id: "hidden-tool", name: "Hidden", noDisplay: true }
];

test("sortedEntries hides noDisplay items and sorts alphabetically with empty query", () => {
  const rows = AppSearch.sortedEntries(SAMPLE_ENTRIES, "");
  assert.deepEqual(rows.map((r) => r.entry.id), [
    "brave-browser",
    "org.gnome.Calculator",
    "com.microsoft.VSCode"
  ]);
});

test("fuzzyScore ranks direct prefix matches above acronym and keyword matches", () => {
  const rows = AppSearch.sortedEntries(SAMPLE_ENTRIES, "vsc");
  assert.equal(rows.length, 1);
  assert.equal(rows[0].entry.id, "com.microsoft.VSCode");

  const mathRows = AppSearch.sortedEntries(SAMPLE_ENTRIES, "math");
  assert.equal(mathRows.length, 1);
  assert.equal(mathRows[0].entry.id, "org.gnome.Calculator");
});

test("sortedEntries respects hiddenCallback filter", () => {
  const rows = AppSearch.sortedEntries(SAMPLE_ENTRIES, "", (e) => e.id === "brave-browser");
  assert.equal(rows.some((r) => r.entry.id === "brave-browser"), false);
});

import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const DockLogic = loadLib("DockLogic.js");

test("normalizeId strips .desktop suffix and deduplicates pinnedIds", () => {
  assert.equal(DockLogic.normalizeId("brave-browser.desktop"), "brave-browser");
  assert.deepEqual(
    DockLogic.pinnedIds({ pinned: ["brave.desktop", "brave", "folio", ""] }, {}),
    ["brave", "folio"]
  );
  assert.deepEqual(
    DockLogic.pinnedIds({}, { pinned: ["omarchy-terminal.desktop"] }),
    ["omarchy-terminal"]
  );
});

test("buildItems merges pinned and running/minimized windows cleanly", () => {
  const windows = [
    { key: "brave", hasEntry: true, workspaceId: 1, minimized: false },
    { key: "calc", hasEntry: true, workspaceId: 2, minimized: false },
    { key: "hidden-scratch", hasEntry: false, workspaceId: -1, minimized: false },
    { key: "min-app", hasEntry: false, workspaceId: -99, minimized: true }
  ];

  const withRunning = DockLogic.buildItems(["brave", "folio"], windows, true);
  assert.deepEqual(withRunning.map((i) => i.key), ["brave", "folio", "calc", "min-app"]);
  assert.equal(withRunning[0].windows.length, 1);
  assert.equal(withRunning[1].windows.length, 0);

  const pinnedOnly = DockLogic.buildItems(["brave", "folio"], windows, false);
  assert.deepEqual(pinnedOnly.map((i) => i.key), ["brave", "folio"]);
});

test("externalInsertIndex preserves hysteresis inside open insertion slot", () => {
  assert.equal(DockLogic.externalInsertIndex(10, 0, 40, 5, -1), 0);
  assert.equal(DockLogic.externalInsertIndex(95, 0, 40, 5, 2), 2);
  assert.equal(DockLogic.externalInsertIndex(118, 0, 40, 5, 2), 2);
  assert.equal(DockLogic.externalInsertIndex(250, 0, 40, 5, 2), 5);
});

test("scrollbarGeometry and scrollOffsetFromThumb round-trip accurately", () => {
  const nonScroll = DockLogic.scrollbarGeometry(0, 200, 300, 280, 22);
  assert.equal(nonScroll.scrollable, false);

  const mid = DockLogic.scrollbarGeometry(250, 1000, 500, 400, 22);
  assert.equal(mid.scrollable, true);
  assert.equal(mid.maxScroll, 500);
  assert.equal(mid.thumbLength, 200);
  assert.equal(mid.thumbPos, 100);
  assert.equal(DockLogic.scrollOffsetFromThumb(mid.thumbPos, mid.maxThumbTravel, mid.maxScroll), 250);
});

test("safePlainText strips markup brackets, newlines, and caps length", () => {
  assert.equal(DockLogic.safePlainText("<b>App\nName</b>", 20), "bApp Name/b");
  assert.equal(DockLogic.safePlainText("A".repeat(100), 10), "AAAAAAAAA…");
});

test("pickWindow prefers current workspace, then minimized, and cycles activated", () => {
  const windows = [
    { workspaceId: 2, minimized: false, activated: false },
    { workspaceId: 1, minimized: false, activated: true },
    { workspaceId: 1, minimized: false, activated: false }
  ];
  assert.equal(DockLogic.pickWindow(windows, 1), 2);
});

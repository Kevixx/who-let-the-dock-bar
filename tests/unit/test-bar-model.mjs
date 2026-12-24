import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const BarModel = loadLib("BarModel.js");

test("normalizePosition falls back to top for unknown edges", () => {
  assert.equal(BarModel.normalizePosition("bottom"), "bottom");
  assert.equal(BarModel.normalizePosition("left"), "left");
  assert.equal(BarModel.normalizePosition("diagonal"), "top");
});

test("slotEdge assigns firstEdge and lastEdge on center sections", () => {
  assert.equal(BarModel.slotEdge(3, 0, "center", "end", "start"), "end");
  assert.equal(BarModel.slotEdge(3, 1, "center", "end", "start"), "center");
  assert.equal(BarModel.slotEdge(3, 2, "center", "end", "start"), "start");
  assert.equal(BarModel.slotEdge(1, 0, "center", "end", "start"), "center");
});

test("layoutWidgets assigns stable keys across section updates", () => {
  const memo = {};
  const first = BarModel.layoutWidgets({
    left: [{ id: "omarchy.menu" }],
    center: [{ id: "omarchy.clock" }],
    right: [{ id: "omarchy.tray" }, { id: "io.github.kevixx.who-let-the-dock-bar" }]
  }, memo);

  const second = BarModel.layoutWidgets({
    left: [{ id: "omarchy.menu" }, { id: "io.github.kevixx.who-let-the-dock-bar" }],
    center: [{ id: "omarchy.clock" }],
    right: [{ id: "omarchy.tray" }]
  }, memo);

  assert.equal(first.sections.right[1], second.sections.left[1]);
});

test("moveEntry and removeEntry mutate layout cleanly", () => {
  const cfg = {
    bar: {
      layout: {
        left: [{ id: "omarchy.menu" }],
        right: [{ id: "omarchy.tray" }, { id: "io.github.kevixx.who-let-the-dock-bar" }]
      }
    }
  };
  const moved = BarModel.moveEntry(cfg, {
    from: { region: "right", index: 1, id: "io.github.kevixx.who-let-the-dock-bar" },
    to: { region: "left", index: 1 }
  });
  assert.equal(moved, true);
  assert.deepEqual(cfg.bar.layout.left.map((e) => e.id), ["omarchy.menu", "io.github.kevixx.who-let-the-dock-bar"]);

  const removed = BarModel.removeEntry(cfg, { region: "left", index: 1, id: "io.github.kevixx.who-let-the-dock-bar" });
  assert.equal(removed, true);
  assert.deepEqual(cfg.bar.layout.left.map((e) => e.id), ["omarchy.menu"]);
});

test("dragDistanceOutside returns 0 inside strip and positive distance outside", () => {
  assert.equal(BarModel.dragDistanceOutside({ x: 100, y: 20 }, 1000, 40), 0);
  assert.equal(BarModel.dragDistanceOutside({ x: 100, y: 70 }, 1000, 40), 30);
});

test("hasNullWidgetComponents detects Omarchy createObject null-component snapshots", () => {
  const layout = BarModel.layoutWidgets({
    left: [{ id: "omarchy.menu" }],
    center: [{ id: "omarchy.clock" }],
    right: [{ id: "omarchy.tray" }]
  }, {});

  // Empty fallback registry is not considered broken.
  assert.equal(BarModel.hasNullWidgetComponents(layout, {}), false);

  // Recreated PluginBarWidgetRegistryApi with all null components triggers repair.
  assert.equal(BarModel.hasNullWidgetComponents(layout, {
    "omarchy.menu": { component: null, metadata: {} },
    "omarchy.clock": { component: null, metadata: {} },
    "omarchy.tray": { component: null, metadata: {} }
  }), true);

  // Live registry with actual Component objects does not trigger repair.
  assert.equal(BarModel.hasNullWidgetComponents(layout, {
    "omarchy.menu": { component: { status: 1 }, metadata: {} },
    "omarchy.clock": { component: { status: 1 }, metadata: {} },
    "omarchy.tray": { component: null, metadata: {} }
  }), false);
});

test("pluginBarApiCacheKey isolates facades per display, island, and plugin", () => {
  const dp1Main = BarModel.pluginBarApiCacheKey("DP-1", "main", "io.github.aryan-techie.todoist");
  const edp2Main = BarModel.pluginBarApiCacheKey("eDP-2", "main", "io.github.aryan-techie.todoist");
  const dp1Isl2 = BarModel.pluginBarApiCacheKey("DP-1", "island-2", "io.github.aryan-techie.todoist");
  const dp1Other = BarModel.pluginBarApiCacheKey("DP-1", "main", "ssupt.bluetooth-audio");

  assert.equal(dp1Main, "DP-1::main::io.github.aryan-techie.todoist");
  assert.equal(edp2Main, "eDP-2::main::io.github.aryan-techie.todoist");
  assert.notEqual(dp1Main, edp2Main);
  assert.notEqual(dp1Main, dp1Isl2);
  assert.notEqual(dp1Main, dp1Other);
  assert.equal(BarModel.pluginBarApiCacheKey("", "", "custom.widget"), "::main::custom.widget");
  assert.equal(BarModel.pluginBarApiCacheKey("DP-1", "main", ""), "");
});

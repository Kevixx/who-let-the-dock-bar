import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const ConfigStore = loadLib("ConfigStore.js");
const PresetStore = loadLib("PresetStore.js");

function buildSampleStudioConfig() {
  let cfg = ConfigStore.normalize({
    visibilityMode: "hover",
    autoHideDelay: 3.5,
    heightPercent: 4.2,
    lengthMode: "fixed",
    lengthPercent: 72,
    barAlignment: "start",
    offsetTopPercent: 1.25,
    offsetBottomPercent: 1.5,
    offsetLeftPercent: 2.0,
    offsetRightPercent: 2.5,
    cornerRadiusPercent: 40,
    cornerTopLeft: "out",
    cornerTopRight: "in",
    cornerBottomLeft: "straight",
    cornerBottomRight: "in",
    cornerTopLeftRadiusPercent: 60,
    backgroundColor: "#1E1E2E",
    backgroundOpacity: 82.5,
    iconColor: "#89B4FA",
    textWeight: 700,
    textShadow: 35,
    backgroundImage: "~/Pictures/bar-bg.png",
    backgroundImageOpacity: 65,
    backgroundImageFit: "screen",
    borderStyle: "glow",
    borderColor: "#CBA6F7",
    borderOpacity: 90,
    borderWidthPercent: 8,
    sectionGapPercent: 45,
    endPaddingPercent: 32,
    reserveSpace: true,
    slideAnimation: true,
    slideDirection: "up",
    slideDuration: 260,
    fadeOnHide: false,
    dockEnabled: true,
    dockSection: "right",
    dockIconScale: 0.78,
    dockIconGapPercent: 42,
    dockShowRunning: false,
    dockShowAppsButton: true,
    standaloneDockVisibility: "always",
    standaloneDockManaged: true,
    settingsWidgetSeeded: true,
    mainName: "Primary Bar",
    mainVisibilityOverride: "always",
    mainDisplays: ["DP-1"],
    mainStyle: {
      backgroundColor: "#11111B",
      borderStyle: "solid"
    },
    searchEnabled: true,
    searchSection: "left",
    desktopAppsEnabled: true,
    desktopAppsShortcutMode: "timed",
    desktopAppsAutoHideDelay: 6.5,
    desktopAppsSearchEnabled: true,
    desktopAppsSearchPosition: "bottom",
    desktopAppsSearchFixed: true,
    desktopAppsSearchTopOffsetPercent: 8.5,
    desktopAppsScrollDirection: "vertical",
    desktopAppsScrollbarPosition: "left",
    desktopAppsPageIndicatorPosition: "top",
    desktopAppsTileStyle: "glass",
    desktopAppsColumns: 8,
    desktopAppsRows: 5,
    desktopAppsIconSizePercent: 6.4,
    desktopAppsTilePaddingPercent: 40,
    desktopAppsMarginTopPercent: 10,
    desktopAppsMarginBottomPercent: 9,
    desktopAppsMarginLeftPercent: 8,
    desktopAppsMarginRightPercent: 8,
    desktopAppsDisplays: ["DP-1", "HDMI-A-1"],
    desktopAppsOrder: ["brave-browser", "kitty", "nautilus"]
  });

  const c2 = ConfigStore.createIsland(cfg, "top");
  cfg = c2.cfg;
  const id2 = c2.island.id;
  cfg = ConfigStore.updateIsland(cfg, id2, {
    name: "Status Pill",
    position: "bottom",
    barAlignment: "end",
    offsetBottomPercent: 3.2,
    lengthMode: "auto",
    visibilityOverride: "manual",
    displays: ["@primary"],
    widgets: ["omarchy.clock", "omarchy.network"]
  });
  cfg = ConfigStore.patchIslandStyle(cfg, id2, {
    backgroundColor: "#4C1D24",
    borderStyle: "dashed",
    borderColor: "#F38BA8",
    slideDirection: "down",
    heightPercent: 3.8
  });
  cfg = ConfigStore.assignDockToIsland(cfg, id2);
  cfg = ConfigStore.assignSearchToIsland(cfg, id2);
  return { cfg, island2Id: id2 };
}

test("whole studio preset round-trips all categories while preserving system and user-order fields", () => {
  const { cfg: studioCfg, island2Id } = buildSampleStudioConfig();
  const preset = PresetStore.capturePreset(studioCfg, {
    name: "Full Workstation",
    categories: PresetStore.CATEGORIES,
    scopeMode: "all",
    barPosition: "top",
    now: "2026-12-21T10:00:00Z"
  }, ConfigStore);

  assert.ok(preset);
  assert.equal(PresetStore.isWholeStudio(preset.categories, preset.scopeMode), true);
  assert.equal(preset.data.barPosition, "top");
  assert.equal(preset.data.islands.length, 1);
  assert.equal(preset.data.dock.dockIslandId, island2Id);
  assert.equal(preset.data.search.searchIslandId, island2Id);

  // Start from a very different config with user's own dock ownership & desktopAppsOrder.
  const currentCfg = ConfigStore.normalize({
    visibilityMode: "manual",
    heightPercent: 2.8,
    dockEnabled: false,
    standaloneDockVisibility: "off",
    standaloneDockManaged: false,
    settingsWidgetSeeded: false,
    desktopAppsOrder: ["firefox", "alacritty"]
  });

  const res = PresetStore.applyPreset(currentCfg, preset, {}, ConfigStore);
  assert.equal(res.ok, true);
  assert.equal(res.barPosition, "top");
  assert.equal(res.dockEnabledChanged, true);
  assert.equal(res.nextDockEnabled, true);

  // Full studio restored:
  assert.equal(res.cfg.heightPercent, 4.2);
  assert.equal(res.cfg.backgroundColor, "#1E1E2E");
  assert.equal(res.cfg.borderStyle, "glow");
  assert.equal(res.cfg.visibilityMode, "hover");
  assert.equal(res.cfg.reserveSpace, true);
  assert.equal(res.cfg.mainName, "Primary Bar");
  assert.equal(res.cfg.mainStyle.backgroundColor, "#11111B");
  assert.equal(res.cfg.islands.length, 1);
  assert.equal(res.cfg.islands[0].name, "Status Pill");
  assert.equal(res.cfg.islands[0].position, "bottom");
  assert.deepEqual(res.cfg.islands[0].widgets, ["omarchy.clock", "omarchy.network"]);
  assert.equal(res.cfg.islands[0].style.backgroundColor, "#4C1D24");
  assert.equal(res.cfg.dockEnabled, true);
  assert.equal(res.cfg.dockIslandId, island2Id);
  assert.equal(res.cfg.searchEnabled, true);
  assert.equal(res.cfg.searchIslandId, island2Id);
  assert.equal(res.cfg.desktopAppsEnabled, true);
  assert.equal(res.cfg.desktopAppsShortcutMode, "timed");
  assert.equal(res.cfg.desktopAppsAutoHideDelay, 6.5);
  assert.equal(res.cfg.desktopAppsSearchPosition, "bottom");
  assert.equal(res.cfg.desktopAppsScrollbarPosition, "left");
  assert.equal(res.cfg.desktopAppsPageIndicatorPosition, "top");
  assert.equal(res.cfg.desktopAppsColumns, 8);
  assert.equal(res.cfg.desktopAppsTileStyle, "glass");

  // System-managed and user-order fields MUST remain untouched:
  assert.equal(res.cfg.standaloneDockVisibility, "off");
  assert.equal(res.cfg.standaloneDockManaged, false);
  assert.equal(res.cfg.settingsWidgetSeeded, false);
  assert.deepEqual(res.cfg.desktopAppsOrder, ["firefox", "alacritty"]);
});

test("selective category loading from a whole-studio preset applies ONLY chosen categories", () => {
  const { cfg: studioCfg } = buildSampleStudioConfig();
  const fullPreset = PresetStore.capturePreset(studioCfg, {
    name: "Studio Snapshot",
    categories: PresetStore.CATEGORIES,
    scopeMode: "all",
    barPosition: "top"
  }, ConfigStore);

  const currentCfg = ConfigStore.normalize({
    visibilityMode: "manual",
    slideDirection: "left",
    heightPercent: 2.5,
    backgroundColor: "#0F172A",
    offsetTopPercent: 0.2,
    dockEnabled: false,
    desktopAppsEnabled: false,
    desktopAppsColumns: 4
  });

  // Load ONLY barStyling from the whole-studio preset!
  const res = PresetStore.applyPreset(currentCfg, fullPreset, {
    categories: ["barStyling"],
    targetMode: "original"
  }, ConfigStore);

  assert.equal(res.ok, true);
  assert.equal(res.barPosition, ""); // barPlacement was not selected
  assert.equal(res.dockEnabledChanged, false);
  assert.equal(res.cfg.heightPercent, 4.2);
  assert.equal(res.cfg.backgroundColor, "#1E1E2E");
  assert.equal(res.cfg.borderStyle, "glow");
  assert.equal(res.cfg.mainStyle.backgroundColor, "#11111B");

  // Unselected categories must remain untouched!
  assert.equal(res.cfg.visibilityMode, "manual");
  assert.equal(res.cfg.slideDirection, "left");
  assert.equal(res.cfg.offsetTopPercent, 0.2);
  assert.equal(res.cfg.islands.length, 0);
  assert.equal(res.cfg.dockEnabled, false);
  assert.equal(res.cfg.desktopAppsEnabled, false);
  assert.equal(res.cfg.desktopAppsColumns, 4);
});

test("island-scoped preset captures resolved settings and applies to original, another island, or all bars", () => {
  const { cfg: studioCfg, island2Id } = buildSampleStudioConfig();

  // Save ONLY Island 2's styling + behavior.
  const islPreset = PresetStore.capturePreset(studioCfg, {
    name: "Crimson Status Look",
    categories: ["barStyling", "barBehavior"],
    scopeMode: "islands",
    islandIds: [island2Id],
    barPosition: "top"
  }, ConfigStore);

  assert.ok(islPreset);
  assert.equal(islPreset.scopeMode, "islands");
  assert.deepEqual(islPreset.islandIds, [island2Id]);
  assert.equal(islPreset.data.islands.length, 1);
  // Resolved values include both island overrides and inherited global values:
  assert.equal(islPreset.data.islands[0].styling.backgroundColor, "#4C1D24");
  assert.equal(islPreset.data.islands[0].styling.iconColor, "#89B4FA");
  assert.equal(islPreset.data.islands[0].behavior.slideDirection, "down");
  assert.equal(islPreset.data.islands[0].behavior.visibilityMode, "manual");

  // 1. Apply ONLY styling onto Main in a fresh config with two islands.
  let dest = ConfigStore.normalize({
    visibilityMode: "always",
    backgroundColor: "#27272A",
    slideDirection: "right"
  });
  const extra = ConfigStore.createIsland(dest, "bottom");
  dest = extra.cfg;
  const destIsl2 = extra.island.id;

  const toMain = PresetStore.applyPreset(dest, islPreset, {
    categories: ["barStyling"],
    targetMode: "island",
    targetIslandId: "main"
  }, ConfigStore);
  assert.equal(toMain.ok, true);
  assert.deepEqual(toMain.touchedTargets, ["main"]);
  assert.equal(toMain.cfg.mainStyle.backgroundColor, "#4C1D24");
  assert.equal(toMain.cfg.mainStyle.borderStyle, "dashed");
  assert.equal(toMain.cfg.mainVisibilityOverride, "inherit"); // behavior not selected
  assert.equal(toMain.cfg.backgroundColor, "#27272A"); // global untouched

  // 2. Apply styling + behavior onto All Bars & Islands.
  const toAll = PresetStore.applyPreset(dest, islPreset, {
    categories: ["barStyling", "barBehavior"],
    targetMode: "all"
  }, ConfigStore);
  assert.equal(toAll.ok, true);
  assert.equal(toAll.cfg.backgroundColor, "#4C1D24");
  assert.equal(toAll.cfg.borderStyle, "dashed");
  assert.equal(toAll.cfg.slideDirection, "down");
  assert.equal(toAll.cfg.visibilityMode, "manual");
  // Cleared conflicting overrides on existing islands too:
  assert.equal(toAll.cfg.islands[0].style.backgroundColor, undefined);

  // 3. Apply original scope onto a config where Island 2 was deleted -> reports missing target cleanly.
  const noIslands = ConfigStore.defaults();
  assert.deepEqual(PresetStore.findMissingOriginalTargets(noIslands, islPreset, ConfigStore), ["Status Pill"]);
  const missingRes = PresetStore.applyPreset(noIslands, islPreset, { targetMode: "original" }, ConfigStore);
  assert.equal(missingRes.ok, false);
  assert.equal(missingRes.error, "no_matching_targets");
  assert.deepEqual(missingRes.missingTargets, ["Status Pill"]);

  // 4. Apply original scope when destIsl2 has the matching ID -> succeeds cleanly.
  const origRes = PresetStore.applyPreset(dest, islPreset, { targetMode: "original" }, ConfigStore);
  assert.equal(origRes.ok, true);
  assert.deepEqual(origRes.touchedTargets, [destIsl2]);
  assert.equal(origRes.cfg.islands[0].style.backgroundColor, "#4C1D24");
  assert.equal(origRes.cfg.islands[0].style.slideDirection, "down");
  assert.equal(origRes.cfg.islands[0].visibilityOverride, "manual");
});

test("applying multi-island preset to a single target lets caller choose sourceIslandId", () => {
  const { cfg: studioCfg, island2Id } = buildSampleStudioConfig();
  const multiPreset = PresetStore.capturePreset(studioCfg, {
    name: "Two Island Mix",
    categories: ["barStyling"],
    scopeMode: "all",
    barPosition: "top"
  }, ConfigStore);

  const sources = PresetStore.listPresetSourceIslands(multiPreset);
  assert.equal(sources.length, 2);
  assert.equal(sources[0].id, "main");
  assert.equal(sources[1].id, island2Id);

  const dest = ConfigStore.defaults();
  const fromIsland2 = PresetStore.applyPreset(dest, multiPreset, {
    categories: ["barStyling"],
    targetMode: "island",
    targetIslandId: "main",
    sourceIslandId: island2Id
  }, ConfigStore);
  assert.equal(fromIsland2.ok, true);
  assert.equal(fromIsland2.cfg.mainStyle.backgroundColor, "#4C1D24");
  assert.equal(fromIsland2.cfg.mainStyle.borderStyle, "dashed");
});

test("library CRUD, sanitization, parse errors, and MAX_PRESETS / MAX_PRESETS_FILE_CHARS bounds", () => {
  let lib = PresetStore.emptyLibrary();
  const p1 = PresetStore.capturePreset(ConfigStore.defaults(), {
    name: "  My \n Clean\tPreset  ",
    categories: ["barStyling"],
    scopeMode: "all"
  }, ConfigStore);
  assert.equal(p1.name, "My Clean Preset");

  const up1 = PresetStore.upsertPreset(lib, p1, ConfigStore);
  assert.equal(up1.ok, true);
  lib = up1.library;
  assert.equal(lib.presets.length, 1);

  // Rename
  const ren = PresetStore.renamePreset(lib, p1.id, "Renamed Preset", "2026-12-21T11:00:00Z", ConfigStore);
  assert.equal(ren.ok, true);
  lib = ren.library;
  assert.equal(lib.presets[0].name, "Renamed Preset");

  // Serialize & parse round-trip
  const ser = PresetStore.serializeLibraryResult(lib, ConfigStore);
  assert.equal(ser.ok, true);
  const parsed = PresetStore.parseLibraryResult(ser.text, ConfigStore);
  assert.equal(parsed.ok, true);
  assert.equal(parsed.library.presets.length, 1);
  assert.equal(parsed.library.presets[0].name, "Renamed Preset");

  // Reject malformed, empty, invalid root, and oversized files cleanly
  assert.equal(PresetStore.parseLibraryResult("", ConfigStore).error, "empty");
  assert.equal(PresetStore.parseLibraryResult("{bad", ConfigStore).error, "parse_error");
  assert.equal(PresetStore.parseLibraryResult("[]", ConfigStore).error, "invalid_root");
  assert.equal(
    PresetStore.parseLibraryResult(" ".repeat(PresetStore.MAX_PRESETS_FILE_CHARS + 10), ConfigStore).error,
    "empty"
  );
  assert.equal(
    PresetStore.parseLibraryResult("x".repeat(PresetStore.MAX_PRESETS_FILE_CHARS + 10), ConfigStore).error,
    "too_large"
  );

  // Unsafe backgroundImage traversal & invalid colors are stripped on parse
  const hostileJson = JSON.stringify({
    version: 1,
    presets: [{
      id: "hostile-1",
      name: "Hostile",
      categories: ["barStyling"],
      scopeMode: "all",
      data: {
        global: {
          backgroundImage: "/home/user/../../etc/passwd",
          backgroundColor: "javascript:alert(1)",
          heightPercent: 9999
        },
        main: { style: {} },
        islands: []
      }
    }]
  });
  const sanitized = PresetStore.parseLibraryResult(hostileJson, ConfigStore);
  assert.equal(sanitized.ok, true);
  assert.equal(sanitized.library.presets[0].data.global.backgroundImage, "");
  assert.equal(sanitized.library.presets[0].data.global.backgroundColor, "");
  assert.equal(sanitized.library.presets[0].data.global.heightPercent, 40);

  // Reject saving builtin presets into user library
  const builtinUpsert = PresetStore.upsertPreset(lib, PresetStore.BUILTIN_PRESETS[0], ConfigStore);
  assert.equal(builtinUpsert.ok, false);

  // Delete
  const del = PresetStore.deletePreset(lib, p1.id, ConfigStore);
  assert.equal(del.ok, true);
  assert.equal(del.library.presets.length, 0);
});

test("built-in starter presets normalize cleanly and preserve user displays", () => {
  assert.ok(PresetStore.BUILTIN_PRESETS.length >= 3);
  const current = ConfigStore.normalize({
    mainDisplays: ["DP-2"],
    desktopAppsOrder: ["obsidian"]
  });

  for (const starter of PresetStore.BUILTIN_PRESETS) {
    const res = PresetStore.applyPreset(current, starter, { targetMode: "original" }, ConfigStore);
    assert.equal(res.ok, true, `Starter preset failed: ${starter.id}`);
    assert.deepEqual(res.cfg.mainDisplays, ["DP-2"]);
    assert.deepEqual(res.cfg.desktopAppsOrder, ["obsidian"]);
  }
});

test("feature-only presets (dock, search, appGrid) apply cleanly and dock-only updates per-island dock overrides", () => {
  const { cfg: studioCfg } = buildSampleStudioConfig();
  const dockPreset = PresetStore.capturePreset(studioCfg, {
    name: "Big Dock",
    categories: ["dock"],
    scopeMode: "all"
  }, ConfigStore);
  const gridPreset = PresetStore.capturePreset(studioCfg, {
    name: "Glass 8x5 Grid",
    categories: ["appGrid"],
    scopeMode: "all"
  }, ConfigStore);

  const cur = ConfigStore.normalize({
    heightPercent: 3.0,
    backgroundColor: "#27272A",
    dockEnabled: false,
    dockIconScale: 0.55,
    mainStyle: { dockIconScale: 0.5, backgroundColor: "#11111B" },
    desktopAppsEnabled: false,
    desktopAppsColumns: 5
  });

  const dRes = PresetStore.applyPreset(cur, dockPreset, {}, ConfigStore);
  assert.equal(dRes.ok, true);
  assert.equal(dRes.dockEnabledChanged, true);
  assert.equal(dRes.cfg.dockIconScale, 0.78);
  assert.equal(dRes.cfg.mainStyle.dockIconScale, undefined);
  assert.equal(dRes.cfg.mainStyle.backgroundColor, "#11111B"); // bar styling untouched
  assert.equal(dRes.cfg.desktopAppsColumns, 5); // appGrid untouched

  const gRes = PresetStore.applyPreset(cur, gridPreset, {}, ConfigStore);
  assert.equal(gRes.ok, true);
  assert.equal(gRes.cfg.desktopAppsEnabled, true);
  assert.equal(gRes.cfg.desktopAppsShortcutMode, "timed");
  assert.equal(gRes.cfg.desktopAppsAutoHideDelay, 6.5);
  assert.equal(gRes.cfg.desktopAppsColumns, 8);
  assert.equal(gRes.cfg.desktopAppsTileStyle, "glass");
  assert.equal(gRes.cfg.dockEnabled, false); // dock untouched
  assert.equal(gRes.cfg.backgroundColor, "#27272A"); // bar styling untouched
});

test("parseLibraryResult detects manipulated presets JSON, typo'd root keys, and dropped broken entries", () => {
  assert.equal(PresetStore.PRESETS_FILENAME, "presets.json");
  assert.equal(PresetStore.PRESETS_BACKUP_FILENAME, "presets.json.bak");
  assert.equal(PresetStore.LEGACY_PRESETS_FILENAME, "who-let-the-dock-bar-presets.json");
  assert.equal(PresetStore.LEGACY_PRESETS_BACKUP_FILENAME, "who-let-the-dock-bar-presets.json.bak");

  // Clean serialized library has zero warnings and zero dropped entries.
  const { cfg: studioCfg } = buildSampleStudioConfig();
  const captured = PresetStore.capturePreset(studioCfg, {
    name: "Clean Preset",
    categories: PresetStore.CATEGORIES,
    scopeMode: "all",
    barPosition: "top"
  }, ConfigStore);
  const lib = PresetStore.upsertPreset(PresetStore.emptyLibrary(), captured, ConfigStore).library;
  const ser = PresetStore.serializeLibraryResult(lib, ConfigStore);
  assert.equal(ser.ok, true);
  const cleanParsed = PresetStore.parseLibraryResult(ser.text, ConfigStore);
  assert.equal(cleanParsed.ok, true);
  assert.equal(cleanParsed.droppedPresets, 0);
  assert.equal(cleanParsed.sanitized, false);

  // Typo'd root property ("preset" instead of "presets") or wrong type is rejected
  // as invalid_root rather than silently loading an empty library and overwriting the file.
  assert.equal(PresetStore.parseLibraryResult(JSON.stringify({ version: 1, preset: [captured] }), ConfigStore).error, "invalid_root");
  assert.equal(PresetStore.parseLibraryResult(JSON.stringify({ version: 1, presets: "oops" }), ConfigStore).error, "invalid_root");

  // Mixed valid + corrupted presets keeps valid entries and reports droppedPresets.
  const mixed = PresetStore.parseLibraryResult(JSON.stringify({
    version: 1,
    presets: [
      captured,
      { id: "", name: "No ID", categories: ["barStyling"] },
      { id: "broken-2", name: "No Categories", categories: ["nonexistent"] },
      null
    ]
  }), ConfigStore);
  assert.equal(mixed.ok, true);
  assert.equal(mixed.library.presets.length, 1);
  assert.equal(mixed.droppedPresets, 3);
  assert.equal(mixed.sanitized, true);

  // Valid preset with clamped hostile values reports sanitized: true, droppedPresets: 0.
  const clamped = PresetStore.parseLibraryResult(JSON.stringify({
    version: 1,
    presets: [{
      id: "clamped-1",
      name: "Clamped",
      categories: ["barStyling"],
      scopeMode: "all",
      data: {
        global: { heightPercent: 999, backgroundColor: "bad-color" },
        main: { style: {} },
        islands: []
      }
    }]
  }), ConfigStore);
  assert.equal(clamped.ok, true);
  assert.equal(clamped.droppedPresets, 0);
  assert.equal(clamped.sanitized, true);
  assert.equal(clamped.library.presets[0].data.global.heightPercent, 40);
  assert.equal(clamped.library.presets[0].data.global.backgroundColor, "");
});

test("PresetStore distinguishes plain JSON objects from lists and bounds conversions before preset limits", () => {
  const giantPlainObj = { length: 1_000_000_000 };
  const giantNullProto = Object.assign(Object.create(null), { length: 1_000_000_000 });
  const spoofedProto = Object.create(Array.prototype);
  spoofedProto.length = 1_000_000_000;

  assert.equal(PresetStore.isArrayLike([]), true);
  assert.equal(PresetStore.isArrayLike(["a", "b"]), true);
  assert.equal(PresetStore.isArrayLike(giantPlainObj), false);
  assert.equal(PresetStore.isArrayLike(giantNullProto), false);
  assert.equal(PresetStore.isArrayLike(spoofedProto), false);
  assert.equal(PresetStore.isArrayLike("12345"), false);

  assert.deepEqual(PresetStore.toArray(giantPlainObj), []);
  assert.deepEqual(PresetStore.toArray(giantNullProto), []);
  assert.deepEqual(PresetStore.toArray(spoofedProto), []);
  assert.deepEqual(PresetStore.toPlain(giantPlainObj), { length: 1_000_000_000 });

  // Explicit and default element caps bound real arrays before copying/converting.
  const largeArr = Array.from({ length: 2000 }, (_, i) => i);
  assert.equal(PresetStore.toArray(largeArr).length, PresetStore.MAX_CONVERT_LIST_ITEMS);
  assert.equal(PresetStore.toArray(largeArr, 12).length, 12);
  assert.equal(PresetStore.toPlain(largeArr).length, PresetStore.MAX_CONVERT_LIST_ITEMS);

  // Deeply nested payloads and oversized objects stay strictly bounded without stack overflow.
  let nested = { leaf: 1 };
  for (let i = 0; i < 60; i++) nested = { child: nested };
  const plainNested = PresetStore.toPlain(nested);
  assert.ok(plainNested && typeof plainNested === "object");

  const wideObj = {};
  for (let i = 0; i < 600; i++) wideObj["k" + i] = i;
  assert.equal(Object.keys(PresetStore.toPlain(wideObj)).length, PresetStore.MAX_CONVERT_OBJECT_KEYS);

  // Direct normalizeLibrary / normalizePreset reject plain objects masquerading as lists in O(1).
  assert.deepEqual(
    PresetStore.normalizeLibrary({ version: 1, presets: { length: 1_000_000_000 } }, ConfigStore),
    PresetStore.emptyLibrary()
  );
  assert.equal(
    PresetStore.normalizePreset({ id: "fake-cats", name: "Fake", categories: { length: 1_000_000_000 } }, ConfigStore),
    null
  );

  // Watched-file loader (parseLibraryResult) handles plain objects with huge `length` safely & fast.
  const t0 = Date.now();
  assert.equal(
    PresetStore.parseLibraryResult(JSON.stringify({ version: 1, presets: { length: 1_000_000_000 } }), ConfigStore).error,
    "invalid_root"
  );

  const nestedGiantJson = JSON.stringify({
    version: 1,
    length: 1_000_000_000,
    presets: [
      { id: "bad-cats", name: "Bad Cats", categories: { length: 1_000_000_000 } },
      {
        id: "giant-data",
        name: "Giant Data",
        categories: ["barStyling"],
        scopeMode: "all",
        data: {
          global: { length: 1_000_000_000, backgroundColor: "#1E1E2E" },
          main: { style: { length: 1_000_000_000 } },
          islands: { length: 1_000_000_000 }
        }
      }
    ]
  });
  const nestedRes = PresetStore.parseLibraryResult(nestedGiantJson, ConfigStore);
  assert.equal(nestedRes.ok, true);
  assert.equal(nestedRes.droppedPresets, 1);
  assert.equal(nestedRes.sanitized, true);
  assert.equal(nestedRes.library.presets.length, 1);
  assert.equal(nestedRes.library.presets[0].data.global.backgroundColor, "#1E1E2E");
  assert.deepEqual(nestedRes.library.presets[0].data.islands, []);

  // Sub-256KB file with 60,000 malformed preset entries completes well under 250ms (bounded scan).
  const manyBrokenJson = '{"version":1,"presets":[' + Array(60000).fill("{}").join(",") + "]}";
  assert.ok(manyBrokenJson.length < PresetStore.MAX_PRESETS_FILE_CHARS);
  const manyBrokenRes = PresetStore.parseLibraryResult(manyBrokenJson, ConfigStore);
  assert.equal(manyBrokenRes.ok, true);
  assert.equal(manyBrokenRes.library.presets.length, 0);
  assert.equal(manyBrokenRes.droppedPresets, 60000);
  assert.equal(manyBrokenRes.sanitized, true);

  // Sub-256KB file with a valid preset carrying 60,000 malformed islands stays bounded.
  const manyIslandsJson =
    '{"version":1,"presets":[{"id":"many-isl","name":"Many","categories":["barStyling"],"scopeMode":"all","data":{"global":{},"main":{"style":{}},"islands":['
    + Array(60000).fill("{}").join(",")
    + "]}}]}";
  assert.ok(manyIslandsJson.length < PresetStore.MAX_PRESETS_FILE_CHARS);
  const manyIslandsRes = PresetStore.parseLibraryResult(manyIslandsJson, ConfigStore);
  assert.equal(manyIslandsRes.ok, true);
  assert.equal(manyIslandsRes.library.presets.length, 1);
  assert.deepEqual(manyIslandsRes.library.presets[0].data.islands, []);
  assert.equal(manyIslandsRes.sanitized, true);

  const elapsedMs = Date.now() - t0;
  assert.ok(elapsedMs < 1000, `Expected bounded parse in < 1000ms, took ${elapsedMs}ms`);
});

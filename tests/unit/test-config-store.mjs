import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const ConfigStore = loadLib("ConfigStore.js");

test("defaults return valid schema v1 configuration", () => {
  const cfg = ConfigStore.defaults();
  assert.equal(cfg.version, 1);
  assert.equal(cfg.visibilityMode, "manual");
  assert.equal(cfg.lengthMode, "auto");
  assert.equal(cfg.barAlignment, "center");
  assert.equal(cfg.backgroundOpacity, -1);
  assert.equal(cfg.cornerRadius, 28);
  assert.equal("cornerMode" in cfg, false);
  assert.equal(cfg.cornerTopLeft, true);
  assert.equal(cfg.cornerTopRight, true);
  assert.equal(cfg.cornerBottomLeft, true);
  assert.equal(cfg.cornerBottomRight, true);
  assert.equal(cfg.offset, 4);
  assert.equal(cfg.offsetTop, 4);
  assert.equal(cfg.offsetRight, 4);
  assert.equal(cfg.offsetBottom, 4);
  assert.equal(cfg.offsetLeft, 4);
  assert.equal(cfg.dockEnabled, false);
  assert.equal(cfg.slideDirection, "auto");
  assert.equal(ConfigStore.normalize({}).dockEnabled, false);
});

test("normalize clamps out-of-range numeric fields and invalid enums", () => {
  const cfg = ConfigStore.normalize({
    visibilityMode: "invalid",
    autoHideDelay: 99,
    height: 2,
    lengthMode: "giant",
    lengthPercent: 10,
    barAlignment: "diagonal",
    offset: -5,
    offsetTop: 100,
    offsetBottom: 0,
    offsetLeft: 16,
    offsetRight: -2,
    cornerRadius: 99,
    cornerTopLeft: false,
    cornerBottomRight: false,
    backgroundOpacity: 150,
    sectionGap: -10,
    endPadding: 99,
    slideDirection: "diagonal",
    dockIconScale: 5.0
  });

  assert.equal(cfg.visibilityMode, "manual");
  assert.equal(cfg.autoHideDelay, 15.0);
  assert.equal(cfg.height, 24);
  assert.equal(cfg.lengthMode, "auto");
  assert.equal(cfg.lengthPercent, 35);
  assert.equal(cfg.barAlignment, "center");
  assert.equal(cfg.offset, 0);
  assert.equal(cfg.offsetTop, 48);
  assert.equal(cfg.offsetBottom, 0);
  assert.equal(cfg.offsetLeft, 16);
  assert.equal(cfg.offsetRight, 0);
  assert.equal(cfg.cornerRadius, 28);
  assert.equal(cfg.cornerTopLeft, false);
  assert.equal(cfg.cornerTopRight, true);
  assert.equal(cfg.cornerBottomLeft, true);
  assert.equal(cfg.cornerBottomRight, false);
  assert.equal(cfg.backgroundOpacity, 100);
  assert.equal(cfg.sectionGap, 0);
  assert.equal(cfg.endPadding, 24);
  assert.equal(cfg.slideDirection, "auto");
  assert.equal(cfg.dockIconScale, 0.82);
});

test("normalize migrates legacy single offset, cornerMode, and full lengthMode", () => {
  const cfg = ConfigStore.normalize({ offset: 12 });
  assert.equal(cfg.offsetTop, 12);
  assert.equal(cfg.offsetRight, 12);
  assert.equal(cfg.offsetBottom, 12);
  assert.equal(cfg.offsetLeft, 12);

  assert.equal(ConfigStore.normalize({ cornerMode: "sharp", cornerRadius: 12 }).cornerRadius, 0);
  assert.equal(ConfigStore.normalize({ cornerMode: "pill", cornerRadius: 12 }).cornerRadius, 28);
  assert.equal(ConfigStore.normalize({ cornerMode: "custom", cornerRadius: 10 }).cornerRadius, 10);

  const migratedFull = ConfigStore.normalize({ lengthMode: "full", lengthPercent: 60 });
  assert.equal(migratedFull.lengthMode, "fixed");
  assert.equal(migratedFull.lengthPercent, 100);
});

test("backgroundOpacity preserves 0% transparent and -1 auto", () => {
  assert.equal(ConfigStore.normalize({ backgroundOpacity: 0 }).backgroundOpacity, 0);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: -1 }).backgroundOpacity, -1);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: null }).backgroundOpacity, -1);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: 35 }).backgroundOpacity, 35);
});

test("sectionGap accepts 0 through 32", () => {
  assert.equal(ConfigStore.normalize({ sectionGap: 0 }).sectionGap, 0);
  assert.equal(ConfigStore.normalize({ sectionGap: 32 }).sectionGap, 32);
  assert.equal(ConfigStore.normalize({ sectionGap: 60 }).sectionGap, 32);
});

test("parseJson and serialize round-trip safely and reject malformed/oversized JSON", () => {
  const patched = ConfigStore.withPatch(ConfigStore.defaults(), {
    visibilityMode: "timed",
    barAlignment: "start",
    offsetBottom: 0,
    offsetLeft: 0,
    cornerTopRight: true,
    cornerTopLeft: false,
    backgroundOpacity: 60
  });
  const roundTripped = ConfigStore.parseJson(ConfigStore.serialize(patched));
  assert.deepEqual(roundTripped, patched);

  assert.deepEqual(ConfigStore.parseJson("{broken"), ConfigStore.defaults());
  assert.deepEqual(ConfigStore.parseJson("x".repeat(70000)), ConfigStore.defaults());
});

test("resolveRadius and resolvePillLength compute exact bounds", () => {
  assert.equal(ConfigStore.resolveRadius({ cornerRadius: 0 }, 40, 0), 0);
  assert.equal(ConfigStore.resolveRadius({ cornerRadius: 12 }, 40, 12), 12);
  assert.equal(ConfigStore.resolveRadius({ cornerRadius: 28 }, 40, 28), 20);
  assert.equal(ConfigStore.resolveRadius({ cornerRadius: 28 }, 56, 28), 28);

  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "fixed", lengthPercent: 100 }, 500, 1800, 34), 1800);
  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "auto" }, 500, 1800, 34), 500);
  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "auto" }, 2400, 1800, 34), 1800);
  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "fixed", lengthPercent: 50 }, 500, 1800, 34), 900);
  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "fixed", lengthPercent: 50 }, 1100, 1800, 34), 1100);
});

test("resolveSlideDirection and resolveSlideOffset support auto and custom up/down/left/right", () => {
  assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: "auto" }, "top"), "up");
  assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: "auto" }, "bottom"), "down");
  assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: "auto" }, "left"), "left");
  assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: "auto" }, "right"), "right");

  for (const dir of ["up", "down", "left", "right"]) {
    assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: dir }, "top"), dir);
    assert.equal(ConfigStore.resolveSlideDirection({ slideDirection: dir }, "right"), dir);
  }

  // At progress 0, offset is always {0, 0}.
  assert.deepEqual(ConfigStore.resolveSlideOffset("left", 0, 660, 4, 600, 34, 1920, 38, 6), { x: 0, y: 0 });

  // Horizontal top bar (1920x38, pill 600x34 at x=660, y=4): each direction exits cleanly past surface bounds.
  const up = ConfigStore.resolveSlideOffset("up", 1, 660, 4, 600, 34, 1920, 38, 6);
  assert.equal(4 + up.y + 34, -6);

  const down = ConfigStore.resolveSlideOffset("down", 1, 660, 4, 600, 34, 1920, 38, 6);
  assert.equal(4 + down.y, 44);

  const left = ConfigStore.resolveSlideOffset("left", 1, 660, 4, 600, 34, 1920, 38, 6);
  assert.equal(660 + left.x + 600, -6);

  const right = ConfigStore.resolveSlideOffset("right", 1, 660, 4, 600, 34, 1920, 38, 6);
  assert.equal(660 + right.x, 1926);

  assert.equal(ConfigStore.normalizeStandaloneDockVisibility("always"), "always");
  assert.equal(ConfigStore.normalizeStandaloneDockVisibility("hidden"), "hidden");
  assert.equal(ConfigStore.normalizeStandaloneDockVisibility("off"), "off");
  assert.equal(ConfigStore.normalizeStandaloneDockVisibility("invalid"), "first-app");

  // Explicit user "off" or unmanaged dock must NOT be restored.
  assert.equal(ConfigStore.standaloneDockRestoreTarget({ standaloneDockVisibility: "first-app", standaloneDockManaged: false }), "");
  assert.equal(ConfigStore.standaloneDockRestoreTarget({ standaloneDockVisibility: "off", standaloneDockManaged: true }), "");
  assert.equal(ConfigStore.standaloneDockRestoreTarget({ standaloneDockVisibility: "off", standaloneDockManaged: false }), "");
  // Plugin-hidden active dock restores cleanly to the saved non-"off" mode.
  assert.equal(ConfigStore.standaloneDockRestoreTarget({ standaloneDockVisibility: "always", standaloneDockManaged: true }), "always");
  assert.equal(ConfigStore.standaloneDockRestoreTarget({ standaloneDockVisibility: "first-app", standaloneDockManaged: true }), "first-app");
});

test("normalize migrates legacy pre-ownership merged dock configs without losing saved mode", () => {
  // Listed version saved standaloneDockVisibility without standaloneDockManaged.
  const upgradedMerged = ConfigStore.normalize({
    dockEnabled: true,
    standaloneDockVisibility: "always"
  });
  assert.equal(upgradedMerged.standaloneDockVisibility, "always");
  assert.equal(upgradedMerged.standaloneDockManaged, true);
  assert.equal(ConfigStore.standaloneDockRestoreTarget(upgradedMerged), "always");

  // Even older config with legacy syncStandaloneDock: true.
  const olderMerged = ConfigStore.normalize({
    dockEnabled: true,
    syncStandaloneDock: true
  });
  assert.equal(olderMerged.standaloneDockVisibility, "first-app");
  assert.equal(olderMerged.standaloneDockManaged, true);
  assert.equal(ConfigStore.standaloneDockRestoreTarget(olderMerged), "first-app");

  // Unmerged legacy config does NOT claim ownership.
  const upgradedUnmerged = ConfigStore.normalize({
    dockEnabled: false,
    standaloneDockVisibility: "always"
  });
  assert.equal(upgradedUnmerged.standaloneDockVisibility, "always");
  assert.equal(upgradedUnmerged.standaloneDockManaged, false);
  assert.equal(ConfigStore.standaloneDockRestoreTarget(upgradedUnmerged), "");

  // Minimal hand-written config without saved mode does NOT claim ownership.
  const minimalMerged = ConfigStore.normalize({ dockEnabled: true });
  assert.equal(minimalMerged.standaloneDockManaged, false);
  assert.equal(ConfigStore.standaloneDockRestoreTarget(minimalMerged), "");

  // Explicit standaloneDockManaged: false is always respected (never overridden).
  const explicitUnmanaged = ConfigStore.normalize({
    dockEnabled: true,
    standaloneDockVisibility: "always",
    standaloneDockManaged: false
  });
  assert.equal(explicitUnmanaged.standaloneDockVisibility, "always");
  assert.equal(explicitUnmanaged.standaloneDockManaged, false);
  assert.equal(ConfigStore.standaloneDockRestoreTarget(explicitUnmanaged), "");
});

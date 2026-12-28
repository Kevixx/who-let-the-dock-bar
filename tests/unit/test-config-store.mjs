import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { loadLib } from "./load-lib.mjs";

const ConfigStore = loadLib("ConfigStore.js");

test("defaults return valid schema v2 percentage-based configuration", () => {
  const cfg = ConfigStore.defaults();
  assert.equal(cfg.version, 2);
  assert.equal(cfg.visibilityMode, "manual");
  assert.equal(cfg.heightPercent, 3.2);
  assert.equal(cfg.lengthMode, "auto");
  assert.equal(cfg.barAlignment, "center");
  assert.equal(cfg.backgroundColor, "");
  assert.equal(cfg.backgroundOpacity, -1);
  assert.equal(cfg.iconColor, "");
  assert.equal(cfg.backgroundImage, "");
  assert.equal(cfg.backgroundImageOpacity, 100);
  assert.equal(cfg.borderStyle, "none");
  assert.equal(cfg.borderColor, "");
  assert.equal(cfg.borderOpacity, 100);
  assert.equal(cfg.borderWidthPercent, 5.0);
  assert.equal(cfg.cornerRadiusPercent, 100);
  assert.equal("cornerMode" in cfg, false);
  assert.equal("unroundedCornerStyle" in cfg, false);
  assert.equal(cfg.cornerTopLeft, "in");
  assert.equal(cfg.cornerTopRight, "in");
  assert.equal(cfg.cornerBottomLeft, "in");
  assert.equal(cfg.cornerBottomRight, "in");
  assert.equal(cfg.offsetTopPercent, 0.4);
  assert.equal(cfg.offsetRightPercent, 0.2);
  assert.equal(cfg.offsetBottomPercent, 0.4);
  assert.equal(cfg.offsetLeftPercent, 0.2);
  assert.equal(cfg.sectionGapPercent, 30);
  assert.equal(cfg.endPaddingPercent, 24);
  assert.equal(cfg.dockIconScale, 0.62);
  assert.equal(cfg.dockIconGapPercent, 35);
  assert.equal(cfg.dockEnabled, false);
  assert.equal(cfg.slideDirection, "auto");
  assert.equal(ConfigStore.normalize({}).dockEnabled, false);
});

test("normalize clamps out-of-range percentage fields and preserves 2-decimal precision", () => {
  const cfg = ConfigStore.normalize({
    visibilityMode: "invalid",
    autoHideDelay: 999,
    heightPercent: -5,
    lengthMode: "giant",
    lengthPercent: 1.25,
    barAlignment: "diagonal",
    offsetTopPercent: 120,
    offsetBottomPercent: 0,
    offsetLeftPercent: 16.246,
    offsetRightPercent: -2,
    cornerRadiusPercent: 150,
    cornerTopLeft: "out",
    cornerBottomRight: "straight",
    backgroundOpacity: 150,
    sectionGapPercent: -10,
    endPaddingPercent: 999,
    slideDirection: "diagonal",
    slideDuration: 5000,
    dockIconScale: 5.0,
    dockIconGapPercent: 500
  });

  assert.equal(cfg.visibilityMode, "manual");
  assert.equal(cfg.autoHideDelay, 300.0);
  assert.equal(cfg.heightPercent, 0.0);
  assert.equal(cfg.lengthMode, "auto");
  assert.equal(cfg.lengthPercent, 1.25);
  assert.equal(cfg.barAlignment, "center");
  assert.equal(cfg.offsetTopPercent, 100.0);
  assert.equal(cfg.offsetBottomPercent, 0.0);
  assert.equal(cfg.offsetLeftPercent, 16.25);
  assert.equal(cfg.offsetRightPercent, 0.0);
  assert.equal(cfg.cornerRadiusPercent, 100);
  assert.equal(cfg.cornerTopLeft, "out");
  assert.equal(cfg.cornerTopRight, "in");
  assert.equal(cfg.cornerBottomLeft, "in");
  assert.equal(cfg.cornerBottomRight, "straight");
  assert.equal(cfg.backgroundOpacity, 100);
  assert.equal(cfg.sectionGapPercent, 0);
  assert.equal(cfg.endPaddingPercent, 400);
  assert.equal(cfg.slideDirection, "auto");
  assert.equal(cfg.slideDuration, 2000);
  assert.equal(cfg.dockIconScale, 1.0);
  assert.equal(cfg.dockIconGapPercent, 200);
});

test("normalize migrates legacy v1 pixel fields, cornerMode, and full lengthMode into percentages", () => {
  const legacyV1 = ConfigStore.normalize({
    version: 1,
    height: 34,
    offsetTop: 12,
    offsetBottom: 0,
    offsetLeft: 24,
    offsetRight: 4,
    cornerRadius: 28,
    sectionGap: 10,
    endPadding: 8
  });
  assert.equal(legacyV1.version, 2);
  assert.equal(legacyV1.heightPercent, 3.15);
  assert.equal(legacyV1.offsetTopPercent, 1.11);
  assert.equal(legacyV1.offsetBottomPercent, 0.0);
  assert.equal(legacyV1.offsetLeftPercent, 1.25);
  assert.equal(legacyV1.offsetRightPercent, 0.21);
  assert.equal(legacyV1.cornerRadiusPercent, 100);
  assert.equal(legacyV1.sectionGapPercent, 29.41);
  assert.equal(legacyV1.endPaddingPercent, 23.53);

  const singleOffset = ConfigStore.normalize({ offset: 12 });
  assert.equal(singleOffset.offsetTopPercent, 1.11);
  assert.equal(singleOffset.offsetBottomPercent, 1.11);
  assert.equal(singleOffset.offsetLeftPercent, 0.63);
  assert.equal(singleOffset.offsetRightPercent, 0.63);

  assert.equal(ConfigStore.normalize({ cornerMode: "sharp", cornerRadius: 12 }).cornerRadiusPercent, 0);
  assert.equal(ConfigStore.normalize({ cornerMode: "pill", cornerRadius: 12 }).cornerRadiusPercent, 100);
  assert.equal(ConfigStore.normalize({ height: 40, cornerRadius: 10 }).cornerRadiusPercent, 50);

  const migratedFull = ConfigStore.normalize({ lengthMode: "full", lengthPercent: 60 });
  assert.equal(migratedFull.lengthMode, "fixed");
  assert.equal(migratedFull.lengthPercent, 100);
});

test("backgroundOpacity preserves 0% transparent and -1 auto", () => {
  assert.equal(ConfigStore.normalize({ backgroundOpacity: 0 }).backgroundOpacity, 0);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: -1 }).backgroundOpacity, -1);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: null }).backgroundOpacity, -1);
  assert.equal(ConfigStore.normalize({ backgroundOpacity: 35.75 }).backgroundOpacity, 35.75);
});

test("0.00 precision and 0-100% offsets work across every numeric field", () => {
  const fine = ConfigStore.normalize({
    autoHideDelay: 0.05,
    slideDuration: 125.5,
    heightPercent: 3.17,
    offsetTopPercent: 100.0,
    offsetBottomPercent: 0.05,
    offsetLeftPercent: 99.95,
    offsetRightPercent: 0.0,
    lengthPercent: 0.0,
    cornerRadiusPercent: 33.33,
    sectionGapPercent: 12.75,
    endPaddingPercent: 0.25,
    backgroundOpacity: 42.65,
    backgroundImageOpacity: 88.25,
    borderStyle: "solid",
    borderOpacity: 66.67,
    borderWidthPercent: 4.25,
    dockIconScale: 0.6225,
    dockIconGapPercent: 15.75
  });
  assert.equal(fine.autoHideDelay, 0.05);
  assert.equal(fine.slideDuration, 125.5);
  assert.equal(fine.heightPercent, 3.17);
  assert.equal(fine.offsetTopPercent, 100.0);
  assert.equal(fine.offsetBottomPercent, 0.05);
  assert.equal(fine.offsetLeftPercent, 99.95);
  assert.equal(fine.offsetRightPercent, 0.0);
  assert.equal(fine.lengthPercent, 0.0);
  assert.equal(fine.cornerRadiusPercent, 33.33);
  assert.equal(fine.sectionGapPercent, 12.75);
  assert.equal(fine.endPaddingPercent, 0.25);
  assert.equal(fine.backgroundOpacity, 42.65);
  assert.equal(fine.backgroundImageOpacity, 88.25);
  assert.equal(fine.borderOpacity, 66.67);
  assert.equal(fine.borderWidthPercent, 4.25);
  assert.equal(fine.dockIconScale, 0.6225);
  assert.equal(fine.dockIconGapPercent, 15.75);

  // 100% cross-axis offset clamps safely to screenCrossAxis - barThickness so the bar stays on screen.
  assert.equal(ConfigStore.resolveFloatEdgeMarginPx({ offsetTopPercent: 100 }, "top", 1920, 1080, 36), 1044);
  assert.equal(ConfigStore.resolveFloatEdgeMarginPx({ offsetBottomPercent: 50 }, "bottom", 1920, 1080, 36), 540);
  assert.equal(ConfigStore.resolveFloatEdgeMarginPx({ offsetLeftPercent: 100 }, "left", 1920, 1080, 36), 1884);
  assert.equal(ConfigStore.resolveFloatEdgeMarginPx({ offsetRightPercent: 0 }, "right", 1920, 1080, 36), 0);

  // Nearest-edge anchor flips cleanly past midpoint so popups/tooltips always
  // open into the larger side of the screen while preserving exact pill coords.
  const bottomNearBottom = ConfigStore.resolveAnchoredEdge({ offsetBottomPercent: 2 }, "bottom", 1920, 1080, 43);
  assert.deepEqual(bottomNearBottom, { edge: "bottom", margin: 22, flipped: false });

  const bottomNearTop = ConfigStore.resolveAnchoredEdge({ offsetBottomPercent: 95 }, "bottom", 1920, 1080, 43);
  assert.deepEqual(bottomNearTop, { edge: "top", margin: 11, flipped: true });

  const bottomAtTop = ConfigStore.resolveAnchoredEdge({ offsetBottomPercent: 100 }, "bottom", 1920, 1080, 43);
  assert.deepEqual(bottomAtTop, { edge: "top", margin: 0, flipped: true });

  const topNearBottom = ConfigStore.resolveAnchoredEdge({ offsetTopPercent: 90 }, "top", 1920, 1080, 40);
  assert.deepEqual(topNearBottom, { edge: "bottom", margin: 68, flipped: true });

  const leftNearRight = ConfigStore.resolveAnchoredEdge({ offsetLeftPercent: 92 }, "left", 1920, 1080, 40);
  assert.deepEqual(leftNearRight, { edge: "right", margin: 114, flipped: true });

  const rightNearLeft = ConfigStore.resolveAnchoredEdge({ offsetRightPercent: 85 }, "right", 1920, 1080, 40);
  assert.deepEqual(rightNearLeft, { edge: "left", margin: 248, flipped: true });
});

test("parseJson and serialize round-trip safely and reject malformed/oversized JSON", () => {
  const patched = ConfigStore.withPatch(ConfigStore.defaults(), {
    visibilityMode: "timed",
    barAlignment: "start",
    heightPercent: 4.5,
    offsetBottomPercent: 0,
    offsetLeftPercent: 2.5,
    cornerRadiusPercent: 50,
    cornerTopRight: "in",
    cornerTopLeft: "out",
    cornerBottomLeft: "straight",
    sectionGapPercent: 80,
    endPaddingPercent: 40,
    dockIconScale: 0.85,
    dockIconGapPercent: 15,
    backgroundOpacity: 60
  });
  const roundTripped = ConfigStore.parseJson(ConfigStore.serialize(patched));
  assert.deepEqual(roundTripped, patched);

  assert.deepEqual(ConfigStore.parseJson("{broken"), ConfigStore.defaults());
  assert.deepEqual(ConfigStore.parseJson("x".repeat(70000)), ConfigStore.defaults());
});

test("percentage resolvers compute proportional pixels across screen resolutions and bar thicknesses", () => {
  const cfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    heightPercent: 5.0,
    offsetTopPercent: 2.0,
    offsetLeftPercent: 5.0,
    cornerRadiusPercent: 100,
    sectionGapPercent: 50,
    endPaddingPercent: 25,
    dockIconScale: 0.80,
    dockIconGapPercent: 25
  });

  // 1080p vs 1440p vs rotated 1080x1920
  assert.equal(ConfigStore.resolveThicknessPx(cfg, 1920, 1080, 18), 54);
  assert.equal(ConfigStore.resolveThicknessPx(cfg, 2560, 1440, 18), 72);
  assert.equal(ConfigStore.resolveThicknessPx(cfg, 1080, 1920, 18), 54);
  assert.equal(ConfigStore.resolveThicknessPx({ heightPercent: 1.0 }, 1920, 1080, 18), 18);

  const offsets1080 = ConfigStore.resolveOffsetsPx(cfg, 1920, 1080);
  assert.equal(offsets1080.top, 22);
  assert.equal(offsets1080.left, 96);

  // Corner radius scales to full pill even on tall bars (80px -> 40px radius).
  assert.equal(ConfigStore.resolveRadius({ cornerRadiusPercent: 0 }, 80), 0);
  assert.equal(ConfigStore.resolveRadius({ cornerRadiusPercent: 50 }, 80), 20);
  assert.equal(ConfigStore.resolveRadius({ cornerRadiusPercent: 100 }, 80), 40);

  // Section gap, end padding, and dock icon metrics scale with bar thickness.
  assert.equal(ConfigStore.resolveSectionGapPx(cfg, 60), 30);
  assert.equal(ConfigStore.resolveEndPaddingPx(cfg, 60), 15);
  assert.deepEqual(ConfigStore.resolveDockIconMetrics(cfg, 50), {
    iconSize: 40,
    iconGap: 10,
    slotAlong: 50
  });
  assert.deepEqual(ConfigStore.resolveDockIconMetrics({ dockIconScale: 1.0, dockIconGapPercent: 0 }, 50), {
    iconSize: 50,
    iconGap: 0,
    slotAlong: 50
  });

  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "fixed", lengthPercent: 100 }, 500, 1800, 34), 1800);
  assert.equal(ConfigStore.resolvePillLength({ lengthMode: "fixed", lengthPercent: 10 }, 120, 1800, 34), 180);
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

test("backgroundColor hex normalization, HSV conversion, and contrast math", () => {
  assert.equal(ConfigStore.normalizeHexColor(""), "");
  assert.equal(ConfigStore.normalizeHexColor(null), "");
  assert.equal(ConfigStore.normalizeHexColor("  #abc "), "#AABBCC");
  assert.equal(ConfigStore.normalizeHexColor("1e1e2e"), "#1E1E2E");
  assert.equal(ConfigStore.normalizeHexColor("#312E81"), "#312E81");
  assert.equal(ConfigStore.normalizeHexColor("#11223344"), "");
  assert.equal(ConfigStore.normalizeHexColor("red"), "");
  assert.equal(ConfigStore.normalizeHexColor("javascript:alert(1)"), "");
  assert.equal(ConfigStore.normalize({ iconColor: "#89b4fa" }).iconColor, "#89B4FA");
  assert.equal(ConfigStore.normalize({ iconColor: "bad-color" }).iconColor, "");
  assert.ok(ConfigStore.ACCENT_COLOR_PRESETS.length >= 9);

  for (const hex of ["#FF0000", "#00FF00", "#0000FF", "#FFFFFF", "#000000", "#1E1E2E", "#F5EFE6", "#312E81"]) {
    const hsv = ConfigStore.hexToHsv(hex);
    assert.equal(ConfigStore.hsvToHex(hsv.h, hsv.s, hsv.v), hex);
  }
  assert.equal(ConfigStore.hsvToHex(360, 1, 1), "#FF0000");
  assert.equal(ConfigStore.hsvToHex(-120, 1, 1), "#0000FF");

  assert.equal(ConfigStore.isLightHexColor("#F8FAFC"), true);
  assert.equal(ConfigStore.isLightHexColor("#F5EFE6"), true);
  assert.equal(ConfigStore.isLightHexColor("#11111B"), false);
  assert.equal(ConfigStore.isLightHexColor("#1E1E2E"), false);
  const bwContrast = ConfigStore.contrastRatio(
    ConfigStore.hexRelativeLuminance("#FFFFFF"),
    ConfigStore.hexRelativeLuminance("#000000")
  );
  assert.ok(bwContrast > 20.9 && bwContrast < 21.1);
});

test("backgroundImage path sanitization, home expansion, and file URL encoding", () => {
  assert.equal(ConfigStore.normalizeImagePath(""), "");
  assert.equal(ConfigStore.normalizeImagePath("/home/user/Pictures/bar.png"), "/home/user/Pictures/bar.png");
  assert.equal(ConfigStore.normalizeImagePath("~/Pictures/my bar.webp"), "~/Pictures/my bar.webp");
  assert.equal(ConfigStore.normalizeImagePath("file:///home/user/my%20wall.png"), "/home/user/my wall.png");
  assert.equal(ConfigStore.normalizeImagePath("/home/user/100% crisp.png"), "/home/user/100% crisp.png");
  assert.equal(ConfigStore.normalizeImagePath("/home/user/foo..bar.png"), "/home/user/foo..bar.png");

  // Reject remote URLs, relative paths, traversal, control chars, and oversized paths.
  assert.equal(ConfigStore.normalizeImagePath("https://example.com/bg.png"), "");
  assert.equal(ConfigStore.normalizeImagePath("http://example.com/bg.png"), "");
  assert.equal(ConfigStore.normalizeImagePath("data:image/png;base64,AAA"), "");
  assert.equal(ConfigStore.normalizeImagePath("relative/path.png"), "");
  assert.equal(ConfigStore.normalizeImagePath("/home/user/../etc/passwd"), "");
  assert.equal(ConfigStore.normalizeImagePath("/home/user/bad\npath.png"), "");
  assert.equal(ConfigStore.normalizeImagePath("/" + "a".repeat(1100) + ".png"), "");

  assert.equal(ConfigStore.resolveImageFilePath("~/Pictures/bg.png", "/home/alice"), "/home/alice/Pictures/bg.png");
  assert.equal(ConfigStore.resolveImageFilePath("~/Pictures/bg.png", "/home/alice/"), "/home/alice/Pictures/bg.png");
  assert.equal(ConfigStore.resolveImageFilePath("/opt/bg.png", "/home/alice"), "/opt/bg.png");
  assert.equal(ConfigStore.resolveImageFilePath("~/Pictures/bg.png", ""), "");

  assert.equal(
    ConfigStore.toFileUrl("/home/alice/My Pics/nebula #1?.png"),
    "file:///home/alice/My%20Pics/nebula%20%231%3F.png"
  );
  assert.equal(ConfigStore.toFileUrl(""), "");
  assert.equal(ConfigStore.toFileUrl("relative/img.png"), "");
});

test("resolvePillBackgroundAlpha and resolvePillImageOpacity keep color and image opacities independent", () => {
  // Default config follows Omarchy bar style.
  const base = ConfigStore.defaults();
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(base, true, false, 1.0), 0);
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(base, false, true, 1.0), 0.35);
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(base, false, false, 0.9), 0.9);
  assert.equal(ConfigStore.resolvePillImageOpacity(base), 0);

  // Custom color defaults to opaque even on a clear bar, while explicit backgroundOpacity overrides it.
  const colored = ConfigStore.withPatch(base, { backgroundColor: "#312E81" });
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(colored, true, false, 1.0), 1.0);
  const coloredTranslucent = ConfigStore.withPatch(colored, { backgroundOpacity: 40 });
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(coloredTranslucent, true, false, 1.0), 0.4);
  const coloredZero = ConfigStore.withPatch(colored, { backgroundOpacity: 0 });
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(coloredZero, false, false, 1.0), 0);

  // Image-only on a clear bar keeps color layer transparent while image opacity runs independently (including 0%).
  const withImage = ConfigStore.withPatch(base, {
    backgroundImage: "~/Pictures/bar.png",
    backgroundImageOpacity: 55
  });
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(withImage, true, false, 1.0), 0);
  assert.equal(ConfigStore.resolvePillImageOpacity(withImage), 0.55);

  const zeroImageOpacity = ConfigStore.normalize({
    backgroundImage: "/tmp/bar.png",
    backgroundImageOpacity: 0
  });
  assert.equal(zeroImageOpacity.backgroundImageOpacity, 0);
  assert.equal(ConfigStore.resolvePillImageOpacity(zeroImageOpacity), 0);

  const clampedImageOpacity = ConfigStore.normalize({
    backgroundImage: "/tmp/bar.png",
    backgroundImageOpacity: 150
  });
  assert.equal(clampedImageOpacity.backgroundImageOpacity, 100);
  assert.equal(ConfigStore.resolvePillImageOpacity(clampedImageOpacity), 1.0);
});

test("border normalization, percentage width/opacity resolvers, and 4-corner SVG stroke path", () => {
  const base = ConfigStore.defaults();
  assert.equal(ConfigStore.resolveBorderOpacity(base), 0);
  assert.equal(ConfigStore.resolveBorderWidthPx(base, 34), 0);

  for (const style of ["solid", "dashed", "dotted", "double", "glow"]) {
    const styled = ConfigStore.normalize({
      borderStyle: style,
      borderColor: "#89b4fa",
      borderOpacity: 75,
      borderWidthPercent: 6.0
    });
    assert.equal(styled.borderStyle, style);
    assert.equal(styled.borderColor, "#89B4FA");
    assert.equal(styled.borderOpacity, 75);
    assert.equal(styled.borderWidthPercent, 6.0);
    assert.equal(ConfigStore.resolveBorderOpacity(styled), 0.75);
    assert.equal(ConfigStore.resolveBorderWidthPx(styled, 34), 2);
    assert.equal(ConfigStore.resolveBorderWidthPx(styled, 80), 5);
  }

  // Invalid style falls back to none; 0% width & 0% opacity resolve cleanly to 0.
  assert.equal(ConfigStore.normalize({ borderStyle: "zigzag" }).borderStyle, "none");
  assert.equal(ConfigStore.normalize({ borderColor: "not-a-color" }).borderColor, "");
  assert.equal(ConfigStore.normalize({ borderWidthPercent: 150 }).borderWidthPercent, 100.0);
  assert.equal(ConfigStore.resolveBorderWidthPx({ borderStyle: "solid", borderWidthPercent: 0 }, 34), 0);
  assert.equal(ConfigStore.resolveBorderWidthPx({ borderStyle: "solid", borderWidthPercent: 0.5 }, 34), 1);
  assert.equal(ConfigStore.resolveBorderWidthPx({ borderStyle: "solid", borderWidthPercent: 35.0 }, 36), 12);
  assert.equal(ConfigStore.resolveBorderOpacity({ borderStyle: "solid", borderOpacity: 0 }), 0);

  // Full pill SVG path omits zero-length side lines and closes cleanly.
  const pillPath = ConfigStore.roundedRectStrokePath(400, 36, 1, 18, 18, 18, 18);
  assert.ok(pillPath.startsWith("M 18 1 L 382 1 A 17 17 0 0 1 399 18"));
  assert.ok(pillPath.endsWith("Z"));
  assert.equal(pillPath.includes("L 399 18"), false);

  // Mixed corners: sharp TL/BR, rounded TR/BL.
  const mixedPath = ConfigStore.roundedRectStrokePath(200, 40, 2, 0, 14, 0, 14);
  assert.ok(mixedPath.startsWith("M 2 2 L 186 2 A 12 12 0 0 1 198 14"));
  assert.ok(mixedPath.includes("L 198 38 L 14 38 A 12 12 0 0 1 2 26"));

  // Degenerate dimensions return empty path safely.
  assert.equal(ConfigStore.roundedRectStrokePath(4, 4, 2, 2, 2, 2, 2), "");
  assert.equal(ConfigStore.roundedRectStrokePath(0, 40, 1, 0, 0, 0, 0), "");
});

test("per-corner in/out/straight cycling, legacy migration, flare margins, and SVG silhouettes", () => {
  // Default is "in" on all 4 corners; cycle forward (in -> out -> straight -> in) and backward.
  const base = ConfigStore.defaults();
  assert.equal(base.cornerTopLeft, "in");
  assert.equal(ConfigStore.nextCornerMode("in"), "out");
  assert.equal(ConfigStore.nextCornerMode("out"), "straight");
  assert.equal(ConfigStore.nextCornerMode("straight"), "in");
  assert.equal(ConfigStore.prevCornerMode("in"), "straight");
  assert.equal(ConfigStore.prevCornerMode("straight"), "out");
  assert.equal(ConfigStore.prevCornerMode("out"), "in");

  // Legacy boolean configs migrate cleanly (respecting legacy unroundedCornerStyle when present).
  const legacyStraight = ConfigStore.normalize({
    cornerTopLeft: true,
    cornerTopRight: false,
    cornerBottomLeft: false,
    cornerBottomRight: true
  });
  assert.equal(legacyStraight.cornerTopLeft, "in");
  assert.equal(legacyStraight.cornerTopRight, "straight");
  assert.equal(legacyStraight.cornerBottomLeft, "straight");
  assert.equal(legacyStraight.cornerBottomRight, "in");

  const legacyOuter = ConfigStore.normalize({
    unroundedCornerStyle: "outer",
    cornerTopLeft: false,
    cornerTopRight: false,
    cornerBottomLeft: true,
    cornerBottomRight: true
  });
  assert.equal(legacyOuter.cornerTopLeft, "out");
  assert.equal(legacyOuter.cornerTopRight, "out");
  assert.equal(legacyOuter.cornerBottomLeft, "in");
  assert.equal(legacyOuter.cornerBottomRight, "in");

  // Invalid mode falls back to default "in".
  assert.equal(ConfigStore.normalize({ cornerTopLeft: "bevel" }).cornerTopLeft, "in");

  // No flare margins when no corner is "out" or radius is 0.
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "straight", cornerTopRight: "straight", cornerBottomLeft: "in", cornerBottomRight: "in" }, 18, false),
    { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  );
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "in", cornerTopRight: "in", cornerBottomLeft: "in", cornerBottomRight: "in" }, 18, false),
    { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  );
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "out", cornerTopRight: "out", cornerBottomLeft: "in", cornerBottomRight: "in" }, 0, false),
    { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  );

  // Horizontal top-notch (TL/TR "out"): flares left & right by radius; no top/bottom flare.
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "out", cornerTopRight: "out", cornerBottomLeft: "in", cornerBottomRight: "in" }, 16, false, 300, 40),
    { active: true, left: 16, right: 16, top: 0, bottom: 0, radius: 16 }
  );

  // Mixed per-corner: TL "straight", TR "out", BL "straight", BR "in" -> only right flares!
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "straight", cornerTopRight: "out", cornerBottomLeft: "straight", cornerBottomRight: "in" }, 16, false, 300, 40),
    { active: true, left: 0, right: 16, top: 0, bottom: 0, radius: 16 }
  );

  // Vertical bar (TL/BL "out"): flares top & bottom by radius; no left/right flare.
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins({ cornerTopLeft: "out", cornerTopRight: "in", cornerBottomLeft: "out", cornerBottomRight: "in" }, 16, true, 40, 300),
    { active: true, left: 0, right: 0, top: 16, bottom: 16, radius: 16 }
  );

  // Horizontal top-notch fill path (inset=0):
  //   body 200x40, radius 16 -> leftFlare=16, rightFlare=16, total 232x40.
  const topNotch = ConfigStore.pillSilhouettePath(200, 40, 16, false, "out", "out", "in", "in", 0);
  assert.ok(topNotch.startsWith("M 0 0 L 232 0 A 16 16 0 0 0 216 16"));
  assert.ok(topNotch.includes("A 16 16 0 0 1 200 40"));
  assert.ok(topNotch.includes("A 16 16 0 0 1 16 24"));
  assert.ok(topNotch.includes("A 16 16 0 0 0 0 0"));
  assert.ok(topNotch.endsWith("Z"));

  // Mixed 3-mode path on one bar: TL straight, TR out, BR in, BL straight (leftFlare=0, rightFlare=16).
  const triMixed = ConfigStore.pillSilhouettePath(200, 40, 16, false, "straight", "out", "in", "straight", 0);
  assert.ok(triMixed.startsWith("M 0 0 L 216 0 A 16 16 0 0 0 200 16"));
  assert.ok(triMixed.includes("A 16 16 0 0 1 184 40"));
  assert.ok(triMixed.includes("L 0 40 L 0 0 Z"));

  // Exact parallel inward offset for border stroke (inset=4, flare=16):
  //   rOut = 16 + 4 = 20, tipOffset = 2 * sqrt(16 * 4) = 16.
  const insetNotch = ConfigStore.pillSilhouettePath(200, 40, 16, false, "out", "out", "in", "in", 4);
  assert.ok(insetNotch.startsWith("M 16 4 L 216 4 A 20 20 0 0 0 212 16"));
  assert.ok(insetNotch.includes("A 12 12 0 0 1 200 36"));
  assert.ok(insetNotch.includes("A 20 20 0 0 0 16 4"));
  assert.ok(insetNotch.endsWith("Z"));

  // Deep inset (inset >= flare) degrades outer corners cleanly to straight inside silhouette.
  const deepInset = ConfigStore.pillSilhouettePath(200, 40, 8, false, "out", "out", "in", "in", 10);
  assert.equal(deepInset, "M 18 10 L 198 10 L 198 30 L 18 30 L 18 10 Z");

  // Vertical left-dock notch (TL/BL "out", TR/BR "in"):
  const leftDock = ConfigStore.pillSilhouettePath(40, 200, 16, true, "out", "in", "in", "out", 0);
  assert.ok(leftDock.startsWith("M 0 0 A 16 16 0 0 0 16 16"));
  assert.ok(leftDock.includes("A 16 16 0 0 1 40 32"));
  assert.ok(leftDock.includes("A 16 16 0 0 1 24 216"));
  assert.ok(leftDock.includes("A 16 16 0 0 0 0 232"));
  assert.ok(leftDock.endsWith("Z"));

  // All straight/in mix has zero flare and zero concave arcs.
  const straightTop = ConfigStore.pillSilhouettePath(200, 40, 16, false, "straight", "straight", "in", "in", 0);
  assert.ok(straightTop.startsWith("M 0 0 L 200 0 L 200 24 A 16 16 0 0 1 184 40"));
  assert.equal(straightTop.includes("0 0 0"), false);

  // Degenerate dimensions return empty string safely.
  assert.equal(ConfigStore.pillSilhouettePath(0, 40, 16, false, "out", "out", "in", "in", 0), "");
  assert.equal(ConfigStore.pillSilhouettePath(20, 20, 10, false, "out", "out", "in", "in", 10), "");
});

test("independent per-corner radius percent defaults, migration, flares, and SVG paths", () => {
  // Defaults initialize all 4 corners to 100%; legacy single cornerRadiusPercent migrates to all 4.
  const base = ConfigStore.defaults();
  assert.equal(base.cornerTopLeftRadiusPercent, 100);
  assert.equal(base.cornerTopRightRadiusPercent, 100);
  assert.equal(base.cornerBottomLeftRadiusPercent, 100);
  assert.equal(base.cornerBottomRightRadiusPercent, 100);

  const migrated = ConfigStore.normalize({ cornerRadiusPercent: 45.5 });
  assert.equal(migrated.cornerTopLeftRadiusPercent, 45.5);
  assert.equal(migrated.cornerTopRightRadiusPercent, 45.5);
  assert.equal(migrated.cornerBottomLeftRadiusPercent, 45.5);
  assert.equal(migrated.cornerBottomRightRadiusPercent, 45.5);

  // Explicit per-corner overrides preserve 2-decimal precision and clamp to [0, 100].
  const custom = ConfigStore.normalize({
    cornerRadiusPercent: 100,
    cornerTopLeft: "out",
    cornerTopRight: "out",
    cornerBottomLeft: "in",
    cornerBottomRight: "in",
    cornerTopLeftRadiusPercent: 100,
    cornerTopRightRadiusPercent: 40.25,
    cornerBottomLeftRadiusPercent: 50,
    cornerBottomRightRadiusPercent: 0
  });
  assert.equal(custom.cornerTopLeftRadiusPercent, 100);
  assert.equal(custom.cornerTopRightRadiusPercent, 40.25);
  assert.equal(custom.cornerBottomLeftRadiusPercent, 50);
  assert.equal(custom.cornerBottomRightRadiusPercent, 0);

  // Resolve independent pixel radii for thickness=40 (max radius 20px).
  const radii = ConfigStore.resolveCornerRadii(custom, 40);
  assert.deepEqual(radii, { topLeft: 20, topRight: 8, bottomLeft: 10, bottomRight: 0 });

  // Asymmetric outer flare margins: left flares 20px (TL), right flares 8px (TR).
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins(custom, radii, false, 200, 40),
    { active: true, left: 20, right: 8, top: 0, bottom: 0, radius: 20 }
  );

  // Path reflects 20px TL outer, 8px TR outer, 0px BR straight, 10px BL inner.
  //   bx0 = 20, bx1 = 220, totalW = 228, bh = 40.
  const asymPath = ConfigStore.pillSilhouettePath(200, 40, radii, false, "out", "out", "in", "in", 0);
  assert.ok(asymPath.startsWith("M 0 0 L 228 0 A 8 8 0 0 0 220 8"));
  assert.ok(asymPath.includes("L 220 40 L 30 40 A 10 10 0 0 1 20 30"));
  assert.ok(asymPath.includes("A 20 20 0 0 0 0 0 Z"));

  // Per-corner inset threshold: inset=9 is >= TR flare (8) so TR degrades to straight while TL (20) stays concave!
  const partialInset = ConfigStore.pillSilhouettePath(200, 40, radii, false, "out", "out", "in", "in", 9);
  assert.ok(partialInset.includes("A 29 29 0 0 0")); // TL concave arc (20 + 9 = 29)
  assert.equal(partialInset.includes("A 17 17 0 0 0"), false); // TR (8 + 9) degraded cleanly to straight

  // Outer corner with 0% radius produces zero flare cleanly.
  const zeroOut = ConfigStore.normalize({ cornerTopLeft: "out", cornerTopLeftRadiusPercent: 0 });
  assert.deepEqual(
    ConfigStore.resolveOuterFlareMargins(zeroOut, ConfigStore.resolveCornerRadii(zeroOut, 40), false, 200, 40),
    { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  );
});

test("resolveDragPlacement handles free offsets, magnetic edge/center snaps, and perpendicular flips", () => {
  const base = {
    screenWidth: 1920,
    screenHeight: 1080,
    startVertical: false,
    currentVertical: false,
    grabOffsetX: 400,
    grabOffsetY: 20,
    horizWidth: 800,
    horizHeight: 40,
    vertWidth: 40,
    vertHeight: 600,
    snapThresholdPx: 12
  };

  // 1. Magnetic snap to top-center when dragging near top edge and horizontal center.
  const topCenter = ConfigStore.resolveDragPlacement({
    ...base,
    pointerX: 968, // rawX = 568, centerX = 560 (dist 8 <= 12)
    pointerY: 28   // rawY = 8, minY = 0 (dist 8 <= 12)
  });
  assert.equal(topCenter.vertical, false);
  assert.equal(topCenter.position, "top");
  assert.equal(topCenter.barAlignment, "center");
  assert.equal(topCenter.snapX, "center");
  assert.equal(topCenter.snapY, "start");
  assert.equal(topCenter.offsetTopPercent, 0);
  assert.equal(topCenter.offsetBottomPercent, 100);
  assert.equal(topCenter.offsetLeftPercent, 50);
  assert.equal(topCenter.offsetRightPercent, 50);

  // 2. Free placement in bottom-left quadrant updates position="bottom", barAlignment="start",
  // and screen-relative complementary % offsets (Top+Bottom=100, Left+Right=100) that round-trip to the exact pixel.
  const freeBL = ConfigStore.resolveDragPlacement({
    ...base,
    pointerX: 700, // rawX = 300 -> 300 / 1920 = 15.63%
    pointerY: 820  // rawY = 800 -> bottom margin = 240 / 1080 = 22.22%
  });
  assert.equal(freeBL.vertical, false);
  assert.equal(freeBL.position, "bottom");
  assert.equal(freeBL.barAlignment, "start");
  assert.equal(freeBL.snapX, "");
  assert.equal(freeBL.snapY, "");
  assert.equal(freeBL.offsetLeftPercent, 15.63);
  assert.equal(freeBL.offsetRightPercent, 84.37);
  assert.equal(freeBL.offsetBottomPercent, 22.22);
  assert.equal(freeBL.offsetTopPercent, 77.78);
  assert.equal(
    Math.round(ConfigStore.resolveAlongAxisPosition(freeBL, freeBL.position, 1920, 800, 0, 0)),
    300
  );
  assert.equal(
    1080 - 40 - ConfigStore.resolveFloatEdgeMarginPx(freeBL, freeBL.position, 1920, 1080, 40),
    800
  );

  // 3. Placement just outside the 12px snap threshold stays free without snapping.
  const nearEdgeFree = ConfigStore.resolveDragPlacement({
    ...base,
    pointerX: 976, // rawX = 576 (16px from center 560 > 12)
    pointerY: 36   // rawY = 16 (16px from top 0 > 12)
  });
  assert.equal(nearEdgeFree.snapX, "");
  assert.equal(nearEdgeFree.snapY, "");
  assert.equal(nearEdgeFree.x, 576);
  assert.equal(nearEdgeFree.y, 16);
  assert.equal(nearEdgeFree.barAlignment, "end");
  assert.ok(nearEdgeFree.offsetTopPercent > 0);

  // 4. Dragging a horizontal bar all the way to the top-left corner does NOT accidentally flip vertical!
  const topLeftCorner = ConfigStore.resolveDragPlacement({
    ...base,
    grabOffsetX: 30,
    pointerX: 32,
    pointerY: 22
  });
  assert.equal(topLeftCorner.vertical, false);
  assert.equal(topLeftCorner.position, "top");
  assert.equal(topLeftCorner.barAlignment, "start");
  assert.equal(topLeftCorner.offsetLeftPercent, 0);
  assert.equal(topLeftCorner.offsetTopPercent, 0);

  // 5. Pulling close to the middle of the left perpendicular edge flips cleanly to vertical left bar!
  const flipLeft = ConfigStore.resolveDragPlacement({
    ...base,
    pointerX: 40,
    pointerY: 540
  });
  assert.equal(flipLeft.vertical, true);
  assert.equal(flipLeft.flipped, true);
  assert.equal(flipLeft.position, "left");
  assert.equal(flipLeft.barAlignment, "center");
  assert.equal(flipLeft.offsetLeftPercent, 0);

  // 6. Hysteresis keeps vertical orientation inside the exit band, and flips back to horizontal further inward.
  const stayVert = ConfigStore.resolveDragPlacement({
    ...base,
    currentVertical: true,
    pointerX: 120, // between enterX (~106) and exitX (~154)
    pointerY: 540
  });
  assert.equal(stayVert.vertical, true);

  const returnHoriz = ConfigStore.resolveDragPlacement({
    ...base,
    currentVertical: true,
    pointerX: 250,
    pointerY: 540
  });
  assert.equal(returnHoriz.vertical, false);

  // 7. Vertical bar pulling near top edge flips smoothly to horizontal top bar.
  const vertToTop = ConfigStore.resolveDragPlacement({
    ...base,
    startVertical: true,
    currentVertical: true,
    grabOffsetX: 20,
    grabOffsetY: 300,
    pointerX: 960,
    pointerY: 30
  });
  assert.equal(vertToTop.vertical, false);
  assert.equal(vertToTop.position, "top");
  assert.equal(vertToTop.barAlignment, "center");

  // 8. Outer flares align cleanly so dropping at left edge gives offsetLeftPercent = 0 with visual x = flare.left.
  const withFlares = ConfigStore.resolveDragPlacement({
    ...base,
    grabOffsetX: 20,
    pointerX: 40,
    pointerY: 25,
    outerFlaresHoriz: { active: true, left: 20, right: 20, top: 0, bottom: 0, radius: 20 }
  });
  assert.equal(withFlares.x, 20);
  assert.equal(withFlares.snapX, "start");
  assert.equal(withFlares.offsetLeftPercent, 0);
});

test("resolveTooltipAnchor aligns smaller centered tray icons to the bar strip edge consistently", () => {
  // On a 50px top bar, a full-height BarWidget (height 50) and a centered 27px
  // System Tray TrayItem (like Voxtype) must produce the exact same Y offset (50 + 6 = 56).
  const fullWidget = ConfigStore.resolveTooltipAnchor({
    position: "top",
    targetCenterX: 948,
    targetCenterY: 25,
    stripX: 300,
    stripY: 0,
    stripWidth: 900,
    stripHeight: 50,
    popupWidth: 180,
    popupHeight: 34,
    windowLeft: 0,
    windowTop: 0,
    screenWidth: 1600,
    screenHeight: 1000
  });
  const trayItem = ConfigStore.resolveTooltipAnchor({
    position: "top",
    targetCenterX: 868,
    targetCenterY: 25,
    stripX: 300,
    stripY: 0,
    stripWidth: 900,
    stripHeight: 50,
    popupWidth: 140,
    popupHeight: 34,
    windowLeft: 0,
    windowTop: 0,
    screenWidth: 1600,
    screenHeight: 1000
  });
  assert.equal(fullWidget.y, 56);
  assert.equal(trayItem.y, 56);
  assert.equal(trayItem.x, 798); // 868 - 140/2

  // Bottom bar places tooltip 6px above strip top, or flips below when too close to screen top.
  const bottomNormal = ConfigStore.resolveTooltipAnchor({
    position: "bottom",
    targetCenterX: 500,
    targetCenterY: 25,
    stripX: 100,
    stripY: 0,
    stripWidth: 800,
    stripHeight: 50,
    popupWidth: 120,
    popupHeight: 34,
    windowLeft: 0,
    windowTop: 950,
    screenWidth: 1600,
    screenHeight: 1000
  });
  assert.equal(bottomNormal.y, -40); // 0 - 34 - 6

  // Left and right vertical bars anchor 6px outside the 50px vertical strip width.
  const leftBar = ConfigStore.resolveTooltipAnchor({
    position: "left",
    targetCenterX: 25,
    targetCenterY: 400,
    stripX: 0,
    stripY: 100,
    stripWidth: 50,
    stripHeight: 700,
    popupWidth: 120,
    popupHeight: 34,
    windowLeft: 0,
    windowTop: 0,
    screenWidth: 1600,
    screenHeight: 1000
  });
  assert.equal(leftBar.x, 56);
  assert.equal(leftBar.y, 383);

  const rightBar = ConfigStore.resolveTooltipAnchor({
    position: "right",
    targetCenterX: 25,
    targetCenterY: 400,
    stripX: 0,
    stripY: 100,
    stripWidth: 50,
    stripHeight: 700,
    popupWidth: 120,
    popupHeight: 34,
    windowLeft: 1550,
    windowTop: 0,
    screenWidth: 1600,
    screenHeight: 1000
  });
  assert.equal(rightBar.x, -126); // 0 - 120 - 6
  assert.equal(rightBar.y, 383);

  // Top bar floated near bottom of screen flips tooltip cleanly above strip.
  const topNearBottom = ConfigStore.resolveTooltipAnchor({
    position: "top",
    targetCenterX: 500,
    targetCenterY: 965,
    stripX: 100,
    stripY: 940,
    stripWidth: 800,
    stripHeight: 50,
    popupWidth: 120,
    popupHeight: 34,
    windowLeft: 0,
    windowTop: 0,
    screenWidth: 1600,
    screenHeight: 1000
  });
  assert.equal(topNearBottom.y, 900); // 940 - 34 - 6
});

test("islands: defaults, creation, non-overlapping placement, update, deletion & MAX_ISLANDS cap", () => {
  // Legacy v2 config with no island keys normalizes cleanly to zero extra islands.
  const base = ConfigStore.normalize({ version: 2, heightPercent: 3.5, barAlignment: "center" });
  assert.deepEqual(base.islands, []);
  assert.equal(base.mainName, "Main");
  assert.equal(base.mainVisibilityOverride, "inherit");
  assert.deepEqual(base.mainStyle, {});
  assert.equal(base.dockIslandId, "main");

  // Creating Island 2 on a top-center main bar picks a non-overlapping edge/alignment slot.
  const r2 = ConfigStore.createIsland(base, "top");
  assert.ok(r2.island);
  assert.equal(r2.island.id, "island-2");
  assert.equal(r2.island.name, "Island 2");
  assert.equal(r2.island.position, "top");
  assert.equal(r2.island.barAlignment, "end");
  assert.equal(r2.island.visibilityOverride, "inherit");
  assert.deepEqual(r2.island.widgets, []);
  assert.deepEqual(r2.island.style, {});

  // Creating Island 3 avoids Main (top:center) and Island 2 (top:end).
  const r3 = ConfigStore.createIsland(r2.cfg, "top");
  assert.equal(r3.island.id, "island-3");
  assert.equal(r3.island.position, "top");
  assert.equal(r3.island.barAlignment, "start");

  // Updating Island 2 moves it independently to vertical right edge with independent hover visibility.
  const moved = ConfigStore.updateIsland(r3.cfg, "island-2", {
    name: "Media Dock",
    position: "right",
    barAlignment: "center",
    offsetRightPercent: 1.5,
    visibilityOverride: "hover"
  });
  const isl2 = ConfigStore.findIsland(moved, "island-2");
  assert.equal(isl2.name, "Media Dock");
  assert.equal(isl2.position, "right");
  assert.equal(isl2.offsetRightPercent, 1.5);
  assert.equal(isl2.visibilityOverride, "hover");

  // Assign dock to Island 2, then delete Island 2 -> dock safely returns to "main".
  const withDock = ConfigStore.assignDockToIsland(moved, "island-2");
  assert.equal(withDock.dockIslandId, "island-2");
  const afterDelete = ConfigStore.deleteIsland(withDock, "island-2");
  assert.equal(ConfigStore.findIsland(afterDelete, "island-2"), null);
  assert.equal(afterDelete.islands.length, 1);
  assert.equal(afterDelete.dockIslandId, "main");

  // Deleting "main" is a no-op.
  assert.equal(ConfigStore.deleteIsland(afterDelete, "main").islands.length, 1);

  // Enforces MAX_ISLANDS cap.
  let capped = base;
  for (let i = 0; i < ConfigStore.MAX_ISLANDS + 3; i++) {
    capped = ConfigStore.createIsland(capped, "top").cfg;
  }
  assert.equal(capped.islands.length, ConfigStore.MAX_ISLANDS);
  const blocked = ConfigStore.createIsland(capped, "top");
  assert.equal(blocked.island, null);
});

test("islands: global inheritance, sparse per-island style overrides, reset & copy", () => {
  let cfg = ConfigStore.normalize({
    heightPercent: 3.2,
    backgroundColor: "#1E1E2E",
    borderStyle: "solid",
    borderColor: "#89B4FA",
    visibilityMode: "timed"
  });
  cfg = ConfigStore.createIsland(cfg, "top").cfg;
  cfg = ConfigStore.createIsland(cfg, "top").cfg;

  // Before overrides, Island 2 inherits all global styles and visibility.
  const inherited = ConfigStore.resolveIslandConfig(cfg, "island-2", "top");
  assert.equal(inherited.heightPercent, 3.2);
  assert.equal(inherited.backgroundColor, "#1E1E2E");
  assert.equal(inherited.borderStyle, "solid");
  assert.equal(inherited.effectiveVisibilityMode, "timed");
  assert.equal(inherited.overrideCount, 0);

  // Patching Island 2's style leaves global defaults & Main untouched.
  cfg = ConfigStore.patchIslandStyle(cfg, "island-2", {
    backgroundColor: "#313244",
    iconColor: "#A6E3A1",
    borderStyle: "glow",
    cornerTopLeft: "out"
  });
  cfg = ConfigStore.updateIsland(cfg, "island-2", { visibilityOverride: "always" });

  const resolved2 = ConfigStore.resolveIslandConfig(cfg, "island-2", "top");
  const resolvedMain = ConfigStore.resolveIslandConfig(cfg, "main", "top");
  assert.equal(resolved2.backgroundColor, "#313244");
  assert.equal(resolved2.iconColor, "#A6E3A1");
  assert.equal(resolved2.borderStyle, "glow");
  assert.equal(resolved2.cornerTopLeft, "out");
  assert.equal(resolved2.effectiveVisibilityMode, "always");
  assert.equal(resolved2.overrideCount, 4);
  assert.equal(resolvedMain.backgroundColor, "#1E1E2E");
  assert.equal(resolvedMain.borderStyle, "solid");
  assert.equal(resolvedMain.overrideCount, 0);

  // Updating global defaults updates non-overridden properties on Island 2, keeping overrides intact.
  cfg = ConfigStore.withPatch(cfg, { heightPercent: 4.5, borderColor: "#F38BA8" });
  const afterGlobal = ConfigStore.resolveIslandConfig(cfg, "island-2", "top");
  assert.equal(afterGlobal.heightPercent, 4.5);
  assert.equal(afterGlobal.borderColor, "#F38BA8");
  assert.equal(afterGlobal.backgroundColor, "#313244"); // override preserved!

  // Copy style from Island 2 -> Island 3.
  cfg = ConfigStore.copyIslandStyle(cfg, "island-2", "island-3", "top");
  const resolved3 = ConfigStore.resolveIslandConfig(cfg, "island-3", "top");
  assert.equal(resolved3.backgroundColor, "#313244");
  assert.equal(resolved3.iconColor, "#A6E3A1");
  assert.equal(resolved3.borderStyle, "glow");
  assert.equal(resolved3.overrideCount, 4);

  // Reset Island 2 style returns it cleanly to global inheritance.
  cfg = ConfigStore.resetIslandStyle(cfg, "island-2");
  const reset2 = ConfigStore.resolveIslandConfig(cfg, "island-2", "top");
  assert.equal(reset2.overrideCount, 0);
  assert.equal(reset2.backgroundColor, "#1E1E2E");
  assert.equal(reset2.borderStyle, "solid");

  // Per-island autoHideDelay overrides independently & resets with null; pill alpha follows Omarchy's native bar background.
  let lookCfg = ConfigStore.normalize({ autoHideDelay: 2.0 });
  lookCfg = ConfigStore.createIsland(lookCfg, "top").cfg;
  lookCfg = ConfigStore.patchIslandStyle(lookCfg, "island-2", { autoHideDelay: 0.75 });
  const lookMain = ConfigStore.resolveIslandConfig(lookCfg, "main", "top");
  const lookIsl2 = ConfigStore.resolveIslandConfig(lookCfg, "island-2", "top");
  assert.equal(lookMain.autoHideDelay, 2.0);
  assert.equal(lookIsl2.autoHideDelay, 0.75);
  assert.equal(lookIsl2.overriddenKeys.autoHideDelay, true);
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(lookMain, true, false, 1.0), 0);
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(lookMain, false, true, 1.0), 0.35);
  assert.equal(ConfigStore.resolvePillBackgroundAlpha(lookMain, false, false, 1.0), 1.0);

  // Global visibilityMode accepts "always" and propagates cleanly to synced islands.
  const alwaysGlobal = ConfigStore.createIsland(ConfigStore.normalize({ visibilityMode: "always" }), "top").cfg;
  assert.equal(alwaysGlobal.visibilityMode, "always");
  assert.equal(ConfigStore.resolveIslandConfig(alwaysGlobal, "island-2", "top").effectiveVisibilityMode, "always");

  // Clearing per-island autoHideDelay with null reverts to global inheritance.
  lookCfg = ConfigStore.patchIslandStyle(lookCfg, "island-2", { autoHideDelay: null });
  const clearedIsl2 = ConfigStore.resolveIslandConfig(lookCfg, "island-2", "top");
  assert.equal(clearedIsl2.autoHideDelay, 2.0);
  assert.equal(clearedIsl2.overrideCount, 0);
});

test("islands: All Islands edits apply to every island including previously customized ones", () => {
  let cfg = ConfigStore.normalize({
    backgroundColor: "#1E1E2E",
    backgroundOpacity: 100,
    iconColor: "#FFFFFF",
    cornerRadiusPercent: 30,
    cornerTopLeft: "in",
    offsetTopPercent: 0,
    offsetLeftPercent: 0,
    barAlignment: "center",
    visibilityMode: "manual"
  });
  cfg = ConfigStore.createIsland(cfg, "top").cfg;
  cfg = ConfigStore.createIsland(cfg, "top").cfg;

  // Customize Main, Island 2, and Island 3 individually first.
  cfg = ConfigStore.patchIslandStyle(cfg, "main", {
    backgroundOpacity: 50,
    cornerTopLeft: "out"
  });
  cfg = ConfigStore.updateIsland(cfg, "main", { visibilityOverride: "always" });
  cfg = ConfigStore.patchIslandStyle(cfg, "island-2", {
    backgroundColor: "#313244",
    backgroundOpacity: 80,
    iconColor: "#A6E3A1",
    cornerTopLeftRadiusPercent: 100
  });
  cfg = ConfigStore.updateIsland(cfg, "island-2", {
    position: "right",
    offsetTopPercent: 20,
    offsetLeftPercent: 5,
    barAlignment: "start",
    visibilityOverride: "hover"
  });
  cfg = ConfigStore.patchIslandStyle(cfg, "island-3", {
    backgroundColor: "#45475A",
    cornerTopLeft: "straight"
  });
  cfg = ConfigStore.updateIsland(cfg, "island-3", {
    position: "left",
    offsetTopPercent: 18,
    offsetLeftPercent: 3,
    visibilityOverride: "timed"
  });

  // 1. Style edits under "all" apply to Main + Island 2 + Island 3 even on previously
  //    overridden keys, while preserving untouched custom overrides on each island.
  cfg = ConfigStore.patchIslandStyle(cfg, "all", {
    backgroundColor: "#89B4FA",
    backgroundOpacity: 65
  });
  const m1 = ConfigStore.resolveIslandConfig(cfg, "main", "top");
  const i2 = ConfigStore.resolveIslandConfig(cfg, "island-2", "top");
  const i3 = ConfigStore.resolveIslandConfig(cfg, "island-3", "top");
  assert.equal(m1.backgroundColor, "#89B4FA");
  assert.equal(m1.backgroundOpacity, 65);
  assert.equal(m1.cornerTopLeft, "out"); // untouched Main override preserved!
  assert.equal(i2.backgroundColor, "#89B4FA");
  assert.equal(i2.backgroundOpacity, 65);
  assert.equal(i2.iconColor, "#A6E3A1"); // untouched Island 2 override preserved!
  assert.equal(i2.cornerTopLeftRadiusPercent, 100); // untouched override preserved!
  assert.equal(i3.backgroundColor, "#89B4FA");
  assert.equal(i3.backgroundOpacity, 65);
  assert.equal(i3.cornerTopLeft, "straight"); // untouched Island 3 override preserved!
  assert.equal(cfg.mainStyle.backgroundOpacity, undefined);
  assert.equal(ConfigStore.findIsland(cfg, "island-2").style.backgroundColor, undefined);

  // 2. Placement edits under "all" update Main + every island for patched keys only.
  cfg = ConfigStore.updateIsland(cfg, "all", { offsetTopPercent: 4, barAlignment: "end", position: "bottom" });
  assert.equal(cfg.offsetTopPercent, 4);
  assert.equal(cfg.barAlignment, "end");
  assert.equal(ConfigStore.findIsland(cfg, "island-2").offsetTopPercent, 4);
  assert.equal(ConfigStore.findIsland(cfg, "island-2").offsetLeftPercent, 5); // untouched!
  assert.equal(ConfigStore.findIsland(cfg, "island-2").barAlignment, "end");
  assert.equal(ConfigStore.findIsland(cfg, "island-2").position, "bottom");
  assert.equal(ConfigStore.findIsland(cfg, "island-3").offsetTopPercent, 4);
  assert.equal(ConfigStore.findIsland(cfg, "island-3").offsetLeftPercent, 3); // untouched!
  assert.equal(ConfigStore.findIsland(cfg, "island-3").position, "bottom");

  // 3. Visibility mode under "all" switches every island and resets per-island visibility overrides.
  cfg = ConfigStore.updateIsland(cfg, "all", { visibilityMode: "hover" });
  assert.equal(cfg.visibilityMode, "hover");
  assert.equal(cfg.mainVisibilityOverride, "inherit");
  assert.equal(ConfigStore.findIsland(cfg, "island-2").visibilityOverride, "inherit");
  assert.equal(ConfigStore.findIsland(cfg, "island-3").visibilityOverride, "inherit");
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "main", "bottom").effectiveVisibilityMode, "hover");
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-2", "bottom").effectiveVisibilityMode, "hover");
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-3", "bottom").effectiveVisibilityMode, "hover");
});

test("islands: stable widget IDs, exclusive widget ownership & cross-island assignment", () => {
  // Raw shell.json layout vs BarModel.layoutWidgets runtime keys produce identical stableIds.
  const rawLayout = {
    left: [{ id: "omarchy.workspaces" }],
    centerBegin: [],
    center: [{ id: "omarchy.clock" }],
    centerEnd: [],
    right: [{ id: "custom.note" }, { id: "custom.note" }, { id: "omarchy.battery" }],
    tray: [{ id: "omarchy.updates" }]
  };
  const listed = ConfigStore.listLayoutWidgets(rawLayout);
  assert.deepEqual(
    listed.map((w) => w.stableId),
    ["omarchy.workspaces", "omarchy.clock", "custom.note", "custom.note@2", "omarchy.battery", "omarchy.updates"]
  );

  // Runtime keys (e.g. after restart with arbitrary #serial numbers) map cleanly back to stableIds!
  const runtimeSections = {
    left: ["omarchy.workspaces#10"],
    centerBegin: [],
    center: ["omarchy.clock#11"],
    centerEnd: [],
    right: ["custom.note#12", "custom.note#13", "omarchy.battery#14"],
    tray: ["omarchy.updates#15"]
  };
  const runtimeEntries = {
    "omarchy.workspaces#10": { id: "omarchy.workspaces" },
    "omarchy.clock#11": { id: "omarchy.clock" },
    "custom.note#12": { id: "custom.note" },
    "custom.note#13": { id: "custom.note" },
    "omarchy.battery#14": { id: "omarchy.battery" },
    "omarchy.updates#15": { id: "omarchy.updates" }
  };
  const stableMap = ConfigStore.buildStableWidgetMap(runtimeSections, runtimeEntries);
  assert.equal(stableMap.byKey["omarchy.clock#11"], "omarchy.clock");
  assert.equal(stableMap.byKey["custom.note#13"], "custom.note@2");
  assert.equal(stableMap.byStable["custom.note@2"], "custom.note#13");

  // Assign clock + second custom note to Island 2, battery to Island 3.
  let cfg = ConfigStore.createIsland(ConfigStore.defaults(), "top").cfg;
  cfg = ConfigStore.createIsland(cfg, "top").cfg;
  cfg = ConfigStore.assignWidgetToIsland(cfg, "omarchy.clock", "island-2");
  cfg = ConfigStore.assignWidgetToIsland(cfg, "custom.note@2", "island-2");
  cfg = ConfigStore.assignWidgetToIsland(cfg, "omarchy.battery", "island-3");

  // Main excludes widgets assigned to extra islands; extra islands resolve live runtime keys.
  const mainFiltered = ConfigStore.filterSectionsForMain(runtimeSections, cfg, stableMap);
  assert.deepEqual(mainFiltered.left, ["omarchy.workspaces#10"]);
  assert.deepEqual(mainFiltered.center, []);
  assert.deepEqual(mainFiltered.right, ["custom.note#12"]);
  assert.deepEqual(ConfigStore.islandWidgetKeys(cfg, "island-2", runtimeEntries, stableMap), ["omarchy.clock#11", "custom.note#13"]);
  assert.deepEqual(ConfigStore.islandWidgetKeys(cfg, "island-3", runtimeEntries, stableMap), ["omarchy.battery#14"]);

  // Re-assigning clock from Island 2 -> Island 3 at index 0 removes it from Island 2 automatically!
  cfg = ConfigStore.assignWidgetToIsland(cfg, "omarchy.clock", "island-3", 0);
  assert.deepEqual(ConfigStore.islandWidgetKeys(cfg, "island-2", runtimeEntries, stableMap), ["custom.note#13"]);
  assert.deepEqual(ConfigStore.islandWidgetKeys(cfg, "island-3", runtimeEntries, stableMap), ["omarchy.clock#11", "omarchy.battery#14"]);
  assert.equal(ConfigStore.ownerIslandOfWidget(cfg, "omarchy.clock#11", stableMap), "island-3");

  // Returning clock to "main" restores it to Main's center section.
  cfg = ConfigStore.assignWidgetToIsland(cfg, "omarchy.clock", "main");
  assert.deepEqual(ConfigStore.filterSectionsForMain(runtimeSections, cfg, stableMap).center, ["omarchy.clock#11"]);
  assert.equal(ConfigStore.ownerIslandOfWidget(cfg, "omarchy.clock", stableMap), "main");
});

test("backgroundImageFit normalization, per-island override, and geometry math for all 6 modes", () => {
  // Default & invalid fallback.
  assert.equal(ConfigStore.defaults().backgroundImageFit, "cover");
  assert.equal(ConfigStore.normalize({ backgroundImageFit: "bogus" }).backgroundImageFit, "cover");
  assert.equal(ConfigStore.normalize({ backgroundImageFit: "screen" }).backgroundImageFit, "screen");

  // Per-island override works independently of global fit mode.
  let cfg = ConfigStore.createIsland(ConfigStore.normalize({ backgroundImageFit: "screen" }), "top").cfg;
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-2", "top").backgroundImageFit, "screen");
  cfg = ConfigStore.patchIslandStyle(cfg, "island-2", { backgroundImageFit: "repeat" });
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "main", "top").backgroundImageFit, "screen");
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-2", "top").backgroundImageFit, "repeat");

  // 1. cover
  assert.deepEqual(
    ConfigStore.resolveBackgroundImageGeometry({ fitMode: "cover", boxWidth: 400, boxHeight: 40, imageWidth: 1920, imageHeight: 1080 }),
    { x: 0, y: 0, width: 400, height: 40, scale: 1, fillMode: "preserveAspectCrop" }
  );

  // 2. stretch
  assert.deepEqual(
    ConfigStore.resolveBackgroundImageGeometry({ fitMode: "stretch", boxWidth: 400, boxHeight: 40, imageWidth: 1920, imageHeight: 1080 }),
    { x: 0, y: 0, width: 400, height: 40, scale: 1, fillMode: "stretch" }
  );

  // 3. fitHeight: 800x400 image fitted to 40px height -> 80x40 centered at x=160 in a 400px bar.
  assert.deepEqual(
    ConfigStore.resolveBackgroundImageGeometry({ fitMode: "fitHeight", boxWidth: 400, boxHeight: 40, imageWidth: 800, imageHeight: 400 }),
    { x: 160, y: 0, width: 80, height: 40, scale: 1, fillMode: "stretch" }
  );

  // 4. fitWidth: 800x400 image fitted to 400px width -> 400x200 centered vertically at y=-80 in a 40px bar.
  assert.deepEqual(
    ConfigStore.resolveBackgroundImageGeometry({ fitMode: "fitWidth", boxWidth: 400, boxHeight: 40, imageWidth: 800, imageHeight: 400 }),
    { x: 0, y: -80, width: 400, height: 200, scale: 1, fillMode: "stretch" }
  );

  // 5. repeat: small 32x32 tile keeps scale=1; oversized 400x400 tile scales cleanly to bar height (40/400 = 0.1).
  const smallTile = ConfigStore.resolveBackgroundImageGeometry({ fitMode: "repeat", boxWidth: 400, boxHeight: 40, imageWidth: 32, imageHeight: 32 });
  assert.deepEqual(smallTile, { x: 0, y: 0, width: 400, height: 40, scale: 1, fillMode: "tile" });
  const largeTile = ConfigStore.resolveBackgroundImageGeometry({ fitMode: "repeat", boxWidth: 400, boxHeight: 40, imageWidth: 400, imageHeight: 400 });
  assert.equal(largeTile.fillMode, "tile");
  assert.equal(largeTile.scale, 0.1);
  assert.equal(largeTile.width, 4000);
  assert.equal(largeTile.height, 400);

  // 6. screen (Screen Cut): 1920x1080 image across 1920x1080 screen gives each island its exact screen-aligned slice.
  const topLeftIsland = ConfigStore.resolveBackgroundImageGeometry({
    fitMode: "screen", boxWidth: 300, boxHeight: 40,
    imageWidth: 1920, imageHeight: 1080,
    screenWidth: 1920, screenHeight: 1080,
    screenX: 20, screenY: 10
  });
  assert.deepEqual(topLeftIsland, { x: -20, y: -10, width: 1920, height: 1080, scale: 1, fillMode: "stretch" });

  const bottomRightIsland = ConfigStore.resolveBackgroundImageGeometry({
    fitMode: "screen", boxWidth: 300, boxHeight: 40,
    imageWidth: 1920, imageHeight: 1080,
    screenWidth: 1920, screenHeight: 1080,
    screenX: 1600, screenY: 1030
  });
  assert.deepEqual(bottomRightIsland, { x: -1600, y: -1030, width: 1920, height: 1080, scale: 1, fillMode: "stretch" });

  // Non-16:9 image (e.g. 2000x2000 square on 1920x1080 screen) scales to cover (1920x1920) centered at offY=-420.
  const squareCover = ConfigStore.resolveBackgroundImageGeometry({
    fitMode: "screen", boxWidth: 300, boxHeight: 40,
    imageWidth: 2000, imageHeight: 2000,
    screenWidth: 1920, screenHeight: 1080,
    screenX: 100, screenY: 50
  });
  assert.deepEqual(squareCover, { x: -100, y: -470, width: 1920, height: 1920, scale: 1, fillMode: "stretch" });
});

test("textWeight and textShadow normalize cleanly and override per island", () => {
  assert.equal(ConfigStore.defaults().textWeight, 600);
  assert.equal(ConfigStore.defaults().textShadow, 0);
  assert.equal(ConfigStore.normalize({ textWeight: 50 }).textWeight, 100);
  assert.equal(ConfigStore.normalize({ textWeight: 1200 }).textWeight, 900);
  assert.equal(ConfigStore.normalize({ textWeight: 700, textShadow: 55.25 }).textWeight, 700);
  assert.equal(ConfigStore.normalize({ textWeight: 700, textShadow: 55.25 }).textShadow, 55.25);
  assert.equal(ConfigStore.textWeightName(100), "thin");
  assert.equal(ConfigStore.textWeightName(400), "normal");
  assert.equal(ConfigStore.textWeightName(600), "semiBold");
  assert.equal(ConfigStore.textWeightName(700), "bold");
  assert.equal(ConfigStore.textWeightName(900), "black");

  let cfg = ConfigStore.createIsland(ConfigStore.normalize({ textWeight: 600, textShadow: 0 }), "top").cfg;
  cfg = ConfigStore.patchIslandStyle(cfg, "island-2", { textWeight: 800, textShadow: 65 });
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "main", "top").textWeight, 600);
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "main", "top").textShadow, 0);
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-2", "top").textWeight, 800);
  assert.equal(ConfigStore.resolveIslandConfig(cfg, "island-2", "top").textShadow, 65);
});

test("islands: per-island display targeting (all, primary, specific displays, toggling & propagation)", () => {
  const laptopScreens = [
    { name: "IPAD-1", x: -1366, y: 0, width: 1366, height: 1024 },
    { name: "eDP-2", x: 0, y: 0, width: 1600, height: 1000 }
  ];
  const desktopScreens = [
    { name: "HDMI-A-1", x: 2560, y: 0, width: 1920, height: 1080 },
    { name: "DP-1", x: 0, y: 0, width: 2560, height: 1440 }
  ];

  // Primary display prefers built-in panel (eDP-*), then origin (0,0), then first screen.
  assert.equal(ConfigStore.resolvePrimaryScreenName(laptopScreens), "eDP-2");
  assert.equal(ConfigStore.resolvePrimaryScreenName(desktopScreens), "DP-1");
  assert.equal(ConfigStore.resolvePrimaryScreenName([{ name: "DP-3", x: 100, y: 100 }]), "DP-3");

  // Normalization & sanitization.
  assert.deepEqual(ConfigStore.normalizeDisplays([]), []);
  assert.deepEqual(ConfigStore.normalizeDisplays(["all"]), []);
  assert.deepEqual(ConfigStore.normalizeDisplays(["primary", "@primary"]), ["@primary"]);
  assert.deepEqual(ConfigStore.normalizeDisplays(["eDP-2", "IPAD-1", "eDP-2", "bad name!"]), ["eDP-2", "IPAD-1"]);

  // Visibility matching across all, primary, specific, multi-subset, and offline displays.
  assert.equal(ConfigStore.islandVisibleOnScreen([], "eDP-2", laptopScreens), true);
  assert.equal(ConfigStore.islandVisibleOnScreen([], "IPAD-1", laptopScreens), true);
  assert.equal(ConfigStore.islandVisibleOnScreen(["@primary"], "eDP-2", laptopScreens), true);
  assert.equal(ConfigStore.islandVisibleOnScreen(["@primary"], "IPAD-1", laptopScreens), false);
  assert.equal(ConfigStore.islandVisibleOnScreen(["IPAD-1"], "IPAD-1", laptopScreens), true);
  assert.equal(ConfigStore.islandVisibleOnScreen(["IPAD-1"], "eDP-2", laptopScreens), false);
  assert.equal(ConfigStore.islandVisibleOnScreen(["HDMI-A-1"], "eDP-2", laptopScreens), false);

  // Toggle transitions: All -> specific, Primary -> specific, multi-toggle, unchecking last -> All.
  assert.deepEqual(ConfigStore.toggleIslandDisplay([], "IPAD-1"), ["IPAD-1"]);
  assert.deepEqual(ConfigStore.toggleIslandDisplay(["@primary"], "IPAD-1"), ["IPAD-1"]);
  assert.deepEqual(ConfigStore.toggleIslandDisplay(["IPAD-1"], "eDP-2"), ["IPAD-1", "eDP-2"]);
  assert.deepEqual(ConfigStore.toggleIslandDisplay(["IPAD-1", "eDP-2"], "IPAD-1"), ["eDP-2"]);
  assert.deepEqual(ConfigStore.toggleIslandDisplay(["eDP-2"], "eDP-2"), []);

  // Order-insensitive display comparison.
  assert.equal(ConfigStore.displaysEqual(["eDP-2", "IPAD-1"], ["IPAD-1", "eDP-2"]), true);
  assert.equal(ConfigStore.displaysEqual(["@primary"], ["eDP-2"]), false);

  // Config persistence & per-island / all-islands updates.
  let cfg = ConfigStore.defaults();
  assert.deepEqual(cfg.mainDisplays, []);
  cfg = ConfigStore.createIsland(cfg, "top").cfg;
  cfg = ConfigStore.updateIsland(cfg, "main", { displays: ["@primary"] });
  cfg = ConfigStore.updateIsland(cfg, "island-2", { displays: ["IPAD-1"] });
  assert.deepEqual(ConfigStore.resolveIslandConfig(cfg, "main", "top").displays, ["@primary"]);
  assert.deepEqual(ConfigStore.resolveIslandConfig(cfg, "island-2", "top").displays, ["IPAD-1"]);

  // New islands inherit Main's display scope by default.
  cfg = ConfigStore.createIsland(cfg, "top").cfg;
  assert.deepEqual(ConfigStore.resolveIslandConfig(cfg, "island-3", "top").displays, ["@primary"]);

  // Updating "all" propagates displays to Main and every extra island.
  cfg = ConfigStore.updateIsland(cfg, "all", { displays: ["eDP-2"] });
  assert.deepEqual(cfg.mainDisplays, ["eDP-2"]);
  assert.deepEqual(ConfigStore.findIsland(cfg, "island-2").displays, ["eDP-2"]);
  assert.deepEqual(ConfigStore.findIsland(cfg, "island-3").displays, ["eDP-2"]);

  // Round-trip through JSON serialization preserves displays cleanly.
  const roundTripped = ConfigStore.parseJson(ConfigStore.serialize(cfg));
  assert.deepEqual(roundTripped.mainDisplays, ["eDP-2"]);
  assert.deepEqual(ConfigStore.findIsland(roundTripped, "island-2").displays, ["eDP-2"]);
});

test("search bar config defaults, normalization, island assignment & deletion fallback", () => {
  const base = ConfigStore.defaults();
  assert.equal(base.searchEnabled, false);
  assert.equal(base.searchSection, "centerEnd");
  assert.equal(base.searchIslandId, "main");
  assert.equal(base.searchFilesEnabled, true);
  assert.equal(base.searchFilesShowHidden, false);

  const normalized = ConfigStore.normalize({
    searchEnabled: true,
    searchSection: "left",
    searchFilesEnabled: false,
    searchFilesShowHidden: true
  });
  assert.equal(normalized.searchEnabled, true);
  assert.equal(normalized.searchSection, "left");
  assert.equal(normalized.searchFilesEnabled, false);
  assert.equal(normalized.searchFilesShowHidden, true);

  // Invalid section falls back safely.
  const invalid = ConfigStore.normalize({ searchSection: "bogus" });
  assert.equal(invalid.searchSection, "centerEnd");

  // Assigning search bar to Island 2 and deleting Island 2 safely returns it to Main.
  let cfg = ConfigStore.createIsland(normalized, "top").cfg;
  cfg = ConfigStore.assignSearchToIsland(cfg, "island-2");
  assert.equal(cfg.searchIslandId, "island-2");
  cfg = ConfigStore.deleteIsland(cfg, "island-2");
  assert.equal(cfg.searchIslandId, "main");
});

test("wallpaper app screen config defaults, normalization, clamping, and order sanitization", () => {
  const def = ConfigStore.defaults();
  assert.equal(def.desktopAppsEnabled, false);
  assert.equal(def.desktopAppsShortcutMode, "toggle");
  assert.equal(def.desktopAppsAutoHideDelay, 5);
  assert.equal(def.desktopAppsSearchEnabled, false);
  assert.equal(def.desktopAppsSearchPosition, "top");
  assert.equal(def.desktopAppsSearchFixed, false);
  assert.equal(def.desktopAppsSearchTopOffsetPercent, 3.5);
  assert.equal(def.desktopAppsScrollDirection, "horizontal");
  assert.equal(def.desktopAppsScrollbarPosition, "right");
  assert.equal(def.desktopAppsPageIndicatorPosition, "bottom");
  assert.equal(def.desktopAppsTileStyle, "clean");
  assert.equal(def.desktopAppsColumns, 6);
  assert.equal(def.desktopAppsRows, 4);
  assert.equal(def.desktopAppsIconSizePercent, 5.2);
  assert.equal(def.desktopAppsTilePaddingPercent, 28);
  assert.deepEqual(def.desktopAppsDisplays, [ConfigStore.PRIMARY_DISPLAY_TOKEN]);
  assert.deepEqual(def.desktopAppsOrder, []);

  const norm = ConfigStore.normalize({
    desktopAppsEnabled: true,
    desktopAppsShortcutMode: "timed",
    desktopAppsAutoHideDelay: 7.256,
    desktopAppsSearchEnabled: true,
    desktopAppsSearchPosition: "bottom",
    desktopAppsSearchFixed: true,
    desktopAppsSearchTopOffsetPercent: 12.345,
    desktopAppsScrollDirection: "vertical",
    desktopAppsScrollbarPosition: "left",
    desktopAppsPageIndicatorPosition: "top",
    desktopAppsTileStyle: "iconOnly",
    desktopAppsColumns: 99,
    desktopAppsRows: 1,
    desktopAppsIconSizePercent: 25,
    desktopAppsTilePaddingPercent: 450,
    desktopAppsMarginTopPercent: -5,
    desktopAppsMarginBottomPercent: 60,
    desktopAppsMarginLeftPercent: 8.256,
    desktopAppsMarginRightPercent: 3.5,
    desktopAppsDisplays: ["eDP-2", "IPAD-1"],
    desktopAppsOrder: ["Brave.desktop", "kitty", "brave", "bad\nname", ""]
  });
  assert.equal(norm.desktopAppsEnabled, true);
  assert.equal(norm.desktopAppsShortcutMode, "timed");
  assert.equal(norm.desktopAppsAutoHideDelay, 7.26);
  assert.equal(norm.desktopAppsSearchEnabled, true);
  assert.equal(norm.desktopAppsSearchPosition, "bottom");
  assert.equal(norm.desktopAppsSearchFixed, true);
  assert.equal(norm.desktopAppsSearchTopOffsetPercent, 12.35);
  assert.equal(norm.desktopAppsScrollDirection, "vertical");
  assert.equal(norm.desktopAppsScrollbarPosition, "left");
  assert.equal(norm.desktopAppsPageIndicatorPosition, "top");
  assert.equal(norm.desktopAppsTileStyle, "iconOnly");
  assert.equal(norm.desktopAppsColumns, 16);
  assert.equal(norm.desktopAppsRows, 2);
  assert.equal(norm.desktopAppsIconSizePercent, 14);
  assert.equal(norm.desktopAppsTilePaddingPercent, 300);
  assert.equal(norm.desktopAppsMarginTopPercent, 0);
  assert.equal(norm.desktopAppsMarginBottomPercent, 40);
  assert.equal(norm.desktopAppsMarginLeftPercent, 8.26);
  assert.equal(norm.desktopAppsMarginRightPercent, 3.5);
  assert.deepEqual(norm.desktopAppsDisplays, ["eDP-2", "IPAD-1"]);
  assert.deepEqual(norm.desktopAppsOrder, ["brave", "kitty", "badname"]);

  const fallback = ConfigStore.normalize({
    desktopAppsShortcutMode: "hover",
    desktopAppsAutoHideDelay: 999,
    desktopAppsSearchPosition: "middle",
    desktopAppsScrollbarPosition: "center",
    desktopAppsPageIndicatorPosition: "left",
    desktopAppsScrollDirection: "diagonal",
    desktopAppsTileStyle: "neon"
  });
  assert.equal(fallback.desktopAppsShortcutMode, "toggle");
  assert.equal(fallback.desktopAppsAutoHideDelay, 300);
  assert.equal(ConfigStore.normalize({ desktopAppsAutoHideDelay: -5 }).desktopAppsAutoHideDelay, 0);
  assert.equal(fallback.desktopAppsSearchPosition, "top");
  assert.equal(fallback.desktopAppsScrollbarPosition, "right");
  assert.equal(fallback.desktopAppsPageIndicatorPosition, "bottom");
  assert.equal(fallback.desktopAppsScrollDirection, "horizontal");
  assert.equal(fallback.desktopAppsTileStyle, "clean");
});

test("parseJsonResult reports load errors cleanly and serializeResult rejects oversized saves without dropping settings", () => {
  // Structured error reporting distinguishes valid configs from empty, malformed, oversized, and non-object inputs.
  assert.equal(ConfigStore.parseJsonResult("").ok, false);
  assert.equal(ConfigStore.parseJsonResult("").error, "empty");
  assert.equal(ConfigStore.parseJsonResult("{broken").ok, false);
  assert.equal(ConfigStore.parseJsonResult("{broken").error, "parse_error");
  assert.equal(ConfigStore.parseJsonResult("[]").ok, false);
  assert.equal(ConfigStore.parseJsonResult("[]").error, "invalid_root");
  assert.equal(ConfigStore.parseJsonResult("x".repeat(ConfigStore.MAX_CONFIG_CHARS + 1)).ok, false);
  assert.equal(ConfigStore.parseJsonResult("x".repeat(ConfigStore.MAX_CONFIG_CHARS + 1)).error, "too_large");

  // Large normalized desktopAppsOrder fits losslessly within MAX_CONFIG_CHARS.
  const hugeOrder = [];
  for (let i = 0; i < 512; i++) {
    const suffix = "-" + String(i).padStart(4, "0");
    hugeOrder.push("org.example.very.long.reverse.dns.application." + "a".repeat(160 - 46 - suffix.length) + suffix);
  }
  const withHugeOrder = ConfigStore.withPatch(ConfigStore.defaults(), {
    visibilityMode: "timed",
    desktopAppsEnabled: true,
    desktopAppsOrder: hugeOrder
  });
  const serHugeRes = ConfigStore.serializeResult(withHugeOrder);
  assert.equal(serHugeRes.ok, true);
  assert.ok(serHugeRes.text.length <= ConfigStore.MAX_CONFIG_CHARS, `Expected <= ${ConfigStore.MAX_CONFIG_CHARS}, got ${serHugeRes.text.length}`);
  const parsedHuge = ConfigStore.parseJsonResult(serHugeRes.text);
  assert.equal(parsedHuge.ok, true);
  assert.equal(parsedHuge.config.visibilityMode, "timed");
  assert.equal(parsedHuge.config.desktopAppsEnabled, true);
  assert.deepEqual(parsedHuge.config.desktopAppsOrder, withHugeOrder.desktopAppsOrder);

  // Oversized config (e.g. 12 maxed-out islands + huge app order) MUST be rejected
  // cleanly rather than silently discarding desktopAppsOrder, island widgets, or islands.
  const hugeIslands = [];
  for (let i = 0; i < ConfigStore.MAX_ISLANDS; i++) {
    const widgets = [];
    for (let w = 0; w < 64; w++) {
      widgets.push(`island${i}.widget.${String(w).padStart(2, "0")}.` + "w".repeat(100));
    }
    hugeIslands.push({
      id: `island-${i + 2}`,
      name: `Island ${i + 2}`,
      position: "top",
      widgets,
      displays: Array.from({ length: 16 }, (_, d) => `DP-${i}-${d}-${"x".repeat(48)}`),
      style: {
        backgroundColor: "#1E1E2E",
        backgroundImage: "/home/user/" + "p".repeat(900) + `/${i}.png`,
        borderStyle: "glow"
      }
    });
  }
  const extremeCfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    visibilityMode: "hover",
    backgroundImage: "/home/user/" + "b".repeat(900) + "/main.png",
    islands: hugeIslands,
    desktopAppsOrder: hugeOrder
  });
  const extremeRes = ConfigStore.serializeResult(extremeCfg);
  assert.equal(extremeRes.ok, false);
  assert.equal(extremeRes.error, "too_large");
  assert.equal(extremeRes.text, "");
  assert.equal(ConfigStore.serialize(extremeCfg), "");
  // Returned config object stays completely intact (zero islands or widgets discarded).
  assert.equal(extremeRes.config.islands.length, ConfigStore.MAX_ISLANDS);
  assert.equal(extremeRes.config.islands[0].widgets.length, 64);
  assert.equal(extremeRes.config.desktopAppsOrder.length, withHugeOrder.desktopAppsOrder.length);

  // Near-limit config whose pretty JSON exceeds MAX_CONFIG_CHARS but whose compact
  // JSON fits succeeds losslessly without dropping any island, widget, or app order.
  const compactIslands = hugeIslands.slice(0, 3);
  const compactCfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    islands: compactIslands,
    desktopAppsOrder: hugeOrder
  });
  const prettyLen = (JSON.stringify(compactCfg, null, 2) + "\n").length;
  const compactLen = (JSON.stringify(compactCfg) + "\n").length;
  assert.ok(prettyLen > ConfigStore.MAX_CONFIG_CHARS, `Expected prettyLen > limit, got ${prettyLen}`);
  assert.ok(compactLen <= ConfigStore.MAX_CONFIG_CHARS, `Expected compactLen <= limit, got ${compactLen}`);
  const compactRes = ConfigStore.serializeResult(compactCfg);
  assert.equal(compactRes.ok, true);
  assert.equal(compactRes.text.length, compactLen);
  const parsedCompact = ConfigStore.parseJsonResult(compactRes.text);
  assert.equal(parsedCompact.ok, true);
  assert.equal(parsedCompact.config.islands.length, 3);
  assert.equal(parsedCompact.config.islands[2].widgets.length, 64);
  assert.deepEqual(parsedCompact.config.desktopAppsOrder, compactCfg.desktopAppsOrder);
});

test("parseJsonResult reports sanitization diagnostics for manipulated JSON without false-positiving on clean or v1 configs", () => {
  assert.equal(ConfigStore.STUDIO_DIRNAME, "omarchy-studio");
  assert.equal(ConfigStore.CONFIG_FILENAME, "config.json");
  assert.equal(ConfigStore.BACKUP_FILENAME, "config.json.bak");
  assert.equal(ConfigStore.LEGACY_CONFIG_FILENAME, "who-let-the-dock-bar.json");
  assert.equal(ConfigStore.LEGACY_BACKUP_FILENAME, "who-let-the-dock-bar.json.bak");

  // Clean serialized v2 config (with extra island & style overrides) has zero sanitization warnings.
  let clean = ConfigStore.withPatch(ConfigStore.defaults(), {
    visibilityMode: "hover",
    backgroundColor: "#1E1E2E",
    borderStyle: "solid",
    borderColor: "#89B4FA",
    desktopAppsEnabled: true
  });
  const created = ConfigStore.createIsland(clean, "top");
  clean = ConfigStore.patchIslandStyle(created.cfg, created.island.id, {
    backgroundColor: "#4C1D24",
    heightPercent: 4.5
  });
  const cleanSer = ConfigStore.serializeResult(clean);
  assert.equal(cleanSer.ok, true);
  const cleanParsed = ConfigStore.parseJsonResult(cleanSer.text);
  assert.equal(cleanParsed.ok, true);
  assert.equal(cleanParsed.sanitized, false);
  assert.equal(cleanParsed.sanitizedCount, 0);
  assert.deepEqual(cleanParsed.unknownKeys, []);

  // Legacy v1 config migration does NOT trigger a manipulation warning.
  const v1Parsed = ConfigStore.parseJsonResult(JSON.stringify({
    version: 1,
    height: 36,
    offsetTop: 8,
    cornerMode: "pill"
  }));
  assert.equal(v1Parsed.ok, true);
  assert.equal(v1Parsed.sanitized, false);

  // Manipulated JSON with unknown keys, out-of-range numbers, invalid enum, bad hex,
  // unsafe traversal path, and invalid island override is clamped cleanly AND flagged.
  const manipulated = ConfigStore.parseJsonResult(JSON.stringify({
    version: 2,
    visibilityMode: "teleport",
    heightPercent: 999,
    backgroundColor: "not-hex",
    backgroundImage: "/home/user/../../etc/passwd",
    typoOption: true,
    mainStyle: {
      borderStyle: "laser",
      bogusStyleKey: 42
    },
    islands: [
      { id: "island-2", position: "diagonal", offsetTopPercent: 250 },
      { id: "!!!" }
    ]
  }));
  assert.equal(manipulated.ok, true);
  assert.equal(manipulated.sanitized, true);
  assert.ok(manipulated.sanitizedCount >= 7, `Expected >= 7 sanitized issues, got ${manipulated.sanitizedCount}`);
  assert.deepEqual(manipulated.unknownKeys, ["typoOption"]);
  assert.equal(manipulated.config.visibilityMode, "manual");
  assert.equal(manipulated.config.heightPercent, 40);
  assert.equal(manipulated.config.backgroundColor, "");
  assert.equal(manipulated.config.backgroundImage, "");
  assert.equal(manipulated.config.islands.length, 1);
  assert.equal(manipulated.config.islands[0].position, "top");
  assert.equal(manipulated.config.islands[0].offsetTopPercent, 100);
});

test("interchangeable complementary offsets keep Top+Bottom=100% and Left+Right=100% and align islands of different lengths identically", () => {
  // 1. Editing Left=40 sets Right=60 (and vice versa) without overriding barAlignment.
  assert.deepEqual(ConfigStore.buildComplementaryOffsetPatch("left", 40), { offsetLeftPercent: 40, offsetRightPercent: 60 });
  assert.deepEqual(ConfigStore.buildComplementaryOffsetPatch("right", 60), { offsetRightPercent: 60, offsetLeftPercent: 40 });
  assert.deepEqual(ConfigStore.buildComplementaryOffsetPatch("top", 25.25), { offsetTopPercent: 25.25, offsetBottomPercent: 74.75 });
  assert.deepEqual(ConfigStore.buildComplementaryOffsetPatch("bottom", 15), { offsetBottomPercent: 15, offsetTopPercent: 85 });

  // 2. Different-length Left island (260px) and Right island (60px) on a 1080p screen
  // MUST align pixel-identically at the same percentage regardless of length:
  //   - barAlignment="end" (Bottom) at Bottom=15% / Top=85% -> BOTH bottom edges at y=918px (162px from bottom)
  const botAligned = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "end",
    offsetTopPercent: 85,
    offsetBottomPercent: 15
  });
  const leftIslYEnd = ConfigStore.resolveAlongAxisPosition(botAligned, "left", 1080, 260, 0, 0);
  const rightIslYEnd = ConfigStore.resolveAlongAxisPosition(botAligned, "right", 1080, 60, 0, 0);
  assert.equal(Math.round(leftIslYEnd + 260), 918);
  assert.equal(Math.round(rightIslYEnd + 60), 918);

  //   - barAlignment="center" (Center) at Bottom=15% / Top=85% -> BOTH centers at y=918px
  const centerAligned = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "center",
    offsetTopPercent: 85,
    offsetBottomPercent: 15
  });
  const leftIslYMid = ConfigStore.resolveAlongAxisPosition(centerAligned, "left", 1080, 260, 0, 0);
  const rightIslYMid = ConfigStore.resolveAlongAxisPosition(centerAligned, "right", 1080, 60, 0, 0);
  assert.equal(Math.round(leftIslYMid + 130), 918);
  assert.equal(Math.round(rightIslYMid + 30), 918);

  //   - barAlignment="start" (Top) at Top=15% / Bottom=85% -> BOTH top edges at y=162px
  const topAligned = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "start",
    offsetTopPercent: 15,
    offsetBottomPercent: 85
  });
  const leftIslYTop = ConfigStore.resolveAlongAxisPosition(topAligned, "left", 1080, 260, 0, 0);
  const rightIslYTop = ConfigStore.resolveAlongAxisPosition(topAligned, "right", 1080, 60, 0, 0);
  assert.equal(Math.round(leftIslYTop), 162);
  assert.equal(Math.round(rightIslYTop), 162);

  // 3. Complementary Left=40/Right=60 NEVER crushes maxPillLength and positions at exact screen %.
  const horizCfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "center",
    offsetLeftPercent: 40,
    offsetRightPercent: 60,
    offsetTopPercent: 30,
    offsetBottomPercent: 70
  });
  assert.equal(ConfigStore.resolveMaxPillLength(horizCfg, "bottom", 1920, 0, 0, 40), 1920);
  // Center anchor at 40% of 1920 = 768px -> 600px pill sits at x=468..1068 (center = 768px).
  assert.equal(Math.round(ConfigStore.resolveAlongAxisPosition(horizCfg, "bottom", 1920, 600, 0, 0) + 300), 768);

  const centeredCfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "center",
    offsetLeftPercent: 50,
    offsetRightPercent: 50
  });
  assert.equal(Math.round(ConfigStore.resolveAlongAxisPosition(centeredCfg, "bottom", 1920, 600, 0, 0)), 660);

  // 4. Legacy non-complementary configs display accurately in resolveComplementaryOffsets without shifting live layout.
  const legacyBottomCenter = ConfigStore.normalize({
    barAlignment: "center",
    offsetTopPercent: 0,
    offsetBottomPercent: 0,
    offsetLeftPercent: 0,
    offsetRightPercent: 0
  });
  assert.deepEqual(ConfigStore.resolveComplementaryOffsets(legacyBottomCenter, "bottom"), {
    top: 100,
    bottom: 0,
    left: 50,
    right: 50
  });

  const legacyRightEnd = ConfigStore.normalize({
    barAlignment: "end",
    offsetTopPercent: 49.36,
    offsetBottomPercent: 15.17,
    offsetLeftPercent: 0,
    offsetRightPercent: 0
  });
  assert.deepEqual(ConfigStore.resolveComplementaryOffsets(legacyRightEnd, "right"), {
    top: 84.83,
    bottom: 15.17,
    left: 100,
    right: 0
  });

  // 5. Alignment and Screen Edge switches emit clean complementary patches.
  assert.deepEqual(ConfigStore.buildAlignmentPatch("start", "bottom"), {
    barAlignment: "start",
    offsetLeftPercent: 0,
    offsetRightPercent: 100
  });
  assert.deepEqual(ConfigStore.buildAlignmentPatch("center", "left"), {
    barAlignment: "center",
    offsetTopPercent: 50,
    offsetBottomPercent: 50
  });
  assert.deepEqual(ConfigStore.buildEdgeSwitchPatch(legacyBottomCenter, "bottom", "top"), {
    position: "top",
    crossAlignment: "auto",
    offsetTopPercent: 0,
    offsetBottomPercent: 100
  });
  assert.deepEqual(ConfigStore.buildEdgeSwitchPatch(legacyBottomCenter, "bottom", "left"), {
    position: "left",
    crossAlignment: "auto",
    offsetLeftPercent: 0,
    offsetRightPercent: 100,
    offsetTopPercent: 50,
    offsetBottomPercent: 50
  });

  // 6. 2D Anchor Point (Horizontal: Left/Center/Right + Vertical: Top/Center/Bottom)
  // preserves existing % offsets instead of resetting them, aligns cross-axis bars of
  // different thicknesses to the exact same centerline, and handles mixed-orientation
  // All Islands updates accurately.
  assert.deepEqual(ConfigStore.resolveAnchorAxes({ barAlignment: "center", crossAlignment: "auto" }, "bottom"), {
    horizontal: "center",
    vertical: "end"
  });
  assert.deepEqual(ConfigStore.resolveAnchorAxes({ barAlignment: "end", crossAlignment: "auto" }, "left"), {
    horizontal: "start",
    vertical: "end"
  });

  // Switching vertical anchor on Island 2 (right edge, Bottom=15% / Top=85%) to Center
  // preserves 85% / 15% cleanly so its center aligns at 15% from bottom!
  let multi = ConfigStore.withPatch(ConfigStore.defaults(), {
    barAlignment: "center",
    offsetTopPercent: 100,
    offsetBottomPercent: 0,
    offsetLeftPercent: 50,
    offsetRightPercent: 50
  });
  const c2 = ConfigStore.createIsland(multi, "bottom");
  multi = ConfigStore.updateIsland(c2.cfg, c2.island.id, {
    position: "right",
    barAlignment: "end",
    offsetTopPercent: 85,
    offsetBottomPercent: 15,
    offsetLeftPercent: 100,
    offsetRightPercent: 0
  });
  const c3 = ConfigStore.createIsland(multi, "bottom");
  multi = ConfigStore.updateIsland(c3.cfg, c3.island.id, {
    position: "left",
    barAlignment: "end",
    offsetTopPercent: 85,
    offsetBottomPercent: 15,
    offsetLeftPercent: 0,
    offsetRightPercent: 100
  });

  // Update Vertical Anchor -> Center on ALL islands: horizontal Main sets crossAlignment="center",
  // while vertical Island 2 & Island 3 set barAlignment="center" — and ALL keep their exact offsets!
  const allVertCenter = ConfigStore.updateIslandAnchor(multi, "all", "vertical", "center", "bottom");
  assert.equal(allVertCenter.crossAlignment, "center");
  assert.equal(allVertCenter.barAlignment, "center");
  assert.equal(allVertCenter.offsetBottomPercent, 0);
  const isl2Centered = ConfigStore.findIsland(allVertCenter, c2.island.id);
  const isl3Centered = ConfigStore.findIsland(allVertCenter, c3.island.id);
  assert.equal(isl2Centered.barAlignment, "center");
  assert.equal(isl2Centered.offsetBottomPercent, 15);
  assert.equal(isl2Centered.offsetTopPercent, 85);
  assert.equal(isl3Centered.barAlignment, "center");
  assert.equal(isl3Centered.offsetBottomPercent, 15);
  assert.equal(isl3Centered.offsetTopPercent, 85);

  // Cross-axis center anchor aligns two horizontal bars of different heights (40px vs 60px)
  // at Top=20% / Bottom=80% on a 1080p screen to the EXACT same centerline (y = 216px)!
  const crossCenterCfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    crossAlignment: "center",
    offsetTopPercent: 20,
    offsetBottomPercent: 80
  });
  const top40 = ConfigStore.resolveFloatEdgeMarginPx(crossCenterCfg, "top", 1920, 1080, 40);
  const bot60 = ConfigStore.resolveFloatEdgeMarginPx(crossCenterCfg, "bottom", 1920, 1080, 60);
  assert.equal(top40 + 20, 216);               // 40px top bar center = 216px
  assert.equal((1080 - 60 - bot60) + 30, 216); // 60px bottom bar center = 216px

  // 9-point matrix atomic update (e.g., point #8: Bottom · Center -> h="center", v="end")
  const pt8 = ConfigStore.updateIslandAnchorPoint(multi, c2.island.id, "center", "end", "bottom");
  const pt8Isl = ConfigStore.findIsland(pt8, c2.island.id);
  assert.deepEqual(ConfigStore.resolveAnchorAxes(pt8Isl, pt8Isl.position), {
    horizontal: "center",
    vertical: "end"
  });
  assert.equal(pt8Isl.offsetBottomPercent, 15);
  assert.equal(pt8Isl.offsetTopPercent, 85);
});

test("multi-island selection state machine and target matching", () => {
  const singleCfg = ConfigStore.defaults();
  assert.deepEqual(ConfigStore.allIslandIds(singleCfg), ["main"]);
  assert.deepEqual(ConfigStore.toggleSelectionTarget(singleCfg, [], "main"), ["main"]);
  assert.deepEqual(ConfigStore.toggleSelectionTarget(singleCfg, ["main"], "main"), []);

  // 2-island config: selecting Main + Island 2 collapses cleanly to All Islands ([]).
  const twoCfg = ConfigStore.createIsland(singleCfg, "bottom").cfg;
  assert.deepEqual(ConfigStore.allIslandIds(twoCfg), ["main", "island-2"]);
  assert.deepEqual(ConfigStore.toggleSelectionTarget(twoCfg, [], "island-2"), ["island-2"]);
  assert.deepEqual(ConfigStore.toggleSelectionTarget(twoCfg, ["island-2"], "main"), []);

  // 3-island config (Main, Island 2, Island 3): build & modify subset cleanly.
  const threeCfg = ConfigStore.createIsland(twoCfg, "bottom").cfg;
  assert.deepEqual(ConfigStore.allIslandIds(threeCfg), ["main", "island-2", "island-3"]);
  assert.deepEqual(ConfigStore.normalizeTargetIds(threeCfg, ["island-3", "all", "island-2", "bogus", "island-2"]), [
    "island-2",
    "island-3"
  ]);
  assert.deepEqual(ConfigStore.normalizeTargetIds(threeCfg, "island-3"), ["island-3"]);

  // Build subset: [] -> [island-2] -> [island-2, island-3] -> remove island-2 -> [island-3] -> []
  let sel = ConfigStore.toggleSelectionTarget(threeCfg, [], "island-2");
  assert.deepEqual(sel, ["island-2"]);
  sel = ConfigStore.toggleSelectionTarget(threeCfg, sel, "island-3");
  assert.deepEqual(sel, ["island-2", "island-3"]);
  // Adding the last remaining island ("main") collapses to All Islands ([]).
  assert.deepEqual(ConfigStore.toggleSelectionTarget(threeCfg, sel, "main"), []);
  // Clicking "all" always resets to [].
  assert.deepEqual(ConfigStore.toggleSelectionTarget(threeCfg, sel, "all"), []);
  // Unknown island ID leaves selection intact.
  assert.deepEqual(ConfigStore.toggleSelectionTarget(threeCfg, sel, "island-99"), ["island-2", "island-3"]);
  // Removing one keeps the remaining island; removing the last returns to All Islands ([]).
  sel = ConfigStore.toggleSelectionTarget(threeCfg, sel, "island-2");
  assert.deepEqual(sel, ["island-3"]);
  sel = ConfigStore.toggleSelectionTarget(threeCfg, sel, "island-3");
  assert.deepEqual(sel, []);

  // Multi-target IPC spec matcher for live highlight & preview.
  assert.equal(ConfigStore.matchesIslandTarget("", "main"), false);
  assert.equal(ConfigStore.matchesIslandTarget("all", "island-2"), true);
  assert.equal(ConfigStore.matchesIslandTarget("island-2", "island-2"), true);
  assert.equal(ConfigStore.matchesIslandTarget("island-2", "island-3"), false);
  assert.equal(ConfigStore.matchesIslandTarget("island-2,island-3", "island-2"), true);
  assert.equal(ConfigStore.matchesIslandTarget("island-2,island-3", "island-3"), true);
  assert.equal(ConfigStore.matchesIslandTarget("island-2,island-3", "main"), false);
  assert.equal(ConfigStore.matchesIslandTarget("main, island-3", "main"), true);
});

test("multi-island batch mutations update only selected islands and preserve unselected islands", () => {
  let cfg = ConfigStore.withPatch(ConfigStore.defaults(), {
    backgroundColor: "#111111",
    offsetTopPercent: 99,
    offsetBottomPercent: 1,
    mainDisplays: ["eDP-2"],
    mainStyle: { borderStyle: "solid", borderColor: "#FF0000" }
  });
  const c2 = ConfigStore.createIsland(cfg, "bottom");
  cfg = ConfigStore.updateIsland(c2.cfg, c2.island.id, {
    name: "Left Rail",
    position: "left",
    barAlignment: "end",
    offsetTopPercent: 85,
    offsetBottomPercent: 15,
    offsetLeftPercent: 0,
    offsetRightPercent: 100,
    widgets: ["omarchy.clock"]
  });
  const c3 = ConfigStore.createIsland(cfg, "bottom");
  cfg = ConfigStore.updateIsland(c3.cfg, c3.island.id, {
    name: "Right Rail",
    position: "right",
    barAlignment: "end",
    offsetTopPercent: 80,
    offsetBottomPercent: 20,
    offsetLeftPercent: 100,
    offsetRightPercent: 0,
    widgets: ["omarchy.battery"]
  });
  const subset = [c2.island.id, c3.island.id];

  // 1. patchIslandsStyle touches only Island 2 + Island 3; Main and global base stay untouched.
  let next = ConfigStore.patchIslandsStyle(cfg, subset, { backgroundColor: "#223344", heightPercent: 4.5 });
  assert.equal(next.backgroundColor, "#111111");
  assert.equal(next.mainStyle.borderStyle, "solid");
  assert.equal(next.mainStyle.backgroundColor, undefined);
  assert.equal(ConfigStore.resolveIslandConfig(next, c2.island.id, "bottom").backgroundColor, "#223344");
  assert.equal(ConfigStore.resolveIslandConfig(next, c3.island.id, "bottom").backgroundColor, "#223344");
  assert.equal(ConfigStore.resolveIslandConfig(next, c2.island.id, "bottom").heightPercent, 4.5);
  assert.equal(ConfigStore.resolveIslandConfig(next, c3.island.id, "bottom").heightPercent, 4.5);

  // 2. updateIslands applies offsets/visibility/displays to subset, ignores name/widgets on multi-select, leaves Main untouched.
  next = ConfigStore.updateIslands(next, subset, {
    name: "Should Be Ignored",
    widgets: [],
    offsetTopPercent: 85,
    offsetBottomPercent: 15,
    visibilityOverride: "hover",
    displays: ["IPAD-1"]
  });
  assert.equal(next.mainVisibilityOverride, "inherit");
  assert.deepEqual(next.mainDisplays, ["eDP-2"]);
  assert.equal(next.offsetBottomPercent, 1);
  const u2 = ConfigStore.findIsland(next, c2.island.id);
  const u3 = ConfigStore.findIsland(next, c3.island.id);
  assert.equal(u2.name, "Left Rail");
  assert.equal(u3.name, "Right Rail");
  assert.deepEqual(u2.widgets, ["omarchy.clock"]);
  assert.deepEqual(u3.widgets, ["omarchy.battery"]);
  assert.equal(u2.visibilityOverride, "hover");
  assert.equal(u3.visibilityOverride, "hover");
  assert.deepEqual(u2.displays, ["IPAD-1"]);
  assert.deepEqual(u3.displays, ["IPAD-1"]);
  assert.equal(u2.offsetBottomPercent, 15);
  assert.equal(u3.offsetBottomPercent, 15);

  // 3. updateIslandsAnchorPoint aligns a mixed horizontal (Main) + vertical (Island 2) subset cleanly without touching Island 3.
  const mixed = ConfigStore.updateIslandsAnchorPoint(next, ["main", c2.island.id], "center", "center", "bottom");
  assert.equal(mixed.barAlignment, "center");
  assert.equal(mixed.crossAlignment, "center");
  const m2 = ConfigStore.findIsland(mixed, c2.island.id);
  const m3 = ConfigStore.findIsland(mixed, c3.island.id);
  assert.equal(m2.barAlignment, "center");
  assert.equal(m2.crossAlignment, "center");
  assert.equal(m2.offsetBottomPercent, 15);
  assert.equal(m3.barAlignment, "end"); // untouched!

  // 4. switchIslandsEdge moves only the selected subset to "top" using each island's own offsets.
  const moved = ConfigStore.switchIslandsEdge(next, subset, "top", "bottom");
  assert.equal(ConfigStore.findIsland(moved, c2.island.id).position, "top");
  assert.equal(ConfigStore.findIsland(moved, c3.island.id).position, "top");
  assert.equal(moved.offsetBottomPercent, 1); // Main untouched!

  // 5. copyStyleToIslands copies Main's style onto both Island 2 & Island 3; Main stays intact.
  const copied = ConfigStore.copyStyleToIslands(next, "main", subset, "bottom");
  assert.equal(ConfigStore.resolveIslandConfig(copied, c2.island.id, "bottom").borderStyle, "solid");
  assert.equal(ConfigStore.resolveIslandConfig(copied, c3.island.id, "bottom").borderColor, "#FF0000");
  assert.equal(ConfigStore.resolveIslandConfig(copied, "main", "bottom").borderColor, "#FF0000");

  // 6. resetIslandsStyle clears only the selected subset's style overrides; Main keeps its custom border.
  const reset = ConfigStore.resetIslandsStyle(copied, subset);
  assert.deepEqual(ConfigStore.findIsland(reset, c2.island.id).style, {});
  assert.deepEqual(ConfigStore.findIsland(reset, c3.island.id).style, {});
  assert.equal(reset.mainStyle.borderStyle, "solid");
});

test("storage migration never relocates legacy symlinks, materializes regular copies safely, and flags dangling destination links", () => {
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "omarchy-studio-mig-"));
  try {
    const legacyDir = path.join(tmpRoot, "omarchy");
    const studioDir = path.join(legacyDir, ConfigStore.STUDIO_DIRNAME);
    fs.mkdirSync(legacyDir, { recursive: true });

    const pairs = [
      [ConfigStore.LEGACY_CONFIG_FILENAME, ConfigStore.CONFIG_FILENAME],
      [ConfigStore.LEGACY_BACKUP_FILENAME, ConfigStore.BACKUP_FILENAME],
      ["who-let-the-dock-bar-presets.json", "presets.json"],
      ["who-let-the-dock-bar-presets.json.bak", "presets.json.bak"]
    ];

    const runMigration = (targetStudio, targetLegacy) => {
      const argv = ConfigStore.buildStorageMigrationArgv(targetStudio, targetLegacy, pairs);
      const res = spawnSync(argv[0], argv.slice(1), { encoding: "utf8" });
      assert.equal(res.status, 0, `Migration script failed: ${res.stderr}`);
      return ConfigStore.parseStorageMigrationOutput(res.stdout);
    };

    // 1. Legacy relative symlink (`../shared.json`) alongside an unrelated file
    //    at `omarchy/shared.json` (which a relocated `../shared.json` WOULD point to!).
    const realRelTarget = path.join(tmpRoot, "shared.json");
    const unrelatedSibling = path.join(legacyDir, "shared.json");
    const origConfigJson = JSON.stringify({ version: 2, visibilityMode: "hover" }) + "\n";
    fs.writeFileSync(realRelTarget, origConfigJson, "utf8");
    fs.writeFileSync(unrelatedSibling, "UNRELATED-DO-NOT-TOUCH\n", "utf8");
    fs.symlinkSync("../shared.json", path.join(legacyDir, ConfigStore.LEGACY_CONFIG_FILENAME));

    // 2. Legacy absolute symlink -> backup file.
    const realAbsTarget = path.join(tmpRoot, "abs-backup.json");
    const absBackupJson = JSON.stringify({ version: 2, visibilityMode: "timed" }) + "\n";
    fs.writeFileSync(realAbsTarget, absBackupJson, "utf8");
    fs.symlinkSync(realAbsTarget, path.join(legacyDir, ConfigStore.LEGACY_BACKUP_FILENAME));

    // 3. Plain regular legacy file -> presets.json (should move atomically & remove legacy path).
    const presetsJson = JSON.stringify({ version: 1, presets: [] }) + "\n";
    fs.writeFileSync(path.join(legacyDir, "who-let-the-dock-bar-presets.json"), presetsJson, "utf8");

    // 4. Dangling legacy relative symlink -> presets.json.bak (must be skipped completely).
    fs.symlinkSync("../does-not-exist.json", path.join(legacyDir, "who-let-the-dock-bar-presets.json.bak"));

    const diag1 = runMigration(studioDir, legacyDir);
    assert.equal(diag1.configBroken, false);
    assert.equal(diag1.configBackupBroken, false);
    assert.equal(diag1.presetsBroken, false);
    assert.equal(diag1.presetsBackupBroken, false);

    // Relative symlink: legacy link stayed untouched, destination is a plain regular file (NOT a symlink).
    const newConfigPath = path.join(studioDir, ConfigStore.CONFIG_FILENAME);
    assert.equal(fs.lstatSync(path.join(legacyDir, ConfigStore.LEGACY_CONFIG_FILENAME)).isSymbolicLink(), true);
    assert.equal(fs.lstatSync(newConfigPath).isSymbolicLink(), false);
    assert.equal(fs.lstatSync(newConfigPath).isFile(), true);
    assert.equal(fs.readFileSync(newConfigPath, "utf8"), origConfigJson);

    // Writing to the migrated config.json never touches either the original target or the unrelated sibling!
    fs.writeFileSync(newConfigPath, '{"version":2,"settingsWidgetSeeded":true}\n', "utf8");
    assert.equal(fs.readFileSync(realRelTarget, "utf8"), origConfigJson);
    assert.equal(fs.readFileSync(unrelatedSibling, "utf8"), "UNRELATED-DO-NOT-TOUCH\n");

    // Absolute symlink: materialized as standalone regular file; legacy symlink stays untouched.
    const newBackupPath = path.join(studioDir, ConfigStore.BACKUP_FILENAME);
    assert.equal(fs.lstatSync(path.join(legacyDir, ConfigStore.LEGACY_BACKUP_FILENAME)).isSymbolicLink(), true);
    assert.equal(fs.lstatSync(newBackupPath).isSymbolicLink(), false);
    assert.equal(fs.readFileSync(newBackupPath, "utf8"), absBackupJson);
    fs.writeFileSync(newBackupPath, '{"version":2}\n', "utf8");
    assert.equal(fs.readFileSync(realAbsTarget, "utf8"), absBackupJson);

    // Plain regular legacy file moved cleanly out of legacyDir into studioDir.
    const newPresetsPath = path.join(studioDir, "presets.json");
    assert.equal(fs.existsSync(path.join(legacyDir, "who-let-the-dock-bar-presets.json")), false);
    assert.equal(fs.lstatSync(newPresetsPath).isFile(), true);
    assert.equal(fs.readFileSync(newPresetsPath, "utf8"), presetsJson);

    // Dangling legacy symlink was NOT moved or materialized into studioDir.
    const newPresetsBakPath = path.join(studioDir, "presets.json.bak");
    assert.equal(fs.existsSync(newPresetsBakPath), false);
    assert.throws(() => fs.lstatSync(newPresetsBakPath));
    assert.equal(fs.lstatSync(path.join(legacyDir, "who-let-the-dock-bar-presets.json.bak")).isSymbolicLink(), true);

    // Re-running migration never overwrites existing studio files or leaves temp files behind.
    runMigration(studioDir, legacyDir);
    assert.equal(fs.readFileSync(newConfigPath, "utf8"), '{"version":2,"settingsWidgetSeeded":true}\n');
    const leftoverTemps = fs.readdirSync(studioDir).filter((n) => n.startsWith(".migrate."));
    assert.deepEqual(leftoverTemps, []);

    // 5. Edge cases in a second directory: oversized symlink target, directory symlink target,
    //    and pre-existing dangling destination symlink reported cleanly as broken.
    const legacyDir2 = path.join(tmpRoot, "omarchy2");
    const studioDir2 = path.join(legacyDir2, ConfigStore.STUDIO_DIRNAME);
    fs.mkdirSync(studioDir2, { recursive: true });

    const hugeFile = path.join(tmpRoot, "huge.json");
    fs.writeFileSync(hugeFile, "a".repeat(ConfigStore.STORAGE_MIGRATION_MAX_BYTES + 100), "utf8");
    fs.symlinkSync(hugeFile, path.join(legacyDir2, ConfigStore.LEGACY_BACKUP_FILENAME));

    const dirTarget = path.join(tmpRoot, "a-dir");
    fs.mkdirSync(dirTarget);
    fs.symlinkSync(dirTarget, path.join(legacyDir2, "who-let-the-dock-bar-presets.json"));

    // Pre-existing dangling symlink at destination config.json (must NOT be overwritten and MUST be flagged).
    fs.symlinkSync("../unrelated-missing.json", path.join(studioDir2, ConfigStore.CONFIG_FILENAME));
    fs.writeFileSync(path.join(legacyDir2, ConfigStore.LEGACY_CONFIG_FILENAME), origConfigJson, "utf8");

    const diag2 = runMigration(studioDir2, legacyDir2);
    assert.equal(diag2.configSymlink, true);
    assert.equal(diag2.configBroken, true);
    assert.equal(diag2.configBackupSymlink, false);
    assert.equal(diag2.configBackupBroken, false);
    assert.equal(diag2.presetsSymlink, false);
    assert.equal(diag2.presetsBroken, false);
    assert.equal(fs.lstatSync(path.join(studioDir2, ConfigStore.CONFIG_FILENAME)).isSymbolicLink(), true);
    assert.equal(fs.existsSync(path.join(legacyDir2, ConfigStore.LEGACY_CONFIG_FILENAME)), true);
    assert.equal(fs.existsSync(path.join(studioDir2, ConfigStore.BACKUP_FILENAME)), false);
    assert.equal(fs.existsSync(path.join(studioDir2, "presets.json")), false);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});

test("safe writer rejects live and broken destination symlinks before writes and recovery replaces only the link entry", () => {
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "omarchy-studio-write-"));
  try {
    const legacyDir = path.join(tmpRoot, "omarchy");
    const studioDir = path.join(legacyDir, ConfigStore.STUDIO_DIRNAME);
    fs.mkdirSync(studioDir, { recursive: true });

    const pairs = [
      [ConfigStore.LEGACY_CONFIG_FILENAME, ConfigStore.CONFIG_FILENAME],
      [ConfigStore.LEGACY_BACKUP_FILENAME, ConfigStore.BACKUP_FILENAME],
      ["who-let-the-dock-bar-presets.json", "presets.json"],
      ["who-let-the-dock-bar-presets.json.bak", "presets.json.bak"]
    ];

    // Simulate a live destination symlink left by an earlier upgrade:
    // omarchy-studio/config.json.bak -> ../unrelated.json (which EXISTS in legacyDir!).
    const unrelatedTarget = path.join(legacyDir, "unrelated.json");
    fs.writeFileSync(unrelatedTarget, "UNRELATED-USER-DATA\n", "utf8");
    const unrelatedIno = fs.statSync(unrelatedTarget).ino;

    const liveConfigTarget = path.join(legacyDir, "live-config-target.json");
    const liveConfigContent = JSON.stringify({ version: 2, visibilityMode: "hover" }) + "\n";
    fs.writeFileSync(liveConfigTarget, liveConfigContent, "utf8");
    const liveConfigIno = fs.statSync(liveConfigTarget).ino;

    const destConfig = path.join(studioDir, ConfigStore.CONFIG_FILENAME);
    const destBackup = path.join(studioDir, ConfigStore.BACKUP_FILENAME);
    const destPresets = path.join(studioDir, "presets.json");
    const destPresetsBak = path.join(studioDir, "presets.json.bak");

    fs.symlinkSync("../live-config-target.json", destConfig);
    fs.symlinkSync("../unrelated.json", destBackup);
    fs.symlinkSync("../missing-target.json", destPresets);

    const targetDir = path.join(tmpRoot, "target-dir");
    fs.mkdirSync(targetDir);
    fs.symlinkSync(targetDir, destPresetsBak);

    // 1. Migration inspection reports ALL live AND broken destination symlinks.
    const migArgv = ConfigStore.buildStorageMigrationArgv(studioDir, legacyDir, pairs);
    const migRes = spawnSync(migArgv[0], migArgv.slice(1), { encoding: "utf8" });
    assert.equal(migRes.status, 0);
    const diag = ConfigStore.parseStorageMigrationOutput(migRes.stdout);
    assert.equal(diag.configSymlink, true);
    assert.equal(diag.configBroken, false);
    assert.equal(diag.configBackupSymlink, true);
    assert.equal(diag.configBackupBroken, false);
    assert.equal(diag.presetsSymlink, true);
    assert.equal(diag.presetsBroken, true);
    assert.equal(diag.presetsBackupSymlink, true);
    assert.equal(diag.presetsBackupBroken, false);

    const runSafeWrite = (dst, text, replaceSymlink) => {
      const argv = ConfigStore.buildSafeWriteArgv(dst, replaceSymlink);
      return spawnSync(argv[0], argv.slice(1), { input: text, encoding: "utf8" });
    };

    // 2. Normal/automatic writes (replaceSymlink=false) reject ALL destination symlinks (exit 2)
    //    and leave every link and target completely untouched.
    assert.equal(runSafeWrite(destConfig, '{"version":2}\n', false).status, 2);
    assert.equal(runSafeWrite(destBackup, '{"version":2}\n', false).status, 2);
    assert.equal(runSafeWrite(destPresets, '{"version":1,"presets":[]}\n', false).status, 2);
    assert.equal(runSafeWrite(destPresetsBak, '{"version":1,"presets":[]}\n', false).status, 2);

    assert.equal(fs.lstatSync(destConfig).isSymbolicLink(), true);
    assert.equal(fs.lstatSync(destBackup).isSymbolicLink(), true);
    assert.equal(fs.lstatSync(destPresets).isSymbolicLink(), true);
    assert.equal(fs.lstatSync(destPresetsBak).isSymbolicLink(), true);
    assert.equal(fs.readFileSync(liveConfigTarget, "utf8"), liveConfigContent);
    assert.equal(fs.statSync(liveConfigTarget).ino, liveConfigIno);
    assert.equal(fs.readFileSync(unrelatedTarget, "utf8"), "UNRELATED-USER-DATA\n");
    assert.equal(fs.statSync(unrelatedTarget).ino, unrelatedIno);
    assert.equal(fs.existsSync(path.join(legacyDir, "missing-target.json")), false);
    assert.deepEqual(fs.readdirSync(targetDir), []);

    // 3. Explicit recovery (replaceSymlink=true) replaces ONLY the symlink entry with a standalone
    //    local regular file via mv -fT, preserving live targets, missing targets, and target dirs!
    const recoveredConfig = JSON.stringify({ version: 2, visibilityMode: "hover", settingsWidgetSeeded: true }) + "\n";
    assert.equal(runSafeWrite(destConfig, recoveredConfig, true).status, 0);
    assert.equal(fs.lstatSync(destConfig).isSymbolicLink(), false);
    assert.equal(fs.lstatSync(destConfig).isFile(), true);
    assert.equal(fs.readFileSync(destConfig, "utf8"), recoveredConfig);
    assert.equal(fs.readFileSync(liveConfigTarget, "utf8"), liveConfigContent);
    assert.equal(fs.statSync(liveConfigTarget).ino, liveConfigIno);

    assert.equal(runSafeWrite(destBackup, recoveredConfig, true).status, 0);
    assert.equal(fs.lstatSync(destBackup).isSymbolicLink(), false);
    assert.equal(fs.readFileSync(destBackup, "utf8"), recoveredConfig);
    assert.equal(fs.readFileSync(unrelatedTarget, "utf8"), "UNRELATED-USER-DATA\n");
    assert.equal(fs.statSync(unrelatedTarget).ino, unrelatedIno);

    const recoveredPresets = JSON.stringify({ version: 1, presets: [] }) + "\n";
    assert.equal(runSafeWrite(destPresets, recoveredPresets, true).status, 0);
    assert.equal(fs.lstatSync(destPresets).isSymbolicLink(), false);
    assert.equal(fs.readFileSync(destPresets, "utf8"), recoveredPresets);
    assert.equal(fs.existsSync(path.join(legacyDir, "missing-target.json")), false);

    // Replacing a symlink pointing to a directory must NOT descend into the directory.
    assert.equal(runSafeWrite(destPresetsBak, recoveredPresets, true).status, 0);
    assert.equal(fs.lstatSync(destPresetsBak).isSymbolicLink(), false);
    assert.equal(fs.lstatSync(destPresetsBak).isFile(), true);
    assert.deepEqual(fs.readdirSync(targetDir), []);

    // 4. Subsequent normal writes succeed once destination is a regular file, and leave zero temps.
    const nextConfig = JSON.stringify({ version: 2, visibilityMode: "timed" }) + "\n";
    assert.equal(runSafeWrite(destConfig, nextConfig, false).status, 0);
    assert.equal(fs.readFileSync(destConfig, "utf8"), nextConfig);
    assert.deepEqual(fs.readdirSync(studioDir).filter((n) => n.startsWith(".write.")), []);

    // 5. buildDetachSymlinkArgv removes ONLY a symlink (preserving its target) and never deletes regular files.
    const extraSymlink = path.join(studioDir, "extra.bak");
    fs.symlinkSync("../unrelated.json", extraSymlink);
    const det1 = ConfigStore.buildDetachSymlinkArgv(extraSymlink);
    assert.equal(spawnSync(det1[0], det1.slice(1), { encoding: "utf8" }).status, 0);
    assert.throws(() => fs.lstatSync(extraSymlink));
    assert.equal(fs.readFileSync(unrelatedTarget, "utf8"), "UNRELATED-USER-DATA\n");
    assert.equal(fs.statSync(unrelatedTarget).ino, unrelatedIno);

    const det2 = ConfigStore.buildDetachSymlinkArgv(destConfig);
    assert.equal(spawnSync(det2[0], det2.slice(1), { encoding: "utf8" }).status, 0);
    assert.equal(fs.readFileSync(destConfig, "utf8"), nextConfig);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});

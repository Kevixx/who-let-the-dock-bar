// Pure configuration schema, validation, and serialization for Nav Bar.
// Stored at ~/.config/omarchy/who-let-the-dock-bar.json and watched live by both
// Bar.qml and SettingsPanel.qml.

var PLUGIN_ID = "io.github.kevixx.who-let-the-dock-bar"
var CONFIG_FILENAME = "who-let-the-dock-bar.json"

var LENGTH_MODES = ["auto", "fixed"]
var BAR_ALIGNMENTS = ["start", "center", "end"]
var DOCK_SECTIONS = ["left", "centerBegin", "centerEnd", "right"]
var VISIBILITY_MODES = ["manual", "hover", "timed"]
var STANDALONE_DOCK_MODES = ["always", "first-app", "hidden"]

function defaults() {
  return {
    version: 1,
    visibilityMode: "manual",
    autoHideDelay: 2.0,
    height: 34,
    lengthMode: "auto",
    lengthPercent: 85,
    barAlignment: "center",
    offset: 4,
    offsetTop: 4,
    offsetRight: 4,
    offsetBottom: 4,
    offsetLeft: 4,
    cornerRadius: 28,
    cornerTopLeft: true,
    cornerTopRight: true,
    cornerBottomLeft: true,
    cornerBottomRight: true,
    backgroundOpacity: -1,
    sectionGap: 10,
    endPadding: 8,
    reserveSpace: false,
    slideAnimation: true,
    slideDuration: 200,
    fadeOnHide: true,
    dockEnabled: false,
    dockSection: "left",
    dockIconScale: 0.62,
    dockShowRunning: true,
    dockShowAppsButton: true,
    standaloneDockVisibility: "first-app",
    settingsWidgetSeeded: false
  }
}

function clampNumber(value, min, max, fallback) {
  var num = Number(value)
  if (!isFinite(num)) return fallback
  if (num < min) return min
  if (num > max) return max
  return num
}

function clampInt(value, min, max, fallback) {
  return Math.round(clampNumber(value, min, max, fallback))
}

function pickEnum(value, allowed, fallback) {
  var s = String(value || "")
  return allowed.indexOf(s) !== -1 ? s : fallback
}

function normalizeOpacity(value) {
  if (value === undefined || value === null || value === "") return -1
  var num = Number(value)
  if (!isFinite(num) || num < 0) return -1
  return clampInt(num, 0, 100, -1)
}

function normalize(raw) {
  var base = defaults()
  if (!raw || typeof raw !== "object") return base
  var legacyOffset = clampInt(raw.offset, 0, 48, base.offset)
  var isLegacyFull = raw.lengthMode === "full"
  var resolvedLengthMode = isLegacyFull ? "fixed" : pickEnum(raw.lengthMode, LENGTH_MODES, base.lengthMode)
  var resolvedLengthPercent = isLegacyFull ? 100 : clampInt(raw.lengthPercent, 35, 100, base.lengthPercent)
  var resolvedCornerRadius = clampInt(raw.cornerRadius, 0, 28, base.cornerRadius)
  if (raw.cornerMode === "sharp") resolvedCornerRadius = 0
  else if (raw.cornerMode === "pill") resolvedCornerRadius = 28
  return {
    version: 1,
    visibilityMode: pickEnum(raw.visibilityMode, VISIBILITY_MODES, base.visibilityMode),
    autoHideDelay: Math.round(clampNumber(raw.autoHideDelay, 0.5, 15.0, base.autoHideDelay) * 2) / 2,
    height: clampInt(raw.height, 24, 56, base.height),
    lengthMode: resolvedLengthMode,
    lengthPercent: resolvedLengthPercent,
    barAlignment: pickEnum(raw.barAlignment, BAR_ALIGNMENTS, base.barAlignment),
    offset: legacyOffset,
    offsetTop: raw.offsetTop !== undefined ? clampInt(raw.offsetTop, 0, 48, legacyOffset) : legacyOffset,
    offsetRight: raw.offsetRight !== undefined ? clampInt(raw.offsetRight, 0, 48, legacyOffset) : legacyOffset,
    offsetBottom: raw.offsetBottom !== undefined ? clampInt(raw.offsetBottom, 0, 48, legacyOffset) : legacyOffset,
    offsetLeft: raw.offsetLeft !== undefined ? clampInt(raw.offsetLeft, 0, 48, legacyOffset) : legacyOffset,
    cornerRadius: resolvedCornerRadius,
    cornerTopLeft: raw.cornerTopLeft !== undefined ? !!raw.cornerTopLeft : base.cornerTopLeft,
    cornerTopRight: raw.cornerTopRight !== undefined ? !!raw.cornerTopRight : base.cornerTopRight,
    cornerBottomLeft: raw.cornerBottomLeft !== undefined ? !!raw.cornerBottomLeft : base.cornerBottomLeft,
    cornerBottomRight: raw.cornerBottomRight !== undefined ? !!raw.cornerBottomRight : base.cornerBottomRight,
    backgroundOpacity: normalizeOpacity(raw.backgroundOpacity),
    sectionGap: clampInt(raw.sectionGap, 0, 32, base.sectionGap),
    endPadding: clampInt(raw.endPadding, 4, 24, base.endPadding),
    reserveSpace: raw.reserveSpace !== undefined ? !!raw.reserveSpace : base.reserveSpace,
    slideAnimation: raw.slideAnimation !== undefined ? !!raw.slideAnimation : base.slideAnimation,
    slideDuration: clampInt(raw.slideDuration, 80, 300, base.slideDuration),
    fadeOnHide: raw.fadeOnHide !== undefined ? !!raw.fadeOnHide : base.fadeOnHide,
    dockEnabled: raw.dockEnabled !== undefined ? !!raw.dockEnabled : base.dockEnabled,
    dockSection: pickEnum(raw.dockSection, DOCK_SECTIONS, base.dockSection),
    dockIconScale: Math.round(clampNumber(raw.dockIconScale, 0.50, 0.82, base.dockIconScale) * 100) / 100,
    dockShowRunning: raw.dockShowRunning !== undefined ? !!raw.dockShowRunning : base.dockShowRunning,
    dockShowAppsButton: raw.dockShowAppsButton !== undefined ? !!raw.dockShowAppsButton : base.dockShowAppsButton,
    standaloneDockVisibility: pickEnum(raw.standaloneDockVisibility, STANDALONE_DOCK_MODES, base.standaloneDockVisibility),
    settingsWidgetSeeded: raw.settingsWidgetSeeded === true
  }
}

function parseJson(text) {
  var source = String(text || "").trim()
  if (!source || source.length > 65536) return defaults()
  try {
    return normalize(JSON.parse(source))
  } catch (e) {
    return defaults()
  }
}

function serialize(cfg) {
  return JSON.stringify(normalize(cfg), null, 2) + "\n"
}

function withPatch(cfg, patch) {
  var merged = normalize(cfg)
  if (patch && typeof patch === "object") {
    for (var key in patch) merged[key] = patch[key]
  }
  return normalize(merged)
}

function resolveRadius(cfg, barThickness, scaledCustomRadius) {
  var maxRadius = Math.max(0, Math.round(barThickness / 2))
  var raw = scaledCustomRadius !== undefined && scaledCustomRadius !== null
    ? Number(scaledCustomRadius)
    : (cfg && cfg.cornerRadius !== undefined ? Number(cfg.cornerRadius) : 28)
  if (!isFinite(raw)) raw = maxRadius
  return Math.max(0, Math.min(maxRadius, Math.round(raw)))
}

function resolvePillLength(cfg, contentExtent, maxPillLength, minThickness) {
  var mode = cfg ? cfg.lengthMode : "auto"
  var content = Math.max(minThickness, Math.ceil(Number(contentExtent) || 0))
  var limit = Math.max(minThickness, Math.floor(Number(maxPillLength) || minThickness))
  if (mode === "full") return limit
  if (mode === "fixed") {
    var pct = clampInt(cfg ? cfg.lengthPercent : 85, 35, 100, 85)
    var target = Math.round(limit * pct / 100)
    return Math.min(limit, Math.max(content, target))
  }
  return Math.min(limit, content)
}

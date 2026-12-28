// Pure configuration schema, validation, and serialization for Nav Bar.
// Stored at ~/.config/omarchy/omarchy-studio/config.json and watched live by
// both Bar.qml and SettingsPanel.qml.

var PLUGIN_ID = "io.github.kevixx.who-let-the-dock-bar"
var STUDIO_DIRNAME = "omarchy-studio"
var CONFIG_FILENAME = "config.json"
var BACKUP_FILENAME = "config.json.bak"
var LEGACY_CONFIG_FILENAME = "who-let-the-dock-bar.json"
var LEGACY_BACKUP_FILENAME = "who-let-the-dock-bar.json.bak"
var STORAGE_MIGRATION_MAX_BYTES = 524288

var STORAGE_MIGRATION_SCRIPT = [
  'dir="$1"',
  'old="$2"',
  'shift 2',
  'mkdir -p -- "$dir" || exit 1',
  '[ -d "$dir" ] || exit 1',
  'max_bytes=' + STORAGE_MIGRATION_MAX_BYTES,
  'read_limit=' + (STORAGE_MIGRATION_MAX_BYTES + 1),
  'publish_temp() {',
  '  tmp="$1"',
  '  dst="$2"',
  '  if ln -P -- "$tmp" "$dst" 2>/dev/null; then',
  '    rm -f -- "$tmp" 2>/dev/null || true',
  '    return 0',
  '  fi',
  '  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then',
  '    if mv -n -- "$tmp" "$dst" 2>/dev/null && [ -e "$dst" ] && [ ! -e "$tmp" ]; then',
  '      return 0',
  '    fi',
  '  fi',
  '  rm -f -- "$tmp" 2>/dev/null || true',
  '  return 1',
  '}',
  'migrate() {',
  '  src="$1"',
  '  dst="$2"',
  '  if [ -e "$dst" ] || [ -L "$dst" ]; then',
  '    return 0',
  '  fi',
  '  if [ -L "$src" ]; then',
  '    [ -f "$src" ] || return 0',
  '    size=$(stat -Lc %s -- "$src" 2>/dev/null) || return 0',
  '    case "$size" in ""|*[!0-9]*) return 0 ;; esac',
  '    [ "$size" -le "$max_bytes" ] || return 0',
  '    tmp=$(mktemp -- "$dir/.migrate.XXXXXX" 2>/dev/null) || return 0',
  '    if head -c "$read_limit" -- "$src" > "$tmp" 2>/dev/null; then',
  '      copied=$(stat -c %s -- "$tmp" 2>/dev/null || printf 999999)',
  '      case "$copied" in ""|*[!0-9]*) copied=999999 ;; esac',
  '      if [ "$copied" -le "$max_bytes" ]; then',
  '        publish_temp "$tmp" "$dst" || true',
  '      else',
  '        rm -f -- "$tmp" 2>/dev/null || true',
  '      fi',
  '    else',
  '      rm -f -- "$tmp" 2>/dev/null || true',
  '    fi',
  '    return 0',
  '  fi',
  '  [ -f "$src" ] || return 0',
  '  if ln -P -- "$src" "$dst" 2>/dev/null; then',
  '    rm -f -- "$src" 2>/dev/null || true',
  '    return 0',
  '  fi',
  '  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then',
  '    tmp=$(mktemp -- "$dir/.migrate.XXXXXX" 2>/dev/null) || return 0',
  '    if cat -- "$src" > "$tmp" 2>/dev/null && publish_temp "$tmp" "$dst"; then',
  '      rm -f -- "$src" 2>/dev/null || true',
  '    else',
  '      rm -f -- "$tmp" 2>/dev/null || true',
  '    fi',
  '  fi',
  '  return 0',
  '}',
  'while [ "$#" -ge 2 ]; do',
  '  migrate "$old/$1" "$dir/$2"',
  '  if [ -L "$dir/$2" ]; then',
  '    if [ ! -e "$dir/$2" ]; then',
  '      printf "broken:%s\\n" "$2"',
  '    else',
  '      printf "symlink:%s\\n" "$2"',
  '    fi',
  '  fi',
  '  shift 2',
  'done',
  'printf "ok\\n"'
].join("\n")

// Atomic, symlink-safe writer reading file content from stdin.
// - mode="reject-symlink" (default for all automatic and normal writes):
//   rejects any live or broken destination symlink (exit code 2) before
//   writing and again before rename(2), leaving both the link and its target
//   untouched.
// - mode="replace-symlink" (only for explicit user-triggered symlink recovery):
//   replaces only the symlink entry itself via `mv -fT` (rename(2)), never
//   following the symlink so the original target file or directory stays intact.
var SAFE_WRITE_SCRIPT = [
  'dst="$1"',
  'mode="$2"',
  'dir=$(dirname -- "$dst")',
  'mkdir -p -- "$dir" || exit 1',
  '[ -d "$dir" ] || exit 1',
  'if [ "$mode" != "replace-symlink" ] && [ -L "$dst" ]; then',
  '  exit 2',
  'fi',
  'if [ -d "$dst" ] && [ ! -L "$dst" ]; then',
  '  exit 3',
  'fi',
  'tmp=$(mktemp -- "$dir/.write.XXXXXX") || exit 1',
  'if ! cat > "$tmp"; then',
  '  rm -f -- "$tmp" 2>/dev/null || true',
  '  exit 1',
  'fi',
  'chmod 600 -- "$tmp" 2>/dev/null || true',
  'if [ "$mode" != "replace-symlink" ] && [ -L "$dst" ]; then',
  '  rm -f -- "$tmp" 2>/dev/null || true',
  '  exit 2',
  'fi',
  'if ! mv -fT -- "$tmp" "$dst" 2>/dev/null; then',
  '  rm -f -- "$tmp" 2>/dev/null || true',
  '  exit 1',
  'fi'
].join("\n")

// Removes ONLY a symlink entry at dst without ever touching a regular file or
// modifying the link target (used when detaching a symlinked .bak without a
// clean in-memory snapshot to materialize).
var SAFE_DETACH_SYMLINK_SCRIPT = [
  'dst="$1"',
  'if [ ! -L "$dst" ]; then',
  '  exit 0',
  'fi',
  'rm -f -- "$dst" || exit 1'
].join("\n")

var LEGACY_CONFIG_KEYS = {
  height: true,
  offset: true,
  offsetTop: true,
  offsetBottom: true,
  offsetLeft: true,
  offsetRight: true,
  cornerRadius: true,
  cornerMode: true,
  unroundedCornerStyle: true,
  sectionGap: true,
  endPadding: true,
  showSettingsButton: true,
  syncStandaloneDock: true
}

var LENGTH_MODES = ["auto", "fixed"]
var BAR_ALIGNMENTS = ["start", "center", "end"]
var CROSS_ALIGNMENTS = ["auto", "start", "center", "end"]
var DOCK_SECTIONS = ["left", "centerBegin", "centerEnd", "right"]
var SEARCH_SECTIONS = ["left", "centerBegin", "centerEnd", "right"]
var DESKTOP_APPS_SCROLL_DIRECTIONS = ["horizontal", "vertical"]
var DESKTOP_APPS_TILE_STYLES = ["clean", "glass", "iconOnly"]
var DESKTOP_APPS_SHORTCUT_MODES = ["toggle", "timed"]
var DESKTOP_APPS_SEARCH_POSITIONS = ["top", "bottom"]
var DESKTOP_APPS_SCROLLBAR_POSITIONS = ["left", "right"]
var DESKTOP_APPS_PAGE_INDICATOR_POSITIONS = ["top", "bottom"]
var MAX_CONFIG_CHARS = 65536
var MAX_DESKTOP_APPS_ORDER = 512
var MAX_DESKTOP_APPS_ORDER_CHARS = 32768
var VISIBILITY_MODES = ["always", "manual", "hover", "timed"]
var ISLAND_VISIBILITY_MODES = ["inherit", "always", "manual", "hover", "timed"]
var IMAGE_FIT_MODES = ["cover", "fitHeight", "fitWidth", "stretch", "repeat", "screen"]
var BAR_POSITIONS = ["top", "bottom", "left", "right"]
var MAX_ISLANDS = 12
var ISLAND_STYLE_KEYS = [
  "autoHideDelay",
  "heightPercent",
  "cornerRadiusPercent",
  "cornerTopLeft",
  "cornerTopRight",
  "cornerBottomLeft",
  "cornerBottomRight",
  "cornerTopLeftRadiusPercent",
  "cornerTopRightRadiusPercent",
  "cornerBottomLeftRadiusPercent",
  "cornerBottomRightRadiusPercent",
  "backgroundColor",
  "backgroundOpacity",
  "iconColor",
  "textWeight",
  "textShadow",
  "backgroundImage",
  "backgroundImageOpacity",
  "backgroundImageFit",
  "borderStyle",
  "borderColor",
  "borderOpacity",
  "borderWidthPercent",
  "sectionGapPercent",
  "endPaddingPercent",
  "reserveSpace",
  "slideAnimation",
  "slideDirection",
  "slideDuration",
  "fadeOnHide",
  "dockIconScale",
  "dockIconGapPercent"
]
var SLIDE_DIRECTIONS = ["auto", "up", "down", "left", "right"]
var STANDALONE_DOCK_MODES = ["always", "first-app", "hidden", "off"]
var CORNER_MODES = ["in", "out", "straight"]
var BORDER_STYLES = ["none", "solid", "dashed", "dotted", "double", "glow"]
var COLOR_PRESETS = [
  "#1E1E2E",
  "#11111B",
  "#0F172A",
  "#27272A",
  "#14261C",
  "#4C1D24",
  "#312E81",
  "#F5EFE6",
  "#F8FAFC"
]
var ACCENT_COLOR_PRESETS = [
  "#FFFFFF",
  "#89B4FA",
  "#94E2D5",
  "#A6E3A1",
  "#F9E2AF",
  "#FAB387",
  "#F38BA8",
  "#CBA6F7",
  "#11111B"
]

var LEGACY_REF_WIDTH = 1920
var LEGACY_REF_HEIGHT = 1080
var PRIMARY_DISPLAY_TOKEN = "@primary"

function defaults() {
  return {
    version: 2,
    visibilityMode: "manual",
    autoHideDelay: 2.0,
    heightPercent: 3.2,
    lengthMode: "auto",
    lengthPercent: 85,
    barAlignment: "center",
    crossAlignment: "auto",
    offsetTopPercent: 0.4,
    offsetRightPercent: 0.2,
    offsetBottomPercent: 0.4,
    offsetLeftPercent: 0.2,
    cornerRadiusPercent: 100,
    cornerTopLeft: "in",
    cornerTopRight: "in",
    cornerBottomLeft: "in",
    cornerBottomRight: "in",
    cornerTopLeftRadiusPercent: 100,
    cornerTopRightRadiusPercent: 100,
    cornerBottomLeftRadiusPercent: 100,
    cornerBottomRightRadiusPercent: 100,
    backgroundColor: "",
    backgroundOpacity: -1,
    iconColor: "",
    textWeight: 600,
    textShadow: 0,
    backgroundImage: "",
    backgroundImageOpacity: 100,
    backgroundImageFit: "cover",
    borderStyle: "none",
    borderColor: "",
    borderOpacity: 100,
    borderWidthPercent: 5.0,
    sectionGapPercent: 30,
    endPaddingPercent: 24,
    reserveSpace: false,
    slideAnimation: true,
    slideDirection: "auto",
    slideDuration: 200,
    fadeOnHide: true,
    dockEnabled: false,
    dockSection: "left",
    dockIconScale: 0.62,
    dockIconGapPercent: 35,
    dockShowRunning: true,
    dockShowAppsButton: true,
    standaloneDockVisibility: "first-app",
    standaloneDockManaged: false,
    settingsWidgetSeeded: false,
    mainName: "Main",
    mainVisibilityOverride: "inherit",
    mainDisplays: [],
    mainStyle: {},
    islands: [],
    dockIslandId: "main",
    searchEnabled: false,
    searchSection: "centerEnd",
    searchIslandId: "main",
    searchFilesEnabled: true,
    searchFilesShowHidden: false,
    desktopAppsEnabled: false,
    desktopAppsShortcutMode: "toggle",
    desktopAppsAutoHideDelay: 5.0,
    desktopAppsSearchEnabled: false,
    desktopAppsSearchPosition: "top",
    desktopAppsSearchFixed: false,
    desktopAppsSearchTopOffsetPercent: 3.5,
    desktopAppsScrollDirection: "horizontal",
    desktopAppsScrollbarPosition: "right",
    desktopAppsPageIndicatorPosition: "bottom",
    desktopAppsTileStyle: "clean",
    desktopAppsColumns: 6,
    desktopAppsRows: 4,
    desktopAppsIconSizePercent: 5.2,
    desktopAppsTilePaddingPercent: 28.0,
    desktopAppsMarginTopPercent: 7.0,
    desktopAppsMarginBottomPercent: 7.0,
    desktopAppsMarginLeftPercent: 6.0,
    desktopAppsMarginRightPercent: 6.0,
    desktopAppsDisplays: [PRIMARY_DISPLAY_TOKEN],
    desktopAppsOrder: []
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

function roundHundredth(value) {
  return Math.round(Number(value) * 100) / 100
}

function roundTenThousandth(value) {
  return Math.round(Number(value) * 10000) / 10000
}

function clampHundredth(value, min, max, fallback) {
  return roundHundredth(clampNumber(value, min, max, fallback))
}

function pickEnum(value, allowed, fallback) {
  var s = String(value || "")
  return allowed.indexOf(s) !== -1 ? s : fallback
}

function normalizeStandaloneDockVisibility(value) {
  return pickEnum(value, STANDALONE_DOCK_MODES, "first-app")
}

// Normalizes a per-corner radius mode ("in" | "out" | "straight"), migrating
// legacy boolean values (true -> "in", false -> "out" if legacy unrounded style
// was "outer", else "straight").
function normalizeCornerMode(value, legacyUnroundedStyle, fallback) {
  var fb = fallback === "out" || fallback === "straight" ? fallback : "in"
  if (value === true) return "in"
  if (value === false) return legacyUnroundedStyle === "outer" ? "out" : "straight"
  var s = String(value || "").toLowerCase()
  if (s === "in" || s === "inner") return "in"
  if (s === "out" || s === "outer") return "out"
  if (s === "straight") return "straight"
  return fb
}

function nextCornerMode(mode) {
  var cur = normalizeCornerMode(mode, "straight", "in")
  var idx = CORNER_MODES.indexOf(cur)
  return CORNER_MODES[(idx + 1) % CORNER_MODES.length]
}

function prevCornerMode(mode) {
  var cur = normalizeCornerMode(mode, "straight", "in")
  var idx = CORNER_MODES.indexOf(cur)
  return CORNER_MODES[(idx + CORNER_MODES.length - 1) % CORNER_MODES.length]
}

// Returns the standalone dock visibility to restore when unmerging or
// switching away from this bar, or "" when the plugin did not hide an active
// standalone dock (preserving a user's explicit "off" setting).
function standaloneDockRestoreTarget(cfg) {
  if (!cfg || cfg.standaloneDockManaged !== true) return ""
  var vis = normalizeStandaloneDockVisibility(cfg.standaloneDockVisibility)
  return vis === "off" ? "" : vis
}

function normalizeOpacity(value) {
  if (value === undefined || value === null || value === "") return -1
  var num = Number(value)
  if (!isFinite(num) || num < 0) return -1
  return clampHundredth(num, 0, 100, -1)
}

function normalizeHexColor(value) {
  if (typeof value !== "string") return ""
  var s = value.trim()
  if (!s) return ""
  if (s.charAt(0) === "#") s = s.slice(1)
  if (/^[0-9a-fA-F]{3}$/.test(s)) {
    return "#" + (s.charAt(0) + s.charAt(0) + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2)).toUpperCase()
  }
  if (/^[0-9a-fA-F]{6}$/.test(s)) {
    return "#" + s.toUpperCase()
  }
  return ""
}

function hexToRgb(hex) {
  var clean = normalizeHexColor(hex)
  if (!clean) return null
  return {
    r: parseInt(clean.slice(1, 3), 16),
    g: parseInt(clean.slice(3, 5), 16),
    b: parseInt(clean.slice(5, 7), 16)
  }
}

function hexToHsv(hex) {
  var rgb = hexToRgb(hex)
  if (!rgb) return { h: 220, s: 0.35, v: 0.25 }
  var r = rgb.r / 255
  var g = rgb.g / 255
  var b = rgb.b / 255
  var max = Math.max(r, g, b)
  var min = Math.min(r, g, b)
  var d = max - min
  var h = 0
  if (d > 0) {
    if (max === r) h = 60 * (((g - b) / d) % 6)
    else if (max === g) h = 60 * ((b - r) / d + 2)
    else h = 60 * ((r - g) / d + 4)
  }
  if (h < 0) h += 360
  var s = max === 0 ? 0 : d / max
  return { h: h, s: s, v: max }
}

function hsvToHex(h, s, v) {
  var hue = isFinite(Number(h)) ? ((Number(h) % 360) + 360) % 360 : 0
  var sat = clampNumber(s, 0, 1, 0)
  var val = clampNumber(v, 0, 1, 0)
  var c = val * sat
  var x = c * (1 - Math.abs((hue / 60) % 2 - 1))
  var m = val - c
  var r = 0, g = 0, b = 0
  if (hue < 60) { r = c; g = x; b = 0 }
  else if (hue < 120) { r = x; g = c; b = 0 }
  else if (hue < 180) { r = 0; g = c; b = x }
  else if (hue < 240) { r = 0; g = x; b = c }
  else if (hue < 300) { r = x; g = 0; b = c }
  else { r = c; g = 0; b = x }
  function toByte(n) {
    var clamped = Math.max(0, Math.min(255, Math.round((n + m) * 255)))
    var hex = clamped.toString(16).toUpperCase()
    return hex.length < 2 ? "0" + hex : hex
  }
  return "#" + toByte(r) + toByte(g) + toByte(b)
}

function rgbRelativeLuminance(r, g, b) {
  function linearize(c) {
    var v = clampNumber(c, 0, 1, 0)
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
  }
  return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
}

function hexRelativeLuminance(hex) {
  var rgb = hexToRgb(hex)
  if (!rgb) return 0
  return rgbRelativeLuminance(rgb.r / 255, rgb.g / 255, rgb.b / 255)
}

function contrastRatio(lumA, lumB) {
  var a = clampNumber(lumA, 0, 1, 0)
  var b = clampNumber(lumB, 0, 1, 0)
  var hi = Math.max(a, b)
  var lo = Math.min(a, b)
  return (hi + 0.05) / (lo + 0.05)
}

function isLightHexColor(hex) {
  return hexRelativeLuminance(hex) > 0.42
}

// Local image path sanitizer: accepts absolute paths (/...) or home-relative
// paths (~/...), strips optional file:// prefix, and rejects remote URLs,
// control characters, parent-directory traversal, and oversized strings.
function normalizeImagePath(value) {
  if (typeof value !== "string") return ""
  var s = value.trim()
  if (!s || s.length > 1024) return ""
  if (/[\x00-\x1f\x7f]/.test(s)) return ""
  if (s.indexOf("file://") === 0) {
    var rest = s.slice(7)
    if (rest.indexOf("localhost/") === 0) rest = rest.slice(9)
    try {
      s = decodeURIComponent(rest)
    } catch (e) {
      return ""
    }
    if (!s || s.length > 1024 || /[\x00-\x1f\x7f]/.test(s)) return ""
  }
  if (s.charAt(0) !== "/" && s.indexOf("~/") !== 0) return ""
  if (/(?:^|\/)\.\.(?:\/|$)/.test(s)) return ""
  return s
}

function resolveImageFilePath(path, homeDir) {
  var clean = normalizeImagePath(path)
  if (!clean) return ""
  if (clean.indexOf("~/") === 0) {
    var home = typeof homeDir === "string" ? homeDir.trim().replace(/\/+$/, "") : ""
    if (!home || home.charAt(0) !== "/") return ""
    return home + clean.slice(1)
  }
  return clean
}

function toFileUrl(resolvedPath) {
  if (typeof resolvedPath !== "string" || resolvedPath.charAt(0) !== "/") return ""
  var parts = resolvedPath.split("/")
  for (var i = 1; i < parts.length; i++) {
    parts[i] = encodeURIComponent(parts[i])
  }
  return "file://" + parts.join("/")
}

function resolvePillBackgroundAlpha(cfg, transparent, glassy, themeAlpha) {
  var bgOpacity = cfg && cfg.backgroundOpacity !== undefined ? Number(cfg.backgroundOpacity) : -1
  if (isFinite(bgOpacity) && bgOpacity >= 0) {
    return Math.max(0, Math.min(1, bgOpacity / 100))
  }
  if (cfg && normalizeHexColor(cfg.backgroundColor)) {
    return 1.0
  }
  var alpha = isFinite(Number(themeAlpha)) ? Math.max(0, Math.min(1, Number(themeAlpha))) : 1.0
  if (transparent) return 0
  if (glassy) return Math.min(alpha, 0.35)
  return alpha
}

function normalizeTextWeight(value, fallback) {
  var fb = fallback !== undefined ? fallback : 600
  var num = Number(value)
  if (!isFinite(num)) return fb
  var clamped = Math.max(100, Math.min(900, Math.round(num)))
  return clamped
}

function textWeightName(weight) {
  var w = normalizeTextWeight(weight, 600)
  if (w < 150) return "thin"
  if (w < 250) return "extraLight"
  if (w < 350) return "light"
  if (w < 450) return "normal"
  if (w < 550) return "medium"
  if (w < 650) return "semiBold"
  if (w < 750) return "bold"
  if (w < 850) return "extraBold"
  return "black"
}

function resolvePillImageOpacity(cfg) {
  if (!cfg || !normalizeImagePath(cfg.backgroundImage)) return 0
  if (cfg.backgroundImageOpacity === undefined || cfg.backgroundImageOpacity === null) return 1.0
  var raw = Number(cfg.backgroundImageOpacity)
  if (!isFinite(raw)) return 1.0
  return Math.max(0, Math.min(1, raw / 100))
}

// Computes exact Image placement inside a clipped (boxWidth x boxHeight) pill
// viewport for all 6 fit modes:
//   - "cover": fill pill cropping excess (PreserveAspectCrop)
//   - "fitHeight": match pill height preserving aspect ratio, centered horizontally
//   - "fitWidth": match pill width preserving aspect ratio, centered vertically
//   - "stretch": fill exact pill width x height
//   - "repeat": tile seamlessly along the pill (scaling oversized images down to bar thickness)
//   - "screen": project image across the full screen (cover) and cut the exact slice at (screenX, screenY)
function resolveBackgroundImageGeometry(params) {
  var p = params || {}
  var mode = pickEnum(p.fitMode, IMAGE_FIT_MODES, "cover")
  var boxW = Math.max(1, Number(p.boxWidth) || 1)
  var boxH = Math.max(1, Number(p.boxHeight) || 1)
  var imgW = Number(p.imageWidth) || 0
  var imgH = Number(p.imageHeight) || 0
  var scrW = Math.max(1, Number(p.screenWidth) || LEGACY_REF_WIDTH)
  var scrH = Math.max(1, Number(p.screenHeight) || LEGACY_REF_HEIGHT)
  var scrX = Number(p.screenX) || 0
  var scrY = Number(p.screenY) || 0

  if (mode === "stretch") {
    return { x: 0, y: 0, width: boxW, height: boxH, scale: 1, fillMode: "stretch" }
  }
  if (mode === "repeat") {
    var tileScale = 1
    if (imgW > 0 && imgH > 0) {
      var fitAxis = boxW >= boxH ? (boxH / imgH) : (boxW / imgW)
      if (fitAxis < 1) tileScale = Math.max(0.05, fitAxis)
    }
    return {
      x: 0,
      y: 0,
      width: Math.ceil(boxW / tileScale),
      height: Math.ceil(boxH / tileScale),
      scale: tileScale,
      fillMode: "tile"
    }
  }
  if (mode === "fitHeight") {
    if (imgW > 0 && imgH > 0) {
      var fhW = Math.max(1, Math.round(imgW * (boxH / imgH)))
      return {
        x: Math.round((boxW - fhW) / 2),
        y: 0,
        width: fhW,
        height: boxH,
        scale: 1,
        fillMode: "stretch"
      }
    }
    return { x: 0, y: 0, width: boxW, height: boxH, scale: 1, fillMode: "preserveAspectFit" }
  }
  if (mode === "fitWidth") {
    if (imgW > 0 && imgH > 0) {
      var fwH = Math.max(1, Math.round(imgH * (boxW / imgW)))
      return {
        x: 0,
        y: Math.round((boxH - fwH) / 2),
        width: boxW,
        height: fwH,
        scale: 1,
        fillMode: "stretch"
      }
    }
    return { x: 0, y: 0, width: boxW, height: boxH, scale: 1, fillMode: "preserveAspectFit" }
  }
  if (mode === "screen") {
    if (imgW > 0 && imgH > 0) {
      var coverScale = Math.max(scrW / imgW, scrH / imgH)
      var fullW = Math.max(1, Math.round(imgW * coverScale))
      var fullH = Math.max(1, Math.round(imgH * coverScale))
      var offX = (scrW - fullW) / 2
      var offY = (scrH - fullH) / 2
      return {
        x: Math.round(offX - scrX),
        y: Math.round(offY - scrY),
        width: fullW,
        height: fullH,
        scale: 1,
        fillMode: "stretch"
      }
    }
    return {
      x: Math.round(-scrX),
      y: Math.round(-scrY),
      width: scrW,
      height: scrH,
      scale: 1,
      fillMode: "preserveAspectCrop"
    }
  }
  return { x: 0, y: 0, width: boxW, height: boxH, scale: 1, fillMode: "preserveAspectCrop" }
}

function resolveBorderOpacity(cfg) {
  if (!cfg || pickEnum(cfg.borderStyle, BORDER_STYLES, "none") === "none") return 0
  if (cfg.borderOpacity === undefined || cfg.borderOpacity === null) return 1.0
  var raw = Number(cfg.borderOpacity)
  if (!isFinite(raw)) return 1.0
  return Math.max(0, Math.min(1, raw / 100))
}

function resolveBorderWidthPx(cfg, barThickness) {
  if (!cfg || pickEnum(cfg.borderStyle, BORDER_STYLES, "none") === "none") return 0
  var thickness = Math.max(12, Math.round(Number(barThickness) || 34))
  var pct = cfg.borderWidthPercent !== undefined ? clampNumber(cfg.borderWidthPercent, 0.0, 100.0, 5.0) : 5.0
  if (pct <= 0) return 0
  var maxWidth = Math.max(1, Math.floor(thickness / 3))
  return Math.max(1, Math.min(maxWidth, Math.round(thickness * pct / 100)))
}

// Builds a closed clockwise SVG stroke path inset by `inset` pixels from the
// pill box, honoring four independent corner radii with zero degenerate edges.
function roundedRectStrokePath(width, height, inset, tl, tr, br, bl) {
  var w = Number(width)
  var h = Number(height)
  var ins = Math.max(0, Number(inset) || 0)
  if (!isFinite(w) || !isFinite(h) || w <= ins * 2 || h <= ins * 2) return ""
  var x0 = ins
  var y0 = ins
  var x1 = w - ins
  var y1 = h - ins
  var iw = x1 - x0
  var ih = y1 - y0
  var maxR = Math.min(iw / 2, ih / 2)
  var rtl = Math.max(0, Math.min((Number(tl) || 0) - ins, maxR))
  var rtr = Math.max(0, Math.min((Number(tr) || 0) - ins, maxR))
  var rbr = Math.max(0, Math.min((Number(br) || 0) - ins, maxR))
  var rbl = Math.max(0, Math.min((Number(bl) || 0) - ins, maxR))
  function f(n) { return String(Math.round(n * 100) / 100) }
  var cmds = ["M " + f(x0 + rtl) + " " + f(y0)]
  if (x1 - rtr > x0 + rtl + 0.01) cmds.push("L " + f(x1 - rtr) + " " + f(y0))
  if (rtr > 0.01) cmds.push("A " + f(rtr) + " " + f(rtr) + " 0 0 1 " + f(x1) + " " + f(y0 + rtr))
  if (y1 - rbr > y0 + rtr + 0.01) cmds.push("L " + f(x1) + " " + f(y1 - rbr))
  if (rbr > 0.01) cmds.push("A " + f(rbr) + " " + f(rbr) + " 0 0 1 " + f(x1 - rbr) + " " + f(y1))
  if (x1 - rbr > x0 + rbl + 0.01) cmds.push("L " + f(x0 + rbl) + " " + f(y1))
  if (rbl > 0.01) cmds.push("A " + f(rbl) + " " + f(rbl) + " 0 0 1 " + f(x0) + " " + f(y1 - rbl))
  if (y1 - rbl > y0 + rtl + 0.01) cmds.push("L " + f(x0) + " " + f(y0 + rtl))
  if (rtl > 0.01) cmds.push("A " + f(rtl) + " " + f(rtl) + " 0 0 1 " + f(x0 + rtl) + " " + f(y0))
  cmds.push("Z")
  return cmds.join(" ")
}

function unpackCornerRadii(radiiOrRadius) {
  if (radiiOrRadius && typeof radiiOrRadius === "object") {
    return {
      topLeft: Math.max(0, Number(radiiOrRadius.topLeft) || 0),
      topRight: Math.max(0, Number(radiiOrRadius.topRight) || 0),
      bottomLeft: Math.max(0, Number(radiiOrRadius.bottomLeft) || 0),
      bottomRight: Math.max(0, Number(radiiOrRadius.bottomRight) || 0)
    }
  }
  var uniform = Math.max(0, Number(radiiOrRadius) || 0)
  return { topLeft: uniform, topRight: uniform, bottomLeft: uniform, bottomRight: uniform }
}

// Computes extra outward flare wing margins for a pill whose corners include
// one or more concave outer curves ("out"), honoring independent per-corner radii.
function resolveOuterFlareMargins(cfg, radiiOrRadius, vertical, bodyWidth, bodyHeight) {
  if (!cfg) {
    return { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  }
  var radii = unpackCornerRadii(radiiOrRadius)
  var bw = Number(bodyWidth)
  var bh = Number(bodyHeight)
  function clampCorner(r) {
    var v = Math.max(0, Number(r) || 0)
    if (isFinite(bw) && bw > 0) v = Math.min(v, bw / 2)
    if (isFinite(bh) && bh > 0) v = Math.min(v, bh / 2)
    return v > 0.01 ? v : 0
  }
  var legacyStyle = cfg.unroundedCornerStyle
  var fTL = normalizeCornerMode(cfg.cornerTopLeft, legacyStyle, "in") === "out" ? clampCorner(radii.topLeft) : 0
  var fTR = normalizeCornerMode(cfg.cornerTopRight, legacyStyle, "in") === "out" ? clampCorner(radii.topRight) : 0
  var fBL = normalizeCornerMode(cfg.cornerBottomLeft, legacyStyle, "in") === "out" ? clampCorner(radii.bottomLeft) : 0
  var fBR = normalizeCornerMode(cfg.cornerBottomRight, legacyStyle, "in") === "out" ? clampCorner(radii.bottomRight) : 0
  var maxFlare = Math.max(fTL, fTR, fBL, fBR)
  if (maxFlare <= 0.01) {
    return { active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 }
  }
  if (vertical) {
    return {
      active: true,
      left: 0,
      right: 0,
      top: Math.max(fTL, fTR),
      bottom: Math.max(fBL, fBR),
      radius: maxFlare
    }
  }
  return {
    active: true,
    left: Math.max(fTL, fBL),
    right: Math.max(fTR, fBR),
    top: 0,
    bottom: 0,
    radius: maxFlare
  }
}

// Builds a closed clockwise SVG path for a pill silhouette (or inset border
// stroke) in coordinates of the expanded flare box:
//   totalWidth  = bodyWidth  + leftFlare + rightFlare
//   totalHeight = bodyHeight + topFlare  + bottomFlare
// Each of the four corners independently accepts "in" (inner convex radius),
// "out" (concave outward flare), or "straight" (sharp 90-degree corner), and
// `radiiOrRadius` may be a single uniform radius or { topLeft, topRight,
// bottomLeft, bottomRight } for independent per-corner curve sizes.
function pillSilhouettePath(bodyWidth, bodyHeight, radiiOrRadius, vertical, tl, tr, br, bl, inset) {
  var bw = Number(bodyWidth)
  var bh = Number(bodyHeight)
  var ins = Math.max(0, Number(inset) || 0)
  if (!isFinite(bw) || !isFinite(bh) || bw <= ins * 2 || bh <= ins * 2) return ""
  var radii = unpackCornerRadii(radiiOrRadius)
  var maxOuter = Math.min(bw / 2, bh / 2)

  function resolveCornerMode(mode, rawR) {
    var m = normalizeCornerMode(mode, "straight", "straight")
    return rawR > 0.01 ? m : "straight"
  }
  var tlMode = resolveCornerMode(tl, radii.topLeft)
  var trMode = resolveCornerMode(tr, radii.topRight)
  var brMode = resolveCornerMode(br, radii.bottomRight)
  var blMode = resolveCornerMode(bl, radii.bottomLeft)

  var fTL = tlMode === "out" ? Math.min(radii.topLeft, maxOuter) : 0
  var fTR = trMode === "out" ? Math.min(radii.topRight, maxOuter) : 0
  var fBR = brMode === "out" ? Math.min(radii.bottomRight, maxOuter) : 0
  var fBL = blMode === "out" ? Math.min(radii.bottomLeft, maxOuter) : 0

  var leftFlare = !vertical ? Math.max(fTL, fBL) : 0
  var rightFlare = !vertical ? Math.max(fTR, fBR) : 0
  var topFlare = vertical ? Math.max(fTL, fTR) : 0
  var bottomFlare = vertical ? Math.max(fBL, fBR) : 0

  var bx0 = leftFlare
  var bx1 = leftFlare + bw
  var by0 = topFlare
  var by1 = topFlare + bh
  var x0 = bx0 + ins
  var x1 = bx1 - ins
  var y0 = by0 + ins
  var y1 = by1 - ins
  var iw = x1 - x0
  var ih = y1 - y0
  if (iw <= 0 || ih <= 0) return ""
  var maxR = Math.min(iw / 2, ih / 2)

  // Per-corner inner radius and exact parallel inward offset for concave arcs:
  // each outer corner's concentric arc stays centered at its exterior point
  // with radius `f + ins`, meeting the inset edge at `2 * sqrt(f * ins)` from
  // the cusp tip. When `ins >= f`, that corner cleanly degrades to straight.
  function cornerGeom(mode, rawR, fVal) {
    if (mode === "in") {
      var ri = Math.max(0, Math.min(rawR - ins, maxR))
      return { eff: ri > 0.01 ? "in" : "straight", rIn: ri, f: 0, rOut: 0, tip: 0 }
    }
    if (mode === "out" && fVal > 0.01 && ins < fVal) {
      return { eff: "out", rIn: 0, f: fVal, rOut: fVal + ins, tip: 2 * Math.sqrt(fVal * ins) }
    }
    return { eff: "straight", rIn: 0, f: 0, rOut: 0, tip: 0 }
  }

  var gTL = cornerGeom(tlMode, radii.topLeft, fTL)
  var gTR = cornerGeom(trMode, radii.topRight, fTR)
  var gBR = cornerGeom(brMode, radii.bottomRight, fBR)
  var gBL = cornerGeom(blMode, radii.bottomLeft, fBL)

  function f(n) { return String(Math.round(n * 100) / 100) }
  var cmds = []
  function moveTo(x, y) { cmds.push("M " + f(x) + " " + f(y)) }
  function lineTo(x, y, px, py) {
    if (Math.abs(x - px) > 0.01 || Math.abs(y - py) > 0.01) cmds.push("L " + f(x) + " " + f(y))
  }

  if (!vertical) {
    var sx = gTL.eff === "out" ? (bx0 - gTL.f + gTL.tip) : (gTL.eff === "in" ? (x0 + gTL.rIn) : x0)
    var sy = y0
    moveTo(sx, sy)
    var cx = sx, cy = sy

    // Top edge -> Top-Right corner
    var trStartX = gTR.eff === "out" ? (bx1 + gTR.f - gTR.tip) : (gTR.eff === "in" ? (x1 - gTR.rIn) : x1)
    lineTo(trStartX, y0, cx, cy); cx = trStartX; cy = y0
    if (gTR.eff === "out") {
      cmds.push("A " + f(gTR.rOut) + " " + f(gTR.rOut) + " 0 0 0 " + f(x1) + " " + f(by0 + gTR.f))
      cx = x1; cy = by0 + gTR.f
    } else if (gTR.eff === "in") {
      cmds.push("A " + f(gTR.rIn) + " " + f(gTR.rIn) + " 0 0 1 " + f(x1) + " " + f(y0 + gTR.rIn))
      cx = x1; cy = y0 + gTR.rIn
    }

    // Right edge -> Bottom-Right corner
    var brStartY = gBR.eff === "out" ? (by1 - gBR.f) : (gBR.eff === "in" ? (y1 - gBR.rIn) : y1)
    lineTo(x1, brStartY, cx, cy); cx = x1; cy = brStartY
    if (gBR.eff === "out") {
      var brEndX = bx1 + gBR.f - gBR.tip
      cmds.push("A " + f(gBR.rOut) + " " + f(gBR.rOut) + " 0 0 0 " + f(brEndX) + " " + f(y1))
      cx = brEndX; cy = y1
    } else if (gBR.eff === "in") {
      cmds.push("A " + f(gBR.rIn) + " " + f(gBR.rIn) + " 0 0 1 " + f(x1 - gBR.rIn) + " " + f(y1))
      cx = x1 - gBR.rIn; cy = y1
    }

    // Bottom edge -> Bottom-Left corner
    var blStartX = gBL.eff === "out" ? (bx0 - gBL.f + gBL.tip) : (gBL.eff === "in" ? (x0 + gBL.rIn) : x0)
    lineTo(blStartX, y1, cx, cy); cx = blStartX; cy = y1
    if (gBL.eff === "out") {
      cmds.push("A " + f(gBL.rOut) + " " + f(gBL.rOut) + " 0 0 0 " + f(x0) + " " + f(by1 - gBL.f))
      cx = x0; cy = by1 - gBL.f
    } else if (gBL.eff === "in") {
      cmds.push("A " + f(gBL.rIn) + " " + f(gBL.rIn) + " 0 0 1 " + f(x0) + " " + f(y1 - gBL.rIn))
      cx = x0; cy = y1 - gBL.rIn
    }

    // Left edge -> Top-Left corner
    var tlStartY = gTL.eff === "out" ? (by0 + gTL.f) : (gTL.eff === "in" ? (y0 + gTL.rIn) : y0)
    lineTo(x0, tlStartY, cx, cy); cx = x0; cy = tlStartY
    if (gTL.eff === "out") {
      cmds.push("A " + f(gTL.rOut) + " " + f(gTL.rOut) + " 0 0 0 " + f(sx) + " " + f(sy))
    } else if (gTL.eff === "in") {
      cmds.push("A " + f(gTL.rIn) + " " + f(gTL.rIn) + " 0 0 1 " + f(sx) + " " + f(sy))
    }
    cmds.push("Z")
    return cmds.join(" ")
  }

  // Vertical orientation: outer curves flare vertically upward (TL/TR) or downward (BL/BR).
  var vsx = gTL.eff === "out" ? x0 : (gTL.eff === "in" ? (x0 + gTL.rIn) : x0)
  var vsy = gTL.eff === "out" ? (by0 - gTL.f + gTL.tip) : y0
  moveTo(vsx, vsy)
  var vcx = vsx, vcy = vsy

  // Top-Left vertical outer arc -> Top edge
  if (gTL.eff === "out") {
    cmds.push("A " + f(gTL.rOut) + " " + f(gTL.rOut) + " 0 0 0 " + f(bx0 + gTL.f) + " " + f(y0))
    vcx = bx0 + gTL.f; vcy = y0
  }

  // Top edge -> Top-Right corner
  var vtrStartX = gTR.eff === "out" ? (bx1 - gTR.f) : (gTR.eff === "in" ? (x1 - gTR.rIn) : x1)
  lineTo(vtrStartX, y0, vcx, vcy); vcx = vtrStartX; vcy = y0
  if (gTR.eff === "out") {
    var vtrEndY = by0 - gTR.f + gTR.tip
    cmds.push("A " + f(gTR.rOut) + " " + f(gTR.rOut) + " 0 0 0 " + f(x1) + " " + f(vtrEndY))
    vcx = x1; vcy = vtrEndY
  } else if (gTR.eff === "in") {
    cmds.push("A " + f(gTR.rIn) + " " + f(gTR.rIn) + " 0 0 1 " + f(x1) + " " + f(y0 + gTR.rIn))
    vcx = x1; vcy = y0 + gTR.rIn
  }

  // Right edge -> Bottom-Right corner
  var vbrStartY = gBR.eff === "out" ? (by1 + gBR.f - gBR.tip) : (gBR.eff === "in" ? (y1 - gBR.rIn) : y1)
  lineTo(x1, vbrStartY, vcx, vcy); vcx = x1; vcy = vbrStartY
  if (gBR.eff === "out") {
    cmds.push("A " + f(gBR.rOut) + " " + f(gBR.rOut) + " 0 0 0 " + f(bx1 - gBR.f) + " " + f(y1))
    vcx = bx1 - gBR.f; vcy = y1
  } else if (gBR.eff === "in") {
    cmds.push("A " + f(gBR.rIn) + " " + f(gBR.rIn) + " 0 0 1 " + f(x1 - gBR.rIn) + " " + f(y1))
    vcx = x1 - gBR.rIn; vcy = y1
  }

  // Bottom edge -> Bottom-Left corner
  var vblStartX = gBL.eff === "out" ? (bx0 + gBL.f) : (gBL.eff === "in" ? (x0 + gBL.rIn) : x0)
  lineTo(vblStartX, y1, vcx, vcy); vcx = vblStartX; vcy = y1
  if (gBL.eff === "out") {
    var vblEndY = by1 + gBL.f - gBL.tip
    cmds.push("A " + f(gBL.rOut) + " " + f(gBL.rOut) + " 0 0 0 " + f(x0) + " " + f(vblEndY))
    vcx = x0; vcy = vblEndY
  } else if (gBL.eff === "in") {
    cmds.push("A " + f(gBL.rIn) + " " + f(gBL.rIn) + " 0 0 1 " + f(x0) + " " + f(y1 - gBL.rIn))
    vcx = x0; vcy = y1 - gBL.rIn
  }

  // Left edge -> Top-Left inner arc (or straight/outer close)
  if (gTL.eff === "in") {
    lineTo(x0, y0 + gTL.rIn, vcx, vcy)
    cmds.push("A " + f(gTL.rIn) + " " + f(gTL.rIn) + " 0 0 1 " + f(vsx) + " " + f(vsy))
  } else {
    lineTo(vsx, vsy, vcx, vcy)
  }
  cmds.push("Z")
  return cmds.join(" ")
}

function migrateLegacyPercent(pxValue, axisLength, minPct, maxPct, fallback) {
  var px = Number(pxValue)
  if (!isFinite(px)) return fallback
  return clampHundredth((px / Math.max(1, axisLength)) * 100, minPct, maxPct, fallback)
}

function normalizeDesktopAppsOrder(value) {
  if (!Array.isArray(value)) return []
  var out = []
  var seen = {}
  var approxChars = 2 // "[]"
  for (var i = 0; i < value.length && out.length < MAX_DESKTOP_APPS_ORDER; i++) {
    var s = String(value[i] || "").trim().toLowerCase().replace(/[\x00-\x1f\x7f]/g, "")
    if (!s) continue
    if (s.slice(-8) === ".desktop") s = s.slice(0, -8)
    if (!s || s.length > 160 || seen[s]) continue
    // Account for pretty-printed JSON entry cost (`    "<escaped>",\n`) so
    // desktopAppsOrder never pushes serialized configs past MAX_CONFIG_CHARS.
    var entryCost = JSON.stringify(s).length + 6
    if (approxChars + entryCost > MAX_DESKTOP_APPS_ORDER_CHARS) break
    seen[s] = true
    out.push(s)
    approxChars += entryCost
  }
  return out
}

function normalize(raw) {
  var base = defaults()
  if (!raw || typeof raw !== "object") return base
  var legacyHeightPx = raw.height !== undefined ? clampNumber(raw.height, 12, 320, 34) : 34
  var resolvedHeightPercent = raw.heightPercent !== undefined
    ? clampHundredth(raw.heightPercent, 0.0, 40.0, base.heightPercent)
    : (raw.height !== undefined
      ? migrateLegacyPercent(legacyHeightPx, LEGACY_REF_HEIGHT, 0.0, 40.0, base.heightPercent)
      : base.heightPercent)
  var hasLegacyOffset = raw.offset !== undefined
  var legacyOffsetPx = hasLegacyOffset ? clampNumber(raw.offset, 0, 1080, 4) : 4
  var resolvedOffsetTopPercent = raw.offsetTopPercent !== undefined
    ? clampHundredth(raw.offsetTopPercent, 0.0, 100.0, base.offsetTopPercent)
    : (raw.offsetTop !== undefined || hasLegacyOffset
      ? migrateLegacyPercent(raw.offsetTop !== undefined ? raw.offsetTop : legacyOffsetPx, LEGACY_REF_HEIGHT, 0.0, 100.0, base.offsetTopPercent)
      : base.offsetTopPercent)
  var resolvedOffsetRightPercent = raw.offsetRightPercent !== undefined
    ? clampHundredth(raw.offsetRightPercent, 0.0, 100.0, base.offsetRightPercent)
    : (raw.offsetRight !== undefined || hasLegacyOffset
      ? migrateLegacyPercent(raw.offsetRight !== undefined ? raw.offsetRight : legacyOffsetPx, LEGACY_REF_WIDTH, 0.0, 100.0, base.offsetRightPercent)
      : base.offsetRightPercent)
  var resolvedOffsetBottomPercent = raw.offsetBottomPercent !== undefined
    ? clampHundredth(raw.offsetBottomPercent, 0.0, 100.0, base.offsetBottomPercent)
    : (raw.offsetBottom !== undefined || hasLegacyOffset
      ? migrateLegacyPercent(raw.offsetBottom !== undefined ? raw.offsetBottom : legacyOffsetPx, LEGACY_REF_HEIGHT, 0.0, 100.0, base.offsetBottomPercent)
      : base.offsetBottomPercent)
  var resolvedOffsetLeftPercent = raw.offsetLeftPercent !== undefined
    ? clampHundredth(raw.offsetLeftPercent, 0.0, 100.0, base.offsetLeftPercent)
    : (raw.offsetLeft !== undefined || hasLegacyOffset
      ? migrateLegacyPercent(raw.offsetLeft !== undefined ? raw.offsetLeft : legacyOffsetPx, LEGACY_REF_WIDTH, 0.0, 100.0, base.offsetLeftPercent)
      : base.offsetLeftPercent)
  var isLegacyFull = raw.lengthMode === "full"
  var resolvedLengthMode = isLegacyFull ? "fixed" : pickEnum(raw.lengthMode, LENGTH_MODES, base.lengthMode)
  var resolvedLengthPercent = isLegacyFull ? 100 : clampHundredth(raw.lengthPercent, 0.0, 100.0, base.lengthPercent)
  var resolvedCornerRadiusPercent = base.cornerRadiusPercent
  if (raw.cornerRadiusPercent !== undefined) {
    resolvedCornerRadiusPercent = clampHundredth(raw.cornerRadiusPercent, 0.0, 100.0, base.cornerRadiusPercent)
  } else if (raw.cornerMode === "sharp") {
    resolvedCornerRadiusPercent = 0
  } else if (raw.cornerMode === "pill") {
    resolvedCornerRadiusPercent = 100
  } else if (raw.cornerRadius !== undefined) {
    var legacyRadius = Number(raw.cornerRadius)
    if (isFinite(legacyRadius)) {
      resolvedCornerRadiusPercent = clampHundredth((legacyRadius / Math.max(1, legacyHeightPx / 2)) * 100, 0.0, 100.0, base.cornerRadiusPercent)
    }
  }
  var resolvedSectionGapPercent = raw.sectionGapPercent !== undefined
    ? clampHundredth(raw.sectionGapPercent, 0.0, 500.0, base.sectionGapPercent)
    : (raw.sectionGap !== undefined
      ? clampHundredth((Number(raw.sectionGap) / Math.max(1, legacyHeightPx)) * 100, 0.0, 500.0, base.sectionGapPercent)
      : base.sectionGapPercent)
  var resolvedEndPaddingPercent = raw.endPaddingPercent !== undefined
    ? clampHundredth(raw.endPaddingPercent, 0.0, 400.0, base.endPaddingPercent)
    : (raw.endPadding !== undefined
      ? clampHundredth((Number(raw.endPadding) / Math.max(1, legacyHeightPx)) * 100, 0.0, 400.0, base.endPaddingPercent)
      : base.endPaddingPercent)
  var dockEnabledVal = raw.dockEnabled !== undefined ? !!raw.dockEnabled : base.dockEnabled
  var standaloneVis = pickEnum(raw.standaloneDockVisibility, STANDALONE_DOCK_MODES, base.standaloneDockVisibility)
  var hasExplicitManaged = raw.standaloneDockManaged !== undefined
  // Legacy upgrade: pre-ownership configs hid the standalone dock after saving
  // a non-"off" standaloneDockVisibility (or with legacy syncStandaloneDock)
  // without writing standaloneDockManaged. Preserve that ownership on upgrade
  // so switching away or unmerging still restores the saved standalone mode.
  var legacyManaged = dockEnabledVal && standaloneVis !== "off"
    && (raw.standaloneDockVisibility !== undefined || raw.syncStandaloneDock === true)
  var standaloneManaged = hasExplicitManaged ? (raw.standaloneDockManaged === true) : legacyManaged
  var rawMainStyle = normalizeIslandStyle(raw.mainStyle)
  var rawIslands = normalizeIslands(raw.islands)
  var resolvedDockIslandId = normalizeDockIslandId(raw.dockIslandId, rawIslands)
  var resolvedSearchIslandId = normalizeDockIslandId(raw.searchIslandId, rawIslands)
  return {
    version: 2,
    visibilityMode: pickEnum(raw.visibilityMode, VISIBILITY_MODES, base.visibilityMode),
    autoHideDelay: clampHundredth(raw.autoHideDelay, 0.0, 300.0, base.autoHideDelay),
    heightPercent: resolvedHeightPercent,
    lengthMode: resolvedLengthMode,
    lengthPercent: resolvedLengthPercent,
    barAlignment: pickEnum(raw.barAlignment, BAR_ALIGNMENTS, base.barAlignment),
    crossAlignment: pickEnum(raw.crossAlignment, CROSS_ALIGNMENTS, base.crossAlignment),
    offsetTopPercent: resolvedOffsetTopPercent,
    offsetRightPercent: resolvedOffsetRightPercent,
    offsetBottomPercent: resolvedOffsetBottomPercent,
    offsetLeftPercent: resolvedOffsetLeftPercent,
    cornerRadiusPercent: resolvedCornerRadiusPercent,
    cornerTopLeft: normalizeCornerMode(raw.cornerTopLeft, raw.unroundedCornerStyle, base.cornerTopLeft),
    cornerTopRight: normalizeCornerMode(raw.cornerTopRight, raw.unroundedCornerStyle, base.cornerTopRight),
    cornerBottomLeft: normalizeCornerMode(raw.cornerBottomLeft, raw.unroundedCornerStyle, base.cornerBottomLeft),
    cornerBottomRight: normalizeCornerMode(raw.cornerBottomRight, raw.unroundedCornerStyle, base.cornerBottomRight),
    cornerTopLeftRadiusPercent: raw.cornerTopLeftRadiusPercent !== undefined
      ? clampHundredth(raw.cornerTopLeftRadiusPercent, 0.0, 100.0, resolvedCornerRadiusPercent)
      : resolvedCornerRadiusPercent,
    cornerTopRightRadiusPercent: raw.cornerTopRightRadiusPercent !== undefined
      ? clampHundredth(raw.cornerTopRightRadiusPercent, 0.0, 100.0, resolvedCornerRadiusPercent)
      : resolvedCornerRadiusPercent,
    cornerBottomLeftRadiusPercent: raw.cornerBottomLeftRadiusPercent !== undefined
      ? clampHundredth(raw.cornerBottomLeftRadiusPercent, 0.0, 100.0, resolvedCornerRadiusPercent)
      : resolvedCornerRadiusPercent,
    cornerBottomRightRadiusPercent: raw.cornerBottomRightRadiusPercent !== undefined
      ? clampHundredth(raw.cornerBottomRightRadiusPercent, 0.0, 100.0, resolvedCornerRadiusPercent)
      : resolvedCornerRadiusPercent,
    backgroundColor: normalizeHexColor(raw.backgroundColor),
    backgroundOpacity: normalizeOpacity(raw.backgroundOpacity),
    iconColor: normalizeHexColor(raw.iconColor),
    textWeight: normalizeTextWeight(raw.textWeight, base.textWeight),
    textShadow: raw.textShadow !== undefined
      ? clampHundredth(raw.textShadow, 0.0, 100.0, base.textShadow)
      : base.textShadow,
    backgroundImage: normalizeImagePath(raw.backgroundImage),
    backgroundImageOpacity: raw.backgroundImageOpacity !== undefined
      ? clampHundredth(raw.backgroundImageOpacity, 0.0, 100.0, base.backgroundImageOpacity)
      : base.backgroundImageOpacity,
    backgroundImageFit: pickEnum(raw.backgroundImageFit, IMAGE_FIT_MODES, base.backgroundImageFit),
    borderStyle: pickEnum(raw.borderStyle, BORDER_STYLES, base.borderStyle),
    borderColor: normalizeHexColor(raw.borderColor),
    borderOpacity: raw.borderOpacity !== undefined
      ? clampHundredth(raw.borderOpacity, 0.0, 100.0, base.borderOpacity)
      : base.borderOpacity,
    borderWidthPercent: raw.borderWidthPercent !== undefined
      ? clampHundredth(raw.borderWidthPercent, 0.0, 100.0, base.borderWidthPercent)
      : base.borderWidthPercent,
    sectionGapPercent: resolvedSectionGapPercent,
    endPaddingPercent: resolvedEndPaddingPercent,
    reserveSpace: raw.reserveSpace !== undefined ? !!raw.reserveSpace : base.reserveSpace,
    slideAnimation: raw.slideAnimation !== undefined ? !!raw.slideAnimation : base.slideAnimation,
    slideDirection: pickEnum(raw.slideDirection, SLIDE_DIRECTIONS, base.slideDirection),
    slideDuration: raw.slideDuration !== undefined ? clampHundredth(raw.slideDuration, 0.0, 2000.0, base.slideDuration) : base.slideDuration,
    fadeOnHide: raw.fadeOnHide !== undefined ? !!raw.fadeOnHide : base.fadeOnHide,
    dockEnabled: dockEnabledVal,
    dockSection: pickEnum(raw.dockSection, DOCK_SECTIONS, base.dockSection),
    dockIconScale: roundTenThousandth(clampNumber(raw.dockIconScale, 0.0, 1.0, base.dockIconScale)),
    dockIconGapPercent: raw.dockIconGapPercent !== undefined
      ? clampHundredth(raw.dockIconGapPercent, 0.0, 200.0, base.dockIconGapPercent)
      : base.dockIconGapPercent,
    dockShowRunning: raw.dockShowRunning !== undefined ? !!raw.dockShowRunning : base.dockShowRunning,
    dockShowAppsButton: raw.dockShowAppsButton !== undefined ? !!raw.dockShowAppsButton : base.dockShowAppsButton,
    standaloneDockVisibility: standaloneVis,
    standaloneDockManaged: standaloneManaged,
    settingsWidgetSeeded: raw.settingsWidgetSeeded === true,
    mainName: normalizeIslandName(raw.mainName, base.mainName),
    mainVisibilityOverride: pickEnum(raw.mainVisibilityOverride, ISLAND_VISIBILITY_MODES, base.mainVisibilityOverride),
    mainDisplays: normalizeDisplays(raw.mainDisplays),
    mainStyle: rawMainStyle,
    islands: rawIslands,
    dockIslandId: resolvedDockIslandId,
    searchEnabled: raw.searchEnabled !== undefined ? !!raw.searchEnabled : base.searchEnabled,
    searchSection: pickEnum(raw.searchSection, SEARCH_SECTIONS, base.searchSection),
    searchIslandId: resolvedSearchIslandId,
    searchFilesEnabled: raw.searchFilesEnabled !== undefined ? !!raw.searchFilesEnabled : base.searchFilesEnabled,
    searchFilesShowHidden: raw.searchFilesShowHidden !== undefined ? !!raw.searchFilesShowHidden : base.searchFilesShowHidden,
    desktopAppsEnabled: raw.desktopAppsEnabled !== undefined ? !!raw.desktopAppsEnabled : base.desktopAppsEnabled,
    desktopAppsShortcutMode: pickEnum(raw.desktopAppsShortcutMode, DESKTOP_APPS_SHORTCUT_MODES, base.desktopAppsShortcutMode),
    desktopAppsAutoHideDelay: raw.desktopAppsAutoHideDelay !== undefined
      ? clampHundredth(raw.desktopAppsAutoHideDelay, 0.0, 300.0, base.desktopAppsAutoHideDelay)
      : base.desktopAppsAutoHideDelay,
    desktopAppsSearchEnabled: raw.desktopAppsSearchEnabled !== undefined ? !!raw.desktopAppsSearchEnabled : base.desktopAppsSearchEnabled,
    desktopAppsSearchPosition: pickEnum(raw.desktopAppsSearchPosition, DESKTOP_APPS_SEARCH_POSITIONS, base.desktopAppsSearchPosition),
    desktopAppsSearchFixed: raw.desktopAppsSearchFixed !== undefined ? !!raw.desktopAppsSearchFixed : base.desktopAppsSearchFixed,
    desktopAppsSearchTopOffsetPercent: raw.desktopAppsSearchTopOffsetPercent !== undefined
      ? clampHundredth(raw.desktopAppsSearchTopOffsetPercent, 0.0, 40.0, base.desktopAppsSearchTopOffsetPercent)
      : base.desktopAppsSearchTopOffsetPercent,
    desktopAppsScrollDirection: pickEnum(raw.desktopAppsScrollDirection, DESKTOP_APPS_SCROLL_DIRECTIONS, base.desktopAppsScrollDirection),
    desktopAppsScrollbarPosition: pickEnum(raw.desktopAppsScrollbarPosition, DESKTOP_APPS_SCROLLBAR_POSITIONS, base.desktopAppsScrollbarPosition),
    desktopAppsPageIndicatorPosition: pickEnum(raw.desktopAppsPageIndicatorPosition, DESKTOP_APPS_PAGE_INDICATOR_POSITIONS, base.desktopAppsPageIndicatorPosition),
    desktopAppsTileStyle: pickEnum(raw.desktopAppsTileStyle, DESKTOP_APPS_TILE_STYLES, base.desktopAppsTileStyle),
    desktopAppsColumns: clampInt(raw.desktopAppsColumns, 2, 16, base.desktopAppsColumns),
    desktopAppsRows: clampInt(raw.desktopAppsRows, 2, 10, base.desktopAppsRows),
    desktopAppsIconSizePercent: raw.desktopAppsIconSizePercent !== undefined
      ? clampHundredth(raw.desktopAppsIconSizePercent, 2.0, 14.0, base.desktopAppsIconSizePercent)
      : base.desktopAppsIconSizePercent,
    desktopAppsTilePaddingPercent: raw.desktopAppsTilePaddingPercent !== undefined
      ? clampHundredth(raw.desktopAppsTilePaddingPercent, 0.0, 300.0, base.desktopAppsTilePaddingPercent)
      : base.desktopAppsTilePaddingPercent,
    desktopAppsMarginTopPercent: raw.desktopAppsMarginTopPercent !== undefined
      ? clampHundredth(raw.desktopAppsMarginTopPercent, 0.0, 40.0, base.desktopAppsMarginTopPercent)
      : base.desktopAppsMarginTopPercent,
    desktopAppsMarginBottomPercent: raw.desktopAppsMarginBottomPercent !== undefined
      ? clampHundredth(raw.desktopAppsMarginBottomPercent, 0.0, 40.0, base.desktopAppsMarginBottomPercent)
      : base.desktopAppsMarginBottomPercent,
    desktopAppsMarginLeftPercent: raw.desktopAppsMarginLeftPercent !== undefined
      ? clampHundredth(raw.desktopAppsMarginLeftPercent, 0.0, 40.0, base.desktopAppsMarginLeftPercent)
      : base.desktopAppsMarginLeftPercent,
    desktopAppsMarginRightPercent: raw.desktopAppsMarginRightPercent !== undefined
      ? clampHundredth(raw.desktopAppsMarginRightPercent, 0.0, 40.0, base.desktopAppsMarginRightPercent)
      : base.desktopAppsMarginRightPercent,
    desktopAppsDisplays: raw.desktopAppsDisplays !== undefined
      ? normalizeDisplays(raw.desktopAppsDisplays)
      : base.desktopAppsDisplays.slice(),
    desktopAppsOrder: normalizeDesktopAppsOrder(raw.desktopAppsOrder)
  }
}

function isHexColorKey(key) {
  return key === "backgroundColor" || key === "iconColor" || key === "borderColor"
}

function scalarChangedOnNormalize(rawVal, normVal, key) {
  if (typeof normVal === "boolean") {
    return typeof rawVal !== "boolean"
  }
  if (typeof normVal === "number") {
    if (key === "backgroundOpacity" && rawVal === null && normVal === -1) return false
    if (typeof rawVal !== "number" || !isFinite(rawVal)) return true
    return Math.abs(rawVal - normVal) > 0.005
  }
  if (typeof normVal === "string") {
    if (typeof rawVal !== "string") return true
    if (isHexColorKey(key)) return rawVal.trim().toLowerCase() !== normVal.toLowerCase()
    return rawVal !== normVal
  }
  return false
}

function stringListChangedOnNormalize(rawVal, normList) {
  if (!Array.isArray(rawVal)) return true
  if (rawVal.length !== normList.length) return true
  for (var i = 0; i < rawVal.length; i++) {
    if (typeof rawVal[i] !== "string" || rawVal[i] !== normList[i]) return true
  }
  return false
}

function countStyleObjectChanges(rawStyle, normStyle) {
  if (rawStyle === undefined) return 0
  if (!rawStyle || typeof rawStyle !== "object" || Array.isArray(rawStyle)) return 1
  var changes = 0
  var keys = Object.keys(rawStyle)
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i]
    if (ISLAND_STYLE_KEYS.indexOf(k) === -1) {
      changes++
      continue
    }
    var rv = rawStyle[k]
    var nv = normStyle ? normStyle[k] : undefined
    if (rv === undefined || rv === null) {
      if (nv !== undefined) changes++
      continue
    }
    if (nv === undefined) {
      changes++
      continue
    }
    if (scalarChangedOnNormalize(rv, nv, k)) changes++
  }
  return changes
}

// Inspect a parsed raw config object against its normalized output to detect
// manual manipulation (out-of-range values, wrong types, invalid paths/colors,
// unknown keys, or dropped island entries) without false-positiving on clean
// configs or legacy v1 migrations.
function inspectSanitization(raw, normalized) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    return { sanitized: false, sanitizedCount: 0, unknownKeys: [] }
  }
  var base = defaults()
  var norm = normalized || normalize(raw)
  var count = 0
  var unknownKeys = []
  var rawKeys = Object.keys(raw)
  var knownIslandFields = {
    id: true,
    name: true,
    position: true,
    lengthMode: true,
    lengthPercent: true,
    barAlignment: true,
    crossAlignment: true,
    offsetTopPercent: true,
    offsetRightPercent: true,
    offsetBottomPercent: true,
    offsetLeftPercent: true,
    visibilityOverride: true,
    widgets: true,
    displays: true,
    style: true
  }

  for (var i = 0; i < rawKeys.length; i++) {
    var key = rawKeys[i]
    var rv = raw[key]
    if (!(key in base)) {
      if (!LEGACY_CONFIG_KEYS[key]) {
        count++
        if (unknownKeys.length < 20) unknownKeys.push(key)
      }
      continue
    }
    if (key === "version") {
      if (rv !== 1 && rv !== 2) count++
      continue
    }
    if (key === "mainStyle") {
      count += countStyleObjectChanges(rv, norm.mainStyle)
      continue
    }
    if (key === "mainDisplays" || key === "desktopAppsDisplays" || key === "desktopAppsOrder") {
      if (stringListChangedOnNormalize(rv, norm[key])) count++
      continue
    }
    if (key === "islands") {
      if (!Array.isArray(rv)) {
        count++
        continue
      }
      if (rv.length !== norm.islands.length) {
        count += Math.abs(rv.length - norm.islands.length)
      }
      var normById = {}
      for (var n = 0; n < norm.islands.length; n++) {
        normById[norm.islands[n].id] = norm.islands[n]
      }
      var seenRawIds = {}
      for (var j = 0; j < rv.length; j++) {
        var rIsl = rv[j]
        if (!rIsl || typeof rIsl !== "object" || Array.isArray(rIsl)) continue
        var rid = normalizeIslandId(rIsl.id)
        if (!rid || seenRawIds[rid] || !normById[rid]) continue
        seenRawIds[rid] = true
        var nIsl = normById[rid]
        var iKeys = Object.keys(rIsl)
        for (var ik = 0; ik < iKeys.length; ik++) {
          var fk = iKeys[ik]
          if (!knownIslandFields[fk]) {
            count++
            continue
          }
          if (fk === "style") {
            count += countStyleObjectChanges(rIsl.style, nIsl.style)
          } else if (fk === "widgets" || fk === "displays") {
            if (stringListChangedOnNormalize(rIsl[fk], nIsl[fk])) count++
          } else if (scalarChangedOnNormalize(rIsl[fk], nIsl[fk], fk)) {
            count++
          }
        }
      }
      continue
    }
    if (scalarChangedOnNormalize(rv, norm[key], key)) {
      count++
    }
  }

  return {
    sanitized: count > 0,
    sanitizedCount: count,
    unknownKeys: unknownKeys
  }
}

// Structured parser so callers can distinguish valid configs from empty,
// malformed, or oversized files and preserve existing files when loading fails.
function parseJsonResult(text) {
  var source = String(text || "").trim()
  if (!source) {
    return { ok: false, error: "empty", config: defaults(), raw: null, sanitized: false, sanitizedCount: 0, unknownKeys: [] }
  }
  if (source.length > MAX_CONFIG_CHARS) {
    return { ok: false, error: "too_large", config: defaults(), raw: null, sanitized: false, sanitizedCount: 0, unknownKeys: [] }
  }
  try {
    var parsed = JSON.parse(source)
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return { ok: false, error: "invalid_root", config: defaults(), raw: null, sanitized: false, sanitizedCount: 0, unknownKeys: [] }
    }
    var normalized = normalize(parsed)
    var diag = inspectSanitization(parsed, normalized)
    return {
      ok: true,
      error: "",
      config: normalized,
      raw: parsed,
      sanitized: diag.sanitized,
      sanitizedCount: diag.sanitizedCount,
      unknownKeys: diag.unknownKeys
    }
  } catch (e) {
    return { ok: false, error: "parse_error", config: defaults(), raw: null, sanitized: false, sanitizedCount: 0, unknownKeys: [] }
  }
}

function parseJson(text) {
  return parseJsonResult(text).config
}

// Strict, lossless serializer enforcing MAX_CONFIG_CHARS without ever dropping
// unrelated user settings (desktopAppsOrder, island widget assignments, or
// islands). Returns `{ ok: true, error: "", text, config }` when the full
// normalized config fits in pretty or compact JSON, or `{ ok: false, error:
// "too_large", text: "", config }` so callers can reject the save and preserve
// the existing configuration intact.
function serializeResult(cfg) {
  var normalized = normalize(cfg)
  var pretty = JSON.stringify(normalized, null, 2) + "\n"
  if (pretty.length <= MAX_CONFIG_CHARS) {
    return { ok: true, error: "", text: pretty, config: normalized }
  }
  var compact = JSON.stringify(normalized) + "\n"
  if (compact.length <= MAX_CONFIG_CHARS) {
    return { ok: true, error: "", text: compact, config: normalized }
  }
  return { ok: false, error: "too_large", text: "", config: normalized }
}

function serialize(cfg) {
  var res = serializeResult(cfg)
  return res.ok ? res.text : ""
}

function withPatch(cfg, patch) {
  var merged = normalize(cfg)
  if (patch && typeof patch === "object") {
    for (var key in patch) merged[key] = patch[key]
  }
  return normalize(merged)
}

function resolveThicknessPx(cfg, screenWidth, screenHeight, minPx) {
  var w = Number(screenWidth) > 0 ? Number(screenWidth) : LEGACY_REF_WIDTH
  var h = Number(screenHeight) > 0 ? Number(screenHeight) : LEGACY_REF_HEIGHT
  var shortSide = Math.max(1, Math.min(w, h))
  var pct = cfg && cfg.heightPercent !== undefined ? clampNumber(cfg.heightPercent, 0.0, 40.0, 3.2) : 3.2
  var floor = Math.max(12, Math.round(Number(minPx) || 18))
  var ceiling = Math.max(floor, Math.round(shortSide * 0.4))
  return Math.max(floor, Math.min(ceiling, Math.round(shortSide * pct / 100)))
}

function resolveOffsetPx(percent, axisLength) {
  var axis = Math.max(0, Number(axisLength) || 0)
  var pct = clampNumber(percent, 0.0, 100.0, 0.0)
  return Math.round(axis * pct / 100)
}

function resolveOffsetsPx(cfg, screenWidth, screenHeight) {
  var w = Number(screenWidth) > 0 ? Number(screenWidth) : LEGACY_REF_WIDTH
  var h = Number(screenHeight) > 0 ? Number(screenHeight) : LEGACY_REF_HEIGHT
  var c = cfg || defaults()
  return {
    top: resolveOffsetPx(c.offsetTopPercent, h),
    right: resolveOffsetPx(c.offsetRightPercent, w),
    bottom: resolveOffsetPx(c.offsetBottomPercent, h),
    left: resolveOffsetPx(c.offsetLeftPercent, w)
  }
}

function oppositePosition(position) {
  if (position === "top") return "bottom"
  if (position === "bottom") return "top"
  if (position === "left") return "right"
  if (position === "right") return "left"
  return "top"
}

function isComplementaryPair(a, b) {
  if (a === undefined || a === null || b === undefined || b === null) return false
  var na = Number(a)
  var nb = Number(b)
  if (!isFinite(na) || !isFinite(nb)) return false
  if (na < 0 || na > 100 || nb < 0 || nb > 100) return false
  return Math.abs((na + nb) - 100.0) <= 0.02
}

// Resolve effective complementary display values (Top + Bottom = 100%,
// Left + Right = 100%) for any bar or island. Existing complementary configs
// pass through directly; legacy non-complementary configs map cleanly to their
// current visual position so sliders reflect where the bar actually sits.
function resolveComplementaryOffsets(cfg, position) {
  var c = cfg || defaults()
  var pos = position === "bottom" || position === "left" || position === "right" ? position : "top"
  var vertical = pos === "left" || pos === "right"
  var align = pickEnum(c.barAlignment, BAR_ALIGNMENTS, "center")
  var rawTop = clampHundredth(c.offsetTopPercent, 0.0, 100.0, 0.0)
  var rawBottom = clampHundredth(c.offsetBottomPercent, 0.0, 100.0, 0.0)
  var rawLeft = clampHundredth(c.offsetLeftPercent, 0.0, 100.0, 0.0)
  var rawRight = clampHundredth(c.offsetRightPercent, 0.0, 100.0, 0.0)

  var top, bottom
  if (isComplementaryPair(c.offsetTopPercent, c.offsetBottomPercent)) {
    top = rawTop
    bottom = clampHundredth(100.0 - top, 0.0, 100.0, 0.0)
  } else if (!vertical) {
    if (pos === "bottom") {
      bottom = rawBottom
      top = clampHundredth(100.0 - bottom, 0.0, 100.0, 100.0)
    } else {
      top = rawTop
      bottom = clampHundredth(100.0 - top, 0.0, 100.0, 100.0)
    }
  } else {
    if (align === "start") {
      top = rawTop
      bottom = clampHundredth(100.0 - top, 0.0, 100.0, 100.0)
    } else if (align === "end") {
      bottom = rawBottom
      top = clampHundredth(100.0 - bottom, 0.0, 100.0, 100.0)
    } else {
      top = clampHundredth(50.0 + (rawTop - rawBottom) / 2.0, 0.0, 100.0, 50.0)
      bottom = clampHundredth(100.0 - top, 0.0, 100.0, 50.0)
    }
  }

  var left, right
  if (isComplementaryPair(c.offsetLeftPercent, c.offsetRightPercent)) {
    left = rawLeft
    right = clampHundredth(100.0 - left, 0.0, 100.0, 0.0)
  } else if (vertical) {
    if (pos === "right") {
      right = rawRight
      left = clampHundredth(100.0 - right, 0.0, 100.0, 100.0)
    } else {
      left = rawLeft
      right = clampHundredth(100.0 - left, 0.0, 100.0, 100.0)
    }
  } else {
    if (align === "start") {
      left = rawLeft
      right = clampHundredth(100.0 - left, 0.0, 100.0, 100.0)
    } else if (align === "end") {
      right = rawRight
      left = clampHundredth(100.0 - right, 0.0, 100.0, 100.0)
    } else {
      left = clampHundredth(50.0 + (rawLeft - rawRight) / 2.0, 0.0, 100.0, 50.0)
      right = clampHundredth(100.0 - left, 0.0, 100.0, 50.0)
    }
  }

  return {
    top: top,
    bottom: bottom,
    left: left,
    right: right
  }
}

// Build a placement patch when editing one edge offset so its opposite edge
// updates interchangeably (e.g., Left = 40% -> Right = 60%, Top = 25% -> Bottom = 75%).
// Preserves `barAlignment` as the anchor reference (Top/Left edge, Center, or
// Bottom/Right edge) so islands of different lengths can align cleanly by their
// top, center, or bottom at any percentage without jumping across 50%.
function buildComplementaryOffsetPatch(edge, rawValue) {
  var val = clampHundredth(rawValue, 0.0, 100.0, 0.0)
  var comp = clampHundredth(100.0 - val, 0.0, 100.0, 0.0)
  if (edge === "top") return { offsetTopPercent: val, offsetBottomPercent: comp }
  if (edge === "bottom") return { offsetBottomPercent: val, offsetTopPercent: comp }
  if (edge === "left") return { offsetLeftPercent: val, offsetRightPercent: comp }
  if (edge === "right") return { offsetRightPercent: val, offsetLeftPercent: comp }
  return {}
}

// Build a placement patch when clicking Left/Center/Right (or Top/Center/Bottom)
// alignment so the complementary along-axis pair snaps to 0/100, 50/50, or 100/0.
function buildAlignmentPatch(alignment, position) {
  var align = pickEnum(alignment, BAR_ALIGNMENTS, "center")
  var vertical = position === "left" || position === "right"
  var startVal = align === "start" ? 0.0 : (align === "end" ? 100.0 : 50.0)
  var endVal = clampHundredth(100.0 - startVal, 0.0, 100.0, 50.0)
  if (vertical) {
    return {
      barAlignment: align,
      offsetTopPercent: startVal,
      offsetBottomPercent: endVal
    }
  }
  return {
    barAlignment: align,
    offsetLeftPercent: startVal,
    offsetRightPercent: endVal
  }
}

// Resolve the effective 2D offset anchor point (`horizontal` and `vertical`,
// each `"start" | "center" | "end"`) that Top/Bottom and Left/Right offsets
// measure from. `"auto"` crossAlignment defaults to the bar's configured edge
// (`"start"` for top/left, `"end"` for bottom/right) for full compatibility.
function resolveAnchorAxes(cfg, position) {
  var c = cfg || defaults()
  var pos = position === "bottom" || position === "left" || position === "right" ? position : "top"
  var vertical = pos === "left" || pos === "right"
  var along = pickEnum(c.barAlignment, BAR_ALIGNMENTS, "center")
  var rawCross = pickEnum(c.crossAlignment, CROSS_ALIGNMENTS, "auto")
  var cross = rawCross === "auto"
    ? ((pos === "bottom" || pos === "right") ? "end" : "start")
    : rawCross
  return {
    horizontal: vertical ? cross : along,
    vertical: vertical ? along : cross
  }
}

// Build a placement patch when changing which point of the bar (`start` =
// top/left edge, `center` = midpoint, `end` = bottom/right edge) offsets are
// calculated from — preserving current complementary offset percentages instead
// of resetting them so islands can be aligned by top, center, bottom, left, or
// right at any percentage.
function buildAnchorPatch(axis, anchorValue, cfg, position) {
  var val = pickEnum(anchorValue, BAR_ALIGNMENTS, "center")
  var pos = position === "bottom" || position === "left" || position === "right" ? position : "top"
  var vertical = pos === "left" || pos === "right"
  var offs = resolveComplementaryOffsets(cfg, pos)
  if (axis === "vertical") {
    var vPatch = {
      offsetTopPercent: offs.top,
      offsetBottomPercent: offs.bottom
    }
    if (vertical) vPatch.barAlignment = val
    else vPatch.crossAlignment = val
    return vPatch
  }
  var hPatch = {
    offsetLeftPercent: offs.left,
    offsetRightPercent: offs.right
  }
  if (!vertical) hPatch.barAlignment = val
  else hPatch.crossAlignment = val
  return hPatch
}

// Build a placement patch when switching Screen Edge (Top/Bottom/Left/Right)
// so the bar moves cleanly to the chosen edge while preserving its edge gap.
function buildEdgeSwitchPatch(cfg, oldPosition, newPosition) {
  var oldPos = oldPosition === "bottom" || oldPosition === "left" || oldPosition === "right" ? oldPosition : "top"
  var newPos = newPosition === "bottom" || newPosition === "left" || newPosition === "right" ? newPosition : "top"
  var offs = resolveComplementaryOffsets(cfg, oldPos)
  var oldVert = oldPos === "left" || oldPos === "right"
  var newVert = newPos === "left" || newPos === "right"
  var align = pickEnum(cfg ? cfg.barAlignment : "center", BAR_ALIGNMENTS, "center")

  var rawGap = oldPos === "top" ? offs.top
    : (oldPos === "bottom" ? offs.bottom
      : (oldPos === "left" ? offs.left : offs.right))
  var edgeGap = rawGap <= 50.0 ? rawGap : clampHundredth(100.0 - rawGap, 0.0, 100.0, 0.0)
  var oppositeGap = clampHundredth(100.0 - edgeGap, 0.0, 100.0, 100.0)

  var patch = { position: newPos, crossAlignment: "auto" }
  if (newPos === "top") {
    patch.offsetTopPercent = edgeGap
    patch.offsetBottomPercent = oppositeGap
  } else if (newPos === "bottom") {
    patch.offsetBottomPercent = edgeGap
    patch.offsetTopPercent = oppositeGap
  } else if (newPos === "left") {
    patch.offsetLeftPercent = edgeGap
    patch.offsetRightPercent = oppositeGap
  } else {
    patch.offsetRightPercent = edgeGap
    patch.offsetLeftPercent = oppositeGap
  }

  if (oldVert !== newVert) {
    var alignStart = align === "start" ? 0.0 : (align === "end" ? 100.0 : 50.0)
    var alignEnd = clampHundredth(100.0 - alignStart, 0.0, 100.0, 50.0)
    if (newVert) {
      patch.offsetTopPercent = alignStart
      patch.offsetBottomPercent = alignEnd
    } else {
      patch.offsetLeftPercent = alignStart
      patch.offsetRightPercent = alignEnd
    }
  }
  return patch
}

// Clamps the cross-axis floating edge margin so 100.00% moves the bar all the
// way to the opposite edge of the screen without overflowing the layer surface.
// For complementary cross-axis pairs, honors the user's chosen cross-axis
// anchor (`start` = top/left edge, `center` = midpoint, `end` = bottom/right
// edge) so bars of different thicknesses align to the exact same pixel line.
function resolveFloatEdgeMarginPx(cfg, position, screenWidth, screenHeight, barThickness) {
  var w = Number(screenWidth) > 0 ? Number(screenWidth) : LEGACY_REF_WIDTH
  var h = Number(screenHeight) > 0 ? Number(screenHeight) : LEGACY_REF_HEIGHT
  var pos = position === "bottom" || position === "left" || position === "right" ? position : "top"
  var vertical = pos === "left" || pos === "right"
  var crossAxis = Math.round(vertical ? w : h)
  var thickness = Math.max(1, Math.round(Number(barThickness) || 34))
  var maxMargin = Math.max(0, crossAxis - thickness)
  var c = cfg || defaults()

  var hasCompCross = vertical
    ? isComplementaryPair(c.offsetLeftPercent, c.offsetRightPercent)
    : isComplementaryPair(c.offsetTopPercent, c.offsetBottomPercent)
  if (hasCompCross) {
    var startPct = vertical
      ? clampNumber(c.offsetLeftPercent, 0.0, 100.0, 0.0)
      : clampNumber(c.offsetTopPercent, 0.0, 100.0, 0.0)
    var anchorPx = (startPct / 100.0) * crossAxis
    var anchors = resolveAnchorAxes(c, pos)
    var crossAnchor = vertical ? anchors.horizontal : anchors.vertical
    var startCoord
    if (crossAnchor === "center") {
      startCoord = anchorPx - thickness / 2.0
    } else if (crossAnchor === "end") {
      startCoord = anchorPx - thickness
    } else {
      startCoord = anchorPx
    }
    startCoord = Math.max(0, Math.min(maxMargin, Math.round(startCoord)))
    return (pos === "bottom" || pos === "right") ? (maxMargin - startCoord) : startCoord
  }

  var offsets = resolveOffsetsPx(c, w, h)
  var raw = pos === "top" ? offsets.top
    : (pos === "bottom" ? offsets.bottom
      : (pos === "left" ? offsets.left : offsets.right))
  return Math.max(0, Math.min(maxMargin, raw))
}

// Maximum length a pill may occupy along its bar axis. Complementary along-axis
// offsets (Left + Right = 100% or Top + Bottom = 100%) position the pill along
// the travel range rather than squeezing its width/height from both sides.
function resolveMaxPillLength(cfg, position, axisLength, outerStart, outerEnd, thickness) {
  var c = cfg || defaults()
  var vertical = position === "left" || position === "right"
  var axis = Math.max(0, Number(axisLength) || 0)
  var oStart = Math.max(0, Number(outerStart) || 0)
  var oEnd = Math.max(0, Number(outerEnd) || 0)
  var minLen = Math.max(1, Number(thickness) || 18)

  var startPct = vertical ? c.offsetTopPercent : c.offsetLeftPercent
  var endPct = vertical ? c.offsetBottomPercent : c.offsetRightPercent
  if (isComplementaryPair(startPct, endPct)) {
    return Math.max(minLen, axis - oStart - oEnd)
  }

  var startPx = resolveOffsetPx(startPct, axis)
  var endPx = resolveOffsetPx(endPct, axis)
  return Math.max(minLen, axis - startPx - endPx - oStart - oEnd)
}

// Compute the resting along-axis coordinate (x for horizontal bars, y for
// vertical bars) inside [minPos, maxPos]. For complementary pairs (Top + Bottom
// = 100% or Left + Right = 100%), places the pill's alignment anchor (`start` =
// top/left edge, `center` = pill midpoint, `end` = bottom/right edge) at the
// exact screen percentage `anchorPx = (startPct / 100) * axis` (= `axis -
// (endPct / 100) * axis`). Because `anchorPx` depends ONLY on screen size and
// not on pill length, islands of completely different lengths align to the exact
// same Y/X coordinate by their top, center, or bottom edge!
function resolveAlongAxisPosition(cfg, position, axisLength, pillLength, outerStart, outerEnd) {
  var c = cfg || defaults()
  var vertical = position === "left" || position === "right"
  var axis = Math.max(0, Number(axisLength) || 0)
  var pill = Math.max(0, Number(pillLength) || 0)
  var oStart = Math.max(0, Number(outerStart) || 0)
  var oEnd = Math.max(0, Number(outerEnd) || 0)
  var fitsFlares = (pill + oStart + oEnd) <= axis
  var minPos = fitsFlares ? oStart : 0
  var maxPos = Math.max(minPos, axis - pill - (fitsFlares ? oEnd : 0))
  var align = pickEnum(c.barAlignment, BAR_ALIGNMENTS, "center")

  var startPct = vertical ? c.offsetTopPercent : c.offsetLeftPercent
  var endPct = vertical ? c.offsetBottomPercent : c.offsetRightPercent
  if (isComplementaryPair(startPct, endPct)) {
    var anchorPx = (clampNumber(startPct, 0.0, 100.0, 50.0) / 100.0) * axis
    var compPos
    if (align === "start") {
      compPos = anchorPx + oStart
    } else if (align === "end") {
      compPos = anchorPx - pill - oEnd
    } else {
      compPos = anchorPx - pill / 2.0
    }
    return Math.max(minPos, Math.min(maxPos, compPos))
  }

  var startPx = resolveOffsetPx(startPct, axis)
  var endPx = resolveOffsetPx(endPct, axis)
  var rawPos
  if (align === "start") {
    rawPos = startPx + oStart
  } else if (align === "end") {
    rawPos = axis - pill - endPx - oEnd
  } else {
    rawPos = startPx + oStart + (axis - startPx - endPx - oStart - oEnd - pill) / 2.0
  }
  return Math.max(minPos, Math.min(maxPos, rawPos))
}

// Resolves the physical screen edge and margin the layer surface should anchor
// to so the pill lands at the exact configured offset while keeping surfaceSpan
// minimal (<= half the screen). When a large offset pushes the pill past screen
// center (e.g. bottom bar with 95% offset floating near top), flipping the
// anchor to the nearer edge lets every popup, menu, and tooltip open cleanly
// into the larger open half of the screen.
function resolveAnchoredEdge(cfg, configuredPosition, screenWidth, screenHeight, barThickness) {
  var pos = configuredPosition === "bottom" || configuredPosition === "left" || configuredPosition === "right"
    ? configuredPosition
    : "top"
  var w = Number(screenWidth) > 0 ? Number(screenWidth) : LEGACY_REF_WIDTH
  var h = Number(screenHeight) > 0 ? Number(screenHeight) : LEGACY_REF_HEIGHT
  var vertical = pos === "left" || pos === "right"
  var crossAxis = Math.round(vertical ? w : h)
  var thickness = Math.max(1, Math.round(Number(barThickness) || 34))
  var maxMargin = Math.max(0, crossAxis - thickness)
  var rawMargin = resolveFloatEdgeMarginPx(cfg, pos, w, h, thickness)
  var oppositeMargin = Math.max(0, maxMargin - rawMargin)
  if (rawMargin > oppositeMargin) {
    return {
      edge: oppositePosition(pos),
      margin: oppositeMargin,
      flipped: true
    }
  }
  return {
    edge: pos,
    margin: rawMargin,
    flipped: false
  }
}

function resolveRadiusForPercent(pct, barThickness) {
  var maxRadius = Math.max(0, Number(barThickness) / 2)
  if (!isFinite(maxRadius) || maxRadius <= 0) return 0
  var clamped = clampNumber(pct, 0.0, 100.0, 100.0)
  return Math.round(maxRadius * clamped / 100)
}

function resolveRadius(cfg, barThickness) {
  var pct = cfg && cfg.cornerRadiusPercent !== undefined ? cfg.cornerRadiusPercent : 100.0
  return resolveRadiusForPercent(pct, barThickness)
}

function resolveCornerRadii(cfg, barThickness) {
  var fallbackPct = cfg && cfg.cornerRadiusPercent !== undefined ? cfg.cornerRadiusPercent : 100.0
  return {
    topLeft: resolveRadiusForPercent(cfg && cfg.cornerTopLeftRadiusPercent !== undefined ? cfg.cornerTopLeftRadiusPercent : fallbackPct, barThickness),
    topRight: resolveRadiusForPercent(cfg && cfg.cornerTopRightRadiusPercent !== undefined ? cfg.cornerTopRightRadiusPercent : fallbackPct, barThickness),
    bottomLeft: resolveRadiusForPercent(cfg && cfg.cornerBottomLeftRadiusPercent !== undefined ? cfg.cornerBottomLeftRadiusPercent : fallbackPct, barThickness),
    bottomRight: resolveRadiusForPercent(cfg && cfg.cornerBottomRightRadiusPercent !== undefined ? cfg.cornerBottomRightRadiusPercent : fallbackPct, barThickness)
  }
}

function resolveSectionGapPx(cfg, barThickness) {
  var thickness = Math.max(1, Number(barThickness) || 34)
  var pct = cfg && cfg.sectionGapPercent !== undefined
    ? clampNumber(cfg.sectionGapPercent, 0.0, 500.0, 30.0)
    : 30.0
  return Math.max(0, Math.round(thickness * pct / 100))
}

function resolveEndPaddingPx(cfg, barThickness) {
  var thickness = Math.max(1, Number(barThickness) || 34)
  var pct = cfg && cfg.endPaddingPercent !== undefined
    ? clampNumber(cfg.endPaddingPercent, 0.0, 400.0, 24.0)
    : 24.0
  return Math.max(0, Math.round(thickness * pct / 100))
}

function resolveDockIconMetrics(cfg, barThickness) {
  var thickness = Math.max(12, Math.round(Number(barThickness) || 34))
  var scale = cfg && cfg.dockIconScale !== undefined ? clampNumber(cfg.dockIconScale, 0.0, 1.0, 0.62) : 0.62
  var gapPct = cfg && cfg.dockIconGapPercent !== undefined ? clampNumber(cfg.dockIconGapPercent, 0.0, 200.0, 35.0) : 35.0
  var iconSize = Math.max(10, Math.min(thickness, Math.round(thickness * scale)))
  var iconGap = Math.max(0, Math.round(iconSize * gapPct / 100))
  var slotAlong = Math.max(iconSize, iconSize + iconGap)
  return {
    iconSize: iconSize,
    iconGap: iconGap,
    slotAlong: slotAlong
  }
}

function resolvePillLength(cfg, contentExtent, maxPillLength, minThickness) {
  var mode = cfg ? cfg.lengthMode : "auto"
  var content = Math.max(minThickness, Math.ceil(Number(contentExtent) || 0))
  var limit = Math.max(minThickness, Math.floor(Number(maxPillLength) || minThickness))
  if (mode === "full") return limit
  if (mode === "fixed") {
    var pct = clampNumber(cfg ? cfg.lengthPercent : 85, 0.0, 100.0, 85.0)
    var target = Math.round(limit * pct / 100)
    return Math.min(limit, Math.max(content, target))
  }
  return Math.min(limit, content)
}

function resolveSlideDirection(cfg, barPosition) {
  var dir = cfg ? String(cfg.slideDirection || "auto") : "auto"
  if (dir === "up" || dir === "down" || dir === "left" || dir === "right") return dir
  if (barPosition === "bottom") return "down"
  if (barPosition === "left") return "left"
  if (barPosition === "right") return "right"
  return "up"
}

function resolveSlideOffset(direction, progress, restX, restY, pillW, pillH, surfaceW, surfaceH, overshoot) {
  var p = Math.max(0, Math.min(1, Number(progress) || 0))
  var extra = Math.max(0, Number(overshoot) || 0)
  if (p <= 0) return { x: 0, y: 0 }
  if (direction === "up") {
    return { x: 0, y: -p * (Math.max(0, Number(restY) || 0) + Math.max(0, Number(pillH) || 0) + extra) }
  }
  if (direction === "down") {
    return { x: 0, y: p * (Math.max(0, (Number(surfaceH) || 0) - (Number(restY) || 0)) + extra) }
  }
  if (direction === "left") {
    return { x: -p * (Math.max(0, Number(restX) || 0) + Math.max(0, Number(pillW) || 0) + extra), y: 0 }
  }
  if (direction === "right") {
    return { x: p * (Math.max(0, (Number(surfaceW) || 0) - (Number(restX) || 0)) + extra), y: 0 }
  }
  return { x: 0, y: 0 }
}

// Computes live free-drag ghost placement, magnetic edge/center snapping,
// perpendicular edge-zone orientation flipping (with hysteresis), and the
// exact barPosition + barAlignment + offset*Percent fields to persist on drop.
function resolveDragPlacement(params) {
  var p = params || {}
  var sw = Math.max(1, Number(p.screenWidth) || LEGACY_REF_WIDTH)
  var sh = Math.max(1, Number(p.screenHeight) || LEGACY_REF_HEIGHT)
  var px = clampNumber(p.pointerX, 0, sw, sw / 2)
  var py = clampNumber(p.pointerY, 0, sh, sh / 2)
  var startVertical = p.startVertical === true
  var curVertical = p.currentVertical !== undefined ? (p.currentVertical === true) : startVertical

  // Perpendicular edge-zone flip with hysteresis and corner exclusion so
  // dragging a horizontal bar to top-left/bottom-right never accidentally
  // flips it vertical (and vice versa for vertical bars).
  var vertical = curVertical
  if (!startVertical) {
    var enterX = Math.max(44, Math.round(sw * 0.055))
    var exitX = Math.round(enterX * 1.45)
    var exclY = Math.max(64, Math.round(sh * 0.12))
    var inSideEnter = (px <= enterX || px >= sw - enterX) && py > exclY && py < sh - exclY
    var inSideStay = (px <= exitX || px >= sw - exitX) && py > Math.round(exclY * 0.65) && py < sh - Math.round(exclY * 0.65)
    vertical = curVertical ? inSideStay : inSideEnter
  } else {
    var enterY = Math.max(44, Math.round(sh * 0.065))
    var exitY = Math.round(enterY * 1.45)
    var exclX = Math.max(64, Math.round(sw * 0.12))
    var inCapEnter = (py <= enterY || py >= sh - enterY) && px > exclX && px < sw - exclX
    var inCapStay = (py <= exitY || py >= sh - exitY) && px > Math.round(exclX * 0.65) && px < sw - Math.round(exclX * 0.65)
    vertical = curVertical ? !inCapEnter : !inCapStay
  }

  var horizW = Math.max(12, Math.min(sw, Number(p.horizWidth) || 400))
  var horizH = Math.max(12, Math.min(sh, Number(p.horizHeight) || 34))
  var vertW = Math.max(12, Math.min(sw, Number(p.vertWidth) || horizH))
  var vertH = Math.max(12, Math.min(sh, Number(p.vertHeight) || Math.min(Math.round(sh * 0.8), horizW)))

  var bw = vertical ? vertW : horizW
  var bh = vertical ? vertH : horizH

  var rawFl = vertical ? p.outerFlaresVert : p.outerFlaresHoriz
  var fl = {
    left: rawFl && Number(rawFl.left) > 0 ? Number(rawFl.left) : 0,
    right: rawFl && Number(rawFl.right) > 0 ? Number(rawFl.right) : 0,
    top: rawFl && Number(rawFl.top) > 0 ? Number(rawFl.top) : 0,
    bottom: rawFl && Number(rawFl.bottom) > 0 ? Number(rawFl.bottom) : 0
  }

  var minX = bw + fl.left + fl.right <= sw ? fl.left : 0
  var maxX = Math.max(minX, sw - bw - (bw + fl.left + fl.right <= sw ? fl.right : 0))
  var minY = bh + fl.top + fl.bottom <= sh ? fl.top : 0
  var maxY = Math.max(minY, sh - bh - (bh + fl.top + fl.bottom <= sh ? fl.bottom : 0))

  var rawX, rawY
  if (vertical === startVertical) {
    var gx = clampNumber(p.grabOffsetX, 0, bw, bw / 2)
    var gy = clampNumber(p.grabOffsetY, 0, bh, bh / 2)
    rawX = px - gx
    rawY = py - gy
  } else if (vertical) {
    rawX = px < sw / 2 ? minX : maxX
    rawY = py - bh / 2
  } else {
    rawX = px - bw / 2
    rawY = py < sh / 2 ? minY : maxY
  }

  var x = clampNumber(rawX, minX, maxX, minX)
  var y = clampNumber(rawY, minY, maxY, minY)

  // Magnetic snapping to screen edges and screen center.
  var snapTol = Math.max(0, Number(p.snapThresholdPx !== undefined ? p.snapThresholdPx : 12))

  var centerX = minX + (maxX - minX) / 2
  var centerY = minY + (maxY - minY) / 2
  var baseX = x
  var baseY = y
  var snapX = ""
  var guideX = -1
  if (snapTol > 0 && maxX - minX >= 1) {
    var candX = [
      { kind: "start", target: minX, guide: 0 },
      { kind: "center", target: centerX, guide: Math.round(sw / 2) },
      { kind: "end", target: maxX, guide: sw - 1 }
    ]
    var bestDistX = snapTol + 1
    for (var ix = 0; ix < candX.length; ix++) {
      var dx = Math.abs(baseX - candX[ix].target)
      if (dx <= snapTol && dx < bestDistX) {
        bestDistX = dx
        x = candX[ix].target
        snapX = candX[ix].kind
        guideX = candX[ix].guide
      }
    }
  }

  var snapY = ""
  var guideY = -1
  if (snapTol > 0 && maxY - minY >= 1) {
    var candY = [
      { kind: "start", target: minY, guide: 0 },
      { kind: "center", target: centerY, guide: Math.round(sh / 2) },
      { kind: "end", target: maxY, guide: sh - 1 }
    ]
    var bestDistY = snapTol + 1
    for (var iy = 0; iy < candY.length; iy++) {
      var dy = Math.abs(baseY - candY[iy].target)
      if (dy <= snapTol && dy < bestDistY) {
        bestDistY = dy
        y = candY[iy].target
        snapY = candY[iy].kind
        guideY = candY[iy].guide
      }
    }
  }

  x = Math.round(x)
  y = Math.round(y)

  // Map dropped pill rect directly to bar.position, barAlignment, and
  // screen-relative complementary offset*Percent pairs (Top + Bottom = 100%,
  // Left + Right = 100%) so dropping on screen and aligning islands of
  // different lengths by exact screen % match pixel-for-pixel.
  var position = "top"
  var barAlignment = "center"
  var offsetTopPercent = 0
  var offsetRightPercent = 100
  var offsetBottomPercent = 100
  var offsetLeftPercent = 0

  if (!vertical) {
    var pillCenterY = y + bh / 2
    position = pillCenterY <= sh / 2 ? "top" : "bottom"
    if (position === "top") {
      offsetTopPercent = clampHundredth((y / sh) * 100, 0.0, 100.0, 0.0)
      offsetBottomPercent = clampHundredth(100 - offsetTopPercent, 0.0, 100.0, 0.0)
    } else {
      offsetBottomPercent = clampHundredth(((sh - (y + bh)) / sh) * 100, 0.0, 100.0, 0.0)
      offsetTopPercent = clampHundredth(100 - offsetBottomPercent, 0.0, 100.0, 0.0)
    }

    if (snapX === "center" || maxX - minX < 1) {
      barAlignment = "center"
      offsetLeftPercent = 50
      offsetRightPercent = 50
    } else if (x - minX <= maxX - x) {
      barAlignment = "start"
      offsetLeftPercent = clampHundredth(((x - minX) / sw) * 100, 0.0, 100.0, 0.0)
      offsetRightPercent = clampHundredth(100 - offsetLeftPercent, 0.0, 100.0, 0.0)
    } else {
      barAlignment = "end"
      offsetRightPercent = clampHundredth(((maxX - x) / sw) * 100, 0.0, 100.0, 0.0)
      offsetLeftPercent = clampHundredth(100 - offsetRightPercent, 0.0, 100.0, 0.0)
    }
  } else {
    var pillCenterX = x + bw / 2
    position = pillCenterX <= sw / 2 ? "left" : "right"
    if (position === "left") {
      offsetLeftPercent = clampHundredth((x / sw) * 100, 0.0, 100.0, 0.0)
      offsetRightPercent = clampHundredth(100 - offsetLeftPercent, 0.0, 100.0, 0.0)
    } else {
      offsetRightPercent = clampHundredth(((sw - (x + bw)) / sw) * 100, 0.0, 100.0, 0.0)
      offsetLeftPercent = clampHundredth(100 - offsetRightPercent, 0.0, 100.0, 0.0)
    }

    if (snapY === "center" || maxY - minY < 1) {
      barAlignment = "center"
      offsetTopPercent = 50
      offsetBottomPercent = 50
    } else if (y - minY <= maxY - y) {
      barAlignment = "start"
      offsetTopPercent = clampHundredth(((y - minY) / sh) * 100, 0.0, 100.0, 0.0)
      offsetBottomPercent = clampHundredth(100 - offsetTopPercent, 0.0, 100.0, 0.0)
    } else {
      barAlignment = "end"
      offsetBottomPercent = clampHundredth(((maxY - y) / sh) * 100, 0.0, 100.0, 0.0)
      offsetTopPercent = clampHundredth(100 - offsetBottomPercent, 0.0, 100.0, 0.0)
    }
  }

  return {
    vertical: vertical,
    flipped: vertical !== startVertical,
    x: x,
    y: y,
    width: Math.round(bw),
    height: Math.round(bh),
    snapX: snapX,
    snapY: snapY,
    guideX: guideX,
    guideY: guideY,
    position: position,
    barAlignment: barAlignment,
    crossAlignment: "auto",
    offsetTopPercent: offsetTopPercent,
    offsetRightPercent: offsetRightPercent,
    offsetBottomPercent: offsetBottomPercent,
    offsetLeftPercent: offsetLeftPercent
  }
}

// Anchors bar tooltips centered on the hovered target along the bar axis while
// aligning the cross-axis to the outer bar pill edge (barStrip), so smaller
// centered items such as System Tray icons (fixed 27px TrayItem) and dock icons
// share the exact same gap from the bar as full-thickness bar widgets.
function resolveTooltipAnchor(params) {
  var p = params || {}
  var pos = String(p.position || "top")
  var cx = Number(p.targetCenterX) || 0
  var cy = Number(p.targetCenterY) || 0
  var sx = Number(p.stripX) || 0
  var sy = Number(p.stripY) || 0
  var sw = Math.max(0, Number(p.stripWidth) || 0)
  var sh = Math.max(0, Number(p.stripHeight) || 0)
  var pw = Math.max(0, Number(p.popupWidth) || 0)
  var ph = Math.max(0, Number(p.popupHeight) || 0)
  var winLeft = Number(p.windowLeft) || 0
  var winTop = Number(p.windowTop) || 0
  var scrW = Math.max(1, Number(p.screenWidth) || LEGACY_REF_WIDTH)
  var scrH = Math.max(1, Number(p.screenHeight) || LEGACY_REF_HEIGHT)
  var gap = p.gap !== undefined ? Number(p.gap) : 6
  var flipMargin = p.flipMargin !== undefined ? Number(p.flipMargin) : 10

  var x = cx - pw / 2
  var y = sy + sh + gap

  if (pos === "bottom") {
    var stripScreenTop = winTop + sy
    y = (stripScreenTop >= ph + flipMargin) ? (sy - ph - gap) : (sy + sh + gap)
  } else if (pos === "top") {
    var stripScreenBottom = winTop + sy + sh
    y = (stripScreenBottom + ph + flipMargin <= scrH) ? (sy + sh + gap) : (sy - ph - gap)
  } else if (pos === "left") {
    var stripScreenRight = winLeft + sx + sw
    x = (stripScreenRight + pw + flipMargin <= scrW) ? (sx + sw + gap) : (sx - pw - gap)
    y = cy - ph / 2
  } else if (pos === "right") {
    var stripScreenLeft = winLeft + sx
    x = (stripScreenLeft >= pw + flipMargin) ? (sx - pw - gap) : (sx + sw + gap)
    y = cy - ph / 2
  }

  return {
    x: Math.round(x),
    y: Math.round(y)
  }
}

// --- Islands / Split Bar helpers (pure JS, backward-compatible with v2) ---

function normalizeIslandId(raw) {
  var s = String(raw || "").trim().toLowerCase().replace(/[^a-z0-9_-]+/g, "-").replace(/^-+|-+$/g, "")
  if (s.length > 32) s = s.slice(0, 32)
  if (!s || s === "main" || s === "all") return ""
  return s
}

function normalizeIslandName(raw, fallback) {
  var s = String(raw || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  if (s.length > 32) s = s.slice(0, 32)
  return s || String(fallback || "Island")
}

// Normalizes per-island display targets:
//   []           -> All connected displays (default)
//   ["@primary"] -> Primary / main display only
//   ["eDP-2", …] -> Specific display output name(s)
function normalizeDisplays(raw) {
  var list = Array.isArray(raw)
    ? raw
    : (typeof raw === "string" && raw.trim().length > 0 ? [raw] : [])
  var out = []
  var seen = {}
  for (var i = 0; i < list.length && out.length < 16; i++) {
    var s = String(list[i] || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
    if (!s || s.length > 64) continue
    if (s.toLowerCase() === "all") return []
    if (s.toLowerCase() === PRIMARY_DISPLAY_TOKEN || s.toLowerCase() === "primary") {
      if (!seen[PRIMARY_DISPLAY_TOKEN]) {
        seen[PRIMARY_DISPLAY_TOKEN] = true
        out.push(PRIMARY_DISPLAY_TOKEN)
      }
      continue
    }
    if (!/^[A-Za-z0-9_.:-]+$/.test(s)) continue
    if (!seen[s]) {
      seen[s] = true
      out.push(s)
    }
  }
  return out
}

// Resolves which connected screen counts as the "Main Display":
//   1. First built-in panel (eDP-*, LVDS-*, DSI-*)
//   2. Else first screen anchored at desktop origin (0, 0)
//   3. Else first screen in the list
function resolvePrimaryScreenName(screens) {
  var list = Array.isArray(screens) ? screens : []
  if (list.length === 0) return ""
  for (var i = 0; i < list.length; i++) {
    var name = list[i] && list[i].name ? String(list[i].name) : ""
    if (name && /^(eDP|LVDS|DSI)-/i.test(name)) return name
  }
  for (var j = 0; j < list.length; j++) {
    var scr = list[j]
    if (!scr || !scr.name) continue
    if (Number(scr.x) === 0 && Number(scr.y) === 0) return String(scr.name)
  }
  for (var k = 0; k < list.length; k++) {
    if (list[k] && list[k].name) return String(list[k].name)
  }
  return ""
}

function islandVisibleOnScreen(displays, screenName, allScreens) {
  var name = String(screenName || "")
  if (!name) return false
  var list = normalizeDisplays(displays)
  if (list.length === 0) return true
  if (list.indexOf(name) !== -1) return true
  if (list.indexOf(PRIMARY_DISPLAY_TOKEN) !== -1) {
    return name === resolvePrimaryScreenName(allScreens)
  }
  return false
}

// Toggles one concrete display output in an island's `displays` list.
// From All Displays ([]) or Main Display (["@primary"]), switches directly to
// only that display; unselecting the last display reverts to All Displays ([]).
function toggleIslandDisplay(currentDisplays, screenName) {
  var name = String(screenName || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  if (!name || name === PRIMARY_DISPLAY_TOKEN || !/^[A-Za-z0-9_.:-]+$/.test(name)) {
    return normalizeDisplays(currentDisplays)
  }
  var cur = normalizeDisplays(currentDisplays)
  if (cur.length === 0 || (cur.length === 1 && cur[0] === PRIMARY_DISPLAY_TOKEN)) {
    return [name]
  }
  var next = []
  var existed = false
  for (var i = 0; i < cur.length; i++) {
    if (cur[i] === PRIMARY_DISPLAY_TOKEN) continue
    if (cur[i] === name) {
      existed = true
    } else {
      next.push(cur[i])
    }
  }
  if (!existed) next.push(name)
  return next
}

function displaysEqual(a, b) {
  var na = normalizeDisplays(a).slice().sort()
  var nb = normalizeDisplays(b).slice().sort()
  if (na.length !== nb.length) return false
  for (var i = 0; i < na.length; i++) {
    if (na[i] !== nb[i]) return false
  }
  return true
}

function normalizeIslandStyleValue(key, value) {
  var base = defaults()
  if (key === "autoHideDelay") return clampHundredth(value, 0.0, 300.0, base.autoHideDelay)
  if (key === "heightPercent") return clampHundredth(value, 0.0, 40.0, base.heightPercent)
  if (key === "cornerRadiusPercent"
    || key === "cornerTopLeftRadiusPercent"
    || key === "cornerTopRightRadiusPercent"
    || key === "cornerBottomLeftRadiusPercent"
    || key === "cornerBottomRightRadiusPercent") {
    return clampHundredth(value, 0.0, 100.0, base.cornerRadiusPercent)
  }
  if (key === "cornerTopLeft" || key === "cornerTopRight"
    || key === "cornerBottomLeft" || key === "cornerBottomRight") {
    return normalizeCornerMode(value, "straight", "in")
  }
  if (key === "backgroundColor" || key === "iconColor" || key === "borderColor") {
    return normalizeHexColor(value)
  }
  if (key === "textWeight") return normalizeTextWeight(value, base.textWeight)
  if (key === "textShadow") return clampHundredth(value, 0.0, 100.0, base.textShadow)
  if (key === "backgroundOpacity") return normalizeOpacity(value)
  if (key === "backgroundImage") return normalizeImagePath(value)
  if (key === "backgroundImageOpacity") return clampHundredth(value, 0.0, 100.0, base.backgroundImageOpacity)
  if (key === "backgroundImageFit") return pickEnum(value, IMAGE_FIT_MODES, base.backgroundImageFit)
  if (key === "borderStyle") return pickEnum(value, BORDER_STYLES, base.borderStyle)
  if (key === "borderOpacity") return clampHundredth(value, 0.0, 100.0, base.borderOpacity)
  if (key === "borderWidthPercent") return clampHundredth(value, 0.0, 100.0, base.borderWidthPercent)
  if (key === "sectionGapPercent") return clampHundredth(value, 0.0, 500.0, base.sectionGapPercent)
  if (key === "endPaddingPercent") return clampHundredth(value, 0.0, 400.0, base.endPaddingPercent)
  if (key === "reserveSpace" || key === "slideAnimation" || key === "fadeOnHide") return !!value
  if (key === "slideDirection") return pickEnum(value, SLIDE_DIRECTIONS, base.slideDirection)
  if (key === "slideDuration") return clampHundredth(value, 0.0, 2000.0, base.slideDuration)
  if (key === "dockIconScale") return roundTenThousandth(clampNumber(value, 0.0, 1.0, base.dockIconScale))
  if (key === "dockIconGapPercent") return clampHundredth(value, 0.0, 200.0, base.dockIconGapPercent)
  return undefined
}

function normalizeIslandStyle(rawStyle) {
  var out = {}
  if (!rawStyle || typeof rawStyle !== "object" || Array.isArray(rawStyle)) return out
  for (var i = 0; i < ISLAND_STYLE_KEYS.length; i++) {
    var key = ISLAND_STYLE_KEYS[i]
    if (rawStyle[key] === undefined || rawStyle[key] === null) continue
    out[key] = normalizeIslandStyleValue(key, rawStyle[key])
  }
  return out
}

function normalizeWidgetKeyList(rawList, claimedSet) {
  var out = []
  if (!Array.isArray(rawList)) return out
  var local = {}
  for (var i = 0; i < rawList.length && out.length < 64; i++) {
    var k = String(rawList[i] || "").trim()
    if (!k || k.length > 128 || /[\x00-\x1f\x7f]/.test(k)) continue
    if (local[k] || (claimedSet && claimedSet[k])) continue
    local[k] = true
    if (claimedSet) claimedSet[k] = true
    out.push(k)
  }
  return out
}

function normalizeIslands(rawIslands) {
  var out = []
  if (!Array.isArray(rawIslands)) return out
  var usedIds = {}
  var claimedWidgets = {}
  for (var i = 0; i < rawIslands.length && out.length < MAX_ISLANDS; i++) {
    var item = rawIslands[i]
    if (!item || typeof item !== "object" || Array.isArray(item)) continue
    var id = normalizeIslandId(item.id)
    if (!id || usedIds[id]) continue
    usedIds[id] = true
    var fallbackName = "Island " + (out.length + 2)
    out.push({
      id: id,
      name: normalizeIslandName(item.name, fallbackName),
      position: pickEnum(item.position, BAR_POSITIONS, "top"),
      barAlignment: pickEnum(item.barAlignment, BAR_ALIGNMENTS, "center"),
      crossAlignment: pickEnum(item.crossAlignment, CROSS_ALIGNMENTS, "auto"),
      offsetTopPercent: clampHundredth(item.offsetTopPercent, 0.0, 100.0, 0.4),
      offsetRightPercent: clampHundredth(item.offsetRightPercent, 0.0, 100.0, 0.2),
      offsetBottomPercent: clampHundredth(item.offsetBottomPercent, 0.0, 100.0, 0.4),
      offsetLeftPercent: clampHundredth(item.offsetLeftPercent, 0.0, 100.0, 0.2),
      lengthMode: pickEnum(item.lengthMode, LENGTH_MODES, "auto"),
      lengthPercent: clampHundredth(item.lengthPercent, 0.0, 100.0, 40),
      visibilityOverride: pickEnum(item.visibilityOverride, ISLAND_VISIBILITY_MODES, "inherit"),
      displays: normalizeDisplays(item.displays),
      widgets: normalizeWidgetKeyList(item.widgets, claimedWidgets),
      style: normalizeIslandStyle(item.style)
    })
  }
  return out
}

function normalizeDockIslandId(raw, islands) {
  var id = normalizeIslandId(raw)
  if (!id || !Array.isArray(islands)) return "main"
  for (var i = 0; i < islands.length; i++) {
    if (islands[i] && islands[i].id === id) return id
  }
  return "main"
}

function findIsland(cfg, islandId) {
  var id = String(islandId || "")
  if (!id || id === "main" || id === "all") return null
  var list = cfg && Array.isArray(cfg.islands) ? cfg.islands : []
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id === id) return list[i]
  }
  return null
}

function allAssignedExtraWidgets(cfg) {
  var map = {}
  var list = cfg && Array.isArray(cfg.islands) ? cfg.islands : []
  for (var i = 0; i < list.length; i++) {
    var island = list[i]
    if (!island || !Array.isArray(island.widgets)) continue
    for (var j = 0; j < island.widgets.length; j++) {
      map[island.widgets[j]] = island.id
    }
  }
  return map
}

function defaultEntryId(entry) {
  if (typeof entry === "string") return entry.trim()
  if (entry && typeof entry === "object") return String(entry.id || entry.type || entry.module || "").trim()
  return ""
}

// Build deterministic stable widget IDs from BarModel.layoutWidgets
// (sections + entries). Unique widget IDs map to their canonical ID (e.g.
// "omarchy.clock"); duplicate occurrences of the same ID get "@2", "@3", ...
// Returns { byKey, byStable, ordered }.
function buildStableWidgetMap(sections, entries, entryIdFn) {
  var outByKey = {}
  var outByStable = {}
  var ordered = []
  var counts = {}
  var sectionNames = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
  var srcSections = sections && typeof sections === "object" ? sections : {}
  var srcEntries = entries && typeof entries === "object" ? entries : {}
  var getId = typeof entryIdFn === "function" ? entryIdFn : defaultEntryId

  for (var s = 0; s < sectionNames.length; s++) {
    var sec = sectionNames[s]
    var list = Array.isArray(srcSections[sec]) ? srcSections[sec] : []
    for (var i = 0; i < list.length; i++) {
      var k = String(list[i] || "")
      if (!k) continue
      var entry = srcEntries[k]
      var rawId = getId(entry) || k.replace(/#\d+$/, "")
      if (!rawId) continue
      var n = (counts[rawId] || 0) + 1
      counts[rawId] = n
      var stableId = n === 1 ? rawId : (rawId + "@" + n)
      outByKey[k] = stableId
      outByStable[stableId] = k
      ordered.push({ key: k, stableId: stableId, id: rawId, region: sec, entry: entry })
    }
  }
  return { byKey: outByKey, byStable: outByStable, ordered: ordered }
}

// Build deterministic stable widget list directly from raw shell.json bar.layout
// ({ left: [...], centerBegin: [...], ... }). Produces identical stableId
// strings to buildStableWidgetMap() so SettingsPanel and Bar always agree.
function listLayoutWidgets(layout, entryIdFn) {
  var ordered = []
  var counts = {}
  var sectionNames = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
  var src = layout && typeof layout === "object" ? layout : {}
  var getId = typeof entryIdFn === "function" ? entryIdFn : defaultEntryId

  for (var s = 0; s < sectionNames.length; s++) {
    var sec = sectionNames[s]
    var list = Array.isArray(src[sec]) ? src[sec] : []
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      var rawId = getId(entry)
      if (!rawId) continue
      var n = (counts[rawId] || 0) + 1
      counts[rawId] = n
      var stableId = n === 1 ? rawId : (rawId + "@" + n)
      ordered.push({ stableId: stableId, id: rawId, region: sec, index: i, entry: entry })
    }
  }
  return ordered
}

function ownerIslandOfWidget(cfg, widgetKey, stableMap) {
  var key = String(widgetKey || "")
  if (!key) return "main"
  var map = allAssignedExtraWidgets(cfg)
  if (map[key]) return map[key]
  if (stableMap && stableMap.byKey && stableMap.byKey[key] && map[stableMap.byKey[key]]) {
    return map[stableMap.byKey[key]]
  }
  return "main"
}

function filterSectionsForMain(sections, cfg, stableMap) {
  var src = sections || {}
  var assigned = allAssignedExtraWidgets(cfg)
  var byKey = stableMap && stableMap.byKey ? stableMap.byKey : null
  var names = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
  var out = {
    left: [],
    centerBegin: [],
    center: [],
    centerEnd: [],
    right: [],
    tray: []
  }
  for (var i = 0; i < names.length; i++) {
    var name = names[i]
    var arr = Array.isArray(src[name]) ? src[name] : []
    var kept = []
    for (var j = 0; j < arr.length; j++) {
      var k = arr[j]
      var stable = byKey ? byKey[k] : ""
      if (!assigned[k] && (!stable || !assigned[stable])) kept.push(k)
    }
    out[name] = kept
  }
  return out
}

function islandWidgetKeys(cfg, islandId, layoutEntries, stableMap) {
  var island = findIsland(cfg, islandId)
  if (!island || !Array.isArray(island.widgets)) return []
  var entries = layoutEntries && typeof layoutEntries === "object" ? layoutEntries : null
  var byStable = stableMap && stableMap.byStable ? stableMap.byStable : null
  var out = []
  var seen = {}
  for (var i = 0; i < island.widgets.length; i++) {
    var stored = island.widgets[i]
    var resolved = ""
    if (byStable && byStable[stored]) {
      resolved = byStable[stored]
    } else if (!entries || entries[stored]) {
      resolved = stored
    }
    if (resolved && !seen[resolved]) {
      seen[resolved] = true
      out.push(resolved)
    }
  }
  return out
}

// Merges global base config + island placement + sparse per-island style
// overrides into a complete config object usable by every ConfigStore resolver.
function resolveIslandConfig(cfg, islandId, mainPosition) {
  var base = normalize(cfg)
  var fallbackPos = pickEnum(mainPosition, BAR_POSITIONS, "top")
  var isMain = !islandId || islandId === "main" || islandId === "all"
  var island = isMain ? null : findIsland(base, islandId)
  if (!isMain && !island) {
    isMain = true
  }

  var resolved = {}
  for (var k in base) {
    if (k === "islands" || k === "mainStyle") continue
    resolved[k] = base[k]
  }

  var overrides = isMain ? (base.mainStyle || {}) : (island.style || {})
  var overriddenKeys = {}
  var overrideCount = 0
  for (var i = 0; i < ISLAND_STYLE_KEYS.length; i++) {
    var sk = ISLAND_STYLE_KEYS[i]
    if (overrides[sk] !== undefined && overrides[sk] !== null) {
      resolved[sk] = overrides[sk]
      overriddenKeys[sk] = true
      overrideCount++
    }
  }

  if (isMain) {
    resolved.islandId = "main"
    resolved.islandName = base.mainName
    resolved.isMain = true
    resolved.position = fallbackPos
    resolved.visibilityOverride = base.mainVisibilityOverride
    resolved.displays = base.mainDisplays.slice()
    resolved.widgets = []
  } else {
    resolved.islandId = island.id
    resolved.islandName = island.name
    resolved.isMain = false
    resolved.position = island.position
    resolved.barAlignment = island.barAlignment
    resolved.crossAlignment = island.crossAlignment
    resolved.offsetTopPercent = island.offsetTopPercent
    resolved.offsetRightPercent = island.offsetRightPercent
    resolved.offsetBottomPercent = island.offsetBottomPercent
    resolved.offsetLeftPercent = island.offsetLeftPercent
    resolved.lengthMode = island.lengthMode
    resolved.lengthPercent = island.lengthPercent
    resolved.visibilityOverride = island.visibilityOverride
    resolved.displays = island.displays.slice()
    resolved.widgets = island.widgets.slice()
  }

  resolved.effectiveVisibilityMode = resolved.visibilityOverride === "inherit"
    ? base.visibilityMode
    : resolved.visibilityOverride
  resolved.overriddenKeys = overriddenKeys
  resolved.overrideCount = overrideCount
  return resolved
}

function createIsland(cfg, mainPosition) {
  var base = normalize(cfg)
  if (base.islands.length >= MAX_ISLANDS) {
    return { cfg: base, island: null }
  }
  var usedIds = {}
  var occupiedSlots = {}
  var mainPos = pickEnum(mainPosition, BAR_POSITIONS, "top")
  occupiedSlots[mainPos + ":" + base.barAlignment] = true
  for (var i = 0; i < base.islands.length; i++) {
    usedIds[base.islands[i].id] = true
    occupiedSlots[base.islands[i].position + ":" + base.islands[i].barAlignment] = true
  }

  var num = base.islands.length + 2
  while (usedIds["island-" + num]) num++
  var newId = "island-" + num
  var newName = "Island " + num

  var oppositeEdge = mainPos === "top" ? "bottom"
    : (mainPos === "bottom" ? "top" : (mainPos === "left" ? "right" : "left"))
  var slotOrder = [
    { position: mainPos, barAlignment: "end" },
    { position: mainPos, barAlignment: "start" },
    { position: oppositeEdge, barAlignment: "center" },
    { position: oppositeEdge, barAlignment: "start" },
    { position: oppositeEdge, barAlignment: "end" },
    { position: "left", barAlignment: "center" },
    { position: "right", barAlignment: "center" },
    { position: mainPos, barAlignment: "center" }
  ]
  var picked = slotOrder[0]
  for (var s = 0; s < slotOrder.length; s++) {
    var slotKey = slotOrder[s].position + ":" + slotOrder[s].barAlignment
    if (!occupiedSlots[slotKey]) {
      picked = slotOrder[s]
      break
    }
  }

  var created = {
    id: newId,
    name: newName,
    position: picked.position,
    barAlignment: picked.barAlignment,
    crossAlignment: "auto",
    offsetTopPercent: base.offsetTopPercent,
    offsetRightPercent: base.offsetRightPercent,
    offsetBottomPercent: base.offsetBottomPercent,
    offsetLeftPercent: base.offsetLeftPercent,
    lengthMode: "auto",
    lengthPercent: 40,
    visibilityOverride: "inherit",
    displays: base.mainDisplays.slice(),
    widgets: [],
    style: {}
  }

  var nextIslands = base.islands.slice()
  nextIslands.push(created)
  var nextCfg = withPatch(base, { islands: nextIslands })
  return { cfg: nextCfg, island: findIsland(nextCfg, newId) }
}

function deleteIsland(cfg, islandId) {
  var base = normalize(cfg)
  var targetId = String(islandId || "")
  if (!targetId || targetId === "main") return base
  var nextIslands = []
  for (var i = 0; i < base.islands.length; i++) {
    if (base.islands[i].id !== targetId) nextIslands.push(base.islands[i])
  }
  return withPatch(base, {
    islands: nextIslands,
    dockIslandId: base.dockIslandId === targetId ? "main" : base.dockIslandId,
    searchIslandId: base.searchIslandId === targetId ? "main" : base.searchIslandId
  })
}

function updateIsland(cfg, islandId, patch) {
  var base = normalize(cfg)
  if (!patch || typeof patch !== "object") return base
  var targetId = String(islandId || "main")
  var placementKeys = ["barAlignment", "crossAlignment", "offsetTopPercent", "offsetRightPercent", "offsetBottomPercent", "offsetLeftPercent", "lengthMode", "lengthPercent"]
  if (targetId === "all") {
    var allTopPatch = {}
    var hasTopChange = false
    for (var api = 0; api < placementKeys.length; api++) {
      var apk = placementKeys[api]
      if (patch[apk] !== undefined) {
        allTopPatch[apk] = patch[apk]
        hasTopChange = true
      }
    }
    var hasVisMode = patch.visibilityMode !== undefined
    if (hasVisMode) {
      allTopPatch.visibilityMode = patch.visibilityMode
      allTopPatch.mainVisibilityOverride = "inherit"
      hasTopChange = true
    }
    var hasDisplays = patch.displays !== undefined
    var normalizedDisplays = hasDisplays ? normalizeDisplays(patch.displays) : null
    if (hasDisplays) {
      allTopPatch.mainDisplays = normalizedDisplays.slice()
      hasTopChange = true
    }
    var hasPos = patch.position !== undefined
    if (!hasTopChange && !hasPos) return base
    var updatedIslands = []
    for (var ai = 0; ai < base.islands.length; ai++) {
      var acur = base.islands[ai]
      var acopy = {}
      for (var ak in acur) acopy[ak] = acur[ak]
      for (var aj = 0; aj < placementKeys.length; aj++) {
        var pkAll = placementKeys[aj]
        if (patch[pkAll] !== undefined) acopy[pkAll] = patch[pkAll]
      }
      if (hasPos) acopy.position = patch.position
      if (hasVisMode) acopy.visibilityOverride = "inherit"
      if (hasDisplays) acopy.displays = normalizedDisplays.slice()
      updatedIslands.push(acopy)
    }
    allTopPatch.islands = updatedIslands
    return withPatch(base, allTopPatch)
  }
  if (targetId === "main") {
    var topPatch = {}
    if (patch.name !== undefined) topPatch.mainName = patch.name
    if (patch.visibilityOverride !== undefined) topPatch.mainVisibilityOverride = patch.visibilityOverride
    if (patch.displays !== undefined) topPatch.mainDisplays = normalizeDisplays(patch.displays)
    for (var pi = 0; pi < placementKeys.length; pi++) {
      var pk = placementKeys[pi]
      if (patch[pk] !== undefined) topPatch[pk] = patch[pk]
    }
    return withPatch(base, topPatch)
  }

  var nextIslands = []
  var changed = false
  for (var i = 0; i < base.islands.length; i++) {
    var cur = base.islands[i]
    if (cur.id !== targetId) {
      nextIslands.push(cur)
      continue
    }
    changed = true
    var copy = {}
    for (var k in cur) copy[k] = cur[k]
    var editable = ["name", "position", "barAlignment", "crossAlignment", "offsetTopPercent", "offsetRightPercent", "offsetBottomPercent", "offsetLeftPercent", "lengthMode", "lengthPercent", "visibilityOverride", "displays", "widgets"]
    for (var j = 0; j < editable.length; j++) {
      var ek = editable[j]
      if (patch[ek] !== undefined) copy[ek] = patch[ek]
    }
    nextIslands.push(copy)
  }
  return changed ? withPatch(base, { islands: nextIslands }) : base
}

// Update the horizontal or vertical offset anchor (`"start" | "center" | "end"`)
// on `"all"`, `"main"`, or one island ID, respecting each island's own
// orientation (horizontal vs vertical) and preserving each island's existing
// complementary offsets without resetting them.
function updateIslandAnchor(cfg, islandId, axis, anchorValue, mainPosition) {
  var base = normalize(cfg)
  var targetId = String(islandId || "main")
  var mainPos = pickEnum(mainPosition, BAR_POSITIONS, "top")
  if (targetId === "all") {
    var mainPatch = buildAnchorPatch(axis, anchorValue, base, mainPos)
    var nextIslands = []
    for (var i = 0; i < base.islands.length; i++) {
      var isl = base.islands[i]
      var copy = {}
      for (var k in isl) copy[k] = isl[k]
      var islPatch = buildAnchorPatch(axis, anchorValue, isl, isl.position)
      for (var pk in islPatch) copy[pk] = islPatch[pk]
      nextIslands.push(copy)
    }
    mainPatch.islands = nextIslands
    return withPatch(base, mainPatch)
  }
  if (targetId === "main") {
    return updateIsland(base, "main", buildAnchorPatch(axis, anchorValue, base, mainPos))
  }
  var target = findIsland(base, targetId)
  if (!target) return base
  return updateIsland(base, targetId, buildAnchorPatch(axis, anchorValue, target, target.position))
}

// Atomically set both horizontal and vertical offset anchors (for the 9-point
// reference matrix) on `"all"`, `"main"`, or one island ID, preserving every
// island's complementary offsets without resetting them.
function updateIslandAnchorPoint(cfg, islandId, horizontalAnchor, verticalAnchor, mainPosition) {
  var step1 = updateIslandAnchor(cfg, islandId, "horizontal", horizontalAnchor, mainPosition)
  return updateIslandAnchor(step1, islandId, "vertical", verticalAnchor, mainPosition)
}

function patchIslandStyle(cfg, islandId, stylePatch) {
  var base = normalize(cfg)
  if (!stylePatch || typeof stylePatch !== "object") return base
  var targetId = String(islandId || "main")
  if (targetId === "all") {
    var touchedKeys = []
    var topStylePatch = {}
    for (var sk in stylePatch) {
      if (ISLAND_STYLE_KEYS.indexOf(sk) === -1) continue
      touchedKeys.push(sk)
      if (stylePatch[sk] !== undefined && stylePatch[sk] !== null) {
        topStylePatch[sk] = stylePatch[sk]
      }
    }
    if (touchedKeys.length === 0) return base

    function stripTouched(existing) {
      var copy = {}
      for (var ek in existing) {
        if (touchedKeys.indexOf(ek) === -1) copy[ek] = existing[ek]
      }
      return normalizeIslandStyle(copy)
    }

    var clearedIslands = []
    for (var ci = 0; ci < base.islands.length; ci++) {
      var ccur = base.islands[ci]
      var ccopy = {}
      for (var ckey in ccur) ccopy[ckey] = ccur[ckey]
      ccopy.style = stripTouched(ccur.style || {})
      clearedIslands.push(ccopy)
    }
    topStylePatch.mainStyle = stripTouched(base.mainStyle || {})
    topStylePatch.islands = clearedIslands
    return withPatch(base, topStylePatch)
  }

  function mergeStyle(existing) {
    var copy = {}
    for (var k in existing) copy[k] = existing[k]
    for (var pk in stylePatch) {
      if (ISLAND_STYLE_KEYS.indexOf(pk) === -1) continue
      if (stylePatch[pk] === undefined || stylePatch[pk] === null) {
        delete copy[pk]
      } else {
        copy[pk] = stylePatch[pk]
      }
    }
    return normalizeIslandStyle(copy)
  }

  if (targetId === "main") {
    return withPatch(base, { mainStyle: mergeStyle(base.mainStyle || {}) })
  }
  var nextIslands = []
  var changed = false
  for (var i = 0; i < base.islands.length; i++) {
    var cur = base.islands[i]
    if (cur.id !== targetId) {
      nextIslands.push(cur)
      continue
    }
    changed = true
    var copy = {}
    for (var ck in cur) copy[ck] = cur[ck]
    copy.style = mergeStyle(cur.style || {})
    nextIslands.push(copy)
  }
  return changed ? withPatch(base, { islands: nextIslands }) : base
}

function resetIslandStyle(cfg, islandId) {
  var base = normalize(cfg)
  var targetId = String(islandId || "main")
  if (targetId === "main") return withPatch(base, { mainStyle: {} })
  var nextIslands = []
  var changed = false
  for (var i = 0; i < base.islands.length; i++) {
    var cur = base.islands[i]
    if (cur.id !== targetId) {
      nextIslands.push(cur)
      continue
    }
    changed = true
    var copy = {}
    for (var ck in cur) copy[ck] = cur[ck]
    copy.style = {}
    nextIslands.push(copy)
  }
  return changed ? withPatch(base, { islands: nextIslands }) : base
}

function copyIslandStyle(cfg, fromIslandId, toIslandId, mainPosition) {
  var base = normalize(cfg)
  var targetId = String(toIslandId || "")
  if (!targetId || targetId === "all" || targetId === fromIslandId) return base
  var source = String(fromIslandId || "all") === "all"
    ? base
    : resolveIslandConfig(base, fromIslandId, mainPosition)
  var nextStyle = {}
  for (var i = 0; i < ISLAND_STYLE_KEYS.length; i++) {
    var key = ISLAND_STYLE_KEYS[i]
    if (source[key] !== base[key]) nextStyle[key] = source[key]
  }
  if (targetId === "main") return withPatch(base, { mainStyle: nextStyle })
  var nextIslands = []
  var changed = false
  for (var j = 0; j < base.islands.length; j++) {
    var cur = base.islands[j]
    if (cur.id !== targetId) {
      nextIslands.push(cur)
      continue
    }
    changed = true
    var copy = {}
    for (var ck in cur) copy[ck] = cur[ck]
    copy.style = nextStyle
    nextIslands.push(copy)
  }
  return changed ? withPatch(base, { islands: nextIslands }) : base
}

function assignWidgetToIsland(cfg, widgetKey, targetIslandId, targetIndex) {
  var base = normalize(cfg)
  var key = String(widgetKey || "").trim()
  if (!key) return base
  var destId = String(targetIslandId || "main")
  var destExists = destId === "main" || !!findIsland(base, destId)
  if (!destExists) destId = "main"

  var nextIslands = []
  for (var i = 0; i < base.islands.length; i++) {
    var cur = base.islands[i]
    var filtered = []
    for (var j = 0; j < cur.widgets.length; j++) {
      if (cur.widgets[j] !== key) filtered.push(cur.widgets[j])
    }
    if (cur.id === destId) {
      var idx = targetIndex !== undefined && targetIndex !== null && Number(targetIndex) >= 0
        ? Math.min(filtered.length, Math.floor(Number(targetIndex)))
        : filtered.length
      filtered.splice(idx, 0, key)
    }
    var copy = {}
    for (var ck in cur) copy[ck] = cur[ck]
    copy.widgets = filtered
    nextIslands.push(copy)
  }
  return withPatch(base, { islands: nextIslands })
}

function assignDockToIsland(cfg, targetIslandId) {
  var base = normalize(cfg)
  var destId = normalizeDockIslandId(targetIslandId, base.islands)
  return withPatch(base, { dockIslandId: destId })
}

function assignSearchToIsland(cfg, targetIslandId) {
  var base = normalize(cfg)
  var destId = normalizeDockIslandId(targetIslandId, base.islands)
  return withPatch(base, { searchIslandId: destId })
}

// --- Multi-island selection & batch mutation helpers ---

function isListLike(val) {
  if (Array.isArray(val)) return true
  if (!val || typeof val !== "object") return false
  var tag = Object.prototype.toString.call(val)
  if (tag !== "[object V4Sequence]" && tag !== "[object QML List]") return false
  return typeof val.length === "number" && val.length >= 0 && isFinite(val.length)
}

function toIdList(raw) {
  if (typeof raw === "string") {
    var s = raw.trim()
    return s ? [s] : []
  }
  if (!isListLike(raw)) return []
  var limit = Math.min(Math.floor(raw.length), MAX_ISLANDS + 16)
  var out = []
  for (var i = 0; i < limit; i++) {
    if (raw[i] !== undefined && raw[i] !== null) {
      var token = String(raw[i]).trim()
      if (token) out.push(token)
    }
  }
  return out
}

function allIslandIds(cfg) {
  var base = normalize(cfg)
  var out = ["main"]
  for (var i = 0; i < base.islands.length; i++) {
    out.push(base.islands[i].id)
  }
  return out
}

function normalizeTargetIds(cfg, targetIds) {
  var base = normalize(cfg)
  var rawList = toIdList(targetIds)
  if (rawList.length === 0) return []
  var wanted = {}
  for (var i = 0; i < rawList.length; i++) {
    var id = rawList[i]
    if (id && id !== "all") wanted[id] = true
  }
  var out = []
  if (wanted["main"]) out.push("main")
  for (var j = 0; j < base.islands.length; j++) {
    var islId = base.islands[j].id
    if (wanted[islId]) out.push(islId)
  }
  return out
}

// State machine for Ctrl+Click / Right-Click multi-island selection.
// Empty array `[]` represents the "All Islands" scope; non-empty array holds
// canonical island IDs (`"main"`, `"island-2"`, ...). Collapses back to `[]`
// when all existing islands are selected (when > 1 island exists) or when the
// last selected island is deselected.
function toggleSelectionTarget(cfg, currentSelectedIds, clickedId) {
  var base = normalize(cfg)
  var id = String(clickedId || "").trim()
  if (!id || id === "all") return []
  var valid = id === "main" || !!findIsland(base, id)
  var cur = normalizeTargetIds(base, currentSelectedIds)
  if (!valid) return cur

  var total = 1 + base.islands.length
  if (cur.length === 0) return [id]

  var exists = cur.indexOf(id) !== -1
  var next = []
  for (var i = 0; i < cur.length; i++) {
    if (cur[i] !== id) next.push(cur[i])
  }
  if (!exists) next.push(id)
  var normalized = normalizeTargetIds(base, next)
  if (normalized.length === 0) return []
  if (total > 1 && normalized.length >= total) return []
  return normalized
}

// Matches a live IPC target spec ("all", "island-2", or "island-2,island-3")
// against an individual panel's islandId.
function matchesIslandTarget(targetSpec, islandId) {
  var spec = String(targetSpec || "").trim()
  var id = String(islandId || "").trim()
  if (!spec || !id) return false
  if (spec === "all") return true
  var parts = spec.split(",")
  for (var i = 0; i < parts.length; i++) {
    var token = parts[i].trim()
    if (token === "all" || token === id) return true
  }
  return false
}

function patchIslandsStyle(cfg, targetIds, stylePatch) {
  var base = normalize(cfg)
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    cur = patchIslandStyle(cur, ids[i], stylePatch)
  }
  return cur
}

function updateIslands(cfg, targetIds, patch) {
  var base = normalize(cfg)
  if (!patch || typeof patch !== "object") return base
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var safePatch = patch
  if (ids.length > 1) {
    safePatch = {}
    for (var k in patch) {
      if (k === "name" || k === "widgets") continue
      safePatch[k] = patch[k]
    }
  }
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    cur = updateIsland(cur, ids[i], safePatch)
  }
  return cur
}

function updateIslandsAnchor(cfg, targetIds, axis, anchorValue, mainPosition) {
  var base = normalize(cfg)
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    cur = updateIslandAnchor(cur, ids[i], axis, anchorValue, mainPosition)
  }
  return cur
}

function updateIslandsAnchorPoint(cfg, targetIds, horizontalAnchor, verticalAnchor, mainPosition) {
  var step1 = updateIslandsAnchor(cfg, targetIds, "horizontal", horizontalAnchor, mainPosition)
  return updateIslandsAnchor(step1, targetIds, "vertical", verticalAnchor, mainPosition)
}

function switchIslandEdge(cfg, islandId, newPosition, mainPosition) {
  var base = normalize(cfg)
  var targetId = String(islandId || "main")
  var mainPos = pickEnum(mainPosition, BAR_POSITIONS, "top")
  var nextPos = pickEnum(newPosition, BAR_POSITIONS, mainPos)
  if (targetId === "all") {
    var mainPatch = buildEdgeSwitchPatch(base, mainPos, nextPos)
    delete mainPatch.position
    var nextIslands = []
    for (var i = 0; i < base.islands.length; i++) {
      var isl = base.islands[i]
      var copy = {}
      for (var k in isl) copy[k] = isl[k]
      var islPatch = buildEdgeSwitchPatch(isl, isl.position, nextPos)
      for (var pk in islPatch) copy[pk] = islPatch[pk]
      nextIslands.push(copy)
    }
    mainPatch.islands = nextIslands
    return withPatch(base, mainPatch)
  }
  if (targetId === "main") {
    return updateIsland(base, "main", buildEdgeSwitchPatch(base, mainPos, nextPos))
  }
  var target = findIsland(base, targetId)
  if (!target) return base
  return updateIsland(base, targetId, buildEdgeSwitchPatch(target, target.position, nextPos))
}

function switchIslandsEdge(cfg, targetIds, newPosition, mainPosition) {
  var base = normalize(cfg)
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    cur = switchIslandEdge(cur, ids[i], newPosition, mainPosition)
  }
  return cur
}

function resetIslandsStyle(cfg, targetIds) {
  var base = normalize(cfg)
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    cur = resetIslandStyle(cur, ids[i])
  }
  return cur
}

function copyStyleToIslands(cfg, fromIslandId, targetIds, mainPosition) {
  var base = normalize(cfg)
  var ids = normalizeTargetIds(base, targetIds)
  if (ids.length === 0) return base
  var fromId = String(fromIslandId || "all")
  var cur = base
  for (var i = 0; i < ids.length; i++) {
    if (ids[i] === fromId) continue
    cur = copyIslandStyle(cur, fromId, ids[i], mainPosition)
  }
  return cur
}

// Builds the POSIX sh argv that ensures studioDir exists, migrates legacy
// files without ever relocating symlinks (plain files move atomically; valid
// regular-file symlinks materialize as standalone plain files while leaving
// the legacy symlink untouched), and reports any dangling destination symlink.
function buildStorageMigrationArgv(studioDir, legacyDir, filePairs) {
  var argv = ["sh", "-c", STORAGE_MIGRATION_SCRIPT, "sh", String(studioDir || ""), String(legacyDir || "")]
  if (!isListLike(filePairs)) return argv
  var pairLimit = Math.min(Math.floor(filePairs.length), 32)
  for (var i = 0; i < pairLimit; i++) {
    var pair = filePairs[i]
    if (!isListLike(pair) || pair.length < 2) continue
    var oldName = String(pair[0] || "").trim()
    var newName = String(pair[1] || "").trim()
    if (!oldName || !newName) continue
    argv.push(oldName)
    argv.push(newName)
  }
  return argv
}

function parseStorageMigrationOutput(text) {
  var symlinks = {}
  var broken = {}
  var lines = String(text || "").split(/\r?\n/)
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (line.indexOf("broken:") === 0) {
      var bName = line.slice(7).trim()
      if (bName) {
        broken[bName] = true
        symlinks[bName] = true
      }
    } else if (line.indexOf("symlink:") === 0) {
      var sName = line.slice(8).trim()
      if (sName) symlinks[sName] = true
    }
  }
  return {
    symlinkFiles: symlinks,
    brokenFiles: broken,
    configSymlink: !!symlinks[CONFIG_FILENAME],
    configBroken: !!broken[CONFIG_FILENAME],
    configBackupSymlink: !!symlinks[BACKUP_FILENAME],
    configBackupBroken: !!broken[BACKUP_FILENAME],
    presetsSymlink: !!symlinks["presets.json"],
    presetsBroken: !!broken["presets.json"],
    presetsBackupSymlink: !!symlinks["presets.json.bak"],
    presetsBackupBroken: !!broken["presets.json.bak"]
  }
}

function buildSafeWriteArgv(targetPath, replaceSymlink) {
  return [
    "sh",
    "-c",
    SAFE_WRITE_SCRIPT,
    "sh",
    String(targetPath || ""),
    replaceSymlink === true ? "replace-symlink" : "reject-symlink"
  ]
}

function buildDetachSymlinkArgv(targetPath) {
  return [
    "sh",
    "-c",
    SAFE_DETACH_SYMLINK_SCRIPT,
    "sh",
    String(targetPath || "")
  ]
}

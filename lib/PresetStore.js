// Pure preset storage, selective capture, and selective apply engine for
// Omarchy Desktop Studio. Zero Qt/QML dependencies; fully unit-testable in Node.js.
// Stored separately at ~/.config/omarchy/omarchy-studio/presets.json so live
// bar configs remain compact and Bar.qml has zero preset parsing overhead.

var PRESETS_FILENAME = "presets.json"
var PRESETS_BACKUP_FILENAME = "presets.json.bak"
var LEGACY_PRESETS_FILENAME = "who-let-the-dock-bar-presets.json"
var LEGACY_PRESETS_BACKUP_FILENAME = "who-let-the-dock-bar-presets.json.bak"
var PRESETS_SCHEMA_VERSION = 1
var MAX_PRESETS = 40
var MAX_PRESETS_SCAN = 256
var MAX_PRESETS_FILE_CHARS = 262144
var MAX_NAME_LENGTH = 60
var MAX_CONVERT_LIST_ITEMS = 512
var MAX_CONVERT_OBJECT_KEYS = 256
var MAX_CONVERT_DEPTH = 12

var CATEGORIES = [
  "barStyling",
  "barPlacement",
  "barBehavior",
  "islandsLayout",
  "dock",
  "search",
  "appGrid"
]

var BAR_CATEGORIES = [
  "barStyling",
  "barPlacement",
  "barBehavior",
  "islandsLayout"
]

var SCOPE_MODES = ["all", "islands"]
var TARGET_MODES = ["original", "all", "island"]

var BAR_STYLING_KEYS = [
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
  "sectionGapPercent",
  "endPaddingPercent",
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
  "borderWidthPercent"
]

var BAR_PLACEMENT_KEYS = [
  "barAlignment",
  "crossAlignment",
  "lengthMode",
  "lengthPercent",
  "offsetTopPercent",
  "offsetRightPercent",
  "offsetBottomPercent",
  "offsetLeftPercent"
]

var BAR_BEHAVIOR_STYLE_KEYS = [
  "autoHideDelay",
  "slideAnimation",
  "slideDirection",
  "slideDuration",
  "fadeOnHide",
  "reserveSpace"
]

var DOCK_STYLE_KEYS = [
  "dockIconScale",
  "dockIconGapPercent"
]

var DOCK_TOP_KEYS = [
  "dockEnabled",
  "dockSection",
  "dockIconScale",
  "dockIconGapPercent",
  "dockShowRunning",
  "dockShowAppsButton",
  "dockIslandId"
]

var SEARCH_TOP_KEYS = [
  "searchEnabled",
  "searchSection",
  "searchIslandId",
  "searchFilesEnabled",
  "searchFilesShowHidden",
  "desktopAppsSearchEnabled",
  "desktopAppsSearchPosition",
  "desktopAppsSearchFixed",
  "desktopAppsSearchTopOffsetPercent"
]

var APP_GRID_TOP_KEYS = [
  "desktopAppsEnabled",
  "desktopAppsShortcutMode",
  "desktopAppsAutoHideDelay",
  "desktopAppsScrollDirection",
  "desktopAppsScrollbarPosition",
  "desktopAppsPageIndicatorPosition",
  "desktopAppsTileStyle",
  "desktopAppsColumns",
  "desktopAppsRows",
  "desktopAppsIconSizePercent",
  "desktopAppsTilePaddingPercent",
  "desktopAppsMarginTopPercent",
  "desktopAppsMarginBottomPercent",
  "desktopAppsMarginLeftPercent",
  "desktopAppsMarginRightPercent",
  "desktopAppsDisplays"
]

var QUICK_SCOPES = [
  { id: "wholeStudio", categories: ["barStyling", "barPlacement", "barBehavior", "islandsLayout", "dock", "search", "appGrid"] },
  { id: "barStyling", categories: ["barStyling"] },
  { id: "barBehavior", categories: ["barBehavior"] },
  { id: "barStyleAndBehavior", categories: ["barStyling", "barBehavior"] },
  { id: "barComplete", categories: ["barStyling", "barPlacement", "barBehavior"] }
]

var BUILTIN_PRESETS = [
  {
    id: "builtin-floating-pill",
    name: "Clean Floating Pill",
    builtin: true,
    createdAt: "",
    updatedAt: "",
    categories: ["barStyling", "barPlacement"],
    scopeMode: "all",
    islandIds: [],
    data: {
      barPosition: "",
      global: {
        heightPercent: 3.2,
        cornerRadiusPercent: 100,
        cornerTopLeft: "in",
        cornerTopRight: "in",
        cornerBottomLeft: "in",
        cornerBottomRight: "in",
        cornerTopLeftRadiusPercent: 100,
        cornerTopRightRadiusPercent: 100,
        cornerBottomLeftRadiusPercent: 100,
        cornerBottomRightRadiusPercent: 100,
        sectionGapPercent: 30,
        endPaddingPercent: 24,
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
        borderWidthPercent: 5,
        barAlignment: "center",
        lengthMode: "auto",
        lengthPercent: 85,
        offsetTopPercent: 0.5,
        offsetRightPercent: 0.4,
        offsetBottomPercent: 0.5,
        offsetLeftPercent: 0.4
      },
      main: { style: {} },
      islands: []
    }
  },
  {
    id: "builtin-edge-flush",
    name: "Edge Flush Bar",
    builtin: true,
    createdAt: "",
    updatedAt: "",
    categories: ["barStyling", "barPlacement"],
    scopeMode: "all",
    islandIds: [],
    data: {
      barPosition: "",
      global: {
        heightPercent: 3.0,
        cornerRadiusPercent: 0,
        cornerTopLeft: "straight",
        cornerTopRight: "straight",
        cornerBottomLeft: "straight",
        cornerBottomRight: "straight",
        cornerTopLeftRadiusPercent: 0,
        cornerTopRightRadiusPercent: 0,
        cornerBottomLeftRadiusPercent: 0,
        cornerBottomRightRadiusPercent: 0,
        sectionGapPercent: 26,
        endPaddingPercent: 20,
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
        borderWidthPercent: 5,
        barAlignment: "center",
        lengthMode: "fixed",
        lengthPercent: 100,
        offsetTopPercent: 0,
        offsetRightPercent: 0,
        offsetBottomPercent: 0,
        offsetLeftPercent: 0
      },
      main: { style: {} },
      islands: []
    }
  },
  {
    id: "builtin-stealth-hover",
    name: "Stealth Auto-Hide",
    builtin: true,
    createdAt: "",
    updatedAt: "",
    categories: ["barBehavior"],
    scopeMode: "all",
    islandIds: [],
    data: {
      global: {
        visibilityMode: "hover",
        autoHideDelay: 1.5,
        slideAnimation: true,
        slideDirection: "auto",
        slideDuration: 180,
        fadeOnHide: true,
        reserveSpace: false
      },
      main: {
        visibilityOverride: "inherit",
        style: {}
      },
      islands: []
    }
  }
]

// Qt 6 QML wraps arrays nested inside Repeater modelData / QVariantMap objects
// as QVariantList / QStringList ([object V4Sequence]) or QQmlListProperty
// ([object QML List]), for which Array.isArray() returns false.
// Plain JS objects ([object Object]) and Qt QVariantMaps ([object V4ReferenceObject])
// with a numeric `length` property are NEVER treated as lists.
function isArrayLike(val) {
  if (Array.isArray(val)) return true
  if (!val || typeof val !== "object") return false
  var tag = Object.prototype.toString.call(val)
  if (tag !== "[object V4Sequence]" && tag !== "[object QML List]") return false
  return typeof val.length === "number" && val.length >= 0 && isFinite(val.length)
}

function boundedListLength(len, maxItems) {
  if (typeof len !== "number" || !isFinite(len) || len <= 0) return 0
  var cap = (typeof maxItems === "number" && isFinite(maxItems) && maxItems >= 0)
    ? Math.floor(maxItems)
    : MAX_CONVERT_LIST_ITEMS
  return Math.min(Math.floor(len), cap)
}

function toArray(val, maxItems) {
  if (!isArrayLike(val)) return []
  var limit = boundedListLength(val.length, maxItems)
  if (limit === 0) return []
  if (Array.isArray(val)) return val.slice(0, limit)
  var out = []
  for (var i = 0; i < limit; i++) out.push(val[i])
  return out
}

function toPlain(val, maxListItems, depth) {
  if (val === null || val === undefined || typeof val !== "object") return val
  var curDepth = typeof depth === "number" ? depth : 0
  if (curDepth >= MAX_CONVERT_DEPTH) return isArrayLike(val) ? [] : {}
  if (isArrayLike(val)) {
    var limit = boundedListLength(val.length, maxListItems)
    var arr = []
    for (var i = 0; i < limit; i++) arr.push(toPlain(val[i], maxListItems, curDepth + 1))
    return arr
  }
  var obj = {}
  var count = 0
  for (var k in val) {
    if (!Object.prototype.hasOwnProperty.call(val, k)) continue
    if (count >= MAX_CONVERT_OBJECT_KEYS) break
    obj[k] = toPlain(val[k], maxListItems, curDepth + 1)
    count++
  }
  return obj
}

function hasCategory(list, cat) {
  return toArray(list).indexOf(cat) !== -1
}

function hasAnyBarCategory(categories) {
  var list = toArray(categories)
  if (list.length === 0) return false
  for (var i = 0; i < BAR_CATEGORIES.length; i++) {
    if (list.indexOf(BAR_CATEGORIES[i]) !== -1) return true
  }
  return false
}

function isWholeStudio(categories, scopeMode) {
  var list = toArray(categories)
  if (scopeMode !== "all" || list.length === 0) return false
  for (var i = 0; i < CATEGORIES.length; i++) {
    if (list.indexOf(CATEGORIES[i]) === -1) return false
  }
  return true
}

function normalizePresetName(raw, fallback) {
  var fb = typeof fallback === "string" && fallback.trim() ? fallback.trim() : "Preset"
  var s = String(raw === undefined || raw === null ? "" : raw)
    .replace(/[\x00-\x1f\x7f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
  if (!s) return fb
  if (s.length > MAX_NAME_LENGTH) s = s.slice(0, MAX_NAME_LENGTH).trim()
  return s || fb
}

function normalizePresetId(raw) {
  var s = String(raw || "").trim().toLowerCase().replace(/[^a-z0-9_-]+/g, "-").replace(/^-+|-+$/g, "")
  if (!s) return ""
  if (s.length > 64) s = s.slice(0, 64).replace(/-+$/g, "")
  return s
}

function generatePresetId(name, existingPresets, nowMs) {
  var base = normalizePresetId(name)
  if (!base || base.indexOf("builtin-") === 0) base = "preset"
  if (base.length > 40) base = base.slice(0, 40).replace(/-+$/g, "")
  var used = {}
  var list = toArray(existingPresets, MAX_PRESETS_SCAN)
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id) used[String(list[i].id)] = true
  }
  var stamp = isFinite(Number(nowMs)) ? Math.floor(Number(nowMs)).toString(36) : Date.now().toString(36)
  var candidate = base + "-" + stamp
  var seq = 2
  while (used[candidate]) {
    candidate = base + "-" + stamp + "-" + seq
    seq++
  }
  return candidate
}

function normalizeCategories(raw) {
  var src = toArray(raw, CATEGORIES.length * 4)
  var out = []
  for (var i = 0; i < CATEGORIES.length; i++) {
    var c = CATEGORIES[i]
    if (src.indexOf(c) !== -1) out.push(c)
  }
  return out
}

function normalizeScopeMode(raw) {
  var s = String(raw || "")
  return SCOPE_MODES.indexOf(s) !== -1 ? s : "all"
}

function normalizeTargetMode(raw) {
  var s = String(raw || "")
  return TARGET_MODES.indexOf(s) !== -1 ? s : "original"
}

function normalizeBarPosition(raw, configStore) {
  var s = String(raw || "")
  var allowed = configStore && Array.isArray(configStore.BAR_POSITIONS)
    ? configStore.BAR_POSITIONS
    : ["top", "bottom", "left", "right"]
  return allowed.indexOf(s) !== -1 ? s : ""
}

function normalizeTimestamp(raw) {
  var s = String(raw || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  if (s.length > 40) s = s.slice(0, 40)
  return s
}

function pickKeys(src, keys) {
  var out = {}
  if (!src || typeof src !== "object") return out
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i]
    if (src[k] !== undefined) out[k] = src[k]
  }
  return out
}

function filterStyleKeysForCategories(styleObj, categories, configStore) {
  if (!styleObj || typeof styleObj !== "object") return {}
  var allowedKeys = []
  if (hasCategory(categories, "barStyling")) allowedKeys = allowedKeys.concat(BAR_STYLING_KEYS)
  if (hasCategory(categories, "barBehavior")) allowedKeys = allowedKeys.concat(BAR_BEHAVIOR_STYLE_KEYS)
  if (hasCategory(categories, "dock")) allowedKeys = allowedKeys.concat(DOCK_STYLE_KEYS)
  var picked = pickKeys(styleObj, allowedKeys)
  return configStore && typeof configStore.normalizeIslandStyle === "function"
    ? configStore.normalizeIslandStyle(picked)
    : picked
}

function styleKeysForCategories(categories) {
  var out = []
  if (hasCategory(categories, "barStyling")) out = out.concat(BAR_STYLING_KEYS)
  if (hasCategory(categories, "barBehavior")) out = out.concat(BAR_BEHAVIOR_STYLE_KEYS)
  if (hasCategory(categories, "dock")) out = out.concat(DOCK_STYLE_KEYS)
  return out
}

function cloneArray(arr) {
  return toArray(arr)
}

function emptyLibrary() {
  return {
    version: PRESETS_SCHEMA_VERSION,
    presets: []
  }
}

function normalizeIslandEntryData(rawIsland, categories, scopeMode, configStore) {
  if (!rawIsland || typeof rawIsland !== "object" || Array.isArray(rawIsland)) return null
  var rawId = String(rawIsland.id || "").trim()
  var isMain = rawIsland.isMain === true || rawId === "main"
  var id = isMain ? "main" : (configStore ? configStore.normalizeIslandId(rawId) : normalizePresetId(rawId))
  if (!id) return null
  var name = configStore
    ? configStore.normalizeIslandName(rawIsland.name, isMain ? "Main" : id)
    : normalizePresetName(rawIsland.name, isMain ? "Main" : id)

  var out = {
    id: id,
    name: name,
    isMain: isMain
  }

  var styleSrc = rawIsland.style && typeof rawIsland.style === "object" ? rawIsland.style : {}
  if (scopeMode === "islands") {
    // Island-scoped snapshots store resolved values per category.
    if (hasCategory(categories, "barStyling")) {
      var stRaw = rawIsland.styling && typeof rawIsland.styling === "object" ? rawIsland.styling : styleSrc
      out.styling = configStore ? configStore.normalizeIslandStyle(pickKeys(stRaw, BAR_STYLING_KEYS)) : pickKeys(stRaw, BAR_STYLING_KEYS)
    }
    if (hasCategory(categories, "barPlacement")) {
      var plRaw = rawIsland.placement && typeof rawIsland.placement === "object" ? rawIsland.placement : rawIsland
      var normBase = configStore ? configStore.normalize(pickKeys(plRaw, BAR_PLACEMENT_KEYS)) : pickKeys(plRaw, BAR_PLACEMENT_KEYS)
      var pl = pickKeys(normBase, BAR_PLACEMENT_KEYS)
      var pos = normalizeBarPosition(plRaw.position, configStore)
      if (pos) pl.position = pos
      out.placement = pl
    }
    if (hasCategory(categories, "barBehavior")) {
      var bhRaw = rawIsland.behavior && typeof rawIsland.behavior === "object" ? rawIsland.behavior : rawIsland
      var bhStyle = configStore
        ? configStore.normalizeIslandStyle(pickKeys(bhRaw, BAR_BEHAVIOR_STYLE_KEYS))
        : pickKeys(bhRaw, BAR_BEHAVIOR_STYLE_KEYS)
      var visModes = configStore && Array.isArray(configStore.VISIBILITY_MODES)
        ? configStore.VISIBILITY_MODES
        : ["always", "manual", "hover", "timed"]
      var islVisModes = configStore && Array.isArray(configStore.ISLAND_VISIBILITY_MODES)
        ? configStore.ISLAND_VISIBILITY_MODES
        : ["inherit", "always", "manual", "hover", "timed"]
      var visMode = visModes.indexOf(String(bhRaw.visibilityMode || "")) !== -1 ? String(bhRaw.visibilityMode) : "manual"
      var visOverride = islVisModes.indexOf(String(bhRaw.visibilityOverride || "")) !== -1 ? String(bhRaw.visibilityOverride) : "inherit"
      var bh = Object.assign({}, bhStyle, {
        visibilityMode: visMode,
        visibilityOverride: visOverride
      })
      if (bhRaw.displays !== undefined) {
        bh.displays = configStore ? configStore.normalizeDisplays(bhRaw.displays) : cloneArray(bhRaw.displays)
      }
      out.behavior = bh
    }
    if (hasCategory(categories, "dock") && rawIsland.dockStyle && typeof rawIsland.dockStyle === "object") {
      out.dockStyle = configStore
        ? configStore.normalizeIslandStyle(pickKeys(rawIsland.dockStyle, DOCK_STYLE_KEYS))
        : pickKeys(rawIsland.dockStyle, DOCK_STYLE_KEYS)
    }
    if (hasCategory(categories, "islandsLayout") && !isMain) {
      out.widgets = configStore ? configStore.normalizeWidgetKeyList(rawIsland.widgets) : cloneArray(rawIsland.widgets)
    }
    return out
  }

  // scopeMode === "all" -> extra islands store sparse style overrides plus optional placement/behavior/widgets.
  var filteredStyle = filterStyleKeysForCategories(styleSrc, categories, configStore)
  if (Object.keys(filteredStyle).length > 0 || hasCategory(categories, "barStyling") || hasCategory(categories, "barBehavior")) {
    out.style = filteredStyle
  }
  if (hasCategory(categories, "barPlacement")) {
    var pNorm = configStore ? configStore.normalize(pickKeys(rawIsland, BAR_PLACEMENT_KEYS)) : pickKeys(rawIsland, BAR_PLACEMENT_KEYS)
    var pPicked = pickKeys(pNorm, BAR_PLACEMENT_KEYS)
    for (var pk in pPicked) out[pk] = pPicked[pk]
    var islPos = normalizeBarPosition(rawIsland.position, configStore)
    if (islPos) out.position = islPos
  }
  if (hasCategory(categories, "barBehavior")) {
    var ivModes = configStore && Array.isArray(configStore.ISLAND_VISIBILITY_MODES)
      ? configStore.ISLAND_VISIBILITY_MODES
      : ["inherit", "always", "manual", "hover", "timed"]
    var ov = String(rawIsland.visibilityOverride || "inherit")
    out.visibilityOverride = ivModes.indexOf(ov) !== -1 ? ov : "inherit"
    if (rawIsland.displays !== undefined) {
      out.displays = configStore ? configStore.normalizeDisplays(rawIsland.displays) : cloneArray(rawIsland.displays)
    }
  }
  if (hasCategory(categories, "islandsLayout") && !isMain) {
    out.widgets = configStore ? configStore.normalizeWidgetKeyList(rawIsland.widgets) : cloneArray(rawIsland.widgets)
  }
  return out
}

function normalizePreset(rawInput, configStore) {
  if (!rawInput || typeof rawInput !== "object" || isArrayLike(rawInput)) return null
  var id = normalizePresetId(rawInput.id)
  if (!id) return null
  var categories = normalizeCategories(rawInput.categories)
  if (categories.length === 0) return null
  var raw = toPlain(rawInput, MAX_CONVERT_LIST_ITEMS, 0)
  var scopeMode = hasAnyBarCategory(categories) ? normalizeScopeMode(raw.scopeMode) : "all"
  var rawData = raw.data && typeof raw.data === "object" && !Array.isArray(raw.data) ? raw.data : {}
  var data = {}

  if (scopeMode === "all") {
    var globalRaw = rawData.global && typeof rawData.global === "object" ? rawData.global : {}
    var normalizedGlobalAll = configStore ? configStore.normalize(globalRaw) : globalRaw
    var globalKeys = []
    if (hasCategory(categories, "barStyling")) globalKeys = globalKeys.concat(BAR_STYLING_KEYS)
    if (hasCategory(categories, "barPlacement")) globalKeys = globalKeys.concat(BAR_PLACEMENT_KEYS)
    if (hasCategory(categories, "barBehavior")) globalKeys = globalKeys.concat(["visibilityMode"]).concat(BAR_BEHAVIOR_STYLE_KEYS)
    if (globalKeys.length > 0) {
      data.global = pickKeys(normalizedGlobalAll, globalKeys)
    }
    if (hasCategory(categories, "barPlacement")) {
      var bp = normalizeBarPosition(rawData.barPosition, configStore)
      if (bp) data.barPosition = bp
    }
    if (hasAnyBarCategory(categories)) {
      var rawMain = rawData.main && typeof rawData.main === "object" ? rawData.main : {}
      var mainOut = {}
      if (hasCategory(categories, "islandsLayout") && rawMain.name !== undefined) {
        mainOut.name = configStore ? configStore.normalizeIslandName(rawMain.name, "Main") : normalizePresetName(rawMain.name, "Main")
      }
      if (hasCategory(categories, "barBehavior")) {
        var mvModes = configStore && Array.isArray(configStore.ISLAND_VISIBILITY_MODES)
          ? configStore.ISLAND_VISIBILITY_MODES
          : ["inherit", "always", "manual", "hover", "timed"]
        var mov = String(rawMain.visibilityOverride || "inherit")
        mainOut.visibilityOverride = mvModes.indexOf(mov) !== -1 ? mov : "inherit"
        if (rawMain.displays !== undefined) {
          mainOut.displays = configStore ? configStore.normalizeDisplays(rawMain.displays) : cloneArray(rawMain.displays)
        }
      }
      mainOut.style = filterStyleKeysForCategories(rawMain.style, categories, configStore)
      data.main = mainOut

      var rawIslands = Array.isArray(rawData.islands) ? rawData.islands : []
      var normIslands = []
      var seenIds = { main: true }
      var maxIslands = configStore && configStore.MAX_ISLANDS ? configStore.MAX_ISLANDS : 12
      var maxIslandScan = Math.min(rawIslands.length, maxIslands * 4)
      for (var i = 0; i < maxIslandScan && normIslands.length < maxIslands; i++) {
        var isl = normalizeIslandEntryData(rawIslands[i], categories, "all", configStore)
        if (!isl || isl.isMain || seenIds[isl.id]) continue
        seenIds[isl.id] = true
        normIslands.push(isl)
      }
      data.islands = normIslands
    }
  } else {
    var srcList = Array.isArray(rawData.islands) ? rawData.islands : []
    var capturedIslands = []
    var usedIslandIds = {}
    var maxIsl = (configStore && configStore.MAX_ISLANDS ? configStore.MAX_ISLANDS : 12) + 1
    var maxIslScan = Math.min(srcList.length, maxIsl * 4)
    for (var j = 0; j < maxIslScan && capturedIslands.length < maxIsl; j++) {
      var snap = normalizeIslandEntryData(srcList[j], categories, "islands", configStore)
      if (!snap || usedIslandIds[snap.id]) continue
      usedIslandIds[snap.id] = true
      capturedIslands.push(snap)
    }
    if (capturedIslands.length === 0 && !hasCategory(categories, "dock") && !hasCategory(categories, "search") && !hasCategory(categories, "appGrid")) {
      return null
    }
    data.islands = capturedIslands
  }

  if (hasCategory(categories, "dock")) {
    var rawDock = rawData.dock && typeof rawData.dock === "object" ? rawData.dock : {}
    var normDockCfg = configStore ? configStore.normalize(rawDock) : rawDock
    var dockObj = pickKeys(normDockCfg, DOCK_TOP_KEYS)
    // Preserve saved dockIslandId string even if islands array wasn't inside rawDock.
    if (rawDock.dockIslandId !== undefined) {
      var dId = String(rawDock.dockIslandId || "").trim()
      dockObj.dockIslandId = dId === "main" ? "main" : (configStore ? (configStore.normalizeIslandId(dId) || "main") : (dId || "main"))
    }
    data.dock = dockObj
  }

  if (hasCategory(categories, "search")) {
    var rawSearch = rawData.search && typeof rawData.search === "object" ? rawData.search : {}
    var normSearchCfg = configStore ? configStore.normalize(rawSearch) : rawSearch
    var searchObj = pickKeys(normSearchCfg, SEARCH_TOP_KEYS)
    if (rawSearch.searchIslandId !== undefined) {
      var sId = String(rawSearch.searchIslandId || "").trim()
      searchObj.searchIslandId = sId === "main" ? "main" : (configStore ? (configStore.normalizeIslandId(sId) || "main") : (sId || "main"))
    }
    data.search = searchObj
  }

  if (hasCategory(categories, "appGrid")) {
    var rawGrid = rawData.appGrid && typeof rawData.appGrid === "object" ? rawData.appGrid : {}
    var normGridCfg = configStore ? configStore.normalize(rawGrid) : rawGrid
    data.appGrid = pickKeys(normGridCfg, APP_GRID_TOP_KEYS)
  }

  var resolvedIslandIds = []
  if (scopeMode === "islands" && Array.isArray(data.islands)) {
    for (var k = 0; k < data.islands.length; k++) {
      resolvedIslandIds.push(data.islands[k].id)
    }
  }

  return {
    id: id,
    name: normalizePresetName(raw.name, "Preset"),
    builtin: raw.builtin === true,
    createdAt: normalizeTimestamp(raw.createdAt),
    updatedAt: normalizeTimestamp(raw.updatedAt),
    categories: categories,
    scopeMode: scopeMode,
    islandIds: resolvedIslandIds,
    data: data
  }
}

function normalizeLibrary(rawInput, configStore) {
  if (!rawInput || typeof rawInput !== "object" || isArrayLike(rawInput)) return emptyLibrary()
  var rawPresets = rawInput.presets
  if (!isArrayLike(rawPresets)) return emptyLibrary()
  var scanLimit = boundedListLength(rawPresets.length, MAX_PRESETS_SCAN)
  var out = []
  var seen = {}
  for (var i = 0; i < scanLimit && out.length < MAX_PRESETS; i++) {
    var preset = normalizePreset(rawPresets[i], configStore)
    if (!preset || preset.builtin || seen[preset.id]) continue
    seen[preset.id] = true
    out.push(preset)
  }
  return {
    version: PRESETS_SCHEMA_VERSION,
    presets: out
  }
}

function presetValueChanged(rawVal, normVal, key, depth) {
  var curDepth = typeof depth === "number" ? depth : 0
  if (curDepth >= MAX_CONVERT_DEPTH) return true
  if (rawVal === undefined) return false
  if (normVal === undefined) return rawVal !== null
  if (Array.isArray(normVal)) {
    if (!Array.isArray(rawVal) || rawVal.length !== normVal.length) return true
    for (var i = 0; i < rawVal.length; i++) {
      if (presetValueChanged(rawVal[i], normVal[i], "", curDepth + 1)) return true
    }
    return false
  }
  if (normVal && typeof normVal === "object") {
    if (!rawVal || typeof rawVal !== "object" || Array.isArray(rawVal)) return true
    var keys = Object.keys(rawVal)
    for (var k = 0; k < keys.length; k++) {
      var prop = keys[k]
      if (!(prop in normVal)) return true
      if (presetValueChanged(rawVal[prop], normVal[prop], prop, curDepth + 1)) return true
    }
    return false
  }
  if (typeof normVal === "boolean") return typeof rawVal !== "boolean"
  if (typeof normVal === "number") {
    if (key === "backgroundOpacity" && rawVal === null && normVal === -1) return false
    return typeof rawVal !== "number" || !isFinite(rawVal) || Math.abs(rawVal - normVal) > 0.005
  }
  if (typeof normVal === "string") {
    if (typeof rawVal !== "string") return true
    if (key === "backgroundColor" || key === "iconColor" || key === "borderColor") {
      return rawVal.trim().toLowerCase() !== normVal.toLowerCase()
    }
    return rawVal !== normVal
  }
  return false
}

function parseLibraryResult(text, configStore) {
  var source = String(text || "").trim()
  if (!source) {
    return { ok: false, error: "empty", library: emptyLibrary(), droppedPresets: 0, sanitized: false }
  }
  if (source.length > MAX_PRESETS_FILE_CHARS) {
    return { ok: false, error: "too_large", library: emptyLibrary(), droppedPresets: 0, sanitized: false }
  }
  try {
    var parsed = JSON.parse(source)
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed) || !Array.isArray(parsed.presets)) {
      return { ok: false, error: "invalid_root", library: emptyLibrary(), droppedPresets: 0, sanitized: false }
    }
    var lib = normalizeLibrary(parsed, configStore)
    var droppedPresets = Math.max(0, parsed.presets.length - lib.presets.length)
    var sanitized = droppedPresets > 0
    if (!sanitized) {
      var rootKeys = Object.keys(parsed)
      for (var rk = 0; rk < rootKeys.length; rk++) {
        if (rootKeys[rk] !== "version" && rootKeys[rk] !== "presets") {
          sanitized = true
          break
        }
      }
    }
    if (!sanitized) {
      if (parsed.version !== undefined && parsed.version !== PRESETS_SCHEMA_VERSION) {
        sanitized = true
      } else {
        for (var i = 0; i < lib.presets.length; i++) {
          if (presetValueChanged(parsed.presets[i], lib.presets[i], "", 0)) {
            sanitized = true
            break
          }
        }
      }
    }
    return {
      ok: true,
      error: "",
      library: lib,
      droppedPresets: droppedPresets,
      sanitized: sanitized
    }
  } catch (e) {
    return { ok: false, error: "parse_error", library: emptyLibrary(), droppedPresets: 0, sanitized: false }
  }
}

function serializeLibraryResult(library, configStore) {
  var normalized = normalizeLibrary(library, configStore)
  var pretty = JSON.stringify(normalized, null, 2) + "\n"
  if (pretty.length <= MAX_PRESETS_FILE_CHARS) {
    return { ok: true, error: "", text: pretty }
  }
  var compact = JSON.stringify(normalized) + "\n"
  if (compact.length <= MAX_PRESETS_FILE_CHARS) {
    return { ok: true, error: "", text: compact }
  }
  return { ok: false, error: "too_large", text: "" }
}

function capturePreset(cfg, options, configStore) {
  var opts = options && typeof options === "object" ? toPlain(options) : {}
  var base = configStore ? configStore.normalize(toPlain(cfg)) : toPlain(cfg)
  var categories = normalizeCategories(opts.categories)
  if (categories.length === 0) return null

  var hasBar = hasAnyBarCategory(categories)
  var scopeMode = hasBar ? normalizeScopeMode(opts.scopeMode) : "all"
  var barPos = normalizeBarPosition(opts.barPosition, configStore)
  var nowIso = normalizeTimestamp(opts.now || new Date().toISOString())
  var name = normalizePresetName(opts.name, "Preset")
  var existingList = Array.isArray(opts.existingPresets) ? opts.existingPresets : []
  var id = opts.id ? normalizePresetId(opts.id) : generatePresetId(name, existingList)
  if (!id || id.indexOf("builtin-") === 0) id = generatePresetId(name, existingList)

  var data = {}
  var capturedIslandIds = []

  if (hasBar) {
    if (scopeMode === "all") {
      var globalKeys = []
      if (hasCategory(categories, "barStyling")) globalKeys = globalKeys.concat(BAR_STYLING_KEYS)
      if (hasCategory(categories, "barPlacement")) globalKeys = globalKeys.concat(BAR_PLACEMENT_KEYS)
      if (hasCategory(categories, "barBehavior")) globalKeys = globalKeys.concat(["visibilityMode"]).concat(BAR_BEHAVIOR_STYLE_KEYS)
      if (globalKeys.length > 0) {
        data.global = pickKeys(base, globalKeys)
      }
      if (hasCategory(categories, "barPlacement") && barPos) {
        data.barPosition = barPos
      }

      var mainObj = {
        style: filterStyleKeysForCategories(base.mainStyle, categories, configStore)
      }
      if (hasCategory(categories, "islandsLayout")) mainObj.name = base.mainName
      if (hasCategory(categories, "barBehavior")) {
        mainObj.visibilityOverride = base.mainVisibilityOverride
        mainObj.displays = cloneArray(base.mainDisplays)
      }
      data.main = mainObj

      var islList = []
      var srcIslands = Array.isArray(base.islands) ? base.islands : []
      for (var i = 0; i < srcIslands.length; i++) {
        var isl = srcIslands[i]
        if (!isl || !isl.id) continue
        var entry = {
          id: isl.id,
          name: isl.name,
          isMain: false,
          style: filterStyleKeysForCategories(isl.style, categories, configStore)
        }
        if (hasCategory(categories, "barPlacement")) {
          entry.position = isl.position
          var plPicked = pickKeys(isl, BAR_PLACEMENT_KEYS)
          for (var pk in plPicked) entry[pk] = plPicked[pk]
        }
        if (hasCategory(categories, "barBehavior")) {
          entry.visibilityOverride = isl.visibilityOverride
          entry.displays = cloneArray(isl.displays)
        }
        if (hasCategory(categories, "islandsLayout")) {
          entry.widgets = cloneArray(isl.widgets)
        }
        islList.push(entry)
      }
      data.islands = islList
    } else {
      // Specific island(s) scope: store resolved effective settings for each selected island.
      var requestedIds = Array.isArray(opts.islandIds) ? opts.islandIds : []
      var seenReq = {}
      var snaps = []
      for (var r = 0; r < requestedIds.length; r++) {
        var reqId = String(requestedIds[r] || "").trim()
        if (!reqId || seenReq[reqId]) continue
        if (reqId !== "main" && !(configStore && configStore.findIsland(base, reqId))) continue
        seenReq[reqId] = true
        var resolved = configStore.resolveIslandConfig(base, reqId, barPos || "top")
        var snap = {
          id: resolved.islandId,
          name: resolved.islandName,
          isMain: resolved.isMain === true
        }
        if (hasCategory(categories, "barStyling")) {
          snap.styling = pickKeys(resolved, BAR_STYLING_KEYS)
        }
        if (hasCategory(categories, "barPlacement")) {
          var pl = pickKeys(resolved, BAR_PLACEMENT_KEYS)
          var resolvedPos = resolved.isMain ? barPos : normalizeBarPosition(resolved.position, configStore)
          if (resolvedPos) pl.position = resolvedPos
          snap.placement = pl
        }
        if (hasCategory(categories, "barBehavior")) {
          snap.behavior = Object.assign(
            pickKeys(resolved, BAR_BEHAVIOR_STYLE_KEYS),
            {
              visibilityMode: resolved.effectiveVisibilityMode,
              visibilityOverride: resolved.visibilityOverride,
              displays: cloneArray(resolved.displays)
            }
          )
        }
        if (hasCategory(categories, "dock")) {
          snap.dockStyle = pickKeys(resolved, DOCK_STYLE_KEYS)
        }
        if (hasCategory(categories, "islandsLayout") && !resolved.isMain) {
          snap.widgets = cloneArray(resolved.widgets)
        }
        snaps.push(snap)
        capturedIslandIds.push(snap.id)
      }
      if (snaps.length === 0) return null
      data.islands = snaps
    }
  }

  if (hasCategory(categories, "dock")) {
    data.dock = pickKeys(base, DOCK_TOP_KEYS)
  }
  if (hasCategory(categories, "search")) {
    data.search = pickKeys(base, SEARCH_TOP_KEYS)
  }
  if (hasCategory(categories, "appGrid")) {
    data.appGrid = pickKeys(base, APP_GRID_TOP_KEYS)
  }

  return normalizePreset({
    id: id,
    name: name,
    builtin: false,
    createdAt: opts.createdAt || nowIso,
    updatedAt: nowIso,
    categories: categories,
    scopeMode: scopeMode,
    islandIds: capturedIslandIds,
    data: data
  }, configStore)
}

function upsertPreset(library, preset, configStore) {
  var lib = normalizeLibrary(library, configStore)
  var clean = normalizePreset(preset, configStore)
  if (!clean || clean.builtin) return { ok: false, error: "invalid_preset", library: lib }
  var next = []
  var replaced = false
  for (var i = 0; i < lib.presets.length; i++) {
    if (lib.presets[i].id === clean.id) {
      next.push(clean)
      replaced = true
    } else {
      next.push(lib.presets[i])
    }
  }
  if (!replaced) {
    if (next.length >= MAX_PRESETS) {
      return { ok: false, error: "limit_reached", library: lib }
    }
    next.unshift(clean)
  }
  return {
    ok: true,
    error: "",
    replaced: replaced,
    preset: clean,
    library: { version: PRESETS_SCHEMA_VERSION, presets: next }
  }
}

function renamePreset(library, presetId, nextName, nowIso, configStore) {
  var lib = normalizeLibrary(library, configStore)
  var id = String(presetId || "")
  var cleanName = normalizePresetName(nextName, "")
  if (!id || !cleanName) return { ok: false, error: "invalid_name", library: lib }
  var found = false
  var next = []
  for (var i = 0; i < lib.presets.length; i++) {
    var cur = lib.presets[i]
    if (cur.id === id) {
      found = true
      var copy = Object.assign({}, cur, {
        name: cleanName,
        updatedAt: normalizeTimestamp(nowIso || cur.updatedAt)
      })
      next.push(copy)
    } else {
      next.push(cur)
    }
  }
  if (!found) return { ok: false, error: "not_found", library: lib }
  return {
    ok: true,
    error: "",
    library: { version: PRESETS_SCHEMA_VERSION, presets: next }
  }
}

function deletePreset(library, presetId, configStore) {
  var lib = normalizeLibrary(library, configStore)
  var id = String(presetId || "")
  var next = []
  var removed = false
  for (var i = 0; i < lib.presets.length; i++) {
    if (lib.presets[i].id === id) removed = true
    else next.push(lib.presets[i])
  }
  return {
    ok: removed,
    library: { version: PRESETS_SCHEMA_VERSION, presets: next }
  }
}

// Lists selectable source island profiles inside a preset so users can pick
// which island's look/behavior to apply when mapping onto a different target.
function listPresetSourceIslands(rawPreset) {
  var preset = toPlain(rawPreset)
  if (!preset || !preset.data) return []
  var out = []
  if (preset.scopeMode === "islands") {
    var list = Array.isArray(preset.data.islands) ? preset.data.islands : []
    for (var i = 0; i < list.length; i++) {
      out.push({ id: list[i].id, name: list[i].name || list[i].id, isMain: !!list[i].isMain })
    }
    return out
  }
  if (hasAnyBarCategory(preset.categories)) {
    var mainName = preset.data.main && preset.data.main.name ? preset.data.main.name : "Main"
    out.push({ id: "main", name: mainName, isMain: true })
    var extras = Array.isArray(preset.data.islands) ? preset.data.islands : []
    for (var j = 0; j < extras.length; j++) {
      out.push({ id: extras[j].id, name: extras[j].name || extras[j].id, isMain: false })
    }
  }
  return out
}

function extractResolvedProfile(preset, sourceIslandId, configStore) {
  var data = preset && preset.data ? preset.data : {}
  var cats = preset && Array.isArray(preset.categories) ? preset.categories : []
  var requested = String(sourceIslandId || "")

  if (preset.scopeMode === "islands") {
    var snaps = Array.isArray(data.islands) ? data.islands : []
    if (snaps.length === 0) return null
    var picked = null
    if (requested) {
      for (var i = 0; i < snaps.length; i++) {
        if (snaps[i].id === requested) { picked = snaps[i]; break }
      }
    }
    if (!picked) {
      for (var j = 0; j < snaps.length; j++) {
        if (snaps[j].isMain) { picked = snaps[j]; break }
      }
    }
    if (!picked) picked = snaps[0]
    var styleOut = {}
    if (picked.styling) Object.assign(styleOut, picked.styling)
    if (picked.behavior) Object.assign(styleOut, pickKeys(picked.behavior, BAR_BEHAVIOR_STYLE_KEYS))
    if (picked.dockStyle) Object.assign(styleOut, picked.dockStyle)
    return {
      id: picked.id,
      name: picked.name,
      isMain: !!picked.isMain,
      style: styleOut,
      placement: picked.placement ? Object.assign({}, picked.placement) : null,
      behavior: picked.behavior ? Object.assign({}, picked.behavior) : null,
      widgets: Array.isArray(picked.widgets) ? picked.widgets.slice() : null
    }
  }

  // scopeMode === "all": merge data.global + requested island overrides (defaulting to main).
  var g = data.global && typeof data.global === "object" ? data.global : {}
  var useMain = !requested || requested === "main" || requested === "all"
  var extra = null
  if (!useMain && Array.isArray(data.islands)) {
    for (var k = 0; k < data.islands.length; k++) {
      if (data.islands[k].id === requested) { extra = data.islands[k]; break }
    }
  }
  if (!extra) useMain = true

  var mergedStyle = {}
  if (hasCategory(cats, "barStyling")) Object.assign(mergedStyle, pickKeys(g, BAR_STYLING_KEYS))
  if (hasCategory(cats, "barBehavior")) Object.assign(mergedStyle, pickKeys(g, BAR_BEHAVIOR_STYLE_KEYS))
  if (hasCategory(cats, "dock") && data.dock) Object.assign(mergedStyle, pickKeys(data.dock, DOCK_STYLE_KEYS))
  var overrides = useMain
    ? (data.main && data.main.style ? data.main.style : {})
    : (extra && extra.style ? extra.style : {})
  Object.assign(mergedStyle, overrides)

  var placementOut = null
  if (hasCategory(cats, "barPlacement")) {
    placementOut = useMain ? pickKeys(g, BAR_PLACEMENT_KEYS) : pickKeys(extra, BAR_PLACEMENT_KEYS)
    var pos = useMain ? normalizeBarPosition(data.barPosition, configStore) : normalizeBarPosition(extra && extra.position, configStore)
    if (pos) placementOut.position = pos
  }

  var behaviorOut = null
  if (hasCategory(cats, "barBehavior")) {
    var visOverride = useMain
      ? (data.main && data.main.visibilityOverride ? data.main.visibilityOverride : "inherit")
      : (extra && extra.visibilityOverride ? extra.visibilityOverride : "inherit")
    var visMode = visOverride && visOverride !== "inherit" ? visOverride : (g.visibilityMode || "manual")
    behaviorOut = Object.assign(
      pickKeys(mergedStyle, BAR_BEHAVIOR_STYLE_KEYS),
      {
        visibilityMode: visMode,
        visibilityOverride: visOverride
      }
    )
    var disp = useMain
      ? (data.main && data.main.displays !== undefined ? data.main.displays : undefined)
      : (extra && extra.displays !== undefined ? extra.displays : undefined)
    if (disp !== undefined) behaviorOut.displays = cloneArray(disp)
  }

  return {
    id: useMain ? "main" : extra.id,
    name: useMain ? ((data.main && data.main.name) || "Main") : (extra.name || extra.id),
    isMain: useMain,
    style: mergedStyle,
    placement: placementOut,
    behavior: behaviorOut,
    widgets: (!useMain && extra && Array.isArray(extra.widgets)) ? extra.widgets.slice() : null
  }
}

function findMatchingIslandId(cfg, snap) {
  if (!snap) return ""
  if (snap.isMain || snap.id === "main") return "main"
  var list = cfg && Array.isArray(cfg.islands) ? cfg.islands : []
  for (var i = 0; i < list.length; i++) {
    if (list[i].id === snap.id) return list[i].id
  }
  var targetName = String(snap.name || "").trim().toLowerCase()
  if (targetName) {
    for (var j = 0; j < list.length; j++) {
      if (String(list[j].name || "").trim().toLowerCase() === targetName) return list[j].id
    }
  }
  return ""
}

function findMissingOriginalTargets(cfg, rawPreset, configStore) {
  var preset = toPlain(rawPreset)
  if (!preset || preset.scopeMode !== "islands" || !preset.data || !Array.isArray(preset.data.islands)) {
    return []
  }
  if (hasCategory(preset.categories, "islandsLayout")) return []
  var base = configStore ? configStore.normalize(cfg) : cfg
  var missing = []
  for (var i = 0; i < preset.data.islands.length; i++) {
    var snap = preset.data.islands[i]
    if (!findMatchingIslandId(base, snap)) {
      missing.push(snap.name || snap.id)
    }
  }
  return missing
}

function applyProfileToSingleIsland(cfg, targetId, profile, categories, configStore) {
  var next = cfg
  var outBarPosition = ""
  var appliedAny = false
  var styleKeys = styleKeysForCategories(categories)

  if (styleKeys.length > 0 && profile.style) {
    var patch = pickKeys(profile.style, styleKeys)
    if (Object.keys(patch).length > 0) {
      next = configStore.patchIslandStyle(next, targetId, patch)
      appliedAny = true
    }
  }

  if (hasCategory(categories, "barPlacement") && profile.placement) {
    var plPatch = pickKeys(profile.placement, BAR_PLACEMENT_KEYS)
    if (targetId === "main") {
      if (profile.placement.position) outBarPosition = profile.placement.position
    } else if (profile.placement.position) {
      plPatch.position = profile.placement.position
    }
    if (Object.keys(plPatch).length > 0) {
      next = configStore.updateIsland(next, targetId, plPatch)
      appliedAny = true
    } else if (outBarPosition) {
      appliedAny = true
    }
  }

  if (hasCategory(categories, "barBehavior") && profile.behavior) {
    var bPatch = {}
    if (profile.behavior.visibilityOverride && profile.behavior.visibilityOverride !== "inherit") {
      bPatch.visibilityOverride = profile.behavior.visibilityOverride
    } else if (profile.behavior.visibilityMode) {
      // Preserve explicit effective mode when copying an island onto another target.
      bPatch.visibilityOverride = profile.behavior.visibilityMode
    }
    if (profile.behavior.displays !== undefined) {
      bPatch.displays = cloneArray(profile.behavior.displays)
    }
    if (Object.keys(bPatch).length > 0) {
      next = configStore.updateIsland(next, targetId, bPatch)
      appliedAny = true
    }
  }

  if (hasCategory(categories, "islandsLayout") && targetId !== "main") {
    var lPatch = {}
    if (profile.name) lPatch.name = profile.name
    if (Array.isArray(profile.widgets)) lPatch.widgets = profile.widgets.slice()
    if (Object.keys(lPatch).length > 0) {
      next = configStore.updateIsland(next, targetId, lPatch)
      appliedAny = true
    }
  }

  return { cfg: next, barPosition: outBarPosition, applied: appliedAny }
}

function applyPreset(cfg, preset, options, configStore) {
  var base = configStore.normalize(toPlain(cfg))
  var cleanPreset = normalizePreset(preset, configStore)
  if (!cleanPreset) {
    return {
      ok: false,
      error: "invalid_preset",
      cfg: base,
      barPosition: "",
      dockEnabledChanged: false,
      nextDockEnabled: base.dockEnabled,
      appliedCategories: [],
      touchedTargets: [],
      missingTargets: []
    }
  }

  var opts = options && typeof options === "object" ? toPlain(options) : {}
  var optCats = toArray(opts.categories)
  var requestedCats = optCats.length > 0
    ? normalizeCategories(optCats)
    : cleanPreset.categories.slice()
  var categories = []
  for (var c = 0; c < requestedCats.length; c++) {
    if (cleanPreset.categories.indexOf(requestedCats[c]) !== -1) categories.push(requestedCats[c])
  }
  if (categories.length === 0) {
    return {
      ok: false,
      error: "no_categories",
      cfg: base,
      barPosition: "",
      dockEnabledChanged: false,
      nextDockEnabled: base.dockEnabled,
      appliedCategories: [],
      touchedTargets: [],
      missingTargets: []
    }
  }

  var targetMode = normalizeTargetMode(opts.targetMode)
  var targetIslandId = String(opts.targetIslandId || "")
  var sourceIslandId = String(opts.sourceIslandId || "")
  var data = cleanPreset.data || {}
  var next = base
  var nextBarPosition = ""
  var touchedTargets = []
  var missingTargets = []
  var prevDockEnabled = base.dockEnabled

  // 1. Apply bar-scoped categories (barStyling, barPlacement, barBehavior, islandsLayout)
  if (hasAnyBarCategory(categories)) {
    if (targetMode === "all") {
      var profileAll = extractResolvedProfile(cleanPreset, sourceIslandId || "main", configStore)
      if (profileAll) {
        var styleKeysAll = styleKeysForCategories(categories)
        if (styleKeysAll.length > 0 && profileAll.style) {
          var sPatchAll = pickKeys(profileAll.style, styleKeysAll)
          if (Object.keys(sPatchAll).length > 0) {
            next = configStore.patchIslandStyle(next, "all", sPatchAll)
          }
        }
        if (hasCategory(categories, "barPlacement") && profileAll.placement) {
          var plPatchAll = pickKeys(profileAll.placement, BAR_PLACEMENT_KEYS)
          if (profileAll.placement.position) {
            plPatchAll.position = profileAll.placement.position
            nextBarPosition = profileAll.placement.position
          }
          if (Object.keys(plPatchAll).length > 0) {
            next = configStore.updateIsland(next, "all", plPatchAll)
          }
        }
        if (hasCategory(categories, "barBehavior") && profileAll.behavior) {
          var bhPatchAll = {}
          if (profileAll.behavior.visibilityMode) bhPatchAll.visibilityMode = profileAll.behavior.visibilityMode
          if (profileAll.behavior.displays !== undefined) bhPatchAll.displays = cloneArray(profileAll.behavior.displays)
          if (Object.keys(bhPatchAll).length > 0) {
            next = configStore.updateIsland(next, "all", bhPatchAll)
          }
        }
        touchedTargets.push("all")
      }
    } else if (targetMode === "island") {
      var validTarget = targetIslandId === "main" || !!configStore.findIsland(next, targetIslandId)
      if (validTarget) {
        var profileOne = extractResolvedProfile(cleanPreset, sourceIslandId || targetIslandId, configStore)
        if (profileOne) {
          var oneRes = applyProfileToSingleIsland(next, targetIslandId, profileOne, categories, configStore)
          next = oneRes.cfg
          if (oneRes.barPosition) nextBarPosition = oneRes.barPosition
          if (oneRes.applied) touchedTargets.push(targetIslandId)
        }
      } else {
        missingTargets.push(targetIslandId || "island")
      }
    } else if (cleanPreset.scopeMode === "all") {
      // Original scope on an all-studio / global preset.
      var gData = data.global && typeof data.global === "object" ? data.global : {}
      var topPatch = {}

      if (hasCategory(categories, "barStyling")) {
        Object.assign(topPatch, pickKeys(gData, BAR_STYLING_KEYS))
      }
      if (hasCategory(categories, "barPlacement")) {
        Object.assign(topPatch, pickKeys(gData, BAR_PLACEMENT_KEYS))
        if (data.barPosition) nextBarPosition = data.barPosition
      }
      if (hasCategory(categories, "barBehavior")) {
        Object.assign(topPatch, pickKeys(gData, ["visibilityMode"].concat(BAR_BEHAVIOR_STYLE_KEYS)))
        if (data.main) {
          if (data.main.visibilityOverride !== undefined) topPatch.mainVisibilityOverride = data.main.visibilityOverride
          if (data.main.displays !== undefined) topPatch.mainDisplays = cloneArray(data.main.displays)
        }
      }
      if (hasCategory(categories, "islandsLayout") && data.main && data.main.name) {
        topPatch.mainName = data.main.name
      }

      // Merge mainStyle only for the keys belonging to selected categories.
      var catStyleKeys = styleKeysForCategories(categories)
      if (catStyleKeys.length > 0) {
        var nextMainStyle = Object.assign({}, next.mainStyle || {})
        for (var mk = 0; mk < catStyleKeys.length; mk++) delete nextMainStyle[catStyleKeys[mk]]
        var savedMainStyle = data.main && data.main.style ? data.main.style : {}
        for (var smk = 0; smk < catStyleKeys.length; smk++) {
          var keyM = catStyleKeys[smk]
          if (savedMainStyle[keyM] !== undefined) nextMainStyle[keyM] = savedMainStyle[keyM]
        }
        topPatch.mainStyle = nextMainStyle
      }

      var savedIslands = Array.isArray(data.islands) ? data.islands : []
      if (hasCategory(categories, "islandsLayout")) {
        // Reconcile the extra islands array to match the saved layout, keeping
        // existing values for categories that were NOT selected to load.
        var existingById = {}
        for (var ei = 0; ei < next.islands.length; ei++) {
          existingById[next.islands[ei].id] = next.islands[ei]
        }
        var rebuilt = []
        for (var si = 0; si < savedIslands.length; si++) {
          var sIsl = savedIslands[si]
          var prevIsl = existingById[sIsl.id] || null
          var mergedIsl = {
            id: sIsl.id,
            name: sIsl.name || (prevIsl ? prevIsl.name : sIsl.id),
            position: prevIsl ? prevIsl.position : (sIsl.position || "top"),
            barAlignment: prevIsl ? prevIsl.barAlignment : (sIsl.barAlignment || "center"),
            offsetTopPercent: prevIsl ? prevIsl.offsetTopPercent : (sIsl.offsetTopPercent !== undefined ? sIsl.offsetTopPercent : next.offsetTopPercent),
            offsetRightPercent: prevIsl ? prevIsl.offsetRightPercent : (sIsl.offsetRightPercent !== undefined ? sIsl.offsetRightPercent : next.offsetRightPercent),
            offsetBottomPercent: prevIsl ? prevIsl.offsetBottomPercent : (sIsl.offsetBottomPercent !== undefined ? sIsl.offsetBottomPercent : next.offsetBottomPercent),
            offsetLeftPercent: prevIsl ? prevIsl.offsetLeftPercent : (sIsl.offsetLeftPercent !== undefined ? sIsl.offsetLeftPercent : next.offsetLeftPercent),
            lengthMode: prevIsl ? prevIsl.lengthMode : (sIsl.lengthMode || "auto"),
            lengthPercent: prevIsl ? prevIsl.lengthPercent : (sIsl.lengthPercent !== undefined ? sIsl.lengthPercent : 40),
            visibilityOverride: prevIsl ? prevIsl.visibilityOverride : (sIsl.visibilityOverride || "inherit"),
            displays: prevIsl ? cloneArray(prevIsl.displays) : cloneArray(sIsl.displays),
            widgets: Array.isArray(sIsl.widgets) ? sIsl.widgets.slice() : [],
            style: prevIsl ? Object.assign({}, prevIsl.style || {}) : {}
          }
          if (hasCategory(categories, "barPlacement")) {
            if (sIsl.position) mergedIsl.position = sIsl.position
            Object.assign(mergedIsl, pickKeys(sIsl, BAR_PLACEMENT_KEYS))
          }
          if (hasCategory(categories, "barBehavior")) {
            if (sIsl.visibilityOverride !== undefined) mergedIsl.visibilityOverride = sIsl.visibilityOverride
            if (sIsl.displays !== undefined) mergedIsl.displays = cloneArray(sIsl.displays)
          }
          if (catStyleKeys.length > 0) {
            for (var rsk = 0; rsk < catStyleKeys.length; rsk++) delete mergedIsl.style[catStyleKeys[rsk]]
            var savedIslStyle = sIsl.style || {}
            for (var rsk2 = 0; rsk2 < catStyleKeys.length; rsk2++) {
              var k2 = catStyleKeys[rsk2]
              if (savedIslStyle[k2] !== undefined) mergedIsl.style[k2] = savedIslStyle[k2]
            }
          }
          rebuilt.push(mergedIsl)
        }
        topPatch.islands = rebuilt
      } else if (next.islands.length > 0) {
        // Keep current island topology, updating matching islands' saved keys
        // and clearing stale overrides on unmentioned islands for applied categories.
        var savedById = {}
        var savedByName = {}
        for (var sbi = 0; sbi < savedIslands.length; sbi++) {
          savedById[savedIslands[sbi].id] = savedIslands[sbi]
          savedByName[String(savedIslands[sbi].name || "").trim().toLowerCase()] = savedIslands[sbi]
        }
        var updatedIslands = []
        for (var ui = 0; ui < next.islands.length; ui++) {
          var curIsl = next.islands[ui]
          var match = savedById[curIsl.id] || savedByName[String(curIsl.name || "").trim().toLowerCase()] || null
          var copyIsl = Object.assign({}, curIsl, {
            displays: cloneArray(curIsl.displays),
            widgets: cloneArray(curIsl.widgets),
            style: Object.assign({}, curIsl.style || {})
          })
          if (catStyleKeys.length > 0) {
            for (var ck = 0; ck < catStyleKeys.length; ck++) delete copyIsl.style[catStyleKeys[ck]]
            if (match && match.style) {
              for (var ck2 = 0; ck2 < catStyleKeys.length; ck2++) {
                var mk2 = catStyleKeys[ck2]
                if (match.style[mk2] !== undefined) copyIsl.style[mk2] = match.style[mk2]
              }
            }
          }
          if (hasCategory(categories, "barPlacement") && match) {
            if (match.position) copyIsl.position = match.position
            Object.assign(copyIsl, pickKeys(match, BAR_PLACEMENT_KEYS))
          }
          if (hasCategory(categories, "barBehavior")) {
            if (match) {
              if (match.visibilityOverride !== undefined) copyIsl.visibilityOverride = match.visibilityOverride
              if (match.displays !== undefined) copyIsl.displays = cloneArray(match.displays)
            } else {
              copyIsl.visibilityOverride = "inherit"
            }
          }
          updatedIslands.push(copyIsl)
        }
        topPatch.islands = updatedIslands
      }

      next = configStore.withPatch(next, topPatch)
      touchedTargets.push("all")
    } else {
      // Original scope on an island-scoped preset: apply each saved island back to its matching island.
      var snapsList = Array.isArray(data.islands) ? data.islands : []
      for (var si2 = 0; si2 < snapsList.length; si2++) {
        var snap = snapsList[si2]
        var matchedId = findMatchingIslandId(next, snap)
        if (!matchedId && hasCategory(categories, "islandsLayout") && !snap.isMain) {
          var maxIslCount = configStore.MAX_ISLANDS || 12
          if (next.islands.length < maxIslCount) {
            var createdIslands = next.islands.slice()
            createdIslands.push({
              id: snap.id,
              name: snap.name || snap.id,
              position: (snap.placement && snap.placement.position) || "top",
              barAlignment: (snap.placement && snap.placement.barAlignment) || "center",
              offsetTopPercent: snap.placement && snap.placement.offsetTopPercent !== undefined ? snap.placement.offsetTopPercent : next.offsetTopPercent,
              offsetRightPercent: snap.placement && snap.placement.offsetRightPercent !== undefined ? snap.placement.offsetRightPercent : next.offsetRightPercent,
              offsetBottomPercent: snap.placement && snap.placement.offsetBottomPercent !== undefined ? snap.placement.offsetBottomPercent : next.offsetBottomPercent,
              offsetLeftPercent: snap.placement && snap.placement.offsetLeftPercent !== undefined ? snap.placement.offsetLeftPercent : next.offsetLeftPercent,
              lengthMode: (snap.placement && snap.placement.lengthMode) || "auto",
              lengthPercent: snap.placement && snap.placement.lengthPercent !== undefined ? snap.placement.lengthPercent : 40,
              visibilityOverride: (snap.behavior && snap.behavior.visibilityOverride) || "inherit",
              displays: snap.behavior && snap.behavior.displays !== undefined ? cloneArray(snap.behavior.displays) : cloneArray(next.mainDisplays),
              widgets: Array.isArray(snap.widgets) ? snap.widgets.slice() : [],
              style: {}
            })
            next = configStore.withPatch(next, { islands: createdIslands })
            matchedId = snap.id
          }
        }
        if (!matchedId) {
          missingTargets.push(snap.name || snap.id)
          continue
        }
        var snapProfile = extractResolvedProfile(cleanPreset, snap.id, configStore)
        if (!snapProfile) continue
        var resSnap = applyProfileToSingleIsland(next, matchedId, snapProfile, categories, configStore)
        next = resSnap.cfg
        if (resSnap.barPosition) nextBarPosition = resSnap.barPosition
        if (resSnap.applied) touchedTargets.push(matchedId)
      }
    }
  }

  // 2. Apply feature categories (dock, search, appGrid)
  var featurePatch = {}
  if (hasCategory(categories, "dock") && data.dock) {
    Object.assign(featurePatch, pickKeys(data.dock, DOCK_TOP_KEYS))
  }
  if (hasCategory(categories, "search") && data.search) {
    Object.assign(featurePatch, pickKeys(data.search, SEARCH_TOP_KEYS))
  }
  if (hasCategory(categories, "appGrid") && data.appGrid) {
    Object.assign(featurePatch, pickKeys(data.appGrid, APP_GRID_TOP_KEYS))
  }
  if (Object.keys(featurePatch).length > 0) {
    next = configStore.withPatch(next, featurePatch)
  }
  if (hasCategory(categories, "dock") && !hasAnyBarCategory(categories) && data.dock) {
    var dockStylePatch = pickKeys(data.dock, DOCK_STYLE_KEYS)
    if (Object.keys(dockStylePatch).length > 0) {
      next = configStore.patchIslandStyle(next, "all", dockStylePatch)
    }
  }

  // Always preserve system-managed and user-order fields regardless of preset contents.
  next = configStore.withPatch(next, {
    standaloneDockVisibility: base.standaloneDockVisibility,
    standaloneDockManaged: base.standaloneDockManaged,
    settingsWidgetSeeded: base.settingsWidgetSeeded,
    desktopAppsOrder: cloneArray(base.desktopAppsOrder)
  })

  var appliedAnything = touchedTargets.length > 0
    || hasCategory(categories, "dock")
    || hasCategory(categories, "search")
    || hasCategory(categories, "appGrid")

  return {
    ok: appliedAnything,
    error: appliedAnything ? "" : "no_matching_targets",
    cfg: next,
    barPosition: nextBarPosition,
    dockEnabledChanged: prevDockEnabled !== next.dockEnabled,
    nextDockEnabled: next.dockEnabled,
    appliedCategories: categories,
    touchedTargets: touchedTargets,
    missingTargets: missingTargets
  }
}

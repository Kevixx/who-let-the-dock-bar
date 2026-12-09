// Pure state and matching helpers for the bar-embedded app dock.
// Mirrors Omarchy's dock matching rules so pins, terminal apps, web apps,
// minimized windows, and click behavior stay consistent with `omarchy dock`.

var MINIMIZED_WORKSPACE = "special:minimized"

var STAND_INS = [
  { id: "omarchy-terminal", category: "TerminalEmulator" },
  { id: "omarchy-browser", category: "WebBrowser" }
]

function normalizeId(value) {
  var id = String(value || "").trim()
  if (id.slice(-8) === ".desktop") id = id.slice(0, -8)
  return id
}

function pinnedIds(dockConfig, defaultsConfig) {
  var source = dockConfig && Array.isArray(dockConfig.pinned) ? dockConfig.pinned
    : (defaultsConfig && Array.isArray(defaultsConfig.pinned) ? defaultsConfig.pinned : [])
  var ids = []
  for (var i = 0; i < source.length; i++) {
    var id = normalizeId(source[i])
    if (id && ids.indexOf(id) === -1) ids.push(id)
  }
  return ids
}

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

function isDockWindow(window) {
  if (!window || !window.key) return false
  if (window.minimized === true) return true
  return window.hasEntry === true && window.workspaceId >= 1
}

function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.omarchy.") !== 0) return ""
  var command = id.slice("org.omarchy.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    if (list[j].runInTerminal && program.slice(program.lastIndexOf("/") + 1) === command) return list[j].id
  }
  return ""
}

function webAppEntryId(appId, entries) {
  var id = String(appId || "")
  var end = id.indexOf("__")
  if (id.indexOf("chrome-") !== 0 || end <= "chrome-".length) return ""
  var host = id.slice(0, end + 2)
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (String(list[i].startupClass || "").indexOf(host) === 0) return list[i].id
  }
  return ""
}

function iconCandidates(entryIcon, key) {
  var icon = String(entryIcon || "").trim()
  if (icon) return [icon]
  var id = String(key || "").trim()
  if (!id) return []
  var names = [id]
  if (id.indexOf("org.omarchy.") === 0) {
    var suffix = id.slice("org.omarchy.".length)
    if (suffix && suffix !== "omarchy") names.push(suffix)
    names.push("omarchy")
  } else if (id.toLowerCase() === "omarchy" && id !== "omarchy") {
    names.push("omarchy")
  }
  return names
}

function standInKey(key, categories, pinned) {
  var pins = pinned || []
  if (pins.indexOf(key) >= 0) return key
  for (var i = 0; i < STAND_INS.length; i++) {
    var standIn = STAND_INS[i]
    if (key !== standIn.id && pins.indexOf(standIn.id) >= 0 && (categories || []).indexOf(standIn.category) >= 0)
      return standIn.id
  }
  return key
}

function buildItems(pinned, windows, showRunning) {
  var includeUnpinned = showRunning !== false
  var items = []
  var byKey = {}

  function itemFor(key, isPinned) {
    if (!byKey[key]) {
      byKey[key] = { key: key, pinned: isPinned, windows: [] }
      items.push(byKey[key])
    }
    return byKey[key]
  }

  for (var i = 0; i < (pinned || []).length; i++) {
    if (pinned[i]) itemFor(pinned[i], true)
  }

  for (var j = 0; j < (windows || []).length; j++) {
    var window = windows[j]
    if (!isDockWindow(window)) continue
    if (byKey[window.key]) byKey[window.key].windows.push(window)
    else if (includeUnpinned) itemFor(window.key, false).windows.push(window)
  }

  return items
}

function orderItems(items, order) {
  var byKey = {}
  for (var i = 0; i < (items || []).length; i++) byKey[items[i].key] = items[i]
  var result = []
  var placed = {}
  for (var j = 0; j < (order || []).length; j++) {
    var key = order[j]
    if (byKey[key] && !placed[key]) {
      result.push(byKey[key])
      placed[key] = true
    }
  }
  for (var k = 0; k < (items || []).length; k++) {
    if (!placed[items[k].key]) result.push(items[k])
  }
  return result
}

function orderKeepsPins(order, pins) {
  var items = (pins || []).map(function(key) { return { key: key } })
  var shown = orderItems(items, order)
  for (var i = 0; i < shown.length; i++) {
    if (shown[i].key !== pins[i]) return false
  }
  return true
}

function orderWithKeyAt(order, key, index) {
  var keys = (order || []).filter(function(other) { return other !== key })
  keys.splice(Math.max(0, Math.min(keys.length, index)), 0, key)
  return keys
}

function pinsInOrder(order, pinned, allPinned) {
  var result = (order || []).filter(function(key) { return pinned[key] === true })
  for (var i = 0; i < (allPinned || []).length; i++) {
    if (result.indexOf(allPinned[i]) === -1 && (order || []).indexOf(allPinned[i]) === -1) result.push(allPinned[i])
  }
  return result
}

// Target slot index while dragging an existing icon along the dock strip.
function dropIndex(fromIndex, offset, slotSize, count) {
  if (count <= 0 || !(slotSize > 0)) return fromIndex
  var target = fromIndex + Math.round(offset / slotSize)
  return Math.max(0, Math.min(count - 1, target))
}

// Target insertion index while dragging an external app from the Apps grid.
// Hysteresis-stable: while a gap is open at `currentInsertIndex`, hovering
// anywhere inside that opened slot keeps the same index without oscillating.
function externalInsertIndex(along, first, slotSize, count, currentInsertIndex) {
  if (count <= 0 || !(slotSize > 0)) return 0
  var current = typeof currentInsertIndex === "number" ? currentInsertIndex : -1
  var idx
  if (current >= 0 && current <= count) {
    var gapStart = first + current * slotSize
    var gapEnd = gapStart + slotSize
    if (along >= gapStart && along <= gapEnd) return current
    if (along < gapStart) idx = Math.round((along - first) / slotSize)
    else idx = Math.round((along - first - slotSize) / slotSize)
  } else {
    idx = Math.round((along - first) / slotSize)
  }
  return Math.max(0, Math.min(count, idx))
}

function clampScroll(offset, contentExtent, viewportExtent) {
  var maxScroll = Math.max(0, Number(contentExtent || 0) - Number(viewportExtent || 0))
  var value = Number(offset || 0)
  if (!isFinite(value) || value < 0) return 0
  if (value > maxScroll) return maxScroll
  return value
}

function scrollbarGeometry(scrollOffset, contentExtent, viewportExtent, trackLength, minThumbLength) {
  var content = Math.max(0, Number(contentExtent || 0))
  var viewport = Math.max(0, Number(viewportExtent || 0))
  var maxScroll = Math.max(0, content - viewport)
  var scrollable = maxScroll > 1 && content > 0 && viewport > 0
  var track = Math.max(0, Number(trackLength || 0))
  var minThumb = Math.max(8, Number(minThumbLength || 20))
  if (!scrollable || track <= 0) {
    return { scrollable: false, maxScroll: 0, thumbLength: 0, thumbPos: 0, maxThumbTravel: 0 }
  }
  var ratio = Math.min(1, viewport / content)
  var thumbLength = Math.min(track, Math.max(minThumb, Math.round(track * ratio)))
  var maxThumbTravel = Math.max(0, track - thumbLength)
  var clamped = clampScroll(scrollOffset, content, viewport)
  var thumbPos = maxThumbTravel > 0 ? Math.round((clamped / maxScroll) * maxThumbTravel) : 0
  return {
    scrollable: true,
    maxScroll: maxScroll,
    thumbLength: thumbLength,
    thumbPos: thumbPos,
    maxThumbTravel: maxThumbTravel
  }
}

function scrollOffsetFromThumb(thumbPos, maxThumbTravel, maxScroll) {
  var travel = Number(maxThumbTravel || 0)
  var limit = Math.max(0, Number(maxScroll || 0))
  if (!(travel > 0) || !(limit > 0)) return 0
  var clampedPos = Math.max(0, Math.min(travel, Number(thumbPos || 0)))
  return (clampedPos / travel) * limit
}

function pickWindow(windows, workspaceId) {
  var list = windows || []
  if (list.length === 0) return -1

  function rank(window) {
    if (window.minimized) return 1
    return window.workspaceId === workspaceId ? 0 : 2
  }

  var order = list.map(function(window, index) { return index })
  order.sort(function(a, b) { return rank(list[a]) - rank(list[b]) || a - b })

  for (var i = 0; i < order.length; i++) {
    if (list[order[i]].activated) return order[(i + 1) % order.length]
  }
  return order[0]
}

function pickClickWindow(mode, windows, workspaceId) {
  var list = windows || []
  if (mode !== "new" && mode !== "workspace") return pickWindow(list, workspaceId)

  var candidates = []
  for (var i = 0; i < list.length; i++) {
    if (list[i].minimized || (mode === "workspace" && list[i].workspaceId === workspaceId)) candidates.push(i)
  }
  var picked = pickWindow(candidates.map(function(index) { return list[index] }), workspaceId)
  return picked < 0 ? -1 : candidates[picked]
}

// Neutralize markup-shaped characters and bound length before passing dynamic
// desktop entry names to shared tooltip sinks.
function safePlainText(value, maxLen) {
  var limit = maxLen > 0 ? maxLen : 80
  var cleaned = String(value || "")
    .replace(/[\r\n\t]+/g, " ")
    .replace(/[<>]/g, "")
    .replace(/\s+/g, " ")
    .trim()
  if (cleaned.length > limit) cleaned = cleaned.slice(0, limit - 1) + "…"
  return cleaned
}

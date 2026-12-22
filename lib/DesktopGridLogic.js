// Pure domain logic for the Wallpaper App Screen (phone-style desktop app grid).
// Handles compact ordered layout, drag-to-reorder shifting, pagination, coordinate
// hit-testing, edge auto-scroll detection, and responsive screen geometry math.
// Zero Qt/QML dependencies so every rule is fast to unit-test in Node.js.

var SCROLL_DIRECTIONS = ["horizontal", "vertical"]
var TILE_STYLES = ["clean", "glass", "iconOnly"]

function normalizeAppId(raw) {
  var s = String(raw || "").trim().toLowerCase()
  if (!s) return ""
  s = s.replace(/[\x00-\x1f\x7f]/g, "")
  if (s.slice(-8) === ".desktop") s = s.slice(0, -8)
  return s
}

function clamp(value, min, max) {
  var n = Number(value)
  if (!isFinite(n)) return min
  if (n < min) return min
  if (n > max) return max
  return n
}

function clampInt(value, min, max, fallback) {
  var n = Number(value)
  if (!isFinite(n)) return fallback
  var res = Math.round(clamp(n, min, max))
  return res === 0 ? 0 : res
}

function entrySortName(item) {
  if (!item) return ""
  return String(item.name || (item.entry && item.entry.name) || item.id || "").trim().toLowerCase()
}

// Reconciles the persisted custom app order against currently installed desktop apps:
//   1. Keeps every still-installed app in its saved custom slot order (no empty gaps).
//   2. Appends newly installed apps at the end in alphabetical order.
//   3. Deduplicates by normalized ID.
function reconcileAppOrder(savedOrder, installedApps) {
  var apps = Array.isArray(installedApps) ? installedApps : []
  var byId = {}
  var uniqueInstalled = []

  for (var i = 0; i < apps.length; i++) {
    var item = apps[i]
    if (!item) continue
    var rawId = item.id !== undefined ? item.id : (item.entry && item.entry.id)
    var id = normalizeAppId(rawId)
    if (!id || byId[id]) continue
    var normalized = {
      id: id,
      rawId: String(rawId || ""),
      name: String(item.name || (item.entry && item.entry.name) || rawId || id),
      entry: item.entry !== undefined ? item.entry : item
    }
    byId[id] = normalized
    uniqueInstalled.push(normalized)
  }

  var orderedApps = []
  var orderedIds = []
  var placed = {}

  if (Array.isArray(savedOrder)) {
    for (var j = 0; j < savedOrder.length; j++) {
      var savedId = normalizeAppId(savedOrder[j])
      if (!savedId || placed[savedId] || !byId[savedId]) continue
      placed[savedId] = true
      orderedApps.push(byId[savedId])
      orderedIds.push(savedId)
    }
  }

  var remaining = []
  for (var k = 0; k < uniqueInstalled.length; k++) {
    if (!placed[uniqueInstalled[k].id]) remaining.push(uniqueInstalled[k])
  }
  remaining.sort(function(a, b) {
    var na = entrySortName(a)
    var nb = entrySortName(b)
    if (na < nb) return -1
    if (na > nb) return 1
    return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)
  })

  for (var r = 0; r < remaining.length; r++) {
    orderedApps.push(remaining[r])
    orderedIds.push(remaining[r].id)
  }

  return {
    orderedApps: orderedApps,
    orderedIds: orderedIds
  }
}

// Builds a lookup map `{ appId -> compactIndex }` for O(1) slot positioning.
function indexMapFromOrder(orderIds) {
  var map = {}
  var list = Array.isArray(orderIds) ? orderIds : []
  for (var i = 0; i < list.length; i++) {
    var id = normalizeAppId(list[i])
    if (id && map[id] === undefined) map[id] = i
  }
  return map
}

// Compact ordered reorder: removes the item at `fromIndex` and inserts it at `toIndex`,
// shifting intermediate apps with zero empty gaps. Returns a new array.
function moveAppInOrder(orderIds, fromIndex, toIndex) {
  var list = Array.isArray(orderIds) ? orderIds.slice() : []
  var len = list.length
  if (len <= 1) return list
  var from = clampInt(fromIndex, 0, len - 1, -1)
  var to = clampInt(toIndex, 0, len - 1, -1)
  if (from < 0 || to < 0 || from === to) return list
  var moved = list.splice(from, 1)[0]
  list.splice(to, 0, moved)
  return list
}

// Computes responsive grid geometry for a screen from percentage margins and grid settings.
function computeGridMetrics(screenWidth, screenHeight, cfg) {
  var w = Math.max(320, Math.round(Number(screenWidth) || 1920))
  var h = Math.max(240, Math.round(Number(screenHeight) || 1080))
  var c = cfg && typeof cfg === "object" ? cfg : {}

  var columns = clampInt(c.desktopAppsColumns, 2, 16, 6)
  var rows = clampInt(c.desktopAppsRows, 2, 10, 4)
  var tileStyle = TILE_STYLES.indexOf(String(c.desktopAppsTileStyle || "")) !== -1
    ? String(c.desktopAppsTileStyle)
    : "clean"
  var iconPct = clamp(c.desktopAppsIconSizePercent !== undefined ? c.desktopAppsIconSizePercent : 5.2, 2.0, 14.0)

  var marginTop = Math.round(h * clamp(c.desktopAppsMarginTopPercent !== undefined ? c.desktopAppsMarginTopPercent : 7.0, 0.0, 40.0) / 100)
  var marginBottom = Math.round(h * clamp(c.desktopAppsMarginBottomPercent !== undefined ? c.desktopAppsMarginBottomPercent : 7.0, 0.0, 40.0) / 100)
  var marginLeft = Math.round(w * clamp(c.desktopAppsMarginLeftPercent !== undefined ? c.desktopAppsMarginLeftPercent : 6.0, 0.0, 40.0) / 100)
  var marginRight = Math.round(w * clamp(c.desktopAppsMarginRightPercent !== undefined ? c.desktopAppsMarginRightPercent : 6.0, 0.0, 40.0) / 100)

  // Guarantee a usable minimum viewport even with aggressive user margins.
  if (marginLeft + marginRight > w - 160) {
    var scaleX = Math.max(0, (w - 160) / Math.max(1, marginLeft + marginRight))
    marginLeft = Math.floor(marginLeft * scaleX)
    marginRight = Math.floor(marginRight * scaleX)
  }
  if (marginTop + marginBottom > h - 160) {
    var scaleY = Math.max(0, (h - 160) / Math.max(1, marginTop + marginBottom))
    marginTop = Math.floor(marginTop * scaleY)
    marginBottom = Math.floor(marginBottom * scaleY)
  }

  var usableWidth = Math.max(160, w - marginLeft - marginRight)
  var usableHeight = Math.max(160, h - marginTop - marginBottom)
  var shortSide = Math.min(w, h)

  var scrollDirection = c.desktopAppsScrollDirection === "vertical" ? "vertical" : "horizontal"
  var searchEnabled = c.desktopAppsSearchEnabled === true
  var searchPosition = c.desktopAppsSearchPosition === "bottom" ? "bottom" : "top"
  var scrollbarPosition = c.desktopAppsScrollbarPosition === "left" ? "left" : "right"
  var pageIndicatorPosition = c.desktopAppsPageIndicatorPosition === "top" ? "top" : "bottom"
  var searchBarHeight = searchEnabled ? clampInt(Math.round(shortSide * 0.042), 34, 48, 40) : 0
  var searchBarGap = searchEnabled ? clampInt(Math.round(shortSide * 0.016), 10, 22, 16) : 0
  var searchTopOffsetPct = clamp(
    c.desktopAppsSearchTopOffsetPercent !== undefined ? c.desktopAppsSearchTopOffsetPercent : 3.5,
    0.0,
    40.0
  )
  var searchOffsetPx = Math.round(h * searchTopOffsetPct / 100)
  var searchBarY = 0
  var gridTopFloor = marginTop
  var gridBottomCeiling = h - marginBottom

  if (searchEnabled) {
    if (searchPosition === "bottom") {
      searchBarY = Math.max(8, Math.min(h - searchBarHeight, h - searchBarHeight - searchOffsetPx))
      gridBottomCeiling = Math.min(gridBottomCeiling, searchBarY - searchBarGap)
    } else {
      searchBarY = Math.min(Math.max(0, h - searchBarHeight - 8), searchOffsetPx)
      gridTopFloor = Math.max(gridTopFloor, searchBarY + searchBarHeight + searchBarGap)
    }
  }

  var pageIndicatorReserve = scrollDirection === "horizontal" ? 30 : 0
  if (scrollDirection === "horizontal") {
    if (pageIndicatorPosition === "top") {
      var topDotsFloor = (searchEnabled && searchPosition === "top")
        ? (searchBarY + searchBarHeight + searchBarGap + pageIndicatorReserve)
        : (pageIndicatorReserve + 8)
      gridTopFloor = Math.max(gridTopFloor, topDotsFloor)
    } else if (searchEnabled && searchPosition === "bottom") {
      gridBottomCeiling = Math.min(gridBottomCeiling, searchBarY - searchBarGap - pageIndicatorReserve)
    }
  }

  var gridUsableHeight = Math.max(112, gridBottomCeiling - gridTopFloor)

  var cellWidth = Math.max(48, Math.floor(usableWidth / columns))
  var cellHeight = Math.max(56, Math.floor(gridUsableHeight / rows))
  var gridWidth = cellWidth * columns
  var gridHeight = cellHeight * rows
  var gridOffsetX = marginLeft + Math.round((usableWidth - gridWidth) / 2)
  var gridOffsetY = gridTopFloor + Math.round(Math.max(0, gridUsableHeight - gridHeight) / 2)
  var searchBarWidth = searchEnabled
    ? Math.max(180, Math.min(gridWidth, Math.min(440, Math.round(gridWidth * 0.42))))
    : 0
  var searchBarX = searchEnabled
    ? (gridOffsetX + Math.round((gridWidth - searchBarWidth) / 2))
    : 0

  var rawIconSize = Math.round(shortSide * iconPct / 100)
  var cellMinSide = Math.min(cellWidth, cellHeight)
  var labelReserve = tileStyle === "iconOnly" ? 8 : Math.max(26, Math.round(cellMinSide * 0.28))
  var maxIconByCell = Math.max(20, Math.min(
    Math.floor(cellMinSide * 0.68),
    Math.floor((cellMinSide - labelReserve) * 0.82)
  ))
  var iconSize = Math.max(20, Math.min(rawIconSize, maxIconByCell))

  // Individual app focus/hover tile box is always a square sized snugly around
  // the icon (+ optional label) using the user's configurable tile margin/padding
  // percentage, clamped to the cell's shorter side so it never overflows.
  var tilePadPct = clamp(
    c.desktopAppsTilePaddingPercent !== undefined ? c.desktopAppsTilePaddingPercent : 28.0,
    0.0,
    300.0
  )
  var tilePadding = Math.round(iconSize * tilePadPct / 100)
  var maxTileSide = Math.max(iconSize, cellMinSide - 6)
  var baseLabelH = tileStyle === "iconOnly"
    ? 0
    : Math.min(Math.max(26, Math.round(iconSize * 0.56)), Math.max(0, maxTileSide - iconSize))
  var minContentSide = tileStyle === "iconOnly"
    ? (iconSize + 4)
    : Math.max(Math.round(iconSize * 1.35), iconSize + baseLabelH + 4)
  var tileSide = Math.min(maxTileSide, Math.max(minContentSide, iconSize + baseLabelH + tilePadding * 2))
  var tileWidth = tileSide
  var tileHeight = tileSide

  return {
    screenWidth: w,
    screenHeight: h,
    marginTop: marginTop,
    marginBottom: marginBottom,
    marginLeft: marginLeft,
    marginRight: marginRight,
    usableWidth: usableWidth,
    usableHeight: usableHeight,
    gridOffsetX: gridOffsetX,
    gridOffsetY: gridOffsetY,
    gridWidth: gridWidth,
    gridHeight: gridHeight,
    searchEnabled: searchEnabled,
    searchPosition: searchPosition,
    scrollbarPosition: scrollbarPosition,
    pageIndicatorPosition: pageIndicatorPosition,
    searchBarX: searchBarX,
    searchBarY: searchBarY,
    searchBarWidth: searchBarWidth,
    searchBarHeight: searchBarHeight,
    searchBarGap: searchBarGap,
    columns: columns,
    rows: rows,
    pageCapacity: columns * rows,
    cellWidth: cellWidth,
    cellHeight: cellHeight,
    iconSize: iconSize,
    tilePadding: tilePadding,
    tileWidth: tileWidth,
    tileHeight: tileHeight
  }
}

function computePageCount(totalCount, columns, rows) {
  var cap = Math.max(1, Math.floor(Number(columns) || 1) * Math.floor(Number(rows) || 1))
  var total = Math.max(0, Math.floor(Number(totalCount) || 0))
  return Math.max(1, Math.ceil(total / cap))
}

function computeVerticalContentHeight(totalCount, metrics) {
  var m = metrics || {}
  var cols = Math.max(1, Math.floor(Number(m.columns) || 1))
  var cellH = Math.max(1, Math.floor(Number(m.cellHeight) || 1))
  var gridH = Math.max(cellH, Math.floor(Number(m.gridHeight) || cellH))
  var total = Math.max(0, Math.floor(Number(totalCount) || 0))
  var totalRows = Math.max(1, Math.ceil(total / cols))
  return Math.max(gridH, totalRows * cellH)
}

// Returns the pixel position of compact slot `slotIndex` inside the scrollable canvas.
function slotPosition(slotIndex, metrics, scrollDirection) {
  var m = metrics || {}
  var cols = Math.max(1, m.columns || 1)
  var cap = Math.max(1, m.pageCapacity || cols)
  var idx = Math.max(0, Math.floor(Number(slotIndex) || 0))
  var vertical = String(scrollDirection || "horizontal") === "vertical"

  if (vertical) {
    var vCol = idx % cols
    var vRow = Math.floor(idx / cols)
    return {
      x: vCol * m.cellWidth,
      y: vRow * m.cellHeight,
      page: 0,
      col: vCol,
      row: vRow
    }
  }

  var page = Math.floor(idx / cap)
  var inPage = idx % cap
  var col = inPage % cols
  var row = Math.floor(inPage / cols)
  return {
    x: page * m.gridWidth + col * m.cellWidth,
    y: row * m.cellHeight,
    page: page,
    col: col,
    row: row
  }
}

// Maps a pointer coordinate `(localX, localY)` relative to the grid viewport into
// the clamped compact slot index `0 .. totalCount - 1`.
function slotIndexAtPoint(localX, localY, metrics, scrollDirection, currentPage, scrollOffsetY, totalCount) {
  var total = Math.max(0, Math.floor(Number(totalCount) || 0))
  if (total <= 0) return -1
  var m = metrics || {}
  var cols = Math.max(1, m.columns || 1)
  var rows = Math.max(1, m.rows || 1)
  var cellW = Math.max(1, m.cellWidth || 1)
  var cellH = Math.max(1, m.cellHeight || 1)
  var vertical = String(scrollDirection || "horizontal") === "vertical"

  var col = clampInt(Math.floor(Number(localX) / cellW), 0, cols - 1, 0)
  if (vertical) {
    var effY = Math.max(0, Number(localY) + Math.max(0, Number(scrollOffsetY) || 0))
    var vRow = Math.max(0, Math.floor(effY / cellH))
    return clampInt(vRow * cols + col, 0, total - 1, total - 1)
  }

  var page = Math.max(0, Math.floor(Number(currentPage) || 0))
  var hRow = clampInt(Math.floor(Number(localY) / cellH), 0, rows - 1, 0)
  var idx = page * (cols * rows) + hRow * cols + col
  return clampInt(idx, 0, total - 1, total - 1)
}

// Detects whether a dragged icon is held near the leading/trailing scroll edge.
// Returns -1 (prev page / scroll up), +1 (next page / scroll down), or 0.
function edgeAutoScrollDirection(localX, localY, viewportWidth, viewportHeight, scrollDirection, edgeZonePx) {
  var zone = Math.max(24, Number(edgeZonePx) || 64)
  var vertical = String(scrollDirection || "horizontal") === "vertical"
  if (vertical) {
    var h = Math.max(1, Number(viewportHeight) || 1)
    if (localY < zone) return -1
    if (localY > h - zone) return 1
    return 0
  }
  var w = Math.max(1, Number(viewportWidth) || 1)
  if (localX < zone) return -1
  if (localX > w - zone) return 1
  return 0
}

function pageFromContentX(contentX, pageWidth, pageCount) {
  var pw = Math.max(1, Number(pageWidth) || 1)
  var count = Math.max(1, Math.floor(Number(pageCount) || 1))
  return clampInt(Math.round((Number(contentX) || 0) / pw), 0, count - 1, 0)
}

// Filters and ranks installed apps for live Wallpaper App Grid filtering while
// the multifunctional search bar is open. Uses `scoreFn(entry, query)` (e.g.
// AppSearch.fuzzyScore), breaking ties by the user's custom slot index, then name.
function filterAppOrder(installedApps, slotIndexMap, query, scoreFn) {
  var apps = Array.isArray(installedApps) ? installedApps : []
  var slots = slotIndexMap && typeof slotIndexMap === "object" ? slotIndexMap : {}
  var q = String(query || "").trim()
  var scored = []

  for (var i = 0; i < apps.length; i++) {
    var item = apps[i]
    if (!item || !item.id) continue
    var id = normalizeAppId(item.id)
    if (!id) continue
    var orderIdx = slots[id] !== undefined ? Number(slots[id]) : (1000000 + i)
    var score = 0
    if (q.length > 0) {
      if (typeof scoreFn === "function") {
        score = Number(scoreFn(item.entry !== undefined ? item.entry : item, q))
      } else {
        var name = entrySortName(item)
        var pos = name.indexOf(q.toLowerCase())
        score = pos >= 0 ? (pos === 0 ? 10000 - name.length : 8000 - pos) : -1
      }
      if (!isFinite(score) || score < 0) continue
    }
    scored.push({
      id: id,
      score: score,
      orderIdx: orderIdx,
      name: entrySortName(item)
    })
  }

  scored.sort(function(a, b) {
    if (q.length > 0 && a.score !== b.score) return b.score - a.score
    if (a.orderIdx !== b.orderIdx) return a.orderIdx - b.orderIdx
    return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)
  })

  var ids = []
  for (var j = 0; j < scored.length; j++) ids.push(scored[j].id)
  return ids
}

// Hit-tests a screen-coordinate click `(screenX, screenY)` against the visible
// app tile cards (using each cell's centered tileWidth x tileHeight box).
// Returns the matching slot index `0 .. totalCount - 1`, or -1 on empty space.
function hitTestTileIndex(screenX, screenY, metrics, scrollDirection, contentX, contentY, verticalTopPad, vpX, vpY, vpWidth, vpHeight, totalCount) {
  var total = Math.max(0, Math.floor(Number(totalCount) || 0))
  if (total <= 0 || !metrics) return -1
  var sx = Number(screenX)
  var sy = Number(screenY)
  if (!isFinite(sx) || !isFinite(sy)) return -1
  if (sx < vpX || sx > vpX + vpWidth || sy < vpY || sy > vpY + vpHeight) return -1

  var cols = Math.max(1, metrics.columns || 1)
  var rows = Math.max(1, metrics.rows || 1)
  var cellW = Math.max(1, metrics.cellWidth || 1)
  var cellH = Math.max(1, metrics.cellHeight || 1)
  var tileW = Math.max(1, metrics.tileWidth || cellW)
  var tileH = Math.max(1, metrics.tileHeight || cellH)
  var vertical = String(scrollDirection || "horizontal") === "vertical"
  var cx = Number(contentX) || 0
  var cy = Number(contentY) || 0
  var topPad = Number(verticalTopPad) || 0

  var canvasX = (sx - vpX) + cx
  var canvasY = (sy - vpY) + cy - topPad
  if (canvasX < 0 || canvasY < 0) return -1

  var idx = -1
  if (vertical) {
    var vCol = Math.floor(canvasX / cellW)
    var vRow = Math.floor(canvasY / cellH)
    if (vCol < 0 || vCol >= cols || vRow < 0) return -1
    idx = vRow * cols + vCol
  } else {
    var gridW = Math.max(1, metrics.gridWidth || (cols * cellW))
    var page = Math.floor(canvasX / gridW)
    var inPageX = canvasX - page * gridW
    var hCol = Math.floor(inPageX / cellW)
    var hRow = Math.floor(canvasY / cellH)
    if (page < 0 || hCol < 0 || hCol >= cols || hRow < 0 || hRow >= rows) return -1
    idx = page * (cols * rows) + hRow * cols + hCol
  }
  if (idx < 0 || idx >= total) return -1

  var pos = slotPosition(idx, metrics, scrollDirection)
  var tileLeft = pos.x + (cellW - tileW) / 2
  var tileTop = pos.y + (cellH - tileH) / 2
  if (canvasX < tileLeft || canvasX > tileLeft + tileW || canvasY < tileTop || canvasY > tileTop + tileH) {
    return -1
  }
  return idx
}

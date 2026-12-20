import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/ConfigStore.js" as ConfigStore
import "../lib/DockLogic.js" as DockLogic

// Embedded app dock strip rendered inside Nav Bar.
// Syncs pinned apps with Omarchy's native `dock.pinned` config in shell.json,
// shows running/minimized apps with focus indicators, and supports both
// horizontal and vertical bars.
Item {
  id: root

  property var bar: null
  property bool vertical: false
  property int barSize: 34
  property real iconScale: 0.62
  property real iconGapPercent: 35
  property bool showRunning: true
  property bool showAppsButton: true
  property bool dockEnabled: false
  property real maxAlongExtent: 0

  readonly property string home: Quickshell.env("HOME")
  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property string userIconsPath: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/icons/"
  readonly property color barForeground: root.bar ? root.bar.barForeground : Commons.Color.bar.text

  readonly property var iconMetrics: ConfigStore.resolveDockIconMetrics(
    { dockIconScale: root.iconScale, dockIconGapPercent: root.iconGapPercent },
    root.barSize
  )
  readonly property int iconSize: iconMetrics.iconSize
  readonly property int iconGap: iconMetrics.iconGap
  readonly property int slotAlong: Math.max(Style.space(12), iconMetrics.slotAlong)
  readonly property real appsButtonExtent: root.showAppsButton ? root.slotAlong : 0
  readonly property real minVisibleExtent: root.appsButtonExtent + root.slotAlong

  // Drag-to-reorder and external drag-in state (matching Omarchy's native dock).
  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  property bool animateShifts: true
  property bool hoverStale: false
  property point dropPoint
  property int insertIndex: -1
  property bool pendingModelSync: false

  // Scroll state when apps exceed the available bar budget (bar thickness stays unchanged).
  property real scrollOffset: 0
  property bool animateScroll: true
  property bool scrollbarDragging: false
  property int edgeScrollDir: 0
  property real lastDragAlong: 0
  property real lastDragAcross: 0

  readonly property int appSlotCount: itemModel.count + (root.insertIndex >= 0 ? 1 : 0)
  readonly property int slotCount: appSlotCount + (root.showAppsButton ? 1 : 0)
  readonly property bool hasApps: root.dockEnabled && slotCount > 0

  readonly property real appsContentExtent: appSlotCount * root.slotAlong
  readonly property real maxAppsExtent: root.maxAlongExtent > 0
    ? Math.max(root.slotAlong, root.maxAlongExtent - root.appsButtonExtent)
    : appsContentExtent
  readonly property real appsViewportExtent: Math.min(appsContentExtent, maxAppsExtent)
  readonly property real maxScroll: Math.max(0, appsContentExtent - appsViewportExtent)
  readonly property bool scrollable: maxScroll > 1
  readonly property bool dockHovered: dockHoverHandler.hovered || root.scrollbarDragging
  readonly property bool busy: root.dragging || root.scrollbarDragging

  readonly property real alongExtent: hasApps ? (root.appsButtonExtent + root.appsViewportExtent) : 0

  Behavior on scrollOffset {
    enabled: root.animateScroll && !root.scrollbarDragging && root.edgeScrollDir === 0
    NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
  }

  onMaxScrollChanged: {
    if (root.scrollOffset > root.maxScroll) root.setScrollImmediate(root.maxScroll)
    if (!root.scrollable) root.edgeScrollDir = 0
  }

  visible: hasApps
  implicitWidth: hasApps ? (root.vertical ? root.barSize : Math.round(root.alongExtent)) : 0
  implicitHeight: hasApps ? (root.vertical ? Math.round(root.alongExtent) : root.barSize) : 0
  width: implicitWidth
  height: implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  // --- Shell config & pinned apps sync ---

  property var userDockConfig: ({})
  property var defaultDockConfig: ({})
  property var order: []
  property var pendingPins: null

  function parseDockSection(raw) {
    try {
      const parsed = JSON.parse(String(raw || ""))
      if (parsed && parsed.dock && typeof parsed.dock === "object") return parsed.dock
    } catch (e) {}
    return ({})
  }

  function applyConfigUpdate() {
    const saved = DockLogic.pinnedIds(root.userDockConfig, root.defaultDockConfig)
    if (!root.pendingPins && !DockLogic.orderKeepsPins(root.order, saved)) root.order = []
    root.pendingPins = null
  }

  FileView {
    id: userShellConfigFile
    path: root.home + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.userDockConfig = root.parseDockSection(text())
      root.applyConfigUpdate()
    }
    onLoadFailed: {
      root.userDockConfig = ({})
      root.applyConfigUpdate()
    }
  }

  FileView {
    id: defaultShellConfigFile
    path: root.omarchyPath + "/config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.defaultDockConfig = root.parseDockSection(text())
      root.applyConfigUpdate()
    }
    onLoadFailed: root.defaultDockConfig = ({})
  }

  // --- Theme-aware icon index & X-Omarchy-Dock-Click metadata ---

  property var iconIndex: ({})
  property var pendingIconIndex: ({})
  property bool iconRescanQueued: false
  property int themeRevision: 0
  property string lastLinksRevision: ""
  property bool iconsRevisionInitialized: false

  property var dockClickModes: ({})
  property var desktopHiddenEntryIds: ({})
  property bool desktopScanQueued: false
  signal desktopEntriesRefreshed()

  function iconIndexScanCommand() {
    return [
      'dirs=("$HOME/.icons" "${XDG_DATA_HOME:-$HOME/.local/share}/icons");',
      'IFS=":" read -ra xdg_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}";',
      'for d in "${xdg_dirs[@]}"; do [[ -n $d ]] && dirs+=("$d/icons"); done;',
      '{',
      '  for base in "${dirs[@]}"; do',
      '    [[ -d $base ]] && find "$base" \\( \\( -path "*/apps/*" -o -path "*/devices/*" \\) \\( -name "*.svg" -o -name "*.png" \\) -o \\( -path "*/mimetypes/*" -name "application-x-executable.png" \\) \\) 2>/dev/null;',
      '    echo;',
      '  done;',
      '  find /usr/share/pixmaps -maxdepth 1 \\( -name "*.svg" -o -name "*.png" \\) 2>/dev/null;',
      '} | awk \'',
      '!length { dir++; next }',
      '{',
      '  name = $0; sub(/^.*\\//, "", name); sub(/\\.[^.]+$/, "", name);',
      '  if (!length(name)) next;',
      '  is_png = !/\\.svg$/;',
      '  tier = ($0 ~ /\\/(Adwaita|AdwaitaLegacy|hicolor)\\//) ? 0 : ($0 ~ /\\/HighContrast\\//) ? 2 : 1;',
      '  sz = is_png && match($0, /\\/[0-9]+x[0-9]+[@\\/]/) ? substr($0, RSTART + 1) + 0 : 0;',
      '  if (!(name in best)) {',
      '    order[++count] = name;',
      '    best[name] = $0; best_png[name] = is_png; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = sz;',
      '  } else if (!is_png) {',
      '    if (best_png[name] || (dir == best_dir[name] && tier < best_tier[name])) { best[name] = $0; best_png[name] = 0; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = 0 }',
      '  } else if (best_png[name] && (dir < best_dir[name] || (dir == best_dir[name] && (tier < best_tier[name] || (tier == best_tier[name] && sz > best_sz[name]))))) {',
      '    best[name] = $0; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = sz;',
      '  }',
      '}',
      'END {',
      '  for (i = 1; i <= count; i++) if (!best_png[order[i]]) print best[order[i]];',
      '  for (i = 1; i <= count; i++) if (best_png[order[i]]) print best[order[i]];',
      '}\''
    ].join(' ')
  }

  function indexIconLine(path) {
    const value = String(path || "").trim()
    if (value.length === 0) return
    const slash = value.lastIndexOf("/")
    const file = slash >= 0 ? value.slice(slash + 1) : value
    const dot = file.lastIndexOf(".")
    const name = dot > 0 ? file.slice(0, dot) : file
    if (name.length > 0 && root.pendingIconIndex[name] === undefined)
      root.pendingIconIndex[name] = value
  }

  function refreshIcons() {
    if (iconIndexScan.running) root.iconRescanQueued = true
    else iconIndexScan.running = true
  }

  function refreshDesktopEntries() {
    if (desktopEntryScan.running) root.desktopScanQueued = true
    else desktopEntryScan.running = true
  }

  function desktopEntryScanCommand() {
    const desktop = [
      Quickshell.env("XDG_CURRENT_DESKTOP"),
      Quickshell.env("XDG_SESSION_DESKTOP"),
      Quickshell.env("DESKTOP_SESSION")
    ].filter(function(v) { return String(v || "").length > 0 }).join(":")
    const script = root.omarchyPath + "/shell/services/desktop-entries.sh"
    return "if [[ -x " + Util.shellQuote(script) + " ]]; then "
      + Util.shellQuote(script) + " " + Util.shellQuote(desktop) + "; fi"
  }

  function loadDesktopEntryScan(output) {
    const modes = ({})
    const hidden = ({})
    const lines = String(output || "").split("\n")
    for (let i = 0; i < lines.length; i++) {
      const fields = lines[i].split("\t")
      if (fields[0] === "dock-click" && fields.length >= 3 && fields[2]) {
        modes[DockLogic.normalizeId(fields[2])] = fields[1]
      } else if (fields[0] === "hidden" && fields.length >= 2 && fields[1]) {
        hidden[DockLogic.normalizeId(fields[1])] = true
      }
    }
    root.dockClickModes = modes
    root.desktopHiddenEntryIds = hidden
    root.desktopEntriesRefreshed()
  }

  Process {
    id: iconIndexScan
    command: ["bash", "-c", root.iconIndexScanCommand()]
    stdout: SplitParser { onRead: function(line) { root.indexIconLine(line) } }
    onStarted: root.pendingIconIndex = ({})
    onExited: {
      root.iconIndex = root.pendingIconIndex
      if (root.iconRescanQueued) {
        root.iconRescanQueued = false
        running = true
      }
    }
  }

  QtObject {
    id: desktopScanBuffer
    property string text: ""
  }

  Process {
    id: desktopEntryScan
    command: ["bash", "-c", root.desktopEntryScanCommand()]
    stdout: SplitParser { onRead: function(line) { desktopScanBuffer.text += line + "\n" } }
    onStarted: desktopScanBuffer.text = ""
    onExited: {
      root.loadDesktopEntryScan(desktopScanBuffer.text)
      if (root.desktopScanQueued) {
        root.desktopScanQueued = false
        running = true
      }
    }
  }

  Timer {
    id: iconIndexDebounce
    interval: 750
    onTriggered: root.refreshIcons()
  }

  FileView {
    path: root.home + "/.local/state/omarchy/current/icons.revision"
    watchChanges: true
    preload: true
    printErrors: false
    onFileChanged: reload()
    onLoadFailed: root.iconsRevisionInitialized = true
    onLoaded: {
      const parts = String(text() || "").trim().split(/\s+/)
      const linksRev = parts.length >= 2 ? parts[1] : ""
      if (!root.iconsRevisionInitialized) {
        root.iconsRevisionInitialized = true
        root.lastLinksRevision = linksRev
        return
      }
      root.themeRevision++
      if (linksRev === "" || linksRev !== root.lastLinksRevision || Object.keys(root.iconIndex).length === 0) {
        root.lastLinksRevision = linksRev
        root.refreshIcons()
      }
    }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() {
      root.refreshDesktopEntries()
      iconIndexDebounce.restart()
    }
  }

  function iconSourceForCandidates(candidates) {
    const revision = root.themeRevision
    function indexedUrl(name) {
      const path = root.iconIndex && Object.prototype.hasOwnProperty.call(root.iconIndex, name) ? root.iconIndex[name] : ""
      return path ? Util.fileUrl(path) + (path.indexOf(root.userIconsPath) === 0 ? "?theme=" + revision : "") : ""
    }
    function lookup(name) {
      const value = String(name || "")
      if (value.length === 0) return ""
      if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
      if (value.charAt(0) === "/") return Util.fileUrl(value)
      const found = indexedUrl(value)
      if (found) return found
      return Quickshell.iconPath(value, true)
    }
    for (let i = 0; i < candidates.length; i++) {
      const resolved = lookup(candidates[i])
      if (resolved.length > 0) return resolved
    }
    return indexedUrl("application-x-executable") || Quickshell.iconPath("application-x-executable", true)
  }

  // --- Running windows & pinned apps model ---

  readonly property var terminalEntries: {
    const values = DesktopEntries.applications.values
    const out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  readonly property var webAppEntries: {
    const values = DesktopEntries.applications.values
    const out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    const entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    const id = DockLogic.claimingEntryId(appId, root.terminalEntries)
      || DockLogic.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  readonly property var pinnedKeys: root.pendingPins || DockLogic.pinnedIds(root.userDockConfig, root.defaultDockConfig)

  readonly property var items: {
    if (!root.dockEnabled) return []
    const appsCount = DesktopEntries.applications.values.length
    if (appsCount < 0) return []
    const pinned = root.pinnedKeys.filter(function(id) {
      return !!DesktopEntries.byId(id)
    })

    const windows = []
    const toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      const toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      const workspace = toplevels[i].workspace
      const minimized = !!workspace && DockLogic.isMinimizedWorkspace(workspace.name)
      if (toplevel.parent && !minimized) continue
      const entry = root.entryForAppId(toplevel.appId)
      windows.push({
        key: entry ? DockLogic.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }

    return DockLogic.orderItems(DockLogic.buildItems(pinned, windows, root.showRunning), root.order)
  }

  readonly property var itemsByKey: {
    const byKey = ({})
    for (let i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function displayNameFor(item) {
    if (!item) return ""
    const entry = entryFor(item)
    if (entry && entry.name) return DockLogic.safePlainText(entry.name)
    if (item.windows && item.windows.length > 0 && item.windows[0].toplevel && item.windows[0].toplevel.title)
      return DockLogic.safePlainText(item.windows[0].toplevel.title)
    return DockLogic.safePlainText(item.key)
  }

  function iconFor(item) {
    const entry = entryFor(item)
    const candidates = DockLogic.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    return root.iconSourceForCandidates(candidates)
  }

  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    if (root.dragging) {
      root.pendingModelSync = true
      return
    }
    root.pendingModelSync = false
    const keys = root.shownKeys()
    for (let i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      let found = -1
      for (let j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // --- Launch pulse feedback ---

  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    const next = ({})
    let changed = false
    const now = Date.now()
    for (const key in root.launches) {
      const launch = root.launches[key]
      const item = root.itemsByKey[key]
      const windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (changed) root.launches = next
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  // --- App actions ---

  function terminalCommand(entry) {
    if (!entry || !entry.runInTerminal) return []
    return (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
  }

  function launchEntry(entry) {
    if (!entry) return
    const id = String(entry.id || "")
    if (!id) return
    const existing = root.itemFor(id)
    if (existing) {
      const next = Object.assign({}, root.launches)
      next[id] = { at: Date.now(), windows: existing.windows.length }
      root.launches = next
    }
    const termCmd = root.terminalCommand(entry)
    if (termCmd.length > 0) {
      Util.execArgv(["omarchy-launch-tui"].concat(termCmd))
      return
    }
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
  }

  function launch(item) {
    const entry = entryFor(item)
    if (!entry) return
    const next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    const termCmd = root.terminalCommand(entry)
    if (termCmd.length > 0) {
      Util.execArgv(["omarchy-launch-tui"].concat(termCmd))
      return
    }
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", String(entry.id) + ".desktop"])
  }

  readonly property var hostMonitor: {
    const win = root.QsWindow.window
    const scr = win ? win.screen : null
    return scr ? Hyprland.monitorFor(scr) : Hyprland.focusedMonitor
  }

  function activeWorkspaceId() {
    const mon = root.hostMonitor || Hyprland.focusedMonitor
    return mon && mon.activeWorkspace ? mon.activeWorkspace.id : -1
  }

  function activate(item) {
    if (!item) return
    const workspaceId = root.activeWorkspaceId()
    const mode = root.dockClickModes[item.key] || ""
    const index = DockLogic.pickClickWindow(mode, item.windows.map(function(w) {
      return { workspaceId: w.workspaceId, minimized: w.minimized, activated: w.toplevel.activated }
    }), workspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    const addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (let i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function bringForward(window) {
    let address = String(window.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) {
      window.toplevel.activate()
      return
    }
    const target = "window = \"address:" + address + "\""
    if (window.minimized) {
      const workspace = root.activeWorkspaceId()
      if (!(workspace >= 1)) return
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  function quit(item) {
    if (!item) return
    const windows = item.windows.slice()
    for (let i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  function openApps() {
    if (root.bar && typeof root.bar.toggleAppGrid === "function") {
      root.bar.toggleAppGrid()
    }
  }

  function isPinned(key) {
    const id = DockLogic.normalizeId(key)
    return id.length > 0 && root.pinnedKeys.indexOf(id) >= 0
  }

  function settleShifts() {
    root.animateShifts = false
    Qt.callLater(function() { root.animateShifts = true })
  }

  function setScrollImmediate(nextOffset) {
    root.animateScroll = false
    root.scrollOffset = DockLogic.clampScroll(nextOffset, root.appsContentExtent, root.appsViewportExtent)
    Qt.callLater(function() { root.animateScroll = true })
  }

  function scrollByWheel(wheel) {
    if (!root.scrollable) return false
    if (root.bar && typeof root.bar.clearTooltip === "function") root.bar.clearTooltip()
    if (root.menuOpen) root.close()
    const px = wheel.pixelDelta
    if (px && (px.x !== 0 || px.y !== 0)) {
      const primary = Math.abs(px.x) > Math.abs(px.y) ? px.x : px.y
      root.setScrollImmediate(root.scrollOffset - primary * Style.touchpadScrollFactor)
      return true
    }
    const ad = wheel.angleDelta
    if (!ad || (ad.x === 0 && ad.y === 0)) return false
    const step = Math.abs(ad.x) > Math.abs(ad.y) ? ad.x : ad.y
    const pixels = -(step / 120) * root.slotAlong * 2.5
    root.scrollOffset = DockLogic.clampScroll(root.scrollOffset + pixels, root.appsContentExtent, root.appsViewportExtent)
    return true
  }

  function ensureIndexVisible(index) {
    if (!root.scrollable || index < 0) return
    const slotStart = index * root.slotAlong
    const slotEnd = slotStart + root.slotAlong
    if (slotStart < root.scrollOffset) {
      root.scrollOffset = DockLogic.clampScroll(slotStart, root.appsContentExtent, root.appsViewportExtent)
    } else if (slotEnd > root.scrollOffset + root.appsViewportExtent) {
      root.scrollOffset = DockLogic.clampScroll(slotEnd - root.appsViewportExtent, root.appsContentExtent, root.appsViewportExtent)
    }
  }

  function updateEdgeScroll(viewportAlong) {
    if (!root.scrollable) {
      root.edgeScrollDir = 0
      return
    }
    const zone = Math.min(root.slotAlong * 0.75, root.appsViewportExtent * 0.25)
    if (viewportAlong < zone && root.scrollOffset > 0) root.edgeScrollDir = -1
    else if (viewportAlong > root.appsViewportExtent - zone && root.scrollOffset < root.maxScroll) root.edgeScrollDir = 1
    else root.edgeScrollDir = 0
  }

  Timer {
    id: edgeAutoScrollTimer
    interval: 16
    repeat: true
    running: (root.dragging || root.insertIndex >= 0) && root.scrollable && root.edgeScrollDir !== 0
    onTriggered: {
      const step = root.edgeScrollDir * Math.max(4, Math.round(root.slotAlong * 0.18))
      const next = DockLogic.clampScroll(root.scrollOffset + step, root.appsContentExtent, root.appsViewportExtent)
      if (next === root.scrollOffset) {
        root.edgeScrollDir = 0
        return
      }
      root.setScrollImmediate(next)
      if (root.insertIndex >= 0) {
        root.insertIndex = root.slotIndexAt(
          root.vertical ? root.lastDragAcross : root.lastDragAlong,
          root.vertical ? root.lastDragAlong : root.lastDragAcross
        )
      } else if (root.dragging) {
        const delta = root.dragOffset + step
        const minOffset = -root.dragIndex * root.slotAlong - root.slotAlong * 0.25
        const maxOffset = (appRepeater.count - 1 - root.dragIndex) * root.slotAlong + root.slotAlong * 0.25
        root.dragOffset = Math.max(minOffset, Math.min(maxOffset, delta))
        root.dropIndex = DockLogic.dropIndex(root.dragIndex, root.dragOffset, root.slotAlong, appRepeater.count)
      }
    }
  }

  function endDrag() {
    root.edgeScrollDir = 0
    root.settleShifts()
    root.hoverStale = true
    root.dragIndex = -1
    root.dropIndex = -1
    root.dragOffset = 0
    if (root.pendingModelSync) {
      root.pendingModelSync = false
      root.syncItemModel()
    }
  }

  function moveItem(fromIndex, toIndex) {
    const keys = root.shownKeys()
    if (fromIndex !== toIndex && fromIndex >= 0 && fromIndex < keys.length) {
      root.placeAt(keys[fromIndex], toIndex)
      root.ensureIndexVisible(toIndex)
    }
  }

  function pinAt(key, index) {
    const id = DockLogic.normalizeId(key)
    if (!id) return
    const from = root.shownKeys().indexOf(id)
    const target = from >= 0 && from < index ? index - 1 : index
    root.placeAt(id, target)
    Qt.callLater(function() { root.ensureIndexVisible(target) })
  }

  function slotIndexAt(localX, localY) {
    const vpAlong = (root.vertical ? localY : localX) - root.appsButtonExtent
    const contentAlong = vpAlong + root.scrollOffset
    return DockLogic.externalInsertIndex(contentAlong, 0, root.slotAlong, itemModel.count, root.insertIndex)
  }

  function setExternalInsertAt(localX, localY) {
    root.lastDragAlong = root.vertical ? localY : localX
    root.lastDragAcross = root.vertical ? localX : localY
    root.updateEdgeScroll(root.lastDragAlong - root.appsButtonExtent)
    root.insertIndex = root.slotIndexAt(localX, localY)
  }

  function clearExternalDrag() {
    root.edgeScrollDir = 0
    root.insertIndex = -1
  }

  function savePins(pins) {
    root.pendingPins = pins
    Util.execArgv(["omarchy-dock", "pinned"].concat(pins))
  }

  function placeAt(key, index) {
    if (!key) return
    root.order = DockLogic.orderWithKeyAt(root.shownKeys(), key, index)
    const pinned = ({})
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    root.savePins(DockLogic.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.shownKeys().length)
    } else {
      root.pendingPins = root.pinnedKeys.filter(function(other) { return other !== key })
      Util.execArgv(["omarchy-dock", "unpin", key])
    }
  }

  function shiftPinned(key, delta) {
    const pins = root.pinnedKeys.slice()
    const idx = pins.indexOf(key)
    if (idx < 0) return
    const target = idx + delta
    if (target < 0 || target >= pins.length) return
    const swapped = pins[target]
    pins[target] = pins[idx]
    pins[idx] = swapped
    root.order = []
    root.savePins(pins)
  }

  // --- Context menu state ---

  property bool menuOpen: false
  property string menuKey: ""
  // Frozen snapshot of the opened app's menu state so the PopupCard never
  // collapses or blanks out during its 120 ms close fade (e.g. after Remove from Dock).
  property var menuSnapshot: null
  readonly property bool menuHasEntry: !!root.menuSnapshot && root.menuSnapshot.hasEntry === true
  readonly property bool menuRunning: !!root.menuSnapshot && root.menuSnapshot.running === true
  readonly property bool menuPinned: !!root.menuSnapshot && root.menuSnapshot.pinned === true
  readonly property int menuPinIndex: root.menuSnapshot ? Number(root.menuSnapshot.pinIndex) : -1
  readonly property int menuPinnedCount: root.menuSnapshot ? Number(root.menuSnapshot.pinnedCount) : 0

  function openMenu(key, anchor) {
    if (!key) return
    const item = root.itemFor(key)
    if (!item) return
    if (root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(anchor)
    if (anchor) {
      const pt = root.mapFromItem(anchor, 0, 0)
      menuAnchorProxy.x = Math.round(pt.x)
      menuAnchorProxy.y = Math.round(pt.y)
      menuAnchorProxy.width = anchor.width
      menuAnchorProxy.height = anchor.height
    } else {
      menuAnchorProxy.x = 0
      menuAnchorProxy.y = 0
      menuAnchorProxy.width = root.width
      menuAnchorProxy.height = root.height
    }
    root.menuKey = key
    root.menuSnapshot = {
      key: item.key,
      name: root.displayNameFor(item),
      hasEntry: !!root.entryFor(item),
      running: item.windows.length > 0,
      pinned: !!item.pinned,
      pinIndex: item.pinned ? root.pinnedKeys.indexOf(item.key) : -1,
      pinnedCount: root.pinnedKeys.length
    }
    root.menuOpen = true
    if (contextMenu.visible && contextMenu.anchor && typeof contextMenu.anchor.updateAnchor === "function")
      contextMenu.anchor.updateAnchor()
  }

  function close() {
    root.menuOpen = false
  }

  function clearMenuState() {
    root.menuKey = ""
    root.menuSnapshot = null
  }

  Component.onCompleted: {
    syncItemModel()
    desktopEntryScan.running = true
    iconIndexScan.running = true
  }

  Component.onDestruction: {
    flushNoAnimUnsets()
  }

  // --- Visual layout ---

  Item {
    id: dockStrip
    anchors.fill: parent
    visible: root.hasApps

    HoverHandler {
      id: dockHoverHandler
      onPointChanged: {
        if (!root.hoverStale || root.dragging) return
        const at = point.position
        if (Math.hypot(at.x - root.dropPoint.x, at.y - root.dropPoint.y) > Style.space(4)) root.hoverStale = false
      }
    }

    WheelHandler {
      enabled: root.scrollable
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      target: null
      onWheel: function(wheel) {
        if (root.scrollByWheel(wheel)) wheel.accepted = true
      }
    }

    // Pinned 3x3 Apps button stays stationary at the start while app icons scroll.
    Item {
      id: appsSlot
      z: 3
      visible: root.showAppsButton
      x: 0
      y: 0
      width: root.showAppsButton ? (root.vertical ? root.barSize : root.slotAlong) : 0
      height: root.showAppsButton ? (root.vertical ? root.slotAlong : root.barSize) : 0

      property bool interactive: true
      property bool pressable: true
      property bool concealed: false
      property int heldButtons: Qt.NoButton
      property var registeredBar: null
      readonly property bool hovered: appsMouse.containsMouse && !root.scrollbarDragging
      readonly property bool pressed: ((appsMouse.pressedButtons | heldButtons) & (Qt.LeftButton | Qt.RightButton)) !== 0
      readonly property bool tooltipHovered: visible && interactive && !concealed && !root.dragging && !root.scrollbarDragging && root.insertIndex < 0 && appsMouse.containsMouse

      function syncClickRegistration() {
        if (registeredBar && typeof registeredBar.unregisterClickTarget === "function")
          registeredBar.unregisterClickTarget(appsSlot)
        registeredBar = root.bar
        if (registeredBar && typeof registeredBar.registerClickTarget === "function")
          registeredBar.registerClickTarget(appsSlot)
      }

      function triggerPress(button) {
        if (root && root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(appsSlot)
        if (root.menuOpen) root.close()
        if (button === Qt.LeftButton) {
          root.openApps()
        } else if (button === Qt.RightButton && root.bar && typeof root.bar.openSettings === "function") {
          root.bar.openSettings()
        }
      }

      onVisibleChanged: {
        if (!visible && registeredBar && typeof registeredBar.hideTooltip === "function")
          registeredBar.hideTooltip(appsSlot)
      }

      Connections {
        target: root
        function onBarChanged() { appsSlot.syncClickRegistration() }
      }

      Component.onCompleted: syncClickRegistration()
      Component.onDestruction: {
        if (registeredBar && typeof registeredBar.hideTooltip === "function")
          registeredBar.hideTooltip(appsSlot)
        if (registeredBar && typeof registeredBar.unregisterClickTarget === "function")
          registeredBar.unregisterClickTarget(appsSlot)
      }

      Rectangle {
        id: appsHoverBackdrop
        width: Math.min(root.barSize, root.iconSize + Style.space(6))
        height: Math.min(root.barSize, root.iconSize + Style.space(6))
        anchors.centerIn: appsIconContainer
        radius: Math.round(width * 0.28)
        color: appsSlot.hovered
          ? Util.alpha(root.barForeground, 0.12)
          : "transparent"

        Behavior on color {
          ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }
      }

      Item {
        id: appsIconContainer
        width: root.iconSize
        height: root.iconSize
        x: Math.round((parent.width - width) / 2)
        y: root.vertical
          ? Math.round((parent.height - height) / 2)
          : Math.max(0, Math.round((parent.height - height) / 2) - (root.barSize - root.iconSize >= Style.space(6) ? Style.space(1) : 0))

        scale: appsSlot.pressed ? 0.88 : (appsSlot.hovered ? 1.1 : 1)

        Behavior on scale {
          NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }

        // 3x3 grid of app squares matching Omarchy's native dock Apps button.
        Grid {
          id: appsGridIcon
          readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
          readonly property real square: Math.max(2, Math.round(root.iconSize * 0.185 * dpr) / dpr)

          anchors.centerIn: parent
          columns: 3
          spacing: Math.max(1, Math.round(root.iconSize * 0.09))

          Repeater {
            model: 9

            delegate: Rectangle {
              width: appsGridIcon.square
              height: appsGridIcon.square
              radius: Math.max(1, Math.round(appsGridIcon.square * 0.2))
              color: root.barForeground
            }
          }
        }
      }

      MouseArea {
        id: appsMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onEntered: {
          if (root.bar && !root.menuOpen && !root.dragging && !root.scrollbarDragging && root.insertIndex < 0 && typeof root.bar.showTooltip === "function")
            root.bar.showTooltip(appsSlot, strings.t("appsTooltip"))
        }
        onExited: {
          if (root.bar && typeof root.bar.hideTooltip === "function")
            root.bar.hideTooltip(appsSlot)
        }
        onClicked: function(mouse) {
          appsSlot.triggerPress(mouse.button)
        }
      }
    }

    // Clipped scrollable viewport holding pinned/running app icons + hover scrollbar.
    Item {
      id: appsViewport
      z: 1
      clip: true
      x: root.vertical ? 0 : root.appsButtonExtent
      y: root.vertical ? root.appsButtonExtent : 0
      width: root.vertical ? root.barSize : Math.round(root.appsViewportExtent)
      height: root.vertical ? Math.round(root.appsViewportExtent) : root.barSize

      // Alpha mask for smooth edge-fade when icons overflow the scrollable viewport.
      // Built from static-gradient rectangles + animated solid covers (never mutating
      // GradientStop values dynamically) and kept permanently layer-enabled because
      // Qt 6 MultiEffect latches the first texture state it observes on maskSource.
      Item {
        id: viewportFadeMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true

        property real startFade: root.scrollable && root.scrollOffset > 1 ? 1.0 : 0.0
        property real endFade: root.scrollable && root.scrollOffset < root.maxScroll - 1 ? 1.0 : 0.0

        Behavior on startFade {
          NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
        }
        Behavior on endFade {
          NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
        }

        readonly property real extent: root.vertical ? height : width
        readonly property real maxFadeRatio: root.vertical ? 0.16 : 0.22
        readonly property real fadePx: Math.max(
          Style.space(8),
          Math.round(
            extent >= root.slotAlong * 1.8
              ? Math.min(root.slotAlong * (root.vertical ? 0.65 : 0.9), extent * maxFadeRatio)
              : extent * 0.22
          )
        )

        // Start edge: static transparent -> opaque gradient under an animated solid cover.
        // At the inner edge (alpha = 1), srcOver(1 - startFade, 1) === 1 so there is never a seam.
        Item {
          x: 0
          y: 0
          width: root.vertical ? parent.width : viewportFadeMask.fadePx
          height: root.vertical ? viewportFadeMask.fadePx : parent.height

          Rectangle {
            anchors.fill: parent
            gradient: Gradient {
              orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
              GradientStop { position: 0.0; color: "#00000000" }
              GradientStop { position: 1.0; color: "#ff000000" }
            }
          }

          Rectangle {
            anchors.fill: parent
            color: "#ff000000"
            opacity: 1.0 - viewportFadeMask.startFade
          }
        }

        // Unfaded interior band.
        Rectangle {
          x: root.vertical ? 0 : viewportFadeMask.fadePx
          y: root.vertical ? viewportFadeMask.fadePx : 0
          width: root.vertical ? parent.width : Math.max(0, parent.width - viewportFadeMask.fadePx * 2)
          height: root.vertical ? Math.max(0, parent.height - viewportFadeMask.fadePx * 2) : parent.height
          color: "#ff000000"
        }

        // End edge: static opaque -> transparent gradient under an animated solid cover.
        Item {
          x: root.vertical ? 0 : Math.max(0, parent.width - viewportFadeMask.fadePx)
          y: root.vertical ? Math.max(0, parent.height - viewportFadeMask.fadePx) : 0
          width: root.vertical ? parent.width : viewportFadeMask.fadePx
          height: root.vertical ? viewportFadeMask.fadePx : parent.height

          Rectangle {
            anchors.fill: parent
            gradient: Gradient {
              orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
              GradientStop { position: 0.0; color: "#ff000000" }
              GradientStop { position: 1.0; color: "#00000000" }
            }
          }

          Rectangle {
            anchors.fill: parent
            color: "#ff000000"
            opacity: 1.0 - viewportFadeMask.endFade
          }
        }
      }

      // Masked content layer so clipped icons dissolve smoothly at overflowing edges
      // on transparent, glassy, and opaque bars alike, while keeping the hover
      // scrollbar crisp outside the mask.
      Item {
        id: appsContentLayer
        anchors.fill: parent
        clip: true
        layer.enabled: root.scrollable && appsViewport.width > 0 && appsViewport.height > 0
        layer.smooth: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: viewportFadeMask
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
        }

        // Subtle visual landing slot while dragging an app in from the Apps grid.
        Rectangle {
          id: dropIndicator
        readonly property real slotPos: Math.max(0, root.insertIndex) * root.slotAlong - root.scrollOffset
        readonly property real boxSize: Math.min(root.barSize, root.iconSize + Style.space(6))

        visible: opacity > 0.01
        opacity: root.insertIndex >= 0 ? 1 : 0
        width: boxSize
        height: boxSize
        radius: Math.round(boxSize * 0.28)
        color: Util.alpha(Commons.Color.accent, 0.16)
        border.width: 1
        border.color: Util.alpha(Commons.Color.accent, 0.45)
        x: root.vertical
          ? Math.round((root.barSize - width) / 2)
          : Math.round(slotPos + (root.slotAlong - width) / 2)
        y: root.vertical
          ? Math.round(slotPos + (root.slotAlong - height) / 2)
          : Math.round((root.barSize - height) / 2) - Style.space(1)

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }
        Behavior on x {
          enabled: !root.vertical && root.insertIndex >= 0 && root.edgeScrollDir === 0
          NumberAnimation { duration: Style.duration(140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        Behavior on y {
          enabled: root.vertical && root.insertIndex >= 0 && root.edgeScrollDir === 0
          NumberAnimation { duration: Style.duration(140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
      }

      Flow {
        id: slotFlow
        x: root.vertical ? 0 : Math.round(-root.scrollOffset)
        y: root.vertical ? Math.round(-root.scrollOffset) : 0
        width: root.vertical ? root.barSize : root.appsContentExtent
        height: root.vertical ? root.appsContentExtent : root.barSize
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 0

        Repeater {
          id: appRepeater
          model: itemModel

          delegate: Item {
            id: appSlot
            required property int index
            required property string key

            readonly property var modelData: root.itemFor(key)
            readonly property string displayName: root.displayNameFor(modelData)
            readonly property bool launching: root.isLaunching(key)
            readonly property bool running: !!modelData && modelData.windows.length > 0
            readonly property bool focused: {
              if (!modelData || !modelData.windows) return false
              for (let i = 0; i < modelData.windows.length; i++) {
                if (modelData.windows[i].toplevel && modelData.windows[i].toplevel.activated) return true
              }
              return false
            }
            readonly property bool allMinimized: {
              if (!running) return false
              for (let i = 0; i < modelData.windows.length; i++) {
                if (!modelData.windows[i].minimized) return false
              }
              return true
            }

            property bool interactive: true
            property bool pressable: true
            property bool concealed: false
            property int heldButtons: Qt.NoButton
            property var registeredBar: null
            readonly property bool lifted: root.dragIndex === index
            readonly property bool inViewport: lifted || !root.scrollable
              || ((index + 1) * root.slotAlong > root.scrollOffset + 2
                && index * root.slotAlong < root.scrollOffset + root.appsViewportExtent - 2)
            property point pressPoint
            property bool dragged: false
            readonly property bool hovered: slotMouse.containsMouse && inViewport && !root.hoverStale && !root.dragging && !root.scrollbarDragging && root.insertIndex < 0
            readonly property bool pressed: ((slotMouse.pressedButtons | heldButtons) & (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton)) !== 0
            readonly property bool tooltipHovered: visible && inViewport && interactive && !concealed && !root.dragging && !root.scrollbarDragging && root.insertIndex < 0 && slotMouse.containsMouse

            readonly property real shift: root.insertIndex >= 0
              ? (index >= root.insertIndex ? root.slotAlong : 0)
              : !root.dragging ? 0
              : lifted ? root.dragOffset
              : (root.dragIndex < index && index <= root.dropIndex) ? -root.slotAlong
              : (root.dropIndex <= index && index < root.dragIndex) ? root.slotAlong
              : 0
            property real displayedShift: shift

            Behavior on displayedShift {
              enabled: root.animateShifts && ((root.dragging && !appSlot.lifted) || root.insertIndex >= 0)
              NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
            }

            z: lifted ? 2 : 0
            width: root.vertical ? root.barSize : root.slotAlong
            height: root.vertical ? root.slotAlong : root.barSize

            function contentPoint(event) {
              return appSlot.mapToItem(slotFlow, event.x, event.y)
            }

            function pointerInViewport(event) {
              if (!root.scrollable) return true
              const vp = appSlot.mapToItem(appsViewport, event.x, event.y)
              return vp.x >= 0 && vp.y >= 0 && vp.x <= appsViewport.width && vp.y <= appsViewport.height
            }

            function syncClickRegistration() {
              if (registeredBar && typeof registeredBar.unregisterClickTarget === "function")
                registeredBar.unregisterClickTarget(appSlot)
              registeredBar = root.bar
              if (registeredBar && typeof registeredBar.registerClickTarget === "function")
                registeredBar.registerClickTarget(appSlot)
            }

            function triggerPress(button) {
              if (root && root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(appSlot)
              if (!appSlot.modelData) return
              if (button === Qt.RightButton) {
                if (root.menuOpen && root.menuKey === appSlot.key) root.close()
                else root.openMenu(appSlot.key, appSlot)
                return
              }
              if (root.menuOpen) root.close()
              if (button === Qt.MiddleButton) root.launch(appSlot.modelData)
              else if (button === Qt.LeftButton) root.activate(appSlot.modelData)
            }

            Connections {
              target: root
              function onBarChanged() { appSlot.syncClickRegistration() }
            }

            Component.onCompleted: syncClickRegistration()
            Component.onDestruction: {
              if (registeredBar && typeof registeredBar.hideTooltip === "function")
                registeredBar.hideTooltip(appSlot)
              if (registeredBar && typeof registeredBar.unregisterClickTarget === "function")
                registeredBar.unregisterClickTarget(appSlot)
            }

            Item {
              id: slotVisual
              anchors.fill: parent
              transform: Translate {
                x: root.vertical ? 0 : appSlot.displayedShift
                y: root.vertical ? appSlot.displayedShift : 0
              }

              Rectangle {
                id: hoverBackdrop
                width: Math.min(root.barSize, root.iconSize + Style.space(6))
                height: Math.min(root.barSize, root.iconSize + Style.space(6))
                anchors.centerIn: iconContainer
                radius: Math.round(width * 0.28)
                color: appSlot.lifted || appSlot.hovered || (root.menuOpen && root.menuKey === appSlot.key)
                  ? Util.alpha(root.barForeground, 0.12)
                  : "transparent"

                Behavior on color {
                  ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                }
              }

              Item {
                id: iconContainer
                property real pulse: 1
                property url iconUrl: appSlot.modelData ? root.iconFor(appSlot.modelData) : ""

                width: root.iconSize
                height: root.iconSize
                x: Math.round((parent.width - width) / 2)
                y: root.vertical
                  ? Math.round((parent.height - height) / 2)
                  : Math.max(0, Math.round((parent.height - height) / 2) - (root.barSize - root.iconSize >= Style.space(6) ? Style.space(1) : 0))

                opacity: appSlot.launching ? pulse : (appSlot.allMinimized ? 0.65 : 1)
                scale: appSlot.lifted ? 1.15 : (appSlot.pressed ? 0.88 : (appSlot.hovered ? 1.1 : 1))

                Behavior on scale {
                  NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                  enabled: !appSlot.launching
                  NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
                }

                function revealIcon() {
                  if (currentImg.status !== Image.Loading && prevImg.source.toString() !== "") iconFadeIn.restart()
                }

                onIconUrlChanged: {
                  iconFadeIn.stop()
                  if (currentImg.status === Image.Ready) prevImg.source = currentImg.source
                  currentImg.opacity = prevImg.source.toString() !== "" ? 0 : 1
                  currentImg.source = iconContainer.iconUrl
                  iconContainer.revealIcon()
                }
                Component.onCompleted: currentImg.source = iconContainer.iconUrl

                Image {
                  id: prevImg
                  anchors.fill: parent
                  sourceSize: currentImg.sourceSize
                  fillMode: Image.PreserveAspectFit
                  asynchronous: true
                  smooth: true
                  mipmap: true
                }

                Image {
                  id: currentImg
                  anchors.fill: parent
                  sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                  fillMode: Image.PreserveAspectFit
                  asynchronous: true
                  smooth: true
                  mipmap: true
                  onStatusChanged: iconContainer.revealIcon()
                }

                NumberAnimation {
                  id: iconFadeIn
                  target: currentImg
                  property: "opacity"
                  to: 1
                  duration: Style.duration(220)
                  easing.type: Easing.OutCubic
                  onFinished: prevImg.source = ""
                }

                SequentialAnimation {
                  running: appSlot.launching && !Style.reduceMotion
                  loops: Animation.Infinite
                  onRunningChanged: if (!running) iconContainer.pulse = 1

                  NumberAnimation { target: iconContainer; property: "pulse"; from: 1; to: 0.55; duration: Style.duration(480); easing.type: Easing.InOutSine }
                  NumberAnimation { target: iconContainer; property: "pulse"; to: 1; duration: Style.duration(480); easing.type: Easing.InOutSine }
                }
              }

              Rectangle {
                id: runningDot
                visible: appSlot.running
                readonly property real longLen: appSlot.focused ? Style.space(10) : Style.space(4)
                readonly property real shortLen: Math.max(2, Style.space(2))

                width: root.vertical ? shortLen : longLen
                height: root.vertical ? longLen : shortLen
                radius: shortLen / 2
                x: root.vertical
                  ? (root.bar && root.bar.position === "right" ? parent.width - width - Style.space(2) : Style.space(2))
                  : Math.round((parent.width - width) / 2)
                y: root.vertical
                  ? Math.round((parent.height - height) / 2)
                  : parent.height - height - Style.space(2)
                color: appSlot.focused
                  ? Commons.Color.accent
                  : (appSlot.allMinimized ? Util.alpha(root.barForeground, 0.35) : Util.alpha(root.barForeground, 0.65))

                Behavior on width {
                  enabled: !root.vertical
                  NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                }
                Behavior on height {
                  enabled: root.vertical
                  NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                }
                Behavior on color {
                  ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
                }
              }
            }

            MouseArea {
              id: slotMouse
              anchors.fill: parent
              enabled: appSlot.inViewport
              hoverEnabled: true
              preventStealing: true
              acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
              cursorShape: appSlot.lifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
              onEntered: {
                if (root.bar && !root.menuOpen && !root.dragging && !root.scrollbarDragging && root.insertIndex < 0 && typeof root.bar.showTooltip === "function")
                  root.bar.showTooltip(appSlot, appSlot.displayName)
              }
              onExited: {
                if (root.bar && typeof root.bar.hideTooltip === "function")
                  root.bar.hideTooltip(appSlot)
              }
              onPressed: function(mouse) {
                if (!appSlot.pointerInViewport(mouse)) {
                  mouse.accepted = false
                  return
                }
                appSlot.dragged = false
                if (mouse.button === Qt.LeftButton) appSlot.pressPoint = appSlot.contentPoint(mouse)
              }
              onPositionChanged: function(mouse) {
                if (!(pressedButtons & Qt.LeftButton)) return
                const pt = appSlot.contentPoint(mouse)
                const delta = root.vertical ? (pt.y - appSlot.pressPoint.y) : (pt.x - appSlot.pressPoint.x)
                if (Math.hypot(pt.x - appSlot.pressPoint.x, pt.y - appSlot.pressPoint.y) > Style.space(4)) appSlot.dragged = true
                if (!root.dragging) {
                  if (Math.abs(delta) < Style.space(6)) return
                  root.close()
                  if (root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(appSlot)
                  root.dropIndex = appSlot.index
                  root.dragIndex = appSlot.index
                }
                if (!appSlot.lifted) return
                const vp = appSlot.mapToItem(appsViewport, mouse.x, mouse.y)
                root.updateEdgeScroll(root.vertical ? vp.y : vp.x)
                const minOffset = -appSlot.index * root.slotAlong - root.slotAlong * 0.25
                const maxOffset = (appRepeater.count - 1 - appSlot.index) * root.slotAlong + root.slotAlong * 0.25
                root.dragOffset = Math.max(minOffset, Math.min(maxOffset, delta))
                root.dropIndex = DockLogic.dropIndex(appSlot.index, delta, root.slotAlong, appRepeater.count)
              }
              onReleased: function(mouse) {
                if (!appSlot.lifted) return
                root.dropPoint = appSlot.mapToItem(dockStrip, mouse.x, mouse.y)
                const from = root.dragIndex
                const to = root.dropIndex
                appSlot.dragged = true
                root.endDrag()
                root.moveItem(from, to)
              }
              onCanceled: {
                if (appSlot.lifted) root.endDrag()
              }
              onClicked: function(mouse) {
                if (appSlot.dragged) {
                  appSlot.dragged = false
                  return
                }
                if (!appSlot.pointerInViewport(mouse)) return
                appSlot.triggerPress(mouse.button)
              }
            }
          }
        }
      }
      }

      // Hover-revealed overlay scrollbar (never changes bar height/thickness).
      Item {
        id: scrollbarOverlay
        z: 10
        visible: root.scrollable
        opacity: root.scrollable && (root.dockHovered || root.scrollbarDragging) ? 1 : 0

        readonly property int hitDepth: Math.max(8, Style.space(8))
        readonly property int trackThickness: Math.max(3, Style.space(3))
        readonly property int trackInset: Style.space(4)
        readonly property real trackLength: Math.max(0, (root.vertical ? parent.height : parent.width) - trackInset * 2)
        readonly property var geom: DockLogic.scrollbarGeometry(
          root.scrollOffset,
          root.appsContentExtent,
          root.appsViewportExtent,
          trackLength,
          Style.space(22)
        )

        x: root.vertical
          ? (root.bar && root.bar.position === "right" ? 0 : parent.width - hitDepth)
          : 0
        y: 0
        width: root.vertical ? hitDepth : parent.width
        height: root.vertical ? parent.height : hitDepth

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }

        Rectangle {
          id: scrollbarTrack
          x: root.vertical
            ? (root.bar && root.bar.position === "right" ? 1 : parent.width - width - 1)
            : scrollbarOverlay.trackInset
          y: root.vertical
            ? scrollbarOverlay.trackInset
            : 1
          width: root.vertical ? scrollbarOverlay.trackThickness : scrollbarOverlay.trackLength
          height: root.vertical ? scrollbarOverlay.trackLength : scrollbarOverlay.trackThickness
          radius: scrollbarOverlay.trackThickness / 2
          color: Util.alpha(root.barForeground, scrollbarMouse.containsMouse || root.scrollbarDragging ? 0.24 : 0.14)

          Behavior on color {
            ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
          }

          Rectangle {
            id: scrollbarThumb
            x: root.vertical ? 0 : scrollbarOverlay.geom.thumbPos
            y: root.vertical ? scrollbarOverlay.geom.thumbPos : 0
            width: root.vertical ? parent.width : scrollbarOverlay.geom.thumbLength
            height: root.vertical ? scrollbarOverlay.geom.thumbLength : parent.height
            radius: scrollbarOverlay.trackThickness / 2
            color: root.scrollbarDragging
              ? Commons.Color.accent
              : (scrollbarMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.88) : Util.alpha(root.barForeground, 0.68))

            Behavior on color {
              ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }
          }
        }

        MouseArea {
          id: scrollbarMouse
          anchors.fill: parent
          enabled: root.scrollable && (root.dockHovered || root.scrollbarDragging)
          hoverEnabled: true
          preventStealing: true
          acceptedButtons: Qt.LeftButton
          cursorShape: root.scrollbarDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

          property real grabOffset: 0

          onPressed: function(mouse) {
            if (root.bar && typeof root.bar.clearTooltip === "function") root.bar.clearTooltip()
            if (root.menuOpen) root.close()
            const g = scrollbarOverlay.geom
            const pos = (root.vertical ? mouse.y : mouse.x) - scrollbarOverlay.trackInset
            if (pos >= g.thumbPos && pos <= g.thumbPos + g.thumbLength) {
              grabOffset = pos - g.thumbPos
            } else {
              grabOffset = g.thumbLength / 2
              root.setScrollImmediate(DockLogic.scrollOffsetFromThumb(pos - grabOffset, g.maxThumbTravel, g.maxScroll))
            }
            root.scrollbarDragging = true
          }
          onPositionChanged: function(mouse) {
            if (!root.scrollbarDragging) return
            const g = scrollbarOverlay.geom
            const pos = (root.vertical ? mouse.y : mouse.x) - scrollbarOverlay.trackInset
            root.setScrollImmediate(DockLogic.scrollOffsetFromThumb(pos - grabOffset, g.maxThumbTravel, g.maxScroll))
          }
          onReleased: root.scrollbarDragging = false
          onCanceled: root.scrollbarDragging = false
          onWheel: function(wheel) {
            wheel.accepted = root.scrollByWheel(wheel)
          }
        }
      }
    }
  }

  // --- Right-click context menu ---

  // Persistent anchor geometry inside the dock so removing an app icon never
  // destroys the popup's anchor item and teleports the fading card to dock center.
  Item {
    id: menuAnchorProxy
    z: -10
  }

  PopupCard {
    id: contextMenu
    anchorItem: menuAnchorProxy
    bar: root.bar
    owner: root
    open: root.menuOpen && !!root.menuSnapshot
    onVisibleChanged: if (!visible && !root.menuOpen) root.clearMenuState()
    padding: Style.spacing.sm
    readonly property real widestRow: {
      let w = menuHeaderText.implicitWidth + Style.spacing.controlPaddingX * 2
      const kids = menuColumn.children
      for (let i = 0; i < kids.length; i++) {
        if (kids[i] && kids[i].visible && "contentWidth" in kids[i])
          w = Math.max(w, Number(kids[i].contentWidth) || 0)
      }
      return Math.ceil(w)
    }
    contentWidth: contextMenu.fittedContentWidth(Math.max(Style.space(156), widestRow + padding * 2 + Style.space(6)))
    contentHeight: contextMenu.fittedContentHeight(menuColumn.implicitHeight)

    Column {
      id: menuColumn
      width: parent.width
      spacing: 0

      Item {
        width: parent.width
        height: Style.spacing.popupRowHeight

        Text {
          id: menuHeaderText
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.rightMargin: Style.spacing.controlPaddingX
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.menuSnapshot ? root.menuSnapshot.name : ""
          color: Util.alpha(Commons.Color.popups.text, 0.65)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      PopupMenuRow {
        visible: root.menuHasEntry && root.menuRunning
        text: strings.t("newWindow")
        onTriggered: {
          const item = root.menuSnapshot ? root.itemFor(root.menuSnapshot.key) : null
          root.close()
          if (item) root.launch(item)
        }
      }

      PopupMenuRow {
        visible: root.menuHasEntry
        text: root.menuPinned ? strings.t("removeFromDock") : strings.t("keepInDock")
        onTriggered: {
          const snap = root.menuSnapshot
          root.close()
          if (snap) root.setPinned(snap.key, !snap.pinned)
        }
      }

      PopupMenuRow {
        visible: root.menuPinIndex > 0
        text: root.vertical ? strings.t("moveUp") : strings.t("moveLeft")
        onTriggered: {
          const snap = root.menuSnapshot
          root.close()
          if (snap) root.shiftPinned(snap.key, -1)
        }
      }

      PopupMenuRow {
        visible: root.menuPinIndex >= 0 && root.menuPinIndex < root.menuPinnedCount - 1
        text: root.vertical ? strings.t("moveDown") : strings.t("moveRight")
        onTriggered: {
          const snap = root.menuSnapshot
          root.close()
          if (snap) root.shiftPinned(snap.key, 1)
        }
      }

      PopupMenuRow {
        visible: root.menuRunning
        text: strings.t("quit")
        onTriggered: {
          const item = root.menuSnapshot ? root.itemFor(root.menuSnapshot.key) : null
          root.close()
          if (item) root.quit(item)
        }
      }
    }
  }
}

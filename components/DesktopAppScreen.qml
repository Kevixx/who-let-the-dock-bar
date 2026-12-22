import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/AppSearch.js" as AppSearch
import "../lib/ConfigStore.js" as ConfigStore
import "../lib/DesktopGridLogic.js" as DesktopGridLogic
import "../lib/DockLogic.js" as DockLogic
import "../lib/SearchEngine.js" as SearchEngine

// Phone-style app screen rendered directly on the desktop wallpaper (WlrLayer.Bottom),
// sitting cleanly behind all application windows and behind the Nav Bar.
// Supports compact drag-to-reorder across pages or vertical scroll, 3 tile styles
// (clean, glass, iconOnly), responsive margins/columns/rows, and display targeting.
Item {
  id: root

  property var bar: null
  readonly property string omarchyPath: (bar && bar.omarchyPath) || Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property var primaryDock: bar && typeof bar.primaryDock === "function" ? bar.primaryDock() : null
  readonly property var cfg: (bar && bar.dockBarConfig) ? bar.dockBarConfig : ConfigStore.defaults()
  readonly property bool screenActive: cfg && cfg.desktopAppsEnabled === true
  readonly property bool shouldShow: root.screenActive && (!root.bar || root.bar.desktopAppsShown !== false)
  property bool windowMapped: shouldShow
  property bool anyPanelInteractiveHover: false
  readonly property bool interactiveHold: root.dragActive
    || root.menuApp !== null
    || root.uninstallApp !== null
    || root.anyPanelInteractiveHover

  signal userActivity()

  Timer {
    id: unmapTimer
    interval: Math.max(20, Style.duration(180) + 20)
    repeat: false
    onTriggered: {
      if (!root.shouldShow) root.windowMapped = false
    }
  }

  function refreshInteractiveHover() {
    const list = screenPanels ? screenPanels.instances : []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].controlHovered) {
        root.anyPanelInteractiveHover = true
        return
      }
    }
    root.anyPanelInteractiveHover = false
  }

  function clearPanelHovers() {
    const list = screenPanels ? screenPanels.instances : []
    for (let i = 0; i < list.length; i++) {
      if (list[i]) list[i].hoveredTileId = ""
    }
    root.anyPanelInteractiveHover = false
  }

  onShouldShowChanged: {
    if (root.shouldShow) {
      unmapTimer.stop()
      root.windowMapped = true
    } else {
      root.closeContextOverlays()
      root.dragActive = false
      root.clearPanelHovers()
      if (Style.duration(180) <= 0) root.windowMapped = false
      else unmapTimer.restart()
    }
  }

  property var configuredHiddenEntryIds: ({})
  property var shellPinnedIds: ({})
  property var installedApps: []
  property var liveOrder: []
  property bool dragActive: false
  readonly property var slotIndexMap: DesktopGridLogic.indexMapFromOrder(root.liveOrder)

  property var menuApp: null
  property var uninstallApp: null
  property var overlayScreen: null
  property point menuPoint: Qt.point(0, 0)
  property bool launchCooldownActive: false

  Timer {
    id: launchCooldownTimer
    interval: 1200
    repeat: false
    onTriggered: root.launchCooldownActive = false
  }

  function noteExternalLaunch() {
    root.launchCooldownActive = true
    launchCooldownTimer.restart()
  }

  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string shellConfigPath: homeDir ? (homeDir + "/.config/omarchy/shell.json") : ""

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  // Stable screen signature so unrelated config changes never recreate PanelWindows.
  readonly property string targetScreenSignature: {
    if (!root.screenActive) return ""
    const screens = (root.bar && root.bar.connectedScreenList) ? root.bar.connectedScreenList : []
    const displays = root.cfg ? root.cfg.desktopAppsDisplays : [ConfigStore.PRIMARY_DISPLAY_TOKEN]
    const parts = []
    for (let i = 0; i < screens.length; i++) {
      if (ConfigStore.islandVisibleOnScreen(displays, screens[i].name, screens)) {
        parts.push(screens[i].name)
      }
    }
    return parts.join("\u0001")
  }
  readonly property var targetScreenNames: targetScreenSignature.length > 0 ? targetScreenSignature.split("\u0001") : []

  function loadConfiguredHides(rawText) {
    const next = ({})
    const lines = String(rawText || "").split(/\n/)
    for (let i = 0; i < lines.length; i++) {
      const id = DockLogic.normalizeId(lines[i])
      if (id.length > 0) next[id] = true
    }
    root.configuredHiddenEntryIds = next
    root.rebuildInstalledApps()
  }

  function isHiddenEntry(entry) {
    const id = DockLogic.normalizeId(entry && entry.id)
    if (!id) return true
    if (root.configuredHiddenEntryIds[id] === true) return true
    const dock = root.primaryDock
    if (dock && dock.desktopHiddenEntryIds && dock.desktopHiddenEntryIds[id] === true) return true
    return false
  }

  function rebuildInstalledApps() {
    if (!root.screenActive) {
      root.installedApps = []
      root.liveOrder = []
      return
    }
    const values = DesktopEntries.applications.values || []
    const visible = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (!entry || entry.noDisplay) continue
      if (root.isHiddenEntry(entry)) continue
      const id = DesktopGridLogic.normalizeAppId(entry.id)
      if (!id) continue
      visible.push({
        id: id,
        rawId: String(entry.id || ""),
        name: DockLogic.safePlainText(AppSearch.entryName(entry), 80),
        entry: entry
      })
    }
    // Keep the Repeater's source list sorted stably by ID so delegates are only
    // created/destroyed when apps are actually installed or removed, never on reorder.
    visible.sort(function(a, b) {
      return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)
    })
    root.installedApps = visible
    if (!root.dragActive) root.syncOrderFromConfig()
  }

  function syncOrderFromConfig() {
    if (!root.screenActive) return
    const saved = (root.cfg && Array.isArray(root.cfg.desktopAppsOrder)) ? root.cfg.desktopAppsOrder : []
    const reconciled = DesktopGridLogic.reconcileAppOrder(saved, root.installedApps)
    root.liveOrder = reconciled.orderedIds
  }

  function appForId(appId) {
    const list = root.installedApps || []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id === appId) return list[i]
    }
    return null
  }

  function clearAllPersistedFilters() {
    const list = screenPanels ? screenPanels.instances : []
    for (let i = 0; i < list.length; i++) {
      if (list[i]) list[i].persistedFilterQuery = ""
    }
  }

  // Returns `{ anchor, initialQuery }` when the user is currently viewing the
  // Wallpaper App Grid on the target (or focused) monitor with grid search enabled,
  // so clicking the bar search icon or pressing the search shortcut expands the
  // appgrid search pill directly instead of opening the standalone overlay.
  function activeGridSearchContext(preferredScreen) {
    if (!root.shouldShow) return null
    const list = screenPanels ? screenPanels.instances : []
    if (list.length === 0) return null
    const targetName = preferredScreen && preferredScreen.name
      ? String(preferredScreen.name)
      : (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name ? String(Hyprland.focusedMonitor.name) : "")
    let panel = null
    for (let i = 0; i < list.length; i++) {
      const candidate = list[i]
      if (!candidate) continue
      if (targetName && candidate.targetScreenName === targetName) {
        panel = candidate
        break
      }
    }
    if (!panel && !targetName && list.length === 1) panel = list[0]
    if (!panel || !panel.visible || !panel.searchEnabled) return null
    if (panel.workspaceOccupied || panel.specialOpen) return null
    const anchor = panel.buildSearchAnchor()
    if (!anchor) return null
    return {
      anchor: anchor,
      initialQuery: panel.persistedFilterQuery || ""
    }
  }

  // Called when the user clicks outside BarSearchOverlay's card on the backdrop:
  //   - Left-click directly on a filtered app tile launches it in 1 click and clears filter.
  //   - Right-click on a filtered app tile keeps the filter and opens its context menu.
  //   - Clicking empty wallpaper space closes the overlay while preserving the typed
  //     filter on the grid so the user can browse, scroll, or click any matching app.
  function handleBackdropClick(targetScreen, screenX, screenY, button, query) {
    if (!root.shouldShow || !targetScreen) return ""
    const name = String(targetScreen.name || "")
    const list = screenPanels ? screenPanels.instances : []
    let panel = null
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].targetScreenName === name) {
        panel = list[i]
        break
      }
    }
    if (!panel || !panel.searchEnabled || !panel.syncsWithSearchOverlay) return ""
    const cleanQuery = String(query || "").trim()
    const hitIdx = panel.hitTestTileAt(screenX, screenY)
    if (hitIdx >= 0 && hitIdx < panel.displayOrder.length) {
      const appItem = root.appForId(panel.displayOrder[hitIdx])
      if (appItem && appItem.entry) {
        if (button === Qt.RightButton) {
          panel.persistedFilterQuery = cleanQuery
          const pt = Qt.point(screenX, screenY)
          const scr = panel.resolvedScreen
          Qt.callLater(function() { root.openContextMenu(appItem, scr, pt) })
          return "context-menu"
        }
        panel.persistedFilterQuery = ""
        root.launchEntry(appItem.entry)
        return "launched"
      }
    }
    if (cleanQuery.length > 0) {
      panel.persistedFilterQuery = cleanQuery
      return "persisted"
    }
    panel.persistedFilterQuery = ""
    return ""
  }

  function arraysEqual(a, b) {
    if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length) return false
    for (let i = 0; i < a.length; i++) {
      if (a[i] !== b[i]) return false
    }
    return true
  }

  function iconSourceFor(entry) {
    if (!entry) return ""
    const dock = root.primaryDock
    const candidates = DockLogic.iconCandidates(entry.icon || "", entry.id || "")
    if (dock && typeof dock.iconSourceForCandidates === "function") {
      const _idx = dock.iconIndex
      const _rev = dock.themeRevision
      if (_idx !== undefined && _rev >= 0) return dock.iconSourceForCandidates(candidates)
    }
    for (let i = 0; i < candidates.length; i++) {
      const value = String(candidates[i] || "")
      if (!value) continue
      if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
      if (value.charAt(0) === "/") return Util.fileUrl(value)
      const themed = Quickshell.iconPath(value, true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function launchEntry(entry) {
    if (!entry) return
    root.clearPanelHovers()
    root.noteExternalLaunch()
    const dock = root.primaryDock
    if (dock && typeof dock.launchEntry === "function") {
      dock.launchEntry(entry)
      return
    }
    const id = String(entry.id || "")
    if (!id) return
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
  }

  function loadShellPins(rawText) {
    const next = ({})
    try {
      const parsed = JSON.parse(String(rawText || "{}"))
      const pinned = parsed && parsed.dock && Array.isArray(parsed.dock.pinned) ? parsed.dock.pinned : []
      for (let i = 0; i < pinned.length; i++) {
        const id = DockLogic.normalizeId(pinned[i])
        if (id.length > 0) next[id] = true
      }
    } catch (e) {}
    root.shellPinnedIds = next
  }

  function isPinned(entry) {
    if (!entry) return false
    const id = DockLogic.normalizeId(entry.id)
    if (!id) return false
    const dock = root.primaryDock
    if (dock && typeof dock.isPinned === "function") {
      const _pins = dock.pinnedKeys
      if (_pins !== undefined) return dock.isPinned(String(entry.id || ""))
    }
    return root.shellPinnedIds[id] === true
  }

  function togglePin(entry) {
    if (!entry) return
    const id = DockLogic.normalizeId(entry.id)
    if (!id) return
    const nextPinned = !root.isPinned(entry)
    const dock = root.primaryDock
    if (dock && typeof dock.setPinned === "function") {
      dock.setPinned(id, nextPinned)
    } else {
      Util.execArgv(["omarchy-dock", nextPinned ? "pin" : "unpin", id])
    }
    const updated = Object.assign({}, root.shellPinnedIds)
    if (nextPinned) updated[id] = true
    else delete updated[id]
    root.shellPinnedIds = updated
  }

  function removeEntry(appItem) {
    if (!appItem || !appItem.entry) return
    const id = String(appItem.entry.id || "")
    if (!id) return
    const name = appItem.name || id
    removalComponent.createObject(root, {
      command: ["bash", "-lc", 'exec "$@"', "bash", root.omarchyPath + "/bin/omarchy-remove-launcher-entry", id, name],
      running: true
    })
  }

  function openContextMenu(appItem, targetScreen, point) {
    if (!appItem || !targetScreen) return
    root.uninstallApp = null
    root.overlayScreen = targetScreen
    root.menuPoint = point
    root.menuApp = appItem
    Qt.callLater(function() {
      if (root.menuApp || root.uninstallApp) overlayKeyScope.forceActiveFocus()
    })
  }

  function closeContextOverlays() {
    root.menuApp = null
    root.uninstallApp = null
    root.overlayScreen = null
  }

  function requestUninstall(appItem) {
    if (!appItem) return
    root.menuApp = null
    uninstallConfirm.selectedIndex = 0
    root.uninstallApp = appItem
    Qt.callLater(function() {
      if (root.uninstallApp) overlayKeyScope.forceActiveFocus()
    })
  }

  function cancelUninstall() {
    root.closeContextOverlays()
  }

  function confirmUninstall() {
    const target = root.uninstallApp
    root.closeContextOverlays()
    if (target) root.removeEntry(target)
  }

  function persistOrder(nextOrder) {
    if (root.bar && typeof root.bar.saveDesktopAppsOrder === "function") {
      root.bar.saveDesktopAppsOrder(nextOrder)
    }
  }

  onScreenActiveChanged: {
    if (root.screenActive) {
      const dock = root.primaryDock
      if (dock && typeof dock.refreshIcons === "function") dock.refreshIcons()
      root.rebuildInstalledApps()
    } else {
      root.closeContextOverlays()
      root.dragActive = false
      root.installedApps = []
      root.liveOrder = []
    }
  }

  onCfgChanged: {
    if (root.screenActive && !root.dragActive) {
      root.syncOrderFromConfig()
    }
  }

  Component.onCompleted: {
    if (root.screenActive) root.rebuildInstalledApps()
  }

  FileView {
    path: root.omarchyPath + "/default/omarchy/launcher.hides"
    watchChanges: true
    printErrors: false
    onLoaded: root.loadConfiguredHides(text())
    onFileChanged: reload()
    onLoadFailed: root.loadConfiguredHides("")
  }

  FileView {
    path: root.shellConfigPath
    watchChanges: true
    printErrors: false
    onLoaded: root.loadShellPins(text())
    onFileChanged: reload()
    onLoadFailed: root.loadShellPins("")
  }

  Component {
    id: removalComponent
    Process {
      onExited: destroy()
    }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() {
      if (root.screenActive) root.rebuildInstalledApps()
    }
  }

  Connections {
    target: root.primaryDock
    ignoreUnknownSignals: true
    function onDesktopHiddenEntryIdsChanged() {
      if (root.screenActive) root.rebuildInstalledApps()
    }
  }

  Variants {
    id: screenPanels
    model: root.targetScreenNames

    delegate: Component {
      PanelWindow {
        id: panel
        required property var modelData
        readonly property string targetScreenName: String(modelData || "")

        readonly property var resolvedScreen: root.bar && typeof root.bar.exactScreenByName === "function"
          ? root.bar.exactScreenByName(targetScreenName)
          : (root.bar && typeof root.bar.screenByName === "function"
            ? root.bar.screenByName(targetScreenName)
            : null)

        screen: resolvedScreen
        visible: resolvedScreen !== null && root.windowMapped
        color: "transparent"
        WlrLayershell.namespace: "omarchy-desktop-apps"
        WlrLayershell.layer: WlrLayer.Bottom
        // When the grid search bar is enabled, keep WlrKeyboardFocus.OnDemand so
        // normal windows never lose focus while clicking the desktop or landing
        // on an empty workspace lets typing immediately launch multifunctional search.
        // Never flip keyboardFocus during panelDragging — changing layer-shell
        // keyboard interactivity mid-drag cancels the active pointer grab.
        WlrLayershell.keyboardFocus: !root.shouldShow || !panel.searchEnabled || root.menuApp !== null || root.uninstallApp !== null
          ? WlrKeyboardFocus.None
          : (panel.typeFocusPriming ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
        exclusionMode: ExclusionMode.Ignore

        property string hoveredTileId: ""
        readonly property bool controlHovered: root.shouldShow && (
          hoveredTileId.length > 0
          || searchPillMouse.containsMouse
          || pillClearMouse.containsMouse
          || verticalScrollMouse.containsMouse
          || verticalScrollMouse.dragging
          || pageDotsHover.hovered
        )
        onControlHoveredChanged: root.refreshInteractiveHover()
        Component.onDestruction: Qt.callLater(root.refreshInteractiveHover)

        anchors {
          top: true
          bottom: true
          left: true
          right: true
        }

        readonly property bool searchEnabled: !!(root.cfg && root.cfg.desktopAppsSearchEnabled)
        readonly property string searchPosition: root.cfg ? root.cfg.desktopAppsSearchPosition : "top"
        readonly property bool searchAtBottom: searchPosition === "bottom"
        readonly property bool searchFixed: !!(root.cfg && root.cfg.desktopAppsSearchFixed)
        readonly property bool scrollbarOnLeft: !!(root.cfg && root.cfg.desktopAppsScrollbarPosition === "left")
        readonly property bool pageIndicatorAtTop: !!(root.cfg && root.cfg.desktopAppsPageIndicatorPosition === "top")
        readonly property bool overlayAnchoredHere: !!(root.bar && root.bar.searchOverlayAnchorScreen === targetScreenName)
        readonly property var monitor: panel.resolvedScreen ? Hyprland.monitorFor(panel.resolvedScreen) : null
        readonly property var workspace: monitor ? monitor.activeWorkspace : null
        readonly property int workspaceId: workspace ? workspace.id : -1
        readonly property bool specialOpen: !!(monitor && monitor.lastIpcObject && monitor.lastIpcObject.specialWorkspace && Number(monitor.lastIpcObject.specialWorkspace.id || 0) !== 0)
        readonly property bool workspaceOccupied: {
          if (workspaceId < 0) return true
          const toplevels = Hyprland.toplevels ? Hyprland.toplevels.values : []
          for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i] && toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
          }
          return false
        }
        readonly property bool monitorFocused: !!(monitor && Hyprland.focusedMonitor && monitor.name === Hyprland.focusedMonitor.name)
        readonly property bool anyModalOpen: !!(root.menuApp || root.uninstallApp || (root.bar && (
          root.bar.sessionLocked
          || root.bar.searchOverlayOpened
          || root.bar.appGridOpened
          || root.bar.activePopout !== null
          || (root.bar.shell && typeof root.bar.shell.isOpen === "function" && root.bar.shell.isOpen(ConfigStore.PLUGIN_ID))
        )))
        readonly property bool emptyDesktopFocused: root.shouldShow && panel.searchEnabled && panel.visible
          && !panel.panelDragging && !panel.anyModalOpen && !root.launchCooldownActive
          && panel.monitorFocused && panel.workspaceId >= 0 && !panel.workspaceOccupied && !panel.specialOpen
        property bool typeFocusPriming: false

        // Live-sync with BarSearchOverlay so typing in the multifunctional search
        // bar dynamically filters and glides matching apps on the wallpaper grid,
        // and preserve the filter after clicking outside so matching icons stay clickable.
        property string persistedFilterQuery: ""
        readonly property bool syncsWithSearchOverlay: panel.searchEnabled
          && !!(root.bar && root.bar.searchOverlayOpened)
          && (panel.overlayAnchoredHere || (panel.monitorFocused && !panel.workspaceOccupied && !panel.specialOpen))
        readonly property string liveOverlayQuery: syncsWithSearchOverlay && root.bar
          ? String(root.bar.searchOverlayQuery || "").trim()
          : ""
        readonly property string activeSearchQuery: syncsWithSearchOverlay
          ? liveOverlayQuery
          : (panel.searchEnabled ? persistedFilterQuery.trim() : "")
        readonly property bool isFiltering: activeSearchQuery.length > 0
        readonly property var displayOrder: isFiltering
          ? DesktopGridLogic.filterAppOrder(root.installedApps, root.slotIndexMap, activeSearchQuery, AppSearch.fuzzyScore)
          : root.liveOrder
        readonly property var displaySlotMap: isFiltering
          ? DesktopGridLogic.indexMapFromOrder(displayOrder)
          : root.slotIndexMap
        property real preFilterContentY: 0
        property int preFilterPage: 0

        function hitTestTileAt(screenX, screenY) {
          return DesktopGridLogic.hitTestTileIndex(
            screenX,
            screenY,
            panel.metrics,
            panel.scrollDirection,
            flick.contentX,
            flick.contentY,
            panel.verticalTopPad,
            viewport.x,
            viewport.y,
            viewport.width,
            viewport.height,
            panel.displayOrder.length
          )
        }

        onSearchEnabledChanged: {
          if (!panel.searchEnabled) panel.persistedFilterQuery = ""
        }

        readonly property string scrollDirection: root.cfg ? root.cfg.desktopAppsScrollDirection : "horizontal"
        readonly property bool isVertical: scrollDirection === "vertical"
        readonly property string tileStyle: root.cfg ? root.cfg.desktopAppsTileStyle : "clean"
        readonly property var metrics: DesktopGridLogic.computeGridMetrics(panel.width, panel.height, root.cfg)
        readonly property int totalApps: displayOrder.length
        readonly property int pageCount: DesktopGridLogic.computePageCount(totalApps, metrics.columns, metrics.rows)
        readonly property int verticalContentHeight: DesktopGridLogic.computeVerticalContentHeight(totalApps, metrics)
        // In vertical scroll mode, pad inside the full-height Flickable canvas
        // instead of clipping below the search pill so scrolling icons glide
        // cleanly past the floating search bar without being sliced mid-screen.
        readonly property int verticalTopPad: isVertical ? metrics.gridOffsetY : 0
        readonly property int verticalBottomPad: isVertical
          ? Math.max(
              metrics.marginBottom,
              (panel.searchEnabled && panel.searchAtBottom)
                ? Math.max(0, panel.height - (metrics.searchBarY - metrics.searchBarGap))
                : 0,
              Math.max(0, panel.height - (metrics.gridOffsetY + metrics.gridHeight))
            )
          : 0

        function buildSearchAnchor() {
          if (!panel.searchEnabled || panel.metrics.searchBarWidth <= 0 || panel.metrics.searchBarHeight <= 0) {
            return null
          }
          const anchorY = (searchPill.visible && searchPill.effectiveY >= 0 && searchPill.effectiveY + searchPill.height <= panel.height)
            ? searchPill.effectiveY
            : panel.metrics.searchBarY
          return {
            screenName: panel.targetScreenName,
            position: panel.searchPosition,
            x: panel.metrics.searchBarX,
            y: anchorY,
            width: panel.metrics.searchBarWidth,
            height: panel.metrics.searchBarHeight
          }
        }

        function openSearchFromGrid(initialQuery) {
          if (!root.bar) return
          const anchor = panel.buildSearchAnchor()
          if (typeof root.bar.openSearchOverlayAt === "function") {
            root.bar.openSearchOverlayAt(anchor, initialQuery || "")
          } else if (typeof root.bar.toggleSearchOverlay === "function") {
            root.bar.toggleSearchOverlay(panel.resolvedScreen)
          }
        }

        function cancelTypeFocusPrime() {
          emptyDesktopSettleTimer.stop()
          typeFocusPrimeTimer.stop()
          panel.typeFocusPriming = false
        }

        onEmptyDesktopFocusedChanged: {
          if (panel.emptyDesktopFocused) {
            emptyDesktopSettleTimer.restart()
          } else {
            panel.cancelTypeFocusPrime()
          }
        }

        onIsFilteringChanged: {
          if (panel.isFiltering) {
            panel.preFilterContentY = flick.contentY
            panel.preFilterPage = panel.currentPage
            if (panel.isVertical) flick.contentY = 0
            else panel.goToPage(0, true)
          } else {
            if (panel.isVertical) {
              const maxScroll = Math.max(0, flick.contentHeight - flick.height)
              flick.contentY = Math.max(0, Math.min(maxScroll, panel.preFilterContentY))
            } else {
              panel.goToPage(panel.preFilterPage, true)
            }
          }
        }

        onActiveSearchQueryChanged: {
          if (panel.isFiltering) {
            if (panel.isVertical) flick.contentY = 0
            else panel.goToPage(0, true)
          }
        }

        property int currentPage: 0
        property bool animateSlots: false
        property bool panelDragging: false
        property var dragApp: null
        property var dragOriginalOrder: []
        property point dragScreenPos: Qt.point(0, 0)
        property int edgeScrollDir: 0
        property real wheelDeltaAccum: 0
        property int swipeStartPage: 0
        property real swipeStartContentX: 0

        function goToPage(pageIndex, instant) {
          if (panel.isVertical) return
          const clamped = Math.max(0, Math.min(panel.pageCount - 1, Math.floor(pageIndex)))
          panel.currentPage = clamped
          if (!instant) root.userActivity()
          const targetX = clamped * flick.width
          pageSnapAnim.stop()
          if (instant || Style.duration(240) === 0) {
            flick.contentX = targetX
          } else {
            pageSnapAnim.from = flick.contentX
            pageSnapAnim.to = targetX
            pageSnapAnim.start()
          }
        }

        function beginDrag(appItem, screenPt) {
          if (!appItem || root.liveOrder.length === 0) return
          pageSnapAnim.stop()
          panel.dragOriginalOrder = root.liveOrder.slice()
          panel.dragApp = appItem
          panel.dragScreenPos = screenPt
          panel.panelDragging = true
          panel.edgeScrollDir = 0
          root.dragActive = true
        }

        function updateDragTarget(screenPt) {
          if (!panel.panelDragging || !panel.dragApp) return
          panel.dragScreenPos = screenPt
          const localX = screenPt.x - panel.metrics.gridOffsetX
          const localY = screenPt.y - panel.metrics.gridOffsetY

          // Check whether the user is holding near a scroll/page-turn edge.
          const edgeZone = Math.max(Style.space(44), Math.round(panel.metrics.cellWidth * 0.45))
          const dir = DesktopGridLogic.edgeAutoScrollDirection(
            localX,
            panel.isVertical ? screenPt.y : localY,
            panel.metrics.gridWidth,
            panel.isVertical ? panel.height : panel.metrics.gridHeight,
            panel.scrollDirection,
            edgeZone
          )
          const canMoveEdge = panel.isVertical
            ? ((dir < 0 && flick.contentY > 0) || (dir > 0 && flick.contentY < Math.max(0, flick.contentHeight - flick.height)))
            : ((dir < 0 && panel.currentPage > 0) || (dir > 0 && panel.currentPage < panel.pageCount - 1))
          const nextEdgeDir = canMoveEdge ? dir : 0
          if (nextEdgeDir !== panel.edgeScrollDir) {
            panel.edgeScrollDir = nextEdgeDir
            if (panel.isVertical) {
              if (nextEdgeDir !== 0) verticalEdgeScrollTimer.start()
              else verticalEdgeScrollTimer.stop()
            } else {
              if (nextEdgeDir !== 0) horizontalEdgePageTimer.restart()
              else horizontalEdgePageTimer.stop()
            }
          }

          const targetSlot = DesktopGridLogic.slotIndexAtPoint(
            localX, localY, panel.metrics, panel.scrollDirection,
            panel.currentPage, flick.contentY, root.liveOrder.length
          )
          const curSlot = root.slotIndexMap[panel.dragApp.id]
          if (targetSlot >= 0 && curSlot !== undefined && targetSlot !== curSlot) {
            root.liveOrder = DesktopGridLogic.moveAppInOrder(root.liveOrder, curSlot, targetSlot)
          }
        }

        function finishDrag(canceled) {
          if (!panel.panelDragging) return
          horizontalEdgePageTimer.stop()
          verticalEdgeScrollTimer.stop()
          panel.edgeScrollDir = 0
          const orig = panel.dragOriginalOrder
          panel.panelDragging = false
          panel.dragApp = null
          panel.dragOriginalOrder = []
          root.dragActive = false

          if (canceled) {
            if (Array.isArray(orig) && orig.length > 0) root.liveOrder = orig
            return
          }
          if (!root.arraysEqual(orig, root.liveOrder)) {
            root.persistOrder(root.liveOrder.slice())
          }
        }

        onPageCountChanged: {
          if (panel.currentPage >= panel.pageCount) {
            panel.goToPage(Math.max(0, panel.pageCount - 1), true)
          }
        }

        onIsVerticalChanged: {
          pageSnapAnim.stop()
          panel.currentPage = 0
          flick.contentX = 0
          flick.contentY = 0
        }

        onWidthChanged: {
          if (!panel.isVertical) panel.goToPage(panel.currentPage, true)
        }

        Component.onCompleted: {
          Qt.callLater(function() {
            panel.animateSlots = true
            if (panel.emptyDesktopFocused) emptyDesktopSettleTimer.restart()
          })
        }

        Timer {
          id: wheelPageCooldown
          interval: 210
          repeat: false
        }

        Timer {
          id: scrollRevealTimer
          interval: 900
          repeat: false
        }

        // Brief settle + 60 ms Exclusive -> OnDemand prime when landing on an
        // empty workspace so typing immediately reaches the desktop layer without
        // requiring a click first, while never blocking other windows or overlays.
        Timer {
          id: emptyDesktopSettleTimer
          interval: 60
          repeat: false
          onTriggered: {
            if (!panel.emptyDesktopFocused) return
            panel.typeFocusPriming = true
            typeFocusPrimeTimer.restart()
            Qt.callLater(function() {
              if (panel.emptyDesktopFocused) typeCatcher.forceActiveFocus()
            })
          }
        }

        Timer {
          id: typeFocusPrimeTimer
          interval: 60
          repeat: false
          onTriggered: panel.typeFocusPriming = false
        }

        Timer {
          id: horizontalEdgePageTimer
          interval: 420
          repeat: true
          onTriggered: {
            if (!panel.panelDragging || panel.isVertical || panel.edgeScrollDir === 0) {
              stop()
              return
            }
            const nextPage = panel.currentPage + panel.edgeScrollDir
            if (nextPage < 0 || nextPage >= panel.pageCount) {
              panel.edgeScrollDir = 0
              stop()
              return
            }
            panel.goToPage(nextPage, false)
            // Immediately preview the dragged icon on the newly reached page.
            panel.updateDragTarget(panel.dragScreenPos)
          }
        }

        Timer {
          id: verticalEdgeScrollTimer
          interval: 16
          repeat: true
          onTriggered: {
            if (!panel.panelDragging || !panel.isVertical || panel.edgeScrollDir === 0) {
              stop()
              return
            }
            const maxScroll = Math.max(0, flick.contentHeight - flick.height)
            const step = Math.max(8, Math.round(panel.metrics.cellHeight * 0.14))
            const nextY = Math.max(0, Math.min(maxScroll, flick.contentY + panel.edgeScrollDir * step))
            if (nextY === flick.contentY) {
              panel.edgeScrollDir = 0
              stop()
              return
            }
            flick.contentY = nextY
            panel.updateDragTarget(panel.dragScreenPos)
          }
        }

        NumberAnimation {
          id: pageSnapAnim
          target: flick
          property: "contentX"
          duration: Style.duration(240)
          easing.type: Easing.OutCubic
        }

        Item {
          id: panelRoot
          anchors.fill: parent
          opacity: root.shouldShow ? 1 : 0

          Behavior on opacity {
            NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }

          // Keyboard catcher on the wallpaper app screen: typing any printable
          // character opens BarSearchOverlay directly over the search pill with
          // that text pre-filled and hands off rapid follow-up keystrokes.
          Item {
            id: typeCatcher
            anchors.fill: parent
            focus: panel.searchEnabled

            Keys.onPressed: function(event) {
              if (!panel.searchEnabled || panel.panelDragging || root.menuApp !== null || root.uninstallApp !== null) return
              const overlayOpen = !!(root.bar && root.bar.searchOverlayOpened)
              if (overlayOpen) {
                if (event.key === Qt.Key_Backspace) {
                  if (root.bar && typeof root.bar.backspaceSearchOverlayInput === "function") {
                    root.bar.backspaceSearchOverlayInput()
                    event.accepted = true
                  }
                  return
                }
                const hasMod = !!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                if (!hasMod && event.text && event.text.length > 0 && !/[\x00-\x1f\x7f]/.test(event.text)) {
                  if (root.bar && typeof root.bar.appendSearchOverlayInput === "function") {
                    root.bar.appendSearchOverlayInput(event.text)
                    event.accepted = true
                  }
                }
                return
              }
              if (event.key === Qt.Key_Escape && panel.persistedFilterQuery.length > 0) {
                panel.persistedFilterQuery = ""
                event.accepted = true
                return
              }
              if (event.key === Qt.Key_Backspace && panel.persistedFilterQuery.length > 0) {
                const trimmed = panel.persistedFilterQuery.slice(0, -1)
                panel.persistedFilterQuery = trimmed
                panel.openSearchFromGrid(trimmed)
                event.accepted = true
                return
              }
              const hasForbiddenMod = !!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
              const ch = SearchEngine.extractTypeToSearchText(event.text, hasForbiddenMod)
              if (!ch) return
              event.accepted = true
              panel.openSearchFromGrid(panel.persistedFilterQuery + ch)
            }
          }

          // Clicking empty wallpaper space focuses typeCatcher so typing starts
          // searching immediately even on workspaces with floating windows.
          MouseArea {
            anchors.fill: parent
            enabled: panel.searchEnabled
            acceptedButtons: Qt.LeftButton
            onPressed: function(mouse) {
              typeCatcher.forceActiveFocus()
              mouse.accepted = false
            }
          }

          // Wheel / touchpad scroll anywhere on the wallpaper flips pages (horizontal)
          // or scrolls smoothly (vertical).
          WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            target: null
            onWheel: function(event) {
              if (panel.panelDragging) return
              root.userActivity()
              if (panel.isVertical) {
                if (flick.contentHeight > flick.height + 1) scrollRevealTimer.restart()
                Util.wheelScroll(flick, event, Math.max(Style.space(96), Math.round(panel.metrics.cellHeight * 1.1)))
                return
              }
              if (panel.pageCount <= 1) return
              const dx = event.angleDelta.x
              const dy = event.angleDelta.y
              const primary = Math.abs(dx) > Math.abs(dy) ? dx : dy
              if (primary === 0) return
              if (wheelPageCooldown.running) return
              panel.wheelDeltaAccum += primary
              if (Math.abs(panel.wheelDeltaAccum) >= 60) {
                const step = panel.wheelDeltaAccum < 0 ? 1 : -1
                panel.wheelDeltaAccum = 0
                const targetPage = Math.max(0, Math.min(panel.pageCount - 1, panel.currentPage + step))
                if (targetPage !== panel.currentPage) {
                  panel.goToPage(targetPage, false)
                  wheelPageCooldown.restart()
                }
              }
            }
          }

          // --- Multifunctional Search Trigger Pill ---
          // When unpinned in vertical scroll mode, sits at the very top (above row 0)
          // or very bottom (below the last row, reached by scrolling all the way down);
          // when desktopAppsSearchFixed is on, stays pinned at the chosen edge.
          Rectangle {
            id: searchPill
            readonly property real maxVerticalScroll: Math.max(0, flick.contentHeight - flick.height)
            readonly property real effectiveY: (!panel.isVertical || panel.searchFixed)
              ? panel.metrics.searchBarY
              : (panel.searchAtBottom
                ? (panel.metrics.searchBarY + (maxVerticalScroll - flick.contentY))
                : (panel.metrics.searchBarY - flick.contentY))
            visible: panel.searchEnabled && panel.metrics.searchBarWidth > 0 && panel.metrics.searchBarHeight > 0
              && effectiveY + height > 0 && effectiveY < panelRoot.height
            x: panel.metrics.searchBarX
            y: effectiveY
            width: panel.metrics.searchBarWidth
            height: panel.metrics.searchBarHeight
            radius: Math.round(height / 2)
            z: 25
            opacity: panel.overlayAnchoredHere ? 0 : 1
            color: Util.alpha(
              Commons.Color.menu.background,
              searchPillMouse.containsMouse ? 0.82 : 0.68
            )
            border.width: 1
            border.color: searchPillMouse.containsMouse
              ? Util.alpha(Commons.Color.accent, 0.72)
              : Util.alpha("#FFFFFF", 0.18)

            Behavior on opacity {
              NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
            }
            Behavior on color {
              ColorAnimation { duration: Style.duration(140) }
            }
            Behavior on border.color {
              ColorAnimation { duration: Style.duration(140) }
            }

            Text {
              id: searchGlyph
              anchors.left: parent.left
              anchors.leftMargin: Style.space(14)
              anchors.verticalCenter: parent.verticalCenter
              text: "󰍉"
              textFormat: Text.PlainText
              color: (searchPillMouse.containsMouse || panel.persistedFilterQuery.length > 0)
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.popups.text, 0.80)
              font.family: Style.font.family
              font.pixelSize: Style.font.body + Style.space(2)
            }

            Text {
              anchors.left: searchGlyph.right
              anchors.leftMargin: Style.space(10)
              anchors.right: searchPillRightControls.visible ? searchPillRightControls.left : parent.right
              anchors.rightMargin: searchPillRightControls.visible ? Style.space(8) : Style.space(14)
              anchors.verticalCenter: parent.verticalCenter
              text: panel.persistedFilterQuery.length > 0
                ? panel.persistedFilterQuery
                : strings.t("searchOverlayPlaceholder")
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: panel.persistedFilterQuery.length > 0
                ? Commons.Color.popups.text
                : Util.alpha(Commons.Color.popups.text, searchPillMouse.containsMouse ? 0.78 : 0.56)
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: searchPillMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                  if (root.bar && typeof root.bar.openSettings === "function") root.bar.openSettings()
                  return
                }
                panel.openSearchFromGrid(panel.persistedFilterQuery)
              }
            }

            Row {
              id: searchPillRightControls
              visible: panel.persistedFilterQuery.length > 0
              anchors.right: parent.right
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)
              z: 2

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: Style.space(20)
                width: Math.max(height, pillMatchCountText.implicitWidth + Style.space(10))
                radius: height / 2
                color: Util.alpha(Commons.Color.accent, 0.22)
                border.width: 1
                border.color: Util.alpha(Commons.Color.accent, 0.45)

                Text {
                  id: pillMatchCountText
                  anchors.centerIn: parent
                  text: String(panel.displayOrder.length)
                  textFormat: Text.PlainText
                  color: Commons.Color.accent
                  font.family: Style.font.menuFamily
                  font.pixelSize: Style.font.caption
                  font.weight: Font.DemiBold
                }
              }

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(22)
                height: Style.space(22)
                radius: width / 2
                color: pillClearMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.18) : "transparent"

                Text {
                  anchors.centerIn: parent
                  text: "×"
                  textFormat: Text.PlainText
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body + Style.space(2)
                }

                MouseArea {
                  id: pillClearMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: panel.persistedFilterQuery = ""
                }
              }
            }
          }

          // --- Main Grid Viewport ---
          Item {
            id: viewport
            x: panel.metrics.gridOffsetX
            y: panel.isVertical ? 0 : panel.metrics.gridOffsetY
            width: panel.metrics.gridWidth
            height: panel.isVertical ? panelRoot.height : panel.metrics.gridHeight

            Flickable {
              id: flick
              anchors.fill: parent
              clip: true
              contentWidth: panel.isVertical ? width : Math.max(width, panel.pageCount * width)
              contentHeight: panel.isVertical
                ? (panel.verticalTopPad + panel.verticalContentHeight + panel.verticalBottomPad)
                : height
              flickableDirection: panel.isVertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
              boundsBehavior: panel.isVertical ? Flickable.StopAtBounds : Flickable.DragOverBounds
              interactive: !panel.panelDragging && !verticalScrollMouse.dragging

              onContentYChanged: {
                if (panel.isVertical && panel.animateSlots && flick.contentHeight > flick.height + 1) {
                  scrollRevealTimer.restart()
                }
              }

              onDragStarted: {
                pageSnapAnim.stop()
                panel.swipeStartPage = panel.currentPage
                panel.swipeStartContentX = flick.contentX
              }

              onDragEnded: {
                if (panel.isVertical || panel.pageCount <= 1) return
                const deltaX = flick.contentX - panel.swipeStartContentX
                const swipeThreshold = Math.max(Style.space(56), flick.width * 0.14)
                let target = panel.swipeStartPage
                if (deltaX > swipeThreshold) target = panel.swipeStartPage + 1
                else if (deltaX < -swipeThreshold) target = panel.swipeStartPage - 1
                else target = DesktopGridLogic.pageFromContentX(flick.contentX, flick.width, panel.pageCount)
                panel.goToPage(target, false)
              }

              onMovementEnded: {
                if (panel.isVertical || panel.pageCount <= 1 || pageSnapAnim.running) return
                const snapped = DesktopGridLogic.pageFromContentX(flick.contentX, flick.width, panel.pageCount)
                panel.goToPage(snapped, false)
              }

              // Stable app tile canvas: Repeater binds to installedApps (stable by ID),
              // while each tile animates x/y reactively from root.slotIndexMap.
              Item {
                id: canvas
                width: flick.contentWidth
                height: flick.contentHeight

                MouseArea {
                  anchors.fill: parent
                  enabled: panel.searchEnabled
                  acceptedButtons: Qt.LeftButton
                  onPressed: function(mouse) {
                    typeCatcher.forceActiveFocus()
                    mouse.accepted = false
                  }
                }

                Repeater {
                  model: root.installedApps

                  delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index

                    readonly property string appId: modelData.id
                    readonly property int slotIdx: panel.displaySlotMap[appId] !== undefined ? panel.displaySlotMap[appId] : -1
                    readonly property bool matchesFilter: slotIdx >= 0
                    readonly property var pos: matchesFilter
                      ? DesktopGridLogic.slotPosition(slotIdx, panel.metrics, panel.scrollDirection)
                      : ({ x: 0, y: 0, page: 0, col: 0, row: 0 })
                    readonly property bool isBeingDragged: panel.panelDragging && panel.dragApp && panel.dragApp.id === appId
                    readonly property bool hovered: tileMouse.containsMouse && !panel.panelDragging
                    onHoveredChanged: {
                      if (tile.hovered) panel.hoveredTileId = tile.appId
                      else if (panel.hoveredTileId === tile.appId) panel.hoveredTileId = ""
                    }
                    Component.onDestruction: {
                      if (panel.hoveredTileId === tile.appId) panel.hoveredTileId = ""
                    }
                    readonly property bool searchSelected: panel.isFiltering && matchesFilter && !!(root.bar && root.bar.searchOverlaySelectedAppId === appId)
                    readonly property bool pressed: tileMouse.pressed && !panel.panelDragging
                    readonly property bool showLabel: panel.tileStyle !== "iconOnly"
                    readonly property bool isGlass: panel.tileStyle === "glass"
                    readonly property string iconSource: root.iconSourceFor(modelData.entry)

                    x: pos.x
                    y: panel.verticalTopPad + pos.y
                    width: panel.metrics.cellWidth
                    height: panel.metrics.cellHeight

                    // Skip painting filtered-out apps and off-screen pages/rows while
                    // keeping 1-cell prefetch margin so scrolling stays smooth.
                    visible: matchesFilter && (isBeingDragged
                      || (x + width >= flick.contentX - width
                          && x <= flick.contentX + flick.width + width
                          && y + height >= flick.contentY - height
                          && y <= flick.contentY + flick.height + height))

                    Behavior on x {
                      enabled: tile.matchesFilter && !tile.isBeingDragged && panel.animateSlots && !flick.dragging
                      NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                    }
                    Behavior on y {
                      enabled: tile.matchesFilter && !tile.isBeingDragged && panel.animateSlots && !flick.dragging
                      NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                    }

                    // Landing slot placeholder while this app is being dragged.
                    Rectangle {
                      visible: tile.isBeingDragged
                      anchors.centerIn: parent
                      width: panel.metrics.tileWidth
                      height: panel.metrics.tileHeight
                      radius: Style.space(14)
                      color: Util.alpha(Commons.Color.accent, 0.14)
                      border.width: Math.max(1, Style.space(2))
                      border.color: Util.alpha(Commons.Color.accent, 0.55)
                    }

                    // Interactive tile surface hugging the app icon + label cleanly.
                    Rectangle {
                      id: tileCard
                      visible: !tile.isBeingDragged
                      anchors.centerIn: parent
                      width: panel.metrics.tileWidth
                      height: panel.metrics.tileHeight
                      radius: Style.space(14)
                      color: tile.searchSelected
                        ? Util.alpha(Commons.Color.accent, tile.isGlass ? 0.28 : 0.22)
                        : (tile.isGlass
                          ? Util.alpha(Commons.Color.menu.background, tile.hovered ? 0.74 : 0.56)
                          : (tile.hovered ? Util.alpha("#FFFFFF", 0.14) : "transparent"))
                      border.width: tile.searchSelected
                        ? Math.max(1, Style.space(2))
                        : ((tile.isGlass || tile.hovered) ? 1 : 0)
                      border.color: tile.searchSelected
                        ? Commons.Color.accent
                        : (tile.hovered
                          ? Util.alpha(Commons.Color.accent, tile.isGlass ? 0.65 : 0.45)
                          : Util.alpha("#FFFFFF", 0.16))
                      scale: tile.pressed ? 0.93 : ((tile.hovered || tile.searchSelected) ? 1.04 : 1.0)

                      Behavior on scale {
                        NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                      }
                      Behavior on color {
                        ColorAnimation { duration: Style.duration(120) }
                      }

                      Column {
                        anchors.centerIn: parent
                        width: Math.max(panel.metrics.iconSize, parent.width - Style.space(10))
                        spacing: tile.showLabel ? Style.space(6) : 0

                        Item {
                          anchors.horizontalCenter: parent.horizontalCenter
                          width: panel.metrics.iconSize
                          height: panel.metrics.iconSize

                          // Subtle drop shadow behind the app icon for contrast on bright wallpapers.
                          Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: Style.space(2)
                            width: parent.width * 0.84
                            height: parent.height * 0.84
                            radius: width * 0.24
                            color: Util.alpha("#000000", tile.isGlass ? 0.22 : 0.30)
                            visible: appIcon.status === Image.Ready
                          }

                          Image {
                            id: appIcon
                            anchors.fill: parent
                            source: tile.iconSource
                            sourceSize: Qt.size(
                              Math.max(32, Math.ceil(width * (panel.screen ? panel.screen.devicePixelRatio : 1))),
                              Math.max(32, Math.ceil(height * (panel.screen ? panel.screen.devicePixelRatio : 1)))
                            )
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            asynchronous: true
                          }
                        }

                        Item {
                          visible: tile.showLabel
                          width: parent.width
                          height: Math.min(labelText.implicitHeight, Math.ceil(Style.font.caption * 2.8))

                          // Soft dark drop-shadow text for crisp readability over any wallpaper.
                          Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            anchors.leftMargin: 1
                            text: tile.modelData.name
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: Util.alpha("#000000", 0.78)
                            font.family: Style.font.menuFamily
                            font.pixelSize: Style.font.caption
                            font.weight: Font.Medium
                          }

                          Text {
                            id: labelText
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            text: tile.modelData.name
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: tile.isGlass ? Commons.Color.popups.text : "#FFFFFF"
                            font.family: Style.font.menuFamily
                            font.pixelSize: Style.font.caption
                            font.weight: Font.Medium
                          }
                        }
                      }
                    }

                    // Sleek hover pill label in Icon-Only mode positioned cleanly beneath the focus box.
                    Rectangle {
                      visible: !tile.isBeingDragged && !tile.showLabel && tile.hovered
                      anchors.horizontalCenter: tileCard.horizontalCenter
                      anchors.top: tileCard.bottom
                      anchors.topMargin: Style.space(4)
                      width: Math.min(tile.width - Style.space(6), iconOnlyHoverText.implicitWidth + Style.space(14))
                      height: iconOnlyHoverText.implicitHeight + Style.space(4)
                      radius: height / 2
                      color: Util.alpha(Commons.Color.menu.background, 0.86)
                      border.width: 1
                      border.color: Util.alpha(Commons.Color.popups.text, 0.22)

                      Text {
                        id: iconOnlyHoverText
                        anchors.centerIn: parent
                        width: parent.width - Style.space(10)
                        text: tile.modelData.name
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: Commons.Color.popups.text
                        font.family: Style.font.menuFamily
                        font.pixelSize: Math.max(9, Style.font.caption - 1)
                        font.weight: Font.Medium
                      }
                    }

                    MouseArea {
                      id: tileMouse
                      anchors.centerIn: parent
                      width: panel.metrics.tileWidth
                      height: panel.metrics.tileHeight
                      hoverEnabled: true
                      acceptedButtons: Qt.LeftButton | Qt.RightButton
                      cursorShape: panel.panelDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                      preventStealing: true

                      property bool didDrag: false
                      property point pressScreenPt: Qt.point(0, 0)

                      onPressed: function(mouse) {
                        emptyDesktopSettleTimer.stop()
                        if (mouse.button === Qt.RightButton) {
                          if (panel.panelDragging) {
                            panel.finishDrag(true)
                          } else {
                            const pt = tileMouse.mapToItem(panelRoot, mouse.x, mouse.y)
                            root.openContextMenu(tile.modelData, panel.resolvedScreen, pt)
                          }
                          return
                        }
                        didDrag = false
                        pressScreenPt = tileMouse.mapToItem(panelRoot, mouse.x, mouse.y)
                      }

                      onPositionChanged: function(mouse) {
                        if (panel.isFiltering) return
                        if (!(mouse.buttons & Qt.LeftButton)) return
                        const curPt = tileMouse.mapToItem(panelRoot, mouse.x, mouse.y)
                        if (!didDrag) {
                          const dx = curPt.x - pressScreenPt.x
                          const dy = curPt.y - pressScreenPt.y
                          if (Math.hypot(dx, dy) < 8) return
                          didDrag = true
                          panel.beginDrag(tile.modelData, curPt)
                        }
                        panel.updateDragTarget(curPt)
                      }

                      onReleased: function(mouse) {
                        if (mouse.button !== Qt.LeftButton) return
                        if (didDrag) {
                          didDrag = false
                          panel.finishDrag(false)
                        } else if (containsMouse) {
                          panel.persistedFilterQuery = ""
                          root.launchEntry(tile.modelData.entry)
                        }
                      }

                      onCanceled: {
                        if (didDrag) {
                          didDrag = false
                          panel.finishDrag(true)
                        }
                      }
                    }
                  }
                }
              }
            }

            // Empty-match pill when a persisted filter has 0 matching apps on the grid.
            Rectangle {
              visible: !panel.syncsWithSearchOverlay && panel.persistedFilterQuery.length > 0 && panel.displayOrder.length === 0
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.space(24), emptyFilterRow.implicitWidth + Style.space(28))
              height: emptyFilterRow.implicitHeight + Style.space(20)
              radius: Style.space(14)
              color: Util.alpha(Commons.Color.menu.background, 0.76)
              border.width: 1
              border.color: Util.alpha("#FFFFFF", 0.16)

              Row {
                id: emptyFilterRow
                anchors.centerIn: parent
                spacing: Style.space(12)

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(implicitWidth, Math.max(Style.space(80), viewport.width - Style.space(140)))
                  elide: Text.ElideRight
                  text: strings.t("noAppsMatch").arg(panel.persistedFilterQuery.trim())
                  textFormat: Text.PlainText
                  color: Commons.Color.popups.text
                  font.family: Style.font.menuFamily
                  font.pixelSize: Style.font.body
                }

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  height: Style.space(26)
                  width: emptyFilterClearText.implicitWidth + Style.space(16)
                  radius: height / 2
                  color: emptyFilterClearMouse.containsMouse
                    ? Util.alpha(Commons.Color.accent, 0.30)
                    : Util.alpha(Commons.Color.accent, 0.18)
                  border.width: 1
                  border.color: Util.alpha(Commons.Color.accent, 0.55)

                  Text {
                    id: emptyFilterClearText
                    anchors.centerIn: parent
                    text: strings.t("desktopAppsSearchClear")
                    textFormat: Text.PlainText
                    color: Commons.Color.accent
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.caption
                    font.weight: Font.DemiBold
                  }

                  MouseArea {
                    id: emptyFilterClearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.persistedFilterQuery = ""
                  }
                }
              }
            }
          }

          // --- Auto-Hiding Interactive Vertical Scrollbar Overlay (Down Scroll Mode) ---
          // Floats on the screen's left or right edge with zero impact on grid centering,
          // staying hidden until actively scrolling or hovered/dragged.
          Item {
            id: verticalScrollbar
            readonly property var geom: DockLogic.scrollbarGeometry(
              flick.contentY,
              flick.contentHeight,
              flick.height,
              height,
              Style.space(32)
            )
            readonly property bool active: verticalScrollMouse.containsMouse || verticalScrollMouse.dragging
            readonly property bool revealed: active || flick.moving || scrollRevealTimer.running

            visible: panel.isVertical && geom.scrollable && !panel.panelDragging
            x: panel.scrollbarOnLeft ? 0 : (panelRoot.width - width)
            width: Style.space(20)
            y: Math.max(Style.space(14), panel.metrics.marginTop)
            height: Math.max(Style.space(48), panelRoot.height - y - Math.max(Style.space(14), panel.metrics.marginBottom))
            z: 20

            Item {
              anchors.fill: parent
              opacity: verticalScrollbar.revealed ? 1.0 : 0.0

              Behavior on opacity {
                NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
              }

              // Subtle translucent track rail.
              Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: verticalScrollbar.active ? Style.space(7) : Style.space(4)
                radius: width / 2
                color: Util.alpha(Commons.Color.menu.background, verticalScrollbar.active ? 0.56 : 0.30)
                border.width: verticalScrollbar.active ? 1 : 0
                border.color: Util.alpha("#FFFFFF", 0.16)

                Behavior on width {
                  NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                }
                Behavior on color {
                  ColorAnimation { duration: Style.duration(120) }
                }
              }

              // Draggable scrollbar thumb.
              Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: verticalScrollbar.geom.thumbPos
                width: verticalScrollbar.active ? Style.space(7) : Style.space(4)
                height: verticalScrollbar.geom.thumbLength
                radius: width / 2
                color: verticalScrollMouse.dragging
                  ? Commons.Color.accent
                  : (verticalScrollMouse.containsMouse
                    ? Util.alpha(Commons.Color.accent, 0.85)
                    : Util.alpha("#FFFFFF", 0.68))

                Behavior on width {
                  NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                }
                Behavior on color {
                  ColorAnimation { duration: Style.duration(120) }
                }
              }
            }

            MouseArea {
              id: verticalScrollMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
              preventStealing: true

              property bool dragging: false
              property real grabOffsetY: 0

              function scrollToThumbY(targetThumbY) {
                const g = verticalScrollbar.geom
                if (!g.scrollable) return
                flick.contentY = DockLogic.scrollOffsetFromThumb(targetThumbY, g.maxThumbTravel, g.maxScroll)
              }

              onPressed: function(mouse) {
                const g = verticalScrollbar.geom
                if (!g.scrollable) return
                dragging = true
                if (mouse.y >= g.thumbPos && mouse.y <= g.thumbPos + g.thumbLength) {
                  grabOffsetY = mouse.y - g.thumbPos
                } else {
                  grabOffsetY = g.thumbLength / 2
                  scrollToThumbY(mouse.y - grabOffsetY)
                }
              }

              onPositionChanged: function(mouse) {
                if (!dragging) return
                scrollToThumbY(mouse.y - grabOffsetY)
              }

              onReleased: {
                if (dragging) scrollRevealTimer.restart()
                dragging = false
              }
              onCanceled: dragging = false
            }
          }

          // --- Horizontal Edge Page-Turn Glow Indicators (only while dragging near edge) ---
          Rectangle {
            visible: !panel.isVertical && panel.panelDragging && panel.edgeScrollDir < 0 && panel.currentPage > 0
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.verticalCenter: viewport.verticalCenter
            width: Style.space(34)
            height: Style.space(76)
            radius: Style.space(17)
            color: Util.alpha(Commons.Color.menu.background, 0.72)
            border.width: 1
            border.color: Util.alpha(Commons.Color.accent, 0.75)

            Text {
              anchors.centerIn: parent
              text: "‹"
              textFormat: Text.PlainText
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.heading + Style.space(6)
              font.bold: true
            }
          }

          Rectangle {
            visible: !panel.isVertical && panel.panelDragging && panel.edgeScrollDir > 0 && panel.currentPage < panel.pageCount - 1
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: viewport.verticalCenter
            width: Style.space(34)
            height: Style.space(76)
            radius: Style.space(17)
            color: Util.alpha(Commons.Color.menu.background, 0.72)
            border.width: 1
            border.color: Util.alpha(Commons.Color.accent, 0.75)

            Text {
              anchors.centerIn: parent
              text: "›"
              textFormat: Text.PlainText
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.heading + Style.space(6)
              font.bold: true
            }
          }

          // --- Phone-Style Page Indicator Dots (Horizontal Paged Mode) ---
          Rectangle {
            id: pageIndicatorPill
            visible: !panel.isVertical && panel.pageCount > 1
            anchors.horizontalCenter: viewport.horizontalCenter

            HoverHandler {
              id: pageDotsHover
            }
            y: {
              if (panel.pageIndicatorAtTop) {
                const minTopY = (panel.searchEnabled && !panel.searchAtBottom)
                  ? (panel.metrics.searchBarY + panel.metrics.searchBarHeight + Style.space(8))
                  : Style.space(10)
                return Math.max(minTopY, panel.metrics.gridOffsetY - height - Style.space(8))
              }
              const maxBottomY = (panel.searchEnabled && panel.searchAtBottom)
                ? (panel.metrics.searchBarY - height - Style.space(8))
                : (panel.height - height - Style.space(10))
              return Math.max(Style.space(8), Math.min(maxBottomY, panel.metrics.gridOffsetY + panel.metrics.gridHeight + Style.space(8)))
            }
            height: Style.space(24)
            width: pageDotsRow.implicitWidth + Style.space(18)
            radius: height / 2
            color: Util.alpha(Commons.Color.menu.background, 0.48)
            border.width: 1
            border.color: Util.alpha("#FFFFFF", 0.14)

            Row {
              id: pageDotsRow
              anchors.centerIn: parent
              spacing: Style.space(7)

              Text {
                text: "‹"
                textFormat: Text.PlainText
                color: panel.currentPage > 0 ? "#FFFFFF" : Util.alpha("#FFFFFF", 0.28)
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -Style.space(4)
                  enabled: panel.currentPage > 0
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: panel.goToPage(panel.currentPage - 1, false)
                }
              }

              Repeater {
                model: panel.pageCount

                delegate: Rectangle {
                  required property int index
                  readonly property bool isActive: index === panel.currentPage

                  anchors.verticalCenter: parent.verticalCenter
                  width: isActive ? Style.space(18) : Style.space(7)
                  height: Style.space(7)
                  radius: height / 2
                  color: isActive ? Commons.Color.accent : Util.alpha("#FFFFFF", 0.42)

                  Behavior on width {
                    NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                  }
                  Behavior on color {
                    ColorAnimation { duration: Style.duration(150) }
                  }

                  MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Style.space(4)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.goToPage(index, false)
                  }
                }
              }

              Text {
                text: "›"
                textFormat: Text.PlainText
                color: panel.currentPage < panel.pageCount - 1 ? "#FFFFFF" : Util.alpha("#FFFFFF", 0.28)
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -Style.space(4)
                  enabled: panel.currentPage < panel.pageCount - 1
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: panel.goToPage(panel.currentPage + 1, false)
                }
              }
            }
          }

          // --- Floating Drag Ghost (lifted smoothly above viewport) ---
          Rectangle {
            id: dragGhost
            visible: panel.panelDragging && panel.dragApp !== null
            width: panel.metrics.tileWidth
            height: panel.metrics.tileHeight
            x: Math.round(panel.dragScreenPos.x - width / 2)
            y: Math.round(panel.dragScreenPos.y - height / 2)
            radius: Style.space(16)
            scale: visible ? 1.08 : 0.92
            color: Util.alpha(Commons.Color.menu.background, panel.tileStyle === "glass" ? 0.82 : 0.62)
            border.width: Math.max(1, Style.space(2))
            border.color: Util.alpha(Commons.Color.accent, 0.72)

            Behavior on scale {
              NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }

            Column {
              anchors.centerIn: parent
              width: parent.width - Style.space(12)
              spacing: panel.tileStyle === "iconOnly" ? 0 : Style.space(5)

              Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: panel.metrics.iconSize
                height: panel.metrics.iconSize
                source: panel.dragApp ? root.iconSourceFor(panel.dragApp.entry) : ""
                sourceSize: Qt.size(
                  Math.max(32, Math.ceil(width * (panel.screen ? panel.screen.devicePixelRatio : 1))),
                  Math.max(32, Math.ceil(height * (panel.screen ? panel.screen.devicePixelRatio : 1)))
                )
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
              }

              Text {
                visible: panel.tileStyle !== "iconOnly"
                width: parent.width
                text: panel.dragApp ? panel.dragApp.name : ""
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: Commons.Color.popups.text
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                font.weight: Font.DemiBold
              }
            }
          }
        }
      }
    }
  }

  // --- Omarchy-Style Right-Click App Context Menu & Uninstall Confirmation Overlay ---
  PanelWindow {
    id: contextOverlay

    readonly property bool hasOverlay: root.screenActive && root.overlayScreen !== null && (root.menuApp !== null || root.uninstallApp !== null)
    screen: root.overlayScreen
    visible: hasOverlay
    color: "transparent"
    WlrLayershell.namespace: "omarchy-desktop-apps-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: hasOverlay ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    Item {
      id: overlayKeyScope
      anchors.fill: parent
      focus: contextOverlay.hasOverlay

      Keys.onPressed: function(event) {
        if (root.uninstallApp) {
          if (uninstallConfirm.handleKey(event)) event.accepted = true
          return
        }
        if (event.key === Qt.Key_Escape) {
          root.closeContextOverlays()
          event.accepted = true
        }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.closeContextOverlays()
      }

      // Exact Omarchy App Menu right-click popup (Open / Keep or Remove from Dock / Uninstall).
      BorderSurface {
        id: appMenu

        readonly property var appItem: root.menuApp
        readonly property var entry: appItem ? appItem.entry : null
        readonly property bool pinned: root.isPinned(entry)

        visible: appItem !== null && root.uninstallApp === null
        width: Math.max(Style.space(160), appMenuColumn.implicitWidth) + padding * 2
        height: appMenuColumn.implicitHeight + padding * 2
        x: Commons.I18n.rightToLeft
          ? Math.max(Style.gapsOut, root.menuPoint.x - width)
          : Math.max(Style.gapsOut, Math.min(root.menuPoint.x, contextOverlay.width - width - Style.gapsOut))
        y: Math.max(Style.gapsOut, Math.min(root.menuPoint.y, contextOverlay.height - height - Style.gapsOut))
        radius: Style.cornerRadius
        color: Commons.Color.popups.background
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
        padding: Style.spacing.sm

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
        }

        Column {
          id: appMenuColumn
          x: appMenu.contentLeftInset
          y: appMenu.contentTopInset
          width: appMenu.width - appMenu.contentLeftInset - appMenu.contentRightInset

          ContextMenuRow {
            text: strings.t("open")
            onTriggered: {
              const entry = appMenu.entry
              root.closeContextOverlays()
              if (entry) root.launchEntry(entry)
            }
          }

          ContextMenuRow {
            text: appMenu.pinned ? strings.t("removeFromDock") : strings.t("keepInDock")
            onTriggered: {
              const entry = appMenu.entry
              root.closeContextOverlays()
              if (entry) root.togglePin(entry)
            }
          }

          ContextMenuRow {
            text: strings.t("uninstall")
            onTriggered: root.requestUninstall(appMenu.appItem)
          }
        }
      }

      ConfirmDialog {
        id: uninstallConfirm
        anchors.fill: parent
        opened: root.uninstallApp !== null
        z: 10
        message: strings.t("uninstallConfirm").arg(root.uninstallApp ? root.uninstallApp.name : "")
        confirmText: strings.t("uninstall")
        background: Commons.Color.menu.background
        foreground: Commons.Color.menu.text
        scrim: Commons.Color.menu.scrim
        selectedBackground: Commons.Color.menu.selectedBackground
        selectedText: Commons.Color.menu.selectedText
        fontFamily: Style.font.menuFamily
        cornerRadius: Style.cornerRadius
        onCanceled: root.cancelUninstall()
        onConfirmed: root.confirmUninstall()
      }
    }
  }

  component ContextMenuRow: Rectangle {
    id: row

    property string text: ""
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.spacing.popupRowHeight : 0
    radius: Style.cornerRadius
    color: rowMouse.containsMouse ? Style.hoverFill : "transparent"

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      textFormat: Text.PlainText
      text: row.text
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.triggered()
    }
  }
}

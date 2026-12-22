import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/AppSearch.js" as AppSearch
import "../lib/DockLogic.js" as DockLogic
import "../lib/OmarchySettingsSearch.js" as OmarchySettings
import "../lib/SearchEngine.js" as SearchEngine

// Alfred / Ulauncher-style multifunctional search overlay for Nav Bar:
//   - Fuzzy app search & instant launch
//   - Omarchy menu & settings search (parsed dynamically from omarchy-menu.jsonc)
//   - Live safe math calculator (Enter copies result to clipboard)
//   - Default-terminal command execution (`> cmd` / `$ cmd` or Alt+Enter)
//   - Direct URL launch & default-browser web search using the browser's own
//     configured default search engine
Item {
  id: root

  property var bar: null
  readonly property string omarchyPath: (bar && bar.omarchyPath) || Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property var primaryDock: bar && typeof bar.primaryDock === "function" ? bar.primaryDock() : null

  DefaultBrowserProbe {
    id: browserProbe
    onBrowserSearchChanged: if (root.opened) root.rebuild()
  }

  property bool opened: false
  property var anchorRect: null
  property string queryText: ""
  property int selectedIndex: 0
  property var results: []
  property var configuredHiddenEntryIds: ({})
  property string copiedFeedback: ""

  signal appLaunched()

  readonly property bool anchoredToGrid: anchorRect !== null
    && Number(anchorRect.width) > 0
    && Number(anchorRect.height) > 0
  readonly property string activeAnchorScreenName: opened && anchoredToGrid
    ? String(anchorRect.screenName || "")
    : ""
  readonly property string selectedAppId: {
    if (!opened || selectedIndex < 0 || selectedIndex >= results.length) return ""
    const item = results[selectedIndex]
    if (!item || item.kind !== "app" || !item.entry) return ""
    return DockLogic.normalizeId(item.entry.id)
  }

  // Live Omarchy menu & settings index (watched directly from Omarchy's JSONC files).
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string defaultMenuPath: root.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
  readonly property string userMenuPath: root.homeDir ? (root.homeDir + "/.config/omarchy/extensions/omarchy-menu.jsonc") : ""
  readonly property string omarchyLanguage: Commons.I18n.language || "en"
  property var defaultMenuItems: []
  property var userMenuItems: []
  property var menuCatalog: ({})
  property var settingsIndex: []

  onOmarchyLanguageChanged: {
    if (root.omarchyLanguage === "en") {
      root.menuCatalog = ({})
      root.rebuildSettingsIndex()
    } else {
      menuCatalogFile.reload()
    }
  }

  readonly property int maxVisibleRows: 7
  readonly property int rowHeight: Math.max(Style.space(48), Math.round(Style.space(52)))
  readonly property int inputHeight: anchoredToGrid
    ? Math.max(Style.space(40), Math.min(Style.space(56), Math.round(Number(anchorRect.height) || Style.space(48))))
    : Math.max(Style.space(52), Math.round(Style.space(56)))
  readonly property int footerHeight: Math.max(Style.space(28), Math.round(Style.space(30)))
  readonly property int borderWidth: Math.max(1, Style.space(2))
  readonly property int baseCardWidth: Math.min(Math.max(Style.space(360), panel.width - Style.space(64)), Style.space(620))
  readonly property int cardWidth: anchoredToGrid
    ? Math.min(panel.width - Style.space(32), Math.max(baseCardWidth, Math.round(Number(anchorRect.width) || 0)))
    : baseCardWidth
  readonly property int listHeight: Math.min(root.results.length, root.maxVisibleRows) * root.rowHeight
  readonly property int cardHeight: root.inputHeight
    + (root.results.length > 0 ? (Style.space(1) + root.listHeight + Style.space(8)) : Style.space(4))
    + root.footerHeight
    + root.borderWidth * 2
  readonly property int cardX: {
    if (!anchoredToGrid) return Math.round((panel.width - cardWidth) / 2)
    const center = Number(anchorRect.x || 0) + Number(anchorRect.width || 0) / 2
    const desired = Math.round(center - cardWidth / 2)
    return Math.max(Style.space(16), Math.min(panel.width - cardWidth - Style.space(16), desired))
  }
  readonly property int cardY: {
    if (!anchoredToGrid) return Math.round(Math.max(Style.space(56), panel.height * 0.16))
    const desired = anchorRect.position === "bottom"
      ? Math.round(Number(anchorRect.y || 0) + Number(anchorRect.height || 0) - cardHeight)
      : Math.round(Number(anchorRect.y || 0))
    return Math.max(Style.space(12), Math.min(panel.height - cardHeight - Style.space(12), desired))
  }

  readonly property var leadItem: root.results.length > 0 ? root.results[0] : null
  readonly property string leadGlyph: {
    if (!leadItem) return "󰍉"
    if (leadItem.kind === "terminal") return "󰆍"
    if (leadItem.kind === "math") return "󰪚"
    if (leadItem.kind === "setting") return leadItem.icon || ""
    if (leadItem.kind === "url" || leadItem.kind === "web") return "󰖟"
    return "󰍉"
  }
  readonly property string leadGlyphFont: (leadItem && leadItem.kind === "setting" && leadItem.iconFont)
    ? leadItem.iconFont
    : Style.font.family

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function loadConfiguredHides(rawText) {
    const next = ({})
    const lines = String(rawText || "").split(/\n/)
    for (let i = 0; i < lines.length; i++) {
      const id = DockLogic.normalizeId(lines[i])
      if (id.length > 0) next[id] = true
    }
    root.configuredHiddenEntryIds = next
    if (root.opened) root.rebuild()
  }

  function isHiddenEntry(entry) {
    const id = DockLogic.normalizeId(entry && entry.id)
    if (!id) return true
    if (root.configuredHiddenEntryIds[id] === true) return true
    const dock = root.primaryDock
    if (dock && dock.desktopHiddenEntryIds && dock.desktopHiddenEntryIds[id] === true) return true
    return false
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

  function launchApp(entry) {
    if (!entry) return
    const dock = root.primaryDock
    if (dock && typeof dock.launchEntry === "function") {
      dock.launchEntry(entry)
      return
    }
    const id = String(entry.id || "")
    if (!id) return
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
  }

  function openInBrowser(url) {
    const target = String(url || "").trim()
    if (!target || (target.indexOf("https://") !== 0 && target.indexOf("http://") !== 0)) return
    Util.execArgv(["omarchy-launch-browser", target])
  }

  function launchWebAction(action) {
    if (!action) return
    if (action.launchMode === "cli-search") {
      const term = String(action.title || action.query || "").trim()
      if (!term) return
      Util.execArgv(["omarchy-launch-browser", "--search", term])
      return
    }
    root.openInBrowser(action.url)
  }

  function runInTerminal(command) {
    const cmd = String(command || "").trim()
    if (!cmd) {
      Util.execArgv(["omarchy-launch-terminal"])
      return
    }
    const userShell = Quickshell.env("SHELL") || "/bin/bash"
    Util.execArgv([
      "omarchy-launch-terminal",
      "-e",
      "/bin/sh",
      "-c",
      's="$1"; shift; printf "\\033[2m$ %s\\033[0m\\n" "$1"; "$s" -ic "$1"; printf "\\n"; exec "$s" -i',
      "_",
      userShell,
      cmd
    ])
  }

  function rebuildSettingsIndex() {
    const extraEntries = [{
      id: "nav-bar.settings",
      icon: "󰒓",
      label: strings.t("settingsTooltip"),
      parentPath: strings.t("title"),
      description: strings.t("subtitle"),
      aliases: ["studio bar", "omarchy studio bar", "nav bar", "navbar", "bar settings", "dock bar"],
      customAction: "nav-bar-settings"
    }]
    root.settingsIndex = OmarchySettings.buildSettingsIndex(
      root.defaultMenuItems,
      root.userMenuItems,
      root.menuCatalog,
      extraEntries
    )
    if (root.opened) root.rebuild()
  }

  function openOmarchySetting(item) {
    if (!item) return
    if (item.customAction === "nav-bar-settings") {
      if (root.bar && typeof root.bar.openSettings === "function") {
        root.bar.openSettings("")
      } else {
        Util.execArgv(["omarchy-shell", "shell", "toggle", "io.github.kevixx.who-let-the-dock-bar"])
      }
      return
    }
    const route = String(item.route || "").trim()
    if (!route) return
    Qt.callLater(function() {
      Util.execArgv(["omarchy-menu", "summon", route])
    })
  }

  function copyMathResult(rawText, formatted) {
    const val = String(rawText || "")
    if (!val) return
    Util.execArgv(["wl-copy", "--", val])
    root.copiedFeedback = strings.t("searchCopied").arg(String(formatted || val))
    copiedCloseTimer.restart()
  }

  function rebuild() {
    const values = DesktopEntries.applications.values || []
    const ranked = AppSearch.sortedEntries(values, root.queryText, function(entry) { return root.isHiddenEntry(entry) })
    const mappedApps = []
    for (let i = 0; i < ranked.length && i < 8; i++) {
      const e = ranked[i].entry
      mappedApps.push({
        id: String((e && e.id) || ""),
        name: DockLogic.safePlainText(AppSearch.entryName(e), 96),
        comment: DockLogic.safePlainText(String((e && (e.comment || e.genericName)) || ""), 120),
        entry: e,
        score: ranked[i].score
      })
    }
    const settingsMatches = OmarchySettings.searchSettings(root.settingsIndex, root.queryText, { limit: 6 })
    root.results = SearchEngine.buildResults(root.queryText, mappedApps, {
      browserSearch: browserProbe.browserSearch,
      settingsMatches: settingsMatches,
      maxApps: 6,
      maxSettings: 5,
      maxCombined: 7
    })
    root.selectedIndex = root.results.length > 0 ? Math.max(0, Math.min(root.selectedIndex, root.results.length - 1)) : 0
    if (resultsList.count > 0) resultsList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function setQuery(text) {
    copiedCloseTimer.stop()
    root.copiedFeedback = ""
    root.queryText = String(text || "")
    root.selectedIndex = 0
    root.rebuild()
  }

  function moveSelection(delta) {
    if (root.results.length === 0) return
    const next = (root.selectedIndex + delta + root.results.length) % root.results.length
    root.selectedIndex = next
    resultsList.positionViewAtIndex(next, ListView.Contain)
  }

  function activateItem(index) {
    const item = root.results[index]
    if (!item) return
    if (item.kind === "math") {
      root.copyMathResult(item.rawText, item.formatted)
      return
    }
    if (item.kind === "app") {
      if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
      root.appLaunched()
      root.close()
      root.launchApp(item.entry)
      return
    }
    if (item.kind === "setting") {
      if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
      root.appLaunched()
      root.close()
      root.openOmarchySetting(item)
      return
    }
    if (item.kind === "terminal") {
      if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
      root.appLaunched()
      root.close()
      root.runInTerminal(item.command)
      return
    }
    if (item.kind === "url") {
      if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
      root.appLaunched()
      root.close()
      root.openInBrowser(item.url)
      return
    }
    if (item.kind === "web") {
      if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
      root.appLaunched()
      root.close()
      root.launchWebAction(item)
    }
  }

  function runQueryInTerminalDirectly() {
    const parsed = SearchEngine.parseTerminalCommand(root.queryText)
    const cmd = parsed ? parsed.command : String(root.queryText || "").trim()
    if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
    root.appLaunched()
    root.close()
    root.runInTerminal(cmd)
  }

  function searchWebDirectly() {
    const action = SearchEngine.buildBrowserSearchItem(root.queryText, browserProbe.browserSearch)
    if (!action) return
    if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
    root.appLaunched()
    root.close()
    root.launchWebAction(action)
  }

  function open(anchor, initialQuery) {
    if (root.bar && typeof root.bar.clearTooltip === "function") root.bar.clearTooltip()
    if (root.bar && root.bar.activePopout) {
      if ("close" in root.bar.activePopout) root.bar.activePopout.close()
      root.bar.activePopout = null
    }
    copiedCloseTimer.stop()
    root.copiedFeedback = ""
    root.anchorRect = (anchor && typeof anchor === "object" && Number(anchor.width) > 0 && Number(anchor.height) > 0)
      ? anchor
      : null
    const seed = typeof initialQuery === "string" ? initialQuery : ""
    root.queryText = seed
    root.selectedIndex = 0
    if (root.defaultMenuItems.length === 0) defaultMenuFile.reload()
    if (root.settingsIndex.length === 0) root.rebuildSettingsIndex()
    browserProbe.refresh()
    const dock = root.primaryDock
    if (dock && typeof dock.refreshIcons === "function") dock.refreshIcons()
    root.rebuild()
    root.opened = true
    Qt.callLater(function() {
      if (root.opened) {
        if (searchField.text !== root.queryText) searchField.text = root.queryText
        searchField.cursorPosition = searchField.text.length
        searchField.forceActiveFocus()
      }
    })
  }

  // Forward rapid keystrokes captured by DesktopAppScreen during the few
  // milliseconds before OverlayWindow finishes mapping and takes activeFocus.
  function appendPendingInput(chunk) {
    if (!root.opened || searchField.activeFocus) return
    const text = String(chunk || "")
    if (!text || /[\x00-\x1f\x7f]/.test(text)) return
    const next = root.queryText + text
    root.setQuery(next)
    if (searchField.text !== next) searchField.text = next
    searchField.cursorPosition = searchField.text.length
  }

  function backspacePendingInput() {
    if (!root.opened || searchField.activeFocus) return
    if (root.queryText.length === 0) return
    const next = root.queryText.slice(0, -1)
    root.setQuery(next)
    if (searchField.text !== next) searchField.text = next
    searchField.cursorPosition = searchField.text.length
  }

  function close() {
    copiedCloseTimer.stop()
    root.copiedFeedback = ""
    root.opened = false
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open(null, "")
  }

  Timer {
    id: copiedCloseTimer
    interval: 420
    repeat: false
    onTriggered: root.close()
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
    id: defaultMenuFile
    path: root.defaultMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.defaultMenuItems = OmarchySettings.keepMenuRows(root.defaultMenuItems, text(), true)
      root.rebuildSettingsIndex()
    }
    onFileChanged: reload()
    onLoadFailed: root.rebuildSettingsIndex()
  }

  FileView {
    id: userMenuFile
    path: root.userMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.userMenuItems = OmarchySettings.keepMenuRows(root.userMenuItems, text(), false)
      root.rebuildSettingsIndex()
    }
    onFileChanged: reload()
    onLoadFailed: {
      root.userMenuItems = []
      root.rebuildSettingsIndex()
    }
  }

  FileView {
    id: menuCatalogFile
    path: root.omarchyLanguage !== "en" ? (root.omarchyPath + "/default/i18n/" + root.omarchyLanguage + "/menu.json") : ""
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.menuCatalog = OmarchySettings.parseCatalog(text())
      root.rebuildSettingsIndex()
    }
    onFileChanged: reload()
    onLoadFailed: {
      root.menuCatalog = ({})
      root.rebuildSettingsIndex()
    }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() { if (root.opened) root.rebuild() }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-keyboard-panel"
    shownLayer: WlrLayer.Overlay
    shownKeyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      opacity: panel.contentRevealed && root.opened ? (root.anchoredToGrid ? 0.22 : 0.55) : 0

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) {
        const targetScreen = panel.screen
        const query = String(root.queryText || "").trim()
        if (targetScreen && root.bar && typeof root.bar.handleSearchBackdropClick === "function") {
          const outcome = root.bar.handleSearchBackdropClick(targetScreen, mouse.x, mouse.y, mouse.button, query)
          if (outcome === "launched") {
            root.appLaunched()
            root.close()
            return
          }
          if (outcome === "context-menu" || outcome === "persisted") {
            root.close()
            return
          }
        }
        root.close()
      }
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      x: root.cardX
      y: root.cardY
      radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(10)
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, root.borderWidth)
      transformOrigin: root.anchoredToGrid ? Item.Top : Item.Center

      opacity: panel.contentRevealed && root.opened ? 1 : 0
      scale: panel.contentRevealed && root.opened ? 1 : (root.anchoredToGrid ? 0.985 : 0.97)

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
      }
      Behavior on scale {
        NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      Behavior on height {
        enabled: root.opened && panel.contentRevealed
        NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: searchField.forceActiveFocus()
      }

      Column {
        anchors.fill: parent
        anchors.margins: root.borderWidth

        // --- Search Input Row ---
        Item {
          width: parent.width
          height: root.inputHeight

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(16)
            anchors.rightMargin: Style.space(14)
            spacing: Style.space(12)

            Text {
              text: root.leadGlyph
              textFormat: Text.PlainText
              color: root.leadItem && (root.leadItem.kind === "math" || root.leadItem.kind === "terminal" || root.leadItem.kind === "setting")
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.popups.text, 0.72)
              font.family: root.leadGlyphFont
              font.pixelSize: Style.font.heading
              Layout.alignment: Qt.AlignVCenter
            }

            Item {
              Layout.fillWidth: true
              Layout.fillHeight: true

              Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: searchField.text.length === 0
                text: strings.t("searchOverlayPlaceholder")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Util.alpha(Commons.Color.popups.text, 0.44)
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.subtitle
              }

              TextInput {
                id: searchField
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: Commons.Color.popups.text
                selectionColor: Util.alpha(Commons.Color.accent, 0.35)
                selectedTextColor: Commons.Color.popups.text
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.subtitle
                clip: true
                focus: root.opened
                onTextEdited: root.setQuery(text)

                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Escape) {
                    if (root.bar && typeof root.bar.clearGridSearchQuery === "function") root.bar.clearGridSearchQuery()
                    root.close()
                    event.accepted = true
                    return
                  }
                  if (event.key === Qt.Key_Down || (event.key === Qt.Key_J && (event.modifiers & Qt.ControlModifier)) || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                    root.moveSelection(1)
                    event.accepted = true
                    return
                  }
                  if (event.key === Qt.Key_Up || (event.key === Qt.Key_K && (event.modifiers & Qt.ControlModifier)) || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                    root.moveSelection(-1)
                    event.accepted = true
                    return
                  }
                  if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (event.modifiers & Qt.AltModifier) {
                      root.runQueryInTerminalDirectly()
                    } else if ((event.modifiers & Qt.ControlModifier) || (event.modifiers & Qt.ShiftModifier)) {
                      root.searchWebDirectly()
                    } else {
                      root.activateItem(root.selectedIndex)
                    }
                    event.accepted = true
                    return
                  }
                }
              }
            }

            // Live math preview badge or copied confirmation pill.
            Rectangle {
              visible: root.copiedFeedback.length > 0 || (root.leadItem !== null && root.leadItem.kind === "math")
              implicitWidth: badgeText.implicitWidth + Style.space(16)
              implicitHeight: Style.space(26)
              radius: Style.space(6)
              color: Util.alpha(Commons.Color.accent, 0.18)
              border.width: 1
              border.color: Util.alpha(Commons.Color.accent, 0.45)
              Layout.alignment: Qt.AlignVCenter

              Text {
                id: badgeText
                anchors.centerIn: parent
                text: root.copiedFeedback.length > 0
                  ? root.copiedFeedback
                  : (root.leadItem && root.leadItem.kind === "math" ? root.leadItem.title : "")
                textFormat: Text.PlainText
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            // Clear button when query is non-empty.
            Text {
              visible: searchField.text.length > 0
              text: "×"
              textFormat: Text.PlainText
              color: clearHover.hovered ? Commons.Color.popups.text : Util.alpha(Commons.Color.popups.text, 0.48)
              font.family: Style.font.family
              font.pixelSize: Style.font.subtitle
              Layout.alignment: Qt.AlignVCenter

              HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
              MouseArea {
                anchors.fill: parent
                anchors.margins: -Style.space(4)
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  searchField.text = ""
                  root.setQuery("")
                  searchField.forceActiveFocus()
                }
              }
            }
          }
        }

        // Divider between input and results.
        Rectangle {
          visible: root.results.length > 0
          width: parent.width
          height: 1
          color: Util.alpha(Commons.Color.popups.text, 0.10)
        }

        // --- Results List ---
        ListView {
          id: resultsList
          visible: root.results.length > 0
          width: parent.width
          height: root.listHeight + (root.results.length > 0 ? Style.space(8) : 0)
          topMargin: Style.space(4)
          bottomMargin: Style.space(4)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.results

          delegate: Item {
            id: rowItem
            required property var modelData
            required property int index
            readonly property bool isSelected: index === root.selectedIndex
            readonly property bool isMath: modelData.kind === "math"
            readonly property bool isTerminal: modelData.kind === "terminal"
            readonly property bool isSetting: modelData.kind === "setting"
            readonly property bool isApp: modelData.kind === "app"
            readonly property bool isUrl: modelData.kind === "url"
            readonly property bool isWeb: modelData.kind === "web"

            width: resultsList.width
            height: root.rowHeight

            Rectangle {
              anchors.fill: parent
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)
              anchors.topMargin: Style.space(2)
              anchors.bottomMargin: Style.space(2)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
              color: rowItem.isSelected
                ? Util.alpha(Commons.Color.accent, rowItem.isMath ? 0.22 : 0.16)
                : (rowItem.isMath ? Util.alpha(Commons.Color.accent, 0.08) : "transparent")
              border.width: rowItem.isSelected ? 1 : 0
              border.color: Util.alpha(Commons.Color.accent, 0.42)

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(12)
                anchors.rightMargin: Style.space(12)
                spacing: Style.space(12)

                // Result icon: app icon for apps, glyph badge for math / web / URL.
                Item {
                  Layout.preferredWidth: Style.space(30)
                  Layout.preferredHeight: Style.space(30)
                  Layout.alignment: Qt.AlignVCenter

                  Image {
                    visible: rowItem.isApp
                    anchors.centerIn: parent
                    width: Style.space(28)
                    height: Style.space(28)
                    source: rowItem.isApp ? root.iconSourceFor(rowItem.modelData.entry) : ""
                    sourceSize: Qt.size(width * 2, height * 2)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                  }

                  Rectangle {
                    visible: !rowItem.isApp
                    anchors.fill: parent
                    radius: Style.space(7)
                    color: (rowItem.isMath || rowItem.isTerminal)
                      ? Util.alpha(Commons.Color.accent, 0.22)
                      : (rowItem.isSetting && rowItem.isSelected
                        ? Util.alpha(Commons.Color.accent, 0.18)
                        : Util.alpha(Commons.Color.popups.text, 0.10))

                    Text {
                      anchors.centerIn: parent
                      text: rowItem.isMath
                        ? "󰪚"
                        : (rowItem.isTerminal
                          ? "󰆍"
                          : (rowItem.isSetting
                            ? (rowItem.modelData.icon || "")
                            : (rowItem.isUrl ? "󰖟" : "󰍉")))
                      textFormat: Text.PlainText
                      color: (rowItem.isMath || rowItem.isTerminal || (rowItem.isSetting && rowItem.isSelected))
                        ? Commons.Color.accent
                        : Commons.Color.popups.text
                      font.family: (rowItem.isSetting && rowItem.modelData.iconFont)
                        ? rowItem.modelData.iconFont
                        : Style.font.family
                      font.pixelSize: Style.font.body + Style.space(2)
                    }
                  }
                }

                // Title + subtitle column.
                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                  spacing: Style.space(1)

                  Text {
                    text: rowItem.isTerminal
                      ? (rowItem.modelData.command && rowItem.modelData.command.length > 0
                        ? strings.t("searchTerminalAction").arg(rowItem.modelData.command)
                        : strings.t("searchTerminalOpen"))
                      : (rowItem.isWeb
                        ? (rowItem.modelData.engineName
                          ? strings.t("searchWebAction").arg(rowItem.modelData.engineName).arg(rowItem.modelData.title)
                          : strings.t("searchWebBrowserAction").arg(rowItem.modelData.browserName || browserProbe.browserName).arg(rowItem.modelData.title))
                        : (rowItem.isUrl
                          ? strings.t("searchOpenUrlAction").arg(rowItem.modelData.title)
                          : rowItem.modelData.title))
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    color: (rowItem.isMath || rowItem.isTerminal) && rowItem.isSelected
                      ? Commons.Color.accent
                      : Commons.Color.popups.text
                    font.family: (rowItem.isMath || rowItem.isTerminal) ? Style.font.family : Style.font.menuFamily
                    font.pixelSize: rowItem.isMath ? Style.font.subtitle : Style.font.body
                    font.bold: rowItem.isMath || rowItem.isSelected
                  }

                  Text {
                    readonly property string subText: rowItem.isTerminal
                      ? (rowItem.modelData.command && rowItem.modelData.command.length > 0
                        ? strings.t("searchTerminalSubtitle")
                        : strings.t("searchTerminalOpenSubtitle"))
                      : (rowItem.isWeb
                        ? strings.t("searchUsesBrowserEngineShort").arg(browserProbe.summaryLabel)
                        : (rowItem.isSetting
                          ? (String(rowItem.modelData.subtitle || "") || strings.t("searchOmarchyMenuSubtitle"))
                          : String(rowItem.modelData.subtitle || "")))
                    visible: subText.length > 0
                    text: subText
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    color: Util.alpha(Commons.Color.popups.text, 0.56)
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.caption
                  }
                }

                // Right-side kind / action pill.
                Rectangle {
                  implicitWidth: kindLabel.implicitWidth + Style.space(12)
                  implicitHeight: Style.space(20)
                  radius: Style.space(4)
                  color: rowItem.isSelected
                    ? Util.alpha(Commons.Color.accent, 0.22)
                    : Util.alpha(Commons.Color.popups.text, 0.08)
                  Layout.alignment: Qt.AlignVCenter

                  Text {
                    id: kindLabel
                    anchors.centerIn: parent
                    text: rowItem.isMath
                      ? (rowItem.isSelected ? strings.t("searchBadgeCopy") : strings.t("searchBadgeMath"))
                      : (rowItem.isTerminal
                        ? (rowItem.isSelected ? strings.t("searchBadgeRun") : strings.t("searchBadgeTerminal"))
                        : (rowItem.isSetting
                          ? (rowItem.modelData.opensMenu ? strings.t("searchBadgeMenu") : strings.t("searchBadgeSetting"))
                          : (rowItem.isApp
                            ? strings.t("searchBadgeApp")
                            : (rowItem.isUrl ? strings.t("searchBadgeUrl") : strings.t("searchBadgeWeb")))))
                    textFormat: Text.PlainText
                    color: rowItem.isSelected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.65)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption - 1
                    font.bold: rowItem.isSelected
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: {
                  if (root.selectedIndex !== rowItem.index) root.selectedIndex = rowItem.index
                }
                onClicked: root.activateItem(rowItem.index)
              }
            }
          }
        }

        // --- Footer Keyboard Legend ---
        Rectangle {
          width: parent.width
          height: 1
          color: Util.alpha(Commons.Color.popups.text, 0.08)
        }

        Item {
          width: parent.width
          height: root.footerHeight

          Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(14)
            anchors.rightMargin: Style.space(14)
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("searchFooterHint").arg(browserProbe.summaryLabel)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Util.alpha(Commons.Color.popups.text, 0.46)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption - 1
          }
        }
      }
    }
  }
}

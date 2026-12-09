import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/AppSearch.js" as AppSearch
import "../lib/DockLogic.js" as DockLogic

// Every app on one grid, integrated with Who Let The Dock Bar.
// Type to narrow, arrows to move, Enter to launch, or drag any app straight
// onto the bar's dock strip to pin it in place.
Item {
  id: root

  property var bar: null
  readonly property string omarchyPath: (bar && bar.omarchyPath) || Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property var primaryDock: bar && typeof bar.primaryDock === "function" ? bar.primaryDock() : null

  property bool opened: false
  property bool dragging: false
  property var dragEntry: null
  property point dragPoint
  property var uninstallEntry: null
  property var menuEntry: null
  property point menuPoint
  property string filterText: ""
  property int selectedIndex: 0
  property var apps: []
  property bool appsStale: false

  property var configuredHiddenEntryIds: ({})
  property var versions: ({})
  property var pendingVersions: ({})

  readonly property int iconSize: Math.round(56 * Style.fontScale)
  readonly property int labelHeight: Math.ceil(labelMetrics.height) * 2
  readonly property int versionHeight: Math.ceil(versionMetrics.height)
  readonly property int cellGutter: Style.spacing.sm
  readonly property int cellPadding: Style.spacing.lg
  readonly property int cellWidth: Math.round(iconSize * 2.2)
  readonly property int cellHeight: cellPadding * 2 + iconSize + Style.spacing.md + labelHeight + Style.spacing.xs + versionHeight
  readonly property int maxColumns: 7
  readonly property int visibleRows: 4
  readonly property int borderWidth: Math.max(1, Style.space(2))
  readonly property int contentMargin: Style.spacing.panelPadding
  readonly property int inset: contentMargin + borderWidth
  readonly property int headerHeight: Math.max(Style.space(36), Style.font.heading + Style.spacing.controlPaddingY * 2)
  readonly property int headerSpacing: Style.spacing.xl
  readonly property int screenMargin: Style.space(40)

  readonly property int cardWidth: Math.min(panel.width - screenMargin * 2, maxColumns * cellWidth + inset * 2)
  readonly property int columns: Math.max(1, Math.floor((cardWidth - inset * 2) / cellWidth))
  readonly property int gridWidth: columns * cellWidth
  readonly property int cardHeight: Math.min(panel.height - screenMargin * 2, inset * 2 + headerHeight + headerSpacing + visibleRows * cellHeight)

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
    root.noteAppsChanged()
  }

  function isHiddenEntry(entry) {
    const id = DockLogic.normalizeId(entry && entry.id)
    if (!id) return true
    if (root.configuredHiddenEntryIds[id] === true) return true
    const dock = root.primaryDock
    if (dock && dock.desktopHiddenEntryIds && dock.desktopHiddenEntryIds[id] === true) return true
    return false
  }

  function entryName(entry) {
    return DockLogic.safePlainText(AppSearch.entryName(entry), 120)
  }

  function versionFor(entry) {
    const id = String((entry && entry.id) || "")
    return DockLogic.safePlainText(root.versions[id] || "", 40)
  }

  function iconSourceFor(entry) {
    if (!entry) return ""
    const dock = root.primaryDock
    const candidates = DockLogic.iconCandidates(entry.icon || "", entry.id || "")
    if (dock && typeof dock.iconSourceForCandidates === "function") {
      // Reference reactive properties so bindings re-evaluate when icons finish scanning or theme changes.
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

  function isPinned(entry) {
    if (!entry) return false
    const dock = root.primaryDock
    if (dock && typeof dock.isPinned === "function") {
      const _pins = dock.pinnedKeys
      if (_pins !== undefined) return dock.isPinned(String(entry.id || ""))
    }
    return false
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
  }

  function launchEntry(entry) {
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

  function removeEntry(entry) {
    if (!entry) return
    const id = String(entry.id || "")
    if (!id) return
    removalComponent.createObject(root, {
      command: ["bash", "-lc", 'exec "$@"', "bash", root.omarchyPath + "/bin/omarchy-remove-launcher-entry", id, root.entryName(entry) || id],
      running: true
    })
  }

  function noteAppsChanged() {
    if (root.opened) root.refresh()
    else root.appsStale = true
  }

  function open() {
    if (root.bar && typeof root.bar.clearTooltip === "function") root.bar.clearTooltip()
    if (root.bar && root.bar.activePopout) {
      if ("close" in root.bar.activePopout) root.bar.activePopout.close()
      root.bar.activePopout = null
    }
    root.selectedIndex = 0
    const dock = root.primaryDock
    if (dock && typeof dock.refreshIcons === "function") dock.refreshIcons()
    if (!versionScan.running) versionScan.running = true
    if (root.appsStale || root.filterText !== "" || root.apps.length === 0) {
      root.filterText = ""
      root.rebuild()
    } else {
      grid.positionViewAtBeginning()
    }
    root.opened = true
    Qt.callLater(function() {
      if (root.opened) keyCatcher.forceActiveFocus()
    })
  }

  function close() {
    if (root.dragging && root.bar && typeof root.bar.endExternalDrag === "function")
      root.bar.endExternalDrag()
    root.opened = false
    root.uninstallEntry = null
    root.dragging = false
    root.dragEntry = null
    root.menuEntry = null
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function dragTo(entry, point) {
    if (!root.dragging) {
      root.menuEntry = null
      root.dragEntry = entry
      root.dragging = true
    }
    root.dragPoint = point
    if (root.bar && typeof root.bar.moveExternalDrag === "function")
      root.bar.moveExternalDrag(panel.screen, point.x, point.y, panel.width, panel.height)
  }

  function dropDrag() {
    const entry = root.dragEntry
    root.dragging = false
    if (entry && root.bar && typeof root.bar.dropExternalDrag === "function")
      root.bar.dropExternalDrag(panel.screen, root.dragPoint.x, root.dragPoint.y, String(entry.id || ""), panel.width, panel.height)
    root.close()
  }

  function requestUninstall(entry) {
    if (!entry) return
    root.menuEntry = null
    uninstallConfirm.selectedIndex = 1
    root.uninstallEntry = entry
  }

  function cancelUninstall() {
    root.uninstallEntry = null
    Qt.callLater(function() { if (root.opened) keyCatcher.forceActiveFocus() })
  }

  function confirmUninstall() {
    const entry = root.uninstallEntry
    root.uninstallEntry = null
    Qt.callLater(function() { if (root.opened) keyCatcher.forceActiveFocus() })
    if (entry) root.removeEntry(entry)
  }

  function openMenu(entry, point) {
    root.menuEntry = entry
    root.menuPoint = point
  }

  function rebuild() {
    root.appsStale = false
    const values = DesktopEntries.applications.values || []
    const rows = AppSearch.sortedEntries(values, root.filterText, function(entry) { return root.isHiddenEntry(entry) })
    root.apps = rows.map(function(row) { return row.entry })
    root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.apps.length - 1))
    grid.positionViewAtBeginning()
  }

  function refresh() {
    const position = grid.contentY
    root.rebuild()
    grid.forceLayout()
    grid.contentY = Math.max(grid.originY, Math.min(position, Math.max(grid.originY, grid.contentHeight - grid.height)))
  }

  function setFilter(text) {
    root.filterText = text
    root.selectedIndex = 0
    root.rebuild()
  }

  function select(delta) {
    if (root.apps.length === 0) return
    root.selectedIndex = Math.max(0, Math.min(root.apps.length - 1, root.selectedIndex + delta))
    grid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
  }

  function launch(index) {
    const entry = root.apps[index]
    if (!entry) return
    root.close()
    root.launchEntry(entry)
  }

  FileView {
    path: root.omarchyPath + "/default/omarchy/launcher.hides"
    watchChanges: true
    printErrors: false
    onLoaded: root.loadConfiguredHides(text())
    onFileChanged: reload()
    onLoadFailed: root.loadConfiguredHides("")
  }

  Process {
    id: versionScan
    command: [root.omarchyPath + "/bin/omarchy-launch-versions"]
    stdout: SplitParser {
      onRead: function(line) {
        const tab = line.indexOf("\t")
        if (tab > 0) root.pendingVersions[line.slice(0, tab)] = line.slice(tab + 1)
      }
    }
    onStarted: root.pendingVersions = ({})
    onExited: root.versions = root.pendingVersions
  }

  Component {
    id: removalComponent

    Process {
      stdout: SplitParser {
        onRead: function(line) { if (line === "terminal" && root.opened) root.close() }
      }
      onExited: destroy()
    }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() { root.noteAppsChanged() }
  }

  Connections {
    target: root.primaryDock
    ignoreUnknownSignals: true
    function onDesktopEntriesRefreshed() { root.noteAppsChanged() }
  }

  FontMetrics {
    id: labelMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.body
  }

  FontMetrics {
    id: versionMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-dock-apps"

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(root.dragging ? 100 : 150); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: {
        if (root.menuEntry) root.menuEntry = null
        else root.close()
      }
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      anchors.centerIn: parent
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, root.borderWidth)
      padding: root.contentMargin
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(root.dragging ? 100 : 150); easing.type: Easing.OutCubic }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.menuEntry = null
      }

      ConfirmDialog {
        id: uninstallConfirm

        anchors.fill: parent
        opened: !!root.uninstallEntry
        z: 10
        message: strings.t("uninstallConfirm").arg(root.uninstallEntry ? root.entryName(root.uninstallEntry) : "")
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

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.uninstallEntry) {
            if (uninstallConfirm.handleKey(event)) event.accepted = true
            return
          }
          if (event.key === Qt.Key_Delete) {
            root.requestUninstall(root.apps[root.selectedIndex])
          } else if (event.key === Qt.Key_Escape) {
            if (root.menuEntry) root.menuEntry = null
            else if (root.filterText) root.setFilter("")
            else root.close()
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (Util.readingKey(event) === Qt.Key_Left) {
            root.select(-1)
          } else if (Util.readingKey(event) === Qt.Key_Right) {
            root.select(1)
          } else if (event.key === Qt.Key_Up) {
            root.select(-root.columns)
          } else if (event.key === Qt.Key_Down) {
            root.select(root.columns)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.launch(root.selectedIndex)
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            root.setFilter(root.filterText + event.text)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        width: root.gridWidth
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: root.headerSpacing

        Rectangle {
          x: root.cellGutter
          width: parent.width - root.cellGutter * 2
          height: root.headerHeight
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.menu.text, 0.06)

          Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.spacing.controlPaddingX
            anchors.rightMargin: Style.spacing.controlPaddingX
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.filterText || strings.t("searchApps")
            color: Commons.Color.menu.text
            opacity: root.filterText ? 1 : 0.58
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }
        }

        Item {
          width: parent.width
          height: parent.height - root.headerHeight - parent.spacing

          GridView {
            id: grid
            anchors.fill: parent
            model: root.apps
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            WheelHandler {
              acceptedDevices: PointerDevice.TouchPad
              target: null
              onWheel: function(event) {
                const bottom = grid.originY + Math.max(0, grid.contentHeight - grid.height)
                grid.contentY = Math.max(grid.originY, Math.min(bottom, grid.contentY - event.pixelDelta.y * Style.touchpadScrollFactor))
              }
            }

            delegate: Item {
              id: cell

              required property int index
              required property var modelData
              readonly property bool selected: index === root.selectedIndex
              property point pressPoint
              property bool moved: false

              width: root.cellWidth
              height: root.cellHeight

              Image {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cellPadding
                width: root.iconSize
                height: root.iconSize
                sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                source: root.iconSourceFor(cell.modelData)
                fillMode: Image.PreserveAspectFit
                asynchronous: false
                smooth: true
                mipmap: true
              }

              Rectangle {
                anchors.centerIn: label
                width: Math.min(cell.width - root.cellGutter * 2, label.contentWidth + Style.spacing.md * 2)
                height: label.contentHeight + Style.spacing.xs * 2
                radius: Style.cornerRadius
                color: cell.selected ? Commons.Color.menu.selectedBackground : "transparent"
              }

              Text {
                id: label
                anchors.top: icon.bottom
                anchors.topMargin: Style.spacing.md
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - (root.cellGutter + Style.spacing.md) * 2
                textFormat: Text.PlainText
                text: root.entryName(cell.modelData)
                color: cell.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.body
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
              }

              Text {
                anchors.top: label.bottom
                anchors.topMargin: Style.spacing.xs * 2
                anchors.horizontalCenter: parent.horizontalCenter
                width: label.width
                visible: cell.selected
                textFormat: Text.PlainText
                text: root.versionFor(cell.modelData)
                color: Commons.Color.menu.text
                opacity: 0.58
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                onContainsMouseChanged: if (containsMouse && !root.dragging && !root.menuEntry) root.selectedIndex = cell.index
                onPressed: function(event) {
                  cell.moved = false
                  cell.pressPoint = Qt.point(event.x, event.y)
                }
                onPositionChanged: function(event) {
                  if (!(pressedButtons & Qt.LeftButton)) return
                  if (!cell.moved && Math.hypot(event.x - cell.pressPoint.x, event.y - cell.pressPoint.y) > Style.space(4)) cell.moved = true
                  if (cell.moved) root.dragTo(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                }
                onReleased: function(event) {
                  if (root.dragging && event.button === Qt.LeftButton) {
                    root.dragPoint = cell.mapToItem(panel.contentItem, event.x, event.y)
                    root.dropDrag()
                  }
                }
                onCanceled: if (root.dragging) root.close()
                onClicked: function(event) {
                  if (cell.moved) return
                  root.selectedIndex = cell.index
                  if (event.button === Qt.RightButton) {
                    root.openMenu(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                    return
                  }
                  if (root.menuEntry) {
                    root.menuEntry = null
                    return
                  }
                  root.launch(cell.index)
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            textFormat: Text.PlainText
            text: strings.t("noAppsMatch").arg(root.filterText)
            color: Commons.Color.menu.text
            opacity: 0.7
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.title
          }
        }
      }
    }

    // Floating dragged app icon under the pointer.
    Image {
      visible: root.dragging && !!root.dragEntry
      x: root.dragPoint.x - width / 2
      y: root.dragPoint.y - height / 2
      width: root.iconSize
      height: root.iconSize
      sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
      source: root.iconSourceFor(root.dragEntry)
      fillMode: Image.PreserveAspectFit
      smooth: true
      mipmap: true
    }

    // Right-click menu on an app cell.
    BorderSurface {
      id: menu

      readonly property var entry: root.menuEntry
      readonly property bool pinned: root.isPinned(entry)

      visible: !!entry && !root.dragging
      width: Math.max(Style.space(160), menuColumn.implicitWidth) + padding * 2
      height: menuColumn.implicitHeight + padding * 2
      x: Commons.I18n.rightToLeft
        ? Math.max(Style.gapsOut, root.menuPoint.x - width)
        : Math.min(root.menuPoint.x, panel.width - width - Style.gapsOut)
      y: Math.min(root.menuPoint.y, panel.height - height - Style.gapsOut)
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
        id: menuColumn
        x: menu.contentLeftInset
        y: menu.contentTopInset
        width: menu.width - menu.contentLeftInset - menu.contentRightInset

        MenuRow {
          text: strings.t("open")
          onTriggered: {
            const entry = menu.entry
            root.close()
            if (entry) root.launchEntry(entry)
          }
        }

        MenuRow {
          text: menu.pinned ? strings.t("removeFromDock") : strings.t("keepInDock")
          onTriggered: {
            if (menu.entry) root.togglePin(menu.entry)
            root.menuEntry = null
          }
        }

        MenuRow {
          text: strings.t("uninstall")
          onTriggered: root.requestUninstall(menu.entry)
        }
      }
    }
  }

  component MenuRow: Rectangle {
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

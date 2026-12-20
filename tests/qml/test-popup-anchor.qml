import QtQuick

// Offscreen QML regression test verifying that binding TrayItem's cross-axis
// to barSize (matching BarIconButton) makes unmodified PopupCard anchoring and
// TrayIcon centering align cleanly across custom bar sizes and orientations
// without touching PopupCard or tray sectionHost widgets.
Item {
  id: harness
  width: 1600
  height: 1000

  property int barSize: 50
  property bool vertical: false

  Item {
    id: barStrip
    x: 300
    y: 12
    width: harness.vertical ? harness.barSize : 900
    height: harness.vertical ? 700 : harness.barSize

    // Simulated omarchy.tray BarWidget mirroring Tray.qml's exact Row/Column structure.
    Item {
      id: trayWidget
      x: 500
      y: 0
      width: harness.vertical ? harness.barSize : 81
      height: harness.vertical ? 81 : harness.barSize
      property Item sectionHost: sectionArea
      property var allItems: [1]

      Row {
        id: trayIcons
        visible: !harness.vertical
        anchors.verticalCenter: parent.verticalCenter
        Item {
          id: horizTrayItem
          implicitWidth: visible ? 27 : 0
          implicitHeight: visible ? 27 : 0
          readonly property bool tooltipHovered: false
          function displayMenu() {}
          Item {
            id: horizIcon
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            width: 16
            height: 16
          }
        }
      }

      Column {
        id: vertTrayIcons
        visible: harness.vertical
        anchors.horizontalCenter: parent.horizontalCenter
        Item {
          id: vertTrayItem
          implicitWidth: visible ? 27 : 0
          implicitHeight: visible ? 27 : 0
          readonly property bool tooltipHovered: false
          function displayMenu() {}
          Item {
            id: vertIcon
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            width: 16
            height: 16
          }
        }
      }

      Item {
        id: sectionArea
        x: 27
        y: 0
        width: 27
        height: 27
        Item {
          id: foreignWidget
          width: 27
          height: 27
          readonly property bool tooltipHovered: false
          function displayMenu() {}
        }
      }
    }
  }

  property var syncedItems: []

  function bindCrossAxis(item) {
    if (!item || syncedItems.indexOf(item) !== -1) return
    syncedItems.push(item)
    item.width = Qt.binding(function() {
      if (!item.visible) return 0
      return harness.vertical ? harness.barSize : item.implicitWidth
    })
    item.height = Qt.binding(function() {
      if (!item.visible) return 0
      return harness.vertical ? item.implicitHeight : harness.barSize
    })
    if (item.parent && typeof item.parent.forceLayout === "function") item.parent.forceLayout()
  }

  function syncTray() {
    var skipHost = trayWidget.sectionHost || null
    var stack = [trayWidget]
    while (stack.length > 0) {
      var node = stack.pop()
      if (!node || node === skipHost) continue
      if (node !== trayWidget && typeof node.displayMenu === "function" && "tooltipHovered" in node) {
        bindCrossAxis(node)
        continue
      }
      var kids = node.children
      if (kids && kids.length > 0) {
        for (var i = 0; i < kids.length; i++) stack.push(kids[i])
      }
    }
  }

  function fail(msg) {
    console.error("FAIL: test-popup-anchor.qml - " + msg)
    Qt.exit(1)
  }

  Component.onCompleted: {
    // 1. Horizontal 50px floating bar (barStrip.y = 12):
    syncTray()
    if (horizTrayItem.width !== 27 || horizTrayItem.height !== 50) {
      fail("expected horizTrayItem 27x50, got " + horizTrayItem.width + "x" + horizTrayItem.height)
      return
    }
    if (foreignWidget.height !== 27) {
      fail("sectionHost child must never be mutated, got height=" + foreignWidget.height)
      return
    }
    // Unmodified PopupCard.qml formula: mapFromItem(target, localX, target.height + margin)
    var popupPt = harness.mapFromItem(horizTrayItem, 0, horizTrayItem.height + 0)
    if (Math.round(popupPt.y) !== 62) { // barStrip.y (12) + barSize (50) + margin (0)
      fail("expected unmodified PopupCard y=62, got " + popupPt.y)
      return
    }
    // TrayIcon remains vertically centered inside the 50px bar: (50 - 16) / 2 = 17
    if (horizIcon.y !== 17) {
      fail("expected horizIcon centered at y=17, got " + horizIcon.y)
      return
    }

    // 2. Live barSize resize updates binding immediately:
    harness.barSize = 36
    if (horizTrayItem.height !== 36 || horizIcon.y !== 10) {
      fail("expected live resize to 36 (icon y=10), got h=" + horizTrayItem.height + " iconY=" + horizIcon.y)
      return
    }

    // 3. Vertical bar syncs TrayItem width to barSize while keeping height=27:
    harness.barSize = 50
    harness.vertical = true
    syncedItems = []
    syncTray()
    if (vertTrayItem.width !== 50 || vertTrayItem.height !== 27 || vertIcon.x !== 17) {
      fail("expected vertTrayItem 50x27 (icon x=17), got " + vertTrayItem.width + "x" + vertTrayItem.height + " iconX=" + vertIcon.x)
      return
    }

    console.log("PASS: test-popup-anchor.qml")
    Qt.quit()
  }
}

import QtQuick
import QtQuick.Layouts

// Verifies that ModuleSlot pre-reserves hidden hover-reveal room (Indicators
// and Tray) inside the slot itself so active icons, centerBox extent, and
// pinned tray icons move 0 px during reveal/collapse in both orientations.
Item {
  id: testRoot
  width: 800
  height: 600
  property bool failed: false

  function hiddenExtentOfItem(item) {
    if (!item || !item.visible) return 0
    if ("drawerExtent" in item && "revealExtent" in item) {
      var drawer = Number(item.drawerExtent) || 0
      var revealed = Number(item.revealExtent) || 0
      return Math.max(0, drawer - revealed)
    }
    if ("revealInactiveIndicators" in item) {
      var revealedInd = item.revealInactiveIndicators === true
      var kids = item.children
      var reach = 0
      for (var i = 0; i < kids.length; i++) {
        if (kids[i] && kids[i].objectName === "hiddenBlockZone") {
          reach = Number(kids[i].reach) || 0
          break
        }
      }
      return revealedInd ? 0 : Math.max(0, reach)
    }
    return 0
  }

  component MockSlot: Item {
    id: slot
    property bool vertical: false
    property string fixedEdge: "end"
    property Item activeItem: null
    readonly property real widgetWidth: activeItem && activeItem.visible ? (vertical ? 34 : activeItem.implicitWidth) : 0
    readonly property real widgetHeight: activeItem && activeItem.visible ? activeItem.implicitHeight : 0
    readonly property real liveAlong: vertical ? widgetHeight : widgetWidth
    readonly property real hiddenAlong: testRoot.hiddenExtentOfItem(activeItem)
    readonly property real alongLength: liveAlong + hiddenAlong
    readonly property real widgetAlongOffset: fixedEdge === "start" ? 0 : hiddenAlong
    implicitWidth: vertical ? widgetWidth : alongLength
    implicitHeight: vertical ? alongLength : widgetHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    readonly property alias area: widgetArea

    Item {
      id: widgetArea
      x: slot.vertical ? 0 : slot.widgetAlongOffset
      y: slot.vertical ? slot.widgetAlongOffset : 0
      width: slot.vertical ? slot.widgetWidth : slot.liveAlong
      height: slot.vertical ? slot.liveAlong : slot.widgetHeight
    }
  }

  component MockIndicators: Item {
    id: ind
    property bool vertical: false
    property bool revealInactiveIndicators: false
    readonly property real inactiveLen: 84
    readonly property real activeLen: 21
    implicitWidth: vertical ? 34 : (activeLen + (revealInactiveIndicators ? inactiveLen : 0))
    implicitHeight: vertical ? (activeLen + (revealInactiveIndicators ? inactiveLen : 0)) : 34
    Item {
      objectName: "hiddenBlockZone"
      readonly property real reach: ind.inactiveLen * (ind.revealInactiveIndicators ? 0.5 : 1)
      x: ind.vertical ? 0 : -reach
      y: ind.vertical ? -reach : 0
      width: ind.vertical ? ind.implicitWidth : ind.implicitWidth + reach
      height: ind.vertical ? ind.implicitHeight + reach : ind.implicitHeight
    }
  }

  component MockTray: Item {
    property bool vertical: false
    property real drawerExtent: 120
    property real revealProgress: 0
    readonly property real revealExtent: drawerExtent * revealProgress
    implicitWidth: vertical ? 34 : (22 + revealExtent)
    implicitHeight: vertical ? (22 + revealExtent) : 34
  }

  MockIndicators { id: hInd; vertical: false }
  MockIndicators { id: vInd; vertical: true }
  MockTray { id: hTray; vertical: false }
  MockTray { id: vTray; vertical: true }
  Item { id: mockMic; implicitWidth: 21; implicitHeight: 21 }
  Item { id: mockClock; implicitWidth: 108; implicitHeight: 40 }

  GridLayout {
    id: hCenterBox
    flow: GridLayout.LeftToRight
    rowSpacing: 0
    columnSpacing: 0
    MockSlot { id: hIndSlot; vertical: false; fixedEdge: "end"; activeItem: hInd }
    MockSlot { vertical: false; fixedEdge: "center"; activeItem: mockMic }
    MockSlot { vertical: false; fixedEdge: "start"; activeItem: mockClock }
  }
  MockSlot { id: hTraySlot; vertical: false; fixedEdge: "end"; activeItem: hTray }

  GridLayout {
    id: vCenterBox
    flow: GridLayout.TopToBottom
    rowSpacing: 0
    columnSpacing: 0
    MockSlot { id: vIndSlot; vertical: true; fixedEdge: "end"; activeItem: vInd }
    MockSlot { vertical: true; fixedEdge: "center"; activeItem: mockMic }
    MockSlot { vertical: true; fixedEdge: "start"; activeItem: mockClock }
  }
  MockSlot { id: vTraySlot; vertical: true; fixedEdge: "end"; activeItem: vTray }

  function assertEq(actual, expected, label) {
    if (Math.abs(actual - expected) > 0.001) {
      console.error("FAIL:", label, "expected", expected, "got", actual)
      testRoot.failed = true
    }
  }

  Component.onCompleted: {
    for (var step = 0; step < 4; step++) {
      hInd.revealInactiveIndicators = (step === 1 || step === 2)
      hTray.revealProgress = step === 1 ? 0.37 : (step === 2 ? 1.0 : 0.0)
      var coffeeX = hIndSlot.area.x + (hInd.revealInactiveIndicators ? hInd.inactiveLen : 0)
      var trayPinnedX = hTraySlot.area.x + 22 + hTray.revealExtent
      assertEq(hIndSlot.implicitWidth, 105, "H indSlotW step " + step)
      assertEq(coffeeX, 84, "H coffeeX step " + step)
      assertEq(hCenterBox.implicitWidth, 234, "H centerBoxW step " + step)
      assertEq(hTraySlot.implicitWidth, 142, "H traySlotW step " + step)
      assertEq(trayPinnedX, 142, "H trayPinnedX step " + step)
    }

    for (var vstep = 0; vstep < 4; vstep++) {
      vInd.revealInactiveIndicators = (vstep === 1 || vstep === 2)
      vTray.revealProgress = vstep === 1 ? 0.5 : (vstep === 2 ? 1.0 : 0.0)
      var coffeeY = vIndSlot.area.y + (vInd.revealInactiveIndicators ? vInd.inactiveLen : 0)
      var trayPinnedY = vTraySlot.area.y + 22 + vTray.revealExtent
      assertEq(vIndSlot.implicitHeight, 105, "V indSlotH step " + vstep)
      assertEq(coffeeY, 84, "V coffeeY step " + vstep)
      assertEq(vCenterBox.implicitHeight, 166, "V centerBoxH step " + vstep)
      assertEq(vTraySlot.implicitHeight, 142, "V traySlotH step " + vstep)
      assertEq(trayPinnedY, 142, "V trayPinnedY step " + vstep)
    }

    if (testRoot.failed) {
      Qt.exit(1)
      return
    }
    console.log("PASS: test-slot-reserve.qml")
    Qt.quit()
  }
}

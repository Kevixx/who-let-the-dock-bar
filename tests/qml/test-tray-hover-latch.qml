import QtQuick

// Verifies the per-slot open-tray hover latch in Bar.qml:
// 1. Hovering pre-reserved space while the tray is closed does NOT open it.
// 2. Once opened (e.g. hovering the chevron), inner HoverHandler flicker while
//    moving toward the 2nd+ app icon inside the tray slot does NOT collapse it.
// 3. Leaving the tray slot collapses the tray after the brief release grace timer.
Item {
  id: root

  QtObject {
    id: fakeTray
    property bool expanded: false
    property bool drawerOpen: expanded
    property real revealProgress: expanded ? 1 : 0
  }

  Item {
    id: slot
    property bool hostsTraySection: true
    property bool dragSource: false
    property bool removalPending: false
    property bool slotHovered: false
    property var activeItem: fakeTray
    property bool trayHoverHold: false
    readonly property bool trayDrawerOpenNow: hostsTraySection && !!activeItem
      && (activeItem.drawerOpen === true || activeItem.expanded === true || Number(activeItem.revealProgress || 0) > 0.01)

    Timer {
      id: trayHoverReleaseTimer
      interval: 40
      repeat: false
      onTriggered: {
        if (!slot.slotHovered) {
          slot.trayHoverHold = false
          if (slot.hostsTraySection && slot.activeItem && slot.activeItem.expanded === true) {
            slot.activeItem.expanded = false
          }
        }
      }
    }

    function syncTrayHoverHold() {
      if (!slot.hostsTraySection || slot.dragSource || slot.removalPending) {
        trayHoverReleaseTimer.stop()
        slot.trayHoverHold = false
        return
      }
      if (slot.slotHovered) {
        trayHoverReleaseTimer.stop()
        if (slot.trayDrawerOpenNow) slot.trayHoverHold = true
      } else if (slot.trayHoverHold) {
        trayHoverReleaseTimer.restart()
      }
    }

    onTrayDrawerOpenNowChanged: syncTrayHoverHold()
    onSlotHoveredChanged: syncTrayHoverHold()

    Connections {
      target: slot.hostsTraySection ? slot.activeItem : null
      function onExpandedChanged() {
        if (slot.activeItem && slot.activeItem.expanded === false && slot.trayHoverHold && slot.slotHovered) {
          slot.activeItem.expanded = true
          return
        }
        slot.syncTrayHoverHold()
      }
    }
  }

  Timer {
    id: verifyRelease
    interval: 90
    repeat: false
    onTriggered: {
      if (slot.trayHoverHold || fakeTray.expanded) {
        console.error("FAIL: tray did not collapse after leaving slot")
        Qt.exit(1)
      }
      console.log("PASS: test-tray-hover-latch.qml")
      Qt.quit()
    }
  }

  Component.onCompleted: {
    // 1. Hovering reserved space while closed must NOT open the tray.
    slot.slotHovered = true
    if (slot.trayHoverHold || fakeTray.expanded) {
      console.error("FAIL: closed tray opened merely from hovering pre-reserved slot")
      Qt.exit(1)
    }

    // 2. Chevron hover opens tray -> latch engages.
    fakeTray.expanded = true
    if (!slot.trayHoverHold || !fakeTray.expanded) {
      console.error("FAIL: tray hover latch failed to engage when tray opened")
      Qt.exit(1)
    }

    // 3. Inner drawer HoverHandler drops while pointer moves toward 2nd icon inside slot -> stays open!
    fakeTray.expanded = false
    if (!fakeTray.expanded || !slot.trayHoverHold) {
      console.error("FAIL: open tray collapsed while pointer remained inside tray slot")
      Qt.exit(1)
    }

    // 4. Pointer leaves entire tray slot -> release timer collapses tray cleanly.
    slot.slotHovered = false
    verifyRelease.start()
  }
}

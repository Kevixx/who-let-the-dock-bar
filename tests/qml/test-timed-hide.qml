import QtQuick

// Verifies the multi-monitor Shortcut + Timer state machine:
// - Stays visible while ANY monitor's bar is hovered (even past delay)
// - Starts a fresh countdown as soon as hover ends
// - Hides cleanly once the countdown completes
Item {
  id: root
  property bool timedToggleMode: true
  property bool barHidden: true
  property bool appGridOpen: false
  property var activePopout: null
  property int hideCount: 0

  component MockPanel: QtObject {
    property bool hovered: false
    property bool interactionBusy: hovered
  }

  MockPanel { id: monitor1 }
  MockPanel { id: monitor2 }
  property var mockPanels: [monitor1, monitor2]

  readonly property bool timedHideShouldRun: {
    if (!root.timedToggleMode || root.barHidden || root.appGridOpen || root.activePopout !== null) return false
    var list = root.mockPanels
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].interactionBusy) return false
    }
    return true
  }

  onTimedHideShouldRunChanged: syncTimedHideTimer()

  function syncTimedHideTimer() {
    if (!root.timedHideShouldRun) {
      globalTimedHideTimer.stop()
    } else if (!globalTimedHideTimer.running) {
      globalTimedHideTimer.restart()
    }
  }

  Timer {
    id: globalTimedHideTimer
    interval: 100
    repeat: false
    onTriggered: {
      if (root.timedHideShouldRun) {
        root.hideCount++
        root.barHidden = true
      }
    }
  }

  Timer {
    id: stepHover
    interval: 30
    onTriggered: {
      monitor2.hovered = true
      stepHold.start()
    }
  }

  Timer {
    id: stepHold
    interval: 180
    onTriggered: {
      if (root.barHidden) {
        console.error("FAIL: bar hid while hovered on monitor 2")
        Qt.exit(1)
      }
      monitor2.hovered = false
      stepAfterLeave.start()
    }
  }

  Timer {
    id: stepAfterLeave
    interval: 180
    onTriggered: {
      if (!root.barHidden || root.hideCount !== 1) {
        console.error("FAIL: bar did not hide after hover leave (barHidden=" + root.barHidden + ", hideCount=" + root.hideCount + ")")
        Qt.exit(1)
      }
      console.log("PASS: test-timed-hide.qml")
      Qt.quit()
    }
  }

  Component.onCompleted: {
    root.barHidden = false
    stepHover.start()
  }
}

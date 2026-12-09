import QtQuick

// Verifies Qt 6.7+ per-corner Rectangle radius properties used by Bar.qml.
Item {
  id: root
  property real pillRadius: 16
  property bool cornerTopLeft: true
  property bool cornerTopRight: false
  property bool cornerBottomLeft: false
  property bool cornerBottomRight: true

  Rectangle {
    id: pill
    width: 300
    height: 40
    topLeftRadius: root.cornerTopLeft ? root.pillRadius : 0
    topRightRadius: root.cornerTopRight ? root.pillRadius : 0
    bottomLeftRadius: root.cornerBottomLeft ? root.pillRadius : 0
    bottomRightRadius: root.cornerBottomRight ? root.pillRadius : 0
  }

  Component.onCompleted: {
    if (pill.topLeftRadius !== 16 || pill.topRightRadius !== 0 || pill.bottomLeftRadius !== 0 || pill.bottomRightRadius !== 16) {
      console.error("FAIL: unexpected initial corner radii")
      Qt.exit(1)
    }
    root.cornerTopRight = true
    root.cornerBottomRight = false
    if (pill.topLeftRadius !== 16 || pill.topRightRadius !== 16 || pill.bottomLeftRadius !== 0 || pill.bottomRightRadius !== 0) {
      console.error("FAIL: corner radii did not update reactively")
      Qt.exit(1)
    }
    console.log("PASS: test-corner-radii.qml")
    Qt.quit()
  }
}

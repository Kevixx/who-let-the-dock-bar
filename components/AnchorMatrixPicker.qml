import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

// Photoshop-style 9-point reference anchor matrix (3x3 radio grid).
// Lets the user pick which point on the bar/island box (Top/Middle/Bottom x
// Left/Center/Right) edge offsets are calculated from without resetting %.
RowLayout {
  id: root

  // Active anchor coordinates: each is "start" | "center" | "end".
  property string horizontalAnchor: "center"
  property string verticalAnchor: "end"
  property bool verticalBar: false

  signal anchorSelected(string horizontal, string vertical)

  property int hoveredIndex: -1

  readonly property var anchorPoints: [
    { h: "start",  v: "start",  col: 0, row: 0 }, // 1: Top Left
    { h: "center", v: "start",  col: 1, row: 0 }, // 2: Top Center
    { h: "end",    v: "start",  col: 2, row: 0 }, // 3: Top Right
    { h: "start",  v: "center", col: 0, row: 1 }, // 4: Middle Left
    { h: "center", v: "center", col: 1, row: 1 }, // 5: Center
    { h: "end",    v: "center", col: 2, row: 1 }, // 6: Middle Right
    { h: "start",  v: "end",    col: 0, row: 2 }, // 7: Bottom Left
    { h: "center", v: "end",    col: 1, row: 2 }, // 8: Bottom Center
    { h: "end",    v: "end",    col: 2, row: 2 }  // 9: Bottom Right
  ]

  readonly property string previewH: hoveredIndex >= 0 && hoveredIndex < anchorPoints.length
    ? anchorPoints[hoveredIndex].h
    : root.horizontalAnchor
  readonly property string previewV: hoveredIndex >= 0 && hoveredIndex < anchorPoints.length
    ? anchorPoints[hoveredIndex].v
    : root.verticalAnchor

  Layout.fillWidth: true
  spacing: Style.space(14)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function verticalLabel(v) {
    if (v === "start") return strings.t("barAlignment.top")
    if (v === "end") return strings.t("barAlignment.bottom")
    return strings.t("barAlignment.center")
  }

  function horizontalLabel(h) {
    if (h === "start") return strings.t("barAlignment.left")
    if (h === "end") return strings.t("barAlignment.right")
    return strings.t("barAlignment.center")
  }

  function pointDisplayName(h, v) {
    if (h === "center" && v === "center") return strings.t("barAlignment.center")
    return verticalLabel(v) + " · " + horizontalLabel(h)
  }

  // --- 3x3 Interactive Reference Box ---
  Item {
    id: matrixHost
    readonly property real boxSize: Style.space(76)
    readonly property real pad: Style.space(11)
    readonly property real innerSpan: boxSize - pad * 2
    implicitWidth: boxSize
    implicitHeight: boxSize
    Layout.alignment: Qt.AlignVCenter

    // Outer subtle container
    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
      color: Util.alpha(Commons.Color.popups.text, 0.04)
      border.width: 1
      border.color: Util.alpha(Commons.Color.popups.text, 0.16)
    }

    // Inner bounding box connecting the 8 outer perimeter anchor points
    Rectangle {
      x: matrixHost.pad
      y: matrixHost.pad
      width: matrixHost.innerSpan
      height: matrixHost.innerSpan
      radius: Style.space(2)
      color: Util.alpha(Commons.Color.accent, 0.05)
      border.width: 1
      border.color: Util.alpha(Commons.Color.popups.text, 0.22)
    }

    // Center crosshairs
    Rectangle {
      x: matrixHost.pad
      y: Math.round(matrixHost.boxSize / 2)
      width: matrixHost.innerSpan
      height: 1
      color: Util.alpha(Commons.Color.popups.text, 0.12)
    }

    Rectangle {
      x: Math.round(matrixHost.boxSize / 2)
      y: matrixHost.pad
      width: 1
      height: matrixHost.innerSpan
      color: Util.alpha(Commons.Color.popups.text, 0.12)
    }

    // 9 radio anchor points
    Repeater {
      model: root.anchorPoints

      Item {
        id: radioCell
        required property var modelData
        required property int index

        readonly property bool checked: root.horizontalAnchor === modelData.h && root.verticalAnchor === modelData.v
        readonly property bool hovered: dotMouse.containsMouse
        readonly property real cellSize: Style.space(22)
        readonly property real cx: matrixHost.pad + (modelData.col / 2.0) * matrixHost.innerSpan
        readonly property real cy: matrixHost.pad + (modelData.row / 2.0) * matrixHost.innerSpan

        x: Math.round(cx - cellSize / 2)
        y: Math.round(cy - cellSize / 2)
        width: cellSize
        height: cellSize

        // Outer radio ring
        Rectangle {
          id: radioRing
          anchors.centerIn: parent
          width: radioCell.checked ? Style.space(13) : (radioCell.hovered ? Style.space(12) : Style.space(10))
          height: width
          radius: width / 2
          color: radioCell.checked
            ? Commons.Color.popups.background
            : (radioCell.hovered
              ? Util.alpha(Commons.Color.accent, 0.22)
              : Commons.Color.popups.background)
          border.width: radioCell.checked ? 2 : 1
          border.color: radioCell.checked
            ? Commons.Color.accent
            : (radioCell.hovered
              ? Util.alpha(Commons.Color.accent, 0.85)
              : Util.alpha(Commons.Color.popups.text, 0.45))

          Behavior on width {
            NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
          }
          Behavior on border.color {
            ColorAnimation { duration: Style.duration(100) }
          }

          // Inner radio dot (classic radio input filled center when selected)
          Rectangle {
            anchors.centerIn: parent
            width: radioCell.checked ? Style.space(5) : 0
            height: width
            radius: width / 2
            color: Commons.Color.accent
            visible: width > 0

            Behavior on width {
              NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
            }
          }
        }

        MouseArea {
          id: dotMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onContainsMouseChanged: {
            if (containsMouse) root.hoveredIndex = radioCell.index
            else if (root.hoveredIndex === radioCell.index) root.hoveredIndex = -1
          }
          onClicked: root.anchorSelected(radioCell.modelData.h, radioCell.modelData.v)
        }
      }
    }
  }

  // --- Readout & Explanation ---
  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.alignment: Qt.AlignVCenter
    spacing: Style.space(4)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: strings.t("anchorPoint")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
      }

      Rectangle {
        implicitWidth: activeLbl.implicitWidth + Style.space(10)
        implicitHeight: activeLbl.implicitHeight + Style.space(4)
        radius: Math.round(implicitHeight / 2)
        color: Util.alpha(Commons.Color.accent, root.hoveredIndex >= 0 ? 0.22 : 0.14)
        border.width: 1
        border.color: Util.alpha(Commons.Color.accent, root.hoveredIndex >= 0 ? 0.55 : 0.36)

        Text {
          id: activeLbl
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.pointDisplayName(root.previewH, root.previewV)
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          font.bold: true
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      text: strings.t("anchorPointHint")
      color: Util.alpha(Commons.Color.popups.text, 0.64)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      Layout.fillWidth: true
      Layout.minimumWidth: 0
    }
  }
}

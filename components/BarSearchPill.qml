import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Compact search icon trigger embedded in the Nav Bar (or any Bar Island).
// Renders cleanly on both horizontal and vertical bars without reserving fake
// text-field space; left-click toggles BarSearchOverlay, right-click opens
// Nav Bar settings for this island.
Item {
  id: root

  property var bar: null
  property bool vertical: false
  property int barSize: 34
  property bool searchEnabled: false
  property bool overlayOpen: false

  readonly property color fg: root.bar ? root.bar.barForeground : Commons.Color.bar.text
  readonly property int buttonSize: Math.max(Style.space(22), Math.min(Math.max(Style.space(22), barSize - Style.space(4)), Math.round(barSize * 0.78)))
  readonly property real alongExtent: searchEnabled ? buttonSize : 0

  visible: searchEnabled && alongExtent > 0
  width: vertical ? barSize : alongExtent
  height: vertical ? alongExtent : barSize
  implicitWidth: width
  implicitHeight: height

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  Rectangle {
    id: iconButton
    anchors.centerIn: parent
    width: root.buttonSize
    height: root.buttonSize
    radius: Math.round(root.buttonSize / 2)
    color: Util.alpha(root.fg, root.overlayOpen ? 0.22 : (btnHover.hovered ? 0.16 : 0.0))
    border.width: root.overlayOpen || btnHover.hovered ? 1 : 0
    border.color: Util.alpha(root.fg, root.overlayOpen ? 0.42 : 0.24)

    Behavior on color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }
    Behavior on border.color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }

    Text {
      anchors.centerIn: parent
      text: "󰍉"
      textFormat: Text.PlainText
      color: root.fg
      opacity: root.overlayOpen || btnHover.hovered ? 1.0 : 0.88
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Math.max(Style.font.caption, Math.round(root.buttonSize * 0.58))
    }

    HoverHandler {
      id: btnHover
      cursorShape: Qt.PointingHandCursor
      onHoveredChanged: {
        if (hovered && !root.overlayOpen && root.bar && typeof root.bar.showTooltip === "function") {
          root.bar.showTooltip(root, strings.t("searchBarTooltip"))
        } else if (!hovered && root.bar && typeof root.bar.hideTooltip === "function") {
          root.bar.hideTooltip(root)
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: function(mouse) {
        if (root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(root)
        if (mouse.button === Qt.RightButton) {
          if (root.bar && typeof root.bar.openSettings === "function") root.bar.openSettings()
          return
        }
        if (root.bar && typeof root.bar.toggleSearchOverlay === "function") {
          root.bar.toggleSearchOverlay()
        }
      }
    }
  }
}

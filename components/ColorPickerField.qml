import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/ConfigStore.js" as ConfigStore

// Live background color selector with theme/accent/preset swatches, #RRGGBB
// text input, and an expandable 2D HSV picker pad.
ColumnLayout {
  id: root

  property string label: ""
  property string placeholder: ""
  property string colorValue: ""
  property color themeColor: Commons.Color.bar.background
  property color accentColor: Commons.Color.accent
  property var presets: ConfigStore.COLOR_PRESETS

  signal colorSelected(string hex)

  property bool pickerExpanded: false
  property real hue: 220
  property real sat: 0.35
  property real val: 0.25
  property bool updatingFromPicker: false

  readonly property string themeHex: colorToHex(root.themeColor)
  readonly property string accentHex: colorToHex(root.accentColor)
  readonly property bool hasCustomColor: root.colorValue.length > 0
  readonly property color activePreviewColor: root.hasCustomColor ? root.colorValue : root.themeColor

  Layout.fillWidth: true
  spacing: Style.space(6)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function toHexByte(channel) {
    const clamped = Math.max(0, Math.min(255, Math.round(Number(channel) * 255)))
    const h = clamped.toString(16).toUpperCase()
    return h.length < 2 ? "0" + h : h
  }

  function colorToHex(c) {
    if (!c) return "#1E1E2E"
    return "#" + toHexByte(c.r) + toHexByte(c.g) + toHexByte(c.b)
  }

  function syncFromColorValue() {
    if (!hexInput.activeFocus && hexInput.text !== root.colorValue) {
      hexInput.text = root.colorValue
    }
    if (root.updatingFromPicker) return
    const hsv = ConfigStore.hexToHsv(root.hasCustomColor ? root.colorValue : root.themeHex)
    root.hue = hsv.h
    root.sat = hsv.s
    root.val = hsv.v
  }

  function emitHsvColor() {
    const hex = ConfigStore.hsvToHex(root.hue, root.sat, root.val)
    root.updatingFromPicker = true
    hexInput.text = hex
    root.colorSelected(hex)
    root.updatingFromPicker = false
  }

  function commitHexInput() {
    const trimmed = String(hexInput.text || "").trim()
    if (!trimmed) {
      root.colorSelected("")
      return
    }
    const clean = ConfigStore.normalizeHexColor(trimmed)
    if (clean) {
      hexInput.text = clean
      root.colorSelected(clean)
    } else {
      hexInput.text = root.colorValue
    }
  }

  Component.onCompleted: syncFromColorValue()
  onColorValueChanged: syncFromColorValue()
  onThemeColorChanged: if (!root.hasCustomColor) syncFromColorValue()

  // Header row: label + current hex/theme readout + Theme reset link.
  RowLayout {
    Layout.fillWidth: true
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      text: root.label.length > 0 ? root.label : strings.t("backgroundColor")
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      Layout.fillWidth: true
    }

    Text {
      textFormat: Text.PlainText
      text: root.hasCustomColor ? root.colorValue : strings.t("backgroundColorTheme")
      color: Util.alpha(Commons.Color.popups.text, 0.72)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: root.hasCustomColor
      textFormat: Text.PlainText
      text: strings.t("backgroundColorReset")
      color: resetMouse.containsMouse ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.56)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.underline: resetMouse.containsMouse

      MouseArea {
        id: resetMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onWheel: function(wheel) { wheel.accepted = false }
        onClicked: root.colorSelected("")
      }
    }
  }

  // Swatch strip: Theme default + Theme Accent + curated color presets.
  Flow {
    Layout.fillWidth: true
    spacing: Style.space(6)

    // Theme default swatch
    Item {
      id: themeSwatch
      width: Style.space(24)
      height: Style.space(24)
      readonly property bool selected: !root.hasCustomColor

      Rectangle {
        id: themeSwatchFrame
        anchors.fill: parent
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
        color: "transparent"
        border.width: themeSwatch.selected ? 2 : 1
        border.color: themeSwatch.selected
          ? Commons.Color.accent
          : (themeSwatchMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.65) : Util.alpha(Commons.Color.popups.text, 0.24))

        Rectangle {
          anchors.fill: parent
          anchors.margins: themeSwatchFrame.border.width + 1
          radius: Math.max(0, themeSwatchFrame.radius - 2)
          color: root.themeColor

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "T"
            font.family: Style.font.family
            font.pixelSize: Math.max(9, Style.font.caption - 2)
            font.bold: true
            color: ConfigStore.isLightHexColor(root.themeHex) ? "#11111B" : "#F8FAFC"
            opacity: 0.82
          }
        }
      }

      MouseArea {
        id: themeSwatchMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onWheel: function(wheel) { wheel.accepted = false }
        onClicked: root.colorSelected("")
      }
    }

    // Active theme accent swatch
    Item {
      id: accentSwatch
      width: Style.space(24)
      height: Style.space(24)
      readonly property bool selected: root.hasCustomColor && root.colorValue === root.accentHex

      Rectangle {
        id: accentSwatchFrame
        anchors.fill: parent
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
        color: "transparent"
        border.width: accentSwatch.selected ? 2 : 1
        border.color: accentSwatch.selected
          ? Commons.Color.accent
          : (accentSwatchMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.65) : Util.alpha(Commons.Color.popups.text, 0.24))

        Rectangle {
          anchors.fill: parent
          anchors.margins: accentSwatchFrame.border.width + 1
          radius: Math.max(0, accentSwatchFrame.radius - 2)
          color: root.accentColor
        }
      }

      MouseArea {
        id: accentSwatchMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onWheel: function(wheel) { wheel.accepted = false }
        onClicked: root.colorSelected(root.accentHex)
      }
    }

    Repeater {
      model: root.presets

      Item {
        id: presetChip
        required property string modelData
        readonly property bool selected: root.colorValue === modelData
        width: Style.space(24)
        height: Style.space(24)

        Rectangle {
          id: presetChipFrame
          anchors.fill: parent
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
          color: "transparent"
          border.width: presetChip.selected ? 2 : 1
          border.color: presetChip.selected
            ? Commons.Color.accent
            : (presetMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.65) : Util.alpha(Commons.Color.popups.text, 0.24))

          Rectangle {
            anchors.fill: parent
            anchors.margins: presetChipFrame.border.width + 1
            radius: Math.max(0, presetChipFrame.radius - 2)
            color: presetChip.modelData
          }
        }

        MouseArea {
          id: presetMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onWheel: function(wheel) { wheel.accepted = false }
          onClicked: root.colorSelected(presetChip.modelData)
        }
      }
    }
  }

  // Hex color input + toggleable HSV color picker button.
  RowLayout {
    Layout.fillWidth: true
    spacing: Style.space(6)

    Rectangle {
      Layout.preferredWidth: Style.space(28)
      Layout.preferredHeight: Style.space(28)
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
      color: root.activePreviewColor
      border.width: 1
      border.color: Util.alpha(Commons.Color.popups.text, 0.28)
    }

    TextField {
      id: hexInput
      Layout.fillWidth: true
      placeholderText: root.placeholder.length > 0 ? root.placeholder : strings.t("backgroundColorPlaceholder")
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      onTextEdited: {
        const trimmed = String(text || "").trim()
        if (/^#?[0-9a-fA-F]{6}$/.test(trimmed)) {
          const clean = ConfigStore.normalizeHexColor(trimmed)
          if (clean) root.colorSelected(clean)
        }
      }
      onAccepted: root.commitHexInput()
      onEditingFinished: root.commitHexInput()
    }

    Button {
      text: root.pickerExpanded ? strings.t("backgroundColorHidePicker") : strings.t("backgroundColorPick")
      bordered: true
      selected: root.pickerExpanded
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      fontSize: Style.font.caption
      onClicked: {
        root.pickerExpanded = !root.pickerExpanded
        if (root.pickerExpanded) root.syncFromColorValue()
      }
    }
  }

  // Expandable 2D Saturation/Value pad + Rainbow Hue bar.
  ColumnLayout {
    visible: root.pickerExpanded
    Layout.fillWidth: true
    spacing: Style.space(6)

    // Saturation (X) / Value (Y) square
    Item {
      id: svPad
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(120)

      Rectangle {
        id: svPadBg
        anchors.fill: parent
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
        color: Qt.hsva(root.hue / 360, 1, 1, 1)
        clip: true
        border.width: 1
        border.color: Util.alpha(Commons.Color.popups.text, 0.22)

        Rectangle {
          anchors.fill: parent
          radius: svPadBg.radius
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#FFFFFFFF" }
            GradientStop { position: 1.0; color: "#00FFFFFF" }
          }
        }

        Rectangle {
          anchors.fill: parent
          radius: svPadBg.radius
          gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#FF000000" }
          }
        }

        // Reticle
        Rectangle {
          readonly property real size: Style.space(12)
          width: size
          height: size
          radius: size / 2
          x: Math.round(root.sat * svPad.width - size / 2)
          y: Math.round((1 - root.val) * svPad.height - size / 2)
          color: "transparent"
          border.width: 2
          border.color: "#FFFFFF"

          Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: "#000000"
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.CrossCursor
        function updateFromMouse(mx, my) {
          if (width <= 0 || height <= 0) return
          root.sat = Math.max(0, Math.min(1, mx / width))
          root.val = Math.max(0, Math.min(1, 1 - my / height))
          root.emitHsvColor()
        }
        onPressed: function(mouse) { updateFromMouse(mouse.x, mouse.y) }
        onPositionChanged: function(mouse) { if (pressed) updateFromMouse(mouse.x, mouse.y) }
      }
    }

    // Hue bar (0..360 deg)
    Item {
      id: hueBar
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(16)

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        border.width: 1
        border.color: Util.alpha(Commons.Color.popups.text, 0.22)
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.000; color: "#FF0000" }
          GradientStop { position: 0.167; color: "#FFFF00" }
          GradientStop { position: 0.333; color: "#00FF00" }
          GradientStop { position: 0.500; color: "#00FFFF" }
          GradientStop { position: 0.667; color: "#0000FF" }
          GradientStop { position: 0.833; color: "#FF00FF" }
          GradientStop { position: 1.000; color: "#FF0000" }
        }
      }

      Rectangle {
        readonly property real thumb: Style.space(14)
        width: thumb
        height: thumb
        radius: thumb / 2
        y: Math.round((parent.height - thumb) / 2)
        x: Math.round(Math.max(0, Math.min(1, root.hue / 360)) * Math.max(1, parent.width - thumb))
        color: Qt.hsva(root.hue / 360, 1, 1, 1)
        border.width: 2
        border.color: "#FFFFFF"
      }

      MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function updateHue(mx) {
          if (width <= 0) return
          const ratio = Math.max(0, Math.min(1, mx / width))
          root.hue = Math.min(359.9, ratio * 360)
          root.emitHsvColor()
        }
        onPressed: function(mouse) { updateHue(mouse.x) }
        onPositionChanged: function(mouse) { if (pressed) updateHue(mouse.x) }
      }
    }
  }
}

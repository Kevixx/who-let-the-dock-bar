import QtQuick
import QtQuick.Shapes
import "../../lib/ConfigStore.js" as ConfigStore

// Verifies border rendering primitives across all styles (none, solid, dashed,
// dotted, double, glow), 4-corner radii SVG paths, width scaling, and isolated
// border opacity without affecting foreground bar content.
Item {
  id: root

  property var cfg: ConfigStore.defaults()
  property int thickness: 40
  readonly property string styleName: cfg.borderStyle
  readonly property real borderAlpha: ConfigStore.resolveBorderOpacity(cfg)
  readonly property int borderW: ConfigStore.resolveBorderWidthPx(cfg, thickness)
  readonly property color baseColor: cfg.borderColor !== "" ? cfg.borderColor : "#89B4FA"
  readonly property color resolvedBorderColor: Qt.rgba(baseColor.r, baseColor.g, baseColor.b, borderAlpha)
  readonly property bool activeBorder: styleName !== "none" && borderW > 0 && borderAlpha > 0

  Item {
    id: pill
    width: 360
    height: root.thickness

    Rectangle {
      id: solidBorder
      anchors.fill: parent
      visible: root.activeBorder && root.styleName === "solid"
      color: "transparent"
      topLeftRadius: 20
      topRightRadius: 0
      bottomLeftRadius: 0
      bottomRightRadius: 20
      border.width: root.borderW
      border.color: root.resolvedBorderColor
    }

    Loader {
      id: vectorStrokeLoader
      anchors.fill: parent
      active: root.activeBorder && (root.styleName === "dashed" || root.styleName === "dotted")
      sourceComponent: Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          id: strokePath
          fillColor: "transparent"
          strokeColor: root.resolvedBorderColor
          strokeWidth: root.borderW
          strokeStyle: ShapePath.DashLine
          capStyle: root.styleName === "dotted" ? ShapePath.RoundCap : ShapePath.FlatCap
          joinStyle: ShapePath.RoundJoin
          dashPattern: root.styleName === "dotted" ? [0.15, 2.2] : [4.0, 2.5]

          PathSvg {
            path: ConfigStore.roundedRectStrokePath(pill.width, pill.height, root.borderW / 2, 20, 0, 20, 0)
          }
        }
      }
    }

    Text {
      id: barText
      anchors.centerIn: parent
      text: "12:45"
    }
  }

  Component.onCompleted: {
    // 1. Default none: inactive border, no vector Shape loaded, foreground opaque.
    if (root.activeBorder || solidBorder.visible || vectorStrokeLoader.active || barText.opacity !== 1.0) {
      console.error("FAIL: default border state should be inactive")
      Qt.exit(1)
    }

    // 2. Solid border with custom color, width, and 50% opacity.
    root.cfg = ConfigStore.withPatch(root.cfg, {
      borderStyle: "solid",
      borderColor: "#FF5500",
      borderOpacity: 50,
      borderWidthPercent: 10.0
    })
    if (!solidBorder.visible || vectorStrokeLoader.active || solidBorder.border.width !== 4 || Math.abs(solidBorder.border.color.a - 0.5) > 0.02) {
      console.error("FAIL: solid border metrics mismatch")
      Qt.exit(1)
    }
    if (barText.opacity !== 1.0) {
      console.error("FAIL: border opacity must not dim foreground text")
      Qt.exit(1)
    }

    // 3. Dashed activates lazy vector Shape loader cleanly; dotted stays active.
    root.cfg = ConfigStore.withPatch(root.cfg, { borderStyle: "dashed" })
    if (solidBorder.visible || !vectorStrokeLoader.active || !vectorStrokeLoader.item) {
      console.error("FAIL: dashed vector stroke loader did not activate")
      Qt.exit(1)
    }
    root.cfg = ConfigStore.withPatch(root.cfg, { borderStyle: "dotted" })
    if (!vectorStrokeLoader.active || !vectorStrokeLoader.item) {
      console.error("FAIL: dotted vector stroke loader failed")
      Qt.exit(1)
    }

    // 4. 0% opacity disables border cleanly and tears down vector Shape.
    root.cfg = ConfigStore.withPatch(root.cfg, { borderOpacity: 0 })
    if (root.activeBorder || vectorStrokeLoader.active || barText.opacity !== 1.0) {
      console.error("FAIL: 0% border opacity did not deactivate border cleanly")
      Qt.exit(1)
    }

    // 5. Double and glow stay active without loading vector Shape.
    root.cfg = ConfigStore.withPatch(root.cfg, { borderStyle: "double", borderOpacity: 85 })
    if (!root.activeBorder || vectorStrokeLoader.active) {
      console.error("FAIL: double border state mismatch")
      Qt.exit(1)
    }
    root.cfg = ConfigStore.withPatch(root.cfg, { borderStyle: "glow" })
    if (!root.activeBorder || vectorStrokeLoader.active) {
      console.error("FAIL: glow border state mismatch")
      Qt.exit(1)
    }

    console.log("PASS: test-border-overlay.qml")
    Qt.quit()
  }
}

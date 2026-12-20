import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../../lib/ConfigStore.js" as ConfigStore

// Verifies per-corner in / out / straight silhouette loading, independent
// mixed corner combinations, flare margin expansion in horizontal and vertical
// orientations, and clean MultiEffect maskSource swapping.
Item {
  id: root

  property var cfg: ConfigStore.defaults()
  property bool vertical: false
  property real bodyW: vertical ? 40 : 320
  property real bodyH: vertical ? 320 : 40

  readonly property var cornerRadii: ConfigStore.resolveCornerRadii(cfg, Math.min(bodyW, bodyH))
  readonly property var flares: ConfigStore.resolveOuterFlareMargins(cfg, cornerRadii, vertical, bodyW, bodyH)
  readonly property bool hasOuterCurve: flares.active
  readonly property real boxW: bodyW + flares.left + flares.right
  readonly property real boxH: bodyH + flares.top + flares.bottom
  readonly property string fillPath: hasOuterCurve
    ? ConfigStore.pillSilhouettePath(
        bodyW, bodyH, cornerRadii, vertical,
        cfg.cornerTopLeft, cfg.cornerTopRight,
        cfg.cornerBottomRight, cfg.cornerBottomLeft,
        0
      )
    : ""
  readonly property string strokePath: hasOuterCurve
    ? ConfigStore.pillSilhouettePath(
        bodyW, bodyH, cornerRadii, vertical,
        cfg.cornerTopLeft, cfg.cornerTopRight,
        cfg.cornerBottomRight, cfg.cornerBottomLeft,
        2
      )
    : ""

  Rectangle {
    id: straightFill
    width: root.bodyW
    height: root.bodyH
    visible: !root.hasOuterCurve
    color: "#1E1E2E"
  }

  // Mirrors Bar.qml / SettingsPanel.qml separate maskSource swap so Qt 6.12
  // never leaves an empty cached FBO mask when returning from outer curves to
  // all-rounded or straight corners.
  Rectangle {
    id: rectMask
    width: root.boxW
    height: root.boxH
    visible: false
    layer.enabled: true
    layer.smooth: true
    topLeftRadius: root.cfg.cornerTopLeft === "in" ? root.cornerRadii.topLeft : 0
    topRightRadius: root.cfg.cornerTopRight === "in" ? root.cornerRadii.topRight : 0
    bottomLeftRadius: root.cfg.cornerBottomLeft === "in" ? root.cornerRadii.bottomLeft : 0
    bottomRightRadius: root.cfg.cornerBottomRight === "in" ? root.cornerRadii.bottomRight : 0
    color: "black"
  }

  Loader {
    id: outerMaskLoader
    width: root.boxW
    height: root.boxH
    active: root.hasOuterCurve
    sourceComponent: Item {
      anchors.fill: parent
      visible: false
      layer.enabled: true
      layer.smooth: true

      Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          fillColor: "black"
          strokeWidth: 0
          strokeColor: "transparent"

          PathSvg {
            path: root.fillPath
          }
        }
      }
    }
  }

  Rectangle {
    id: bgImageStub
    width: root.boxW
    height: root.boxH
    visible: false
    color: "#22CC66"
  }

  MultiEffect {
    id: bgImageEffect
    width: root.boxW
    height: root.boxH
    source: bgImageStub
    maskEnabled: true
    maskSource: root.hasOuterCurve && outerMaskLoader.item ? outerMaskLoader.item : rectMask
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
  }

  Loader {
    id: outerShapeLoader
    width: root.boxW
    height: root.boxH
    active: root.hasOuterCurve
    sourceComponent: Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: "#1E1E2E"
        strokeWidth: 0
        strokeColor: "transparent"

        PathSvg {
          path: root.fillPath
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: "#89B4FA"
        strokeWidth: 4
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath
        }
      }
    }
  }

  Component.onCompleted: {
    // 1. Default all "in": native Rectangle path, zero Shape loaded, rectMask active.
    if (root.hasOuterCurve || outerShapeLoader.active || !straightFill.visible || bgImageEffect.maskSource !== rectMask) {
      console.error("FAIL: default config should not activate outer curve Shape")
      Qt.exit(1)
    }

    // 2. Mix straight + in (no "out"): still zero Shape loaded.
    root.cfg = ConfigStore.withPatch(root.cfg, {
      cornerTopLeft: "straight",
      cornerTopRight: "straight"
    })
    if (root.hasOuterCurve || outerShapeLoader.active || rectMask.topLeftRadius !== 0 || rectMask.bottomLeftRadius !== 20) {
      console.error("FAIL: straight+in mix should stay on native Rectangle mask")
      Qt.exit(1)
    }

    // 3. Mix all three modes on one bar (TL straight, TR out, BL straight, BR in):
    //    only right side flares (+20 width), outer Shape & outer mask activate.
    root.cfg = ConfigStore.withPatch(root.cfg, {
      cornerTopLeft: "straight",
      cornerTopRight: "out",
      cornerBottomLeft: "straight",
      cornerBottomRight: "in"
    })
    if (!root.hasOuterCurve || !outerShapeLoader.active || !outerShapeLoader.item) {
      console.error("FAIL: mixed tri-mode outer curve Shape did not activate")
      Qt.exit(1)
    }
    if (root.flares.left !== 0 || root.flares.right !== 20 || root.boxW !== 340 || root.boxH !== 40) {
      console.error("FAIL: asymmetric outer flare geometry mismatch: " + JSON.stringify(root.flares))
      Qt.exit(1)
    }
    if (bgImageEffect.maskSource !== outerMaskLoader.item) {
      console.error("FAIL: MultiEffect did not switch to outerMaskLoader")
      Qt.exit(1)
    }

    // 3b. Asymmetric per-corner radii: TL "out" 100% (20px) + TR "out" 40% (8px)
    //     + BL "in" 50% (10px) + BR "in" 25% (5px) -> left flare 20, right flare 8.
    root.cfg = ConfigStore.withPatch(root.cfg, {
      cornerTopLeft: "out",
      cornerTopRight: "out",
      cornerBottomLeft: "in",
      cornerBottomRight: "in",
      cornerTopLeftRadiusPercent: 100,
      cornerTopRightRadiusPercent: 40,
      cornerBottomLeftRadiusPercent: 50,
      cornerBottomRightRadiusPercent: 25
    })
    if (root.flares.left !== 20 || root.flares.right !== 8 || root.boxW !== 348 || rectMask.bottomLeftRadius !== 10 || rectMask.bottomRightRadius !== 5) {
      console.error("FAIL: per-corner independent radius geometry mismatch: " + JSON.stringify(root.flares))
      Qt.exit(1)
    }

    // 4. Vertical bar with TL/BL "out" (100% / 100%): flares expand height, not width.
    root.vertical = true
    root.cfg = ConfigStore.withPatch(root.cfg, {
      cornerTopLeft: "out",
      cornerTopRight: "in",
      cornerBottomLeft: "out",
      cornerBottomRight: "in",
      cornerTopLeftRadiusPercent: 100,
      cornerTopRightRadiusPercent: 100,
      cornerBottomLeftRadiusPercent: 100,
      cornerBottomRightRadiusPercent: 100
    })
    if (!root.hasOuterCurve || root.flares.left !== 0 || root.flares.top !== 20 || root.flares.bottom !== 20 || root.boxW !== 40 || root.boxH !== 360) {
      console.error("FAIL: vertical outer flare geometry mismatch: " + JSON.stringify(root.flares))
      Qt.exit(1)
    }

    // 5. Return to all 4 corners "in": swaps MultiEffect cleanly back to rectMask and unloads Shape loaders.
    root.vertical = false
    root.cfg = ConfigStore.withPatch(root.cfg, {
      cornerTopLeft: "in",
      cornerTopRight: "in",
      cornerBottomLeft: "in",
      cornerBottomRight: "in"
    })
    if (root.hasOuterCurve || outerShapeLoader.active || outerMaskLoader.active || bgImageEffect.maskSource !== rectMask) {
      console.error("FAIL: returning to all 'in' did not swap maskSource back to rectMask")
      Qt.exit(1)
    }

    console.log("PASS: test-outer-curve.qml")
    Qt.quit()
  }
}

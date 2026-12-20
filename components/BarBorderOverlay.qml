import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import "../lib/ConfigStore.js" as ConfigStore

// Visual-only border renderer for the floating pill bar and live settings
// preview. Supports solid, dashed, dotted, double, and glow styles while
// honoring independent 4-corner radii, straight or concave outer unrounded
// corners, custom color, width, and isolated opacity.
Item {
  id: root

  property string borderStyle: "none"
  property color borderColor: Commons.Color.accent
  property real borderOpacity: 1.0
  property real borderWidth: 0
  property real topLeftRadius: 0
  property real topRightRadius: 0
  property real bottomLeftRadius: 0
  property real bottomRightRadius: 0
  property bool vertical: false
  property real bodyWidth: width
  property real bodyHeight: height
  property real pillRadius: Math.max(topLeftRadius, topRightRadius, bottomLeftRadius, bottomRightRadius)
  property real cornerTopLeftRadius: pillRadius
  property real cornerTopRightRadius: pillRadius
  property real cornerBottomLeftRadius: pillRadius
  property real cornerBottomRightRadius: pillRadius
  property string cornerTopLeft: topLeftRadius > 0 ? "in" : "straight"
  property string cornerTopRight: topRightRadius > 0 ? "in" : "straight"
  property string cornerBottomLeft: bottomLeftRadius > 0 ? "in" : "straight"
  property string cornerBottomRight: bottomRightRadius > 0 ? "in" : "straight"

  readonly property bool activeBorder: borderStyle !== "none" && borderWidth > 0 && borderOpacity > 0 && width > 0 && height > 0
  readonly property bool useOuterCurve: (cornerTopLeft === "out" && cornerTopLeftRadius > 0.01)
    || (cornerTopRight === "out" && cornerTopRightRadius > 0.01)
    || (cornerBottomLeft === "out" && cornerBottomLeftRadius > 0.01)
    || (cornerBottomRight === "out" && cornerBottomRightRadius > 0.01)
  readonly property color resolvedColor: Qt.rgba(
    borderColor.r, borderColor.g, borderColor.b,
    Math.max(0, Math.min(1, borderOpacity))
  )
  readonly property real minBodyDim: Math.max(1, Math.min(bodyWidth, bodyHeight))
  readonly property real halfMinDim: Math.max(1, minBodyDim / 2)

  // Double-line metrics (outer ring + gap + inner ring).
  readonly property real doubleLineWidth: Math.max(1, Math.round(borderWidth * 0.4))
  readonly property real doubleGapWidth: Math.max(1, Math.round(borderWidth * 0.35))
  readonly property real doubleInnerInset: doubleLineWidth + doubleGapWidth
  readonly property bool showDoubleInner: borderStyle === "double"
    && (doubleInnerInset * 2 + doubleLineWidth * 2 < minBodyDim)

  // Glow halo metrics (3 concentric translucent inward border rings + crisp rim).
  readonly property real glowCoreWidth: Math.max(1, Math.round(borderWidth * 0.65))
  readonly property real glowBand1: Math.min(halfMinDim, Math.max(glowCoreWidth + 1, Math.round(borderWidth * 1.45)))
  readonly property real glowBand2: Math.min(halfMinDim, Math.max(glowBand1 + 1, Math.round(borderWidth * 2.4)))
  readonly property real glowBand3: Math.min(halfMinDim, Math.max(glowBand2 + 1, Math.round(borderWidth * 3.5)))

  function strokePath(inset) {
    if (root.useOuterCurve) {
      return ConfigStore.pillSilhouettePath(
        root.bodyWidth, root.bodyHeight,
        {
          topLeft: root.cornerTopLeftRadius,
          topRight: root.cornerTopRightRadius,
          bottomLeft: root.cornerBottomLeftRadius,
          bottomRight: root.cornerBottomRightRadius
        },
        root.vertical,
        root.cornerTopLeft, root.cornerTopRight,
        root.cornerBottomRight, root.cornerBottomLeft,
        inset
      )
    }
    return ConfigStore.roundedRectStrokePath(
      root.width, root.height, inset,
      root.topLeftRadius, root.topRightRadius,
      root.bottomRightRadius, root.bottomLeftRadius
    )
  }

  visible: activeBorder

  // Solid border (zero vector overhead when straight corners are used).
  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "solid"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.borderWidth
    border.color: root.resolvedColor
  }

  // Double border (concentric outer + inner rounded frames).
  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "double"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.doubleLineWidth
    border.color: root.resolvedColor
  }

  Rectangle {
    anchors.fill: parent
    anchors.margins: root.doubleInnerInset
    visible: root.activeBorder && !root.useOuterCurve && root.showDoubleInner
    color: "transparent"
    topLeftRadius: Math.max(0, root.topLeftRadius - root.doubleInnerInset)
    topRightRadius: Math.max(0, root.topRightRadius - root.doubleInnerInset)
    bottomLeftRadius: Math.max(0, root.bottomLeftRadius - root.doubleInnerInset)
    bottomRightRadius: Math.max(0, root.bottomRightRadius - root.doubleInnerInset)
    border.width: root.doubleLineWidth
    border.color: root.resolvedColor
  }

  // Glow border (soft layered luminous inner rim + crisp outer highlight).
  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "glow"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.glowBand3
    border.color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.08)))
  }

  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "glow"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.glowBand2
    border.color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.18)))
  }

  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "glow"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.glowBand1
    border.color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.36)))
  }

  Rectangle {
    anchors.fill: parent
    visible: root.activeBorder && !root.useOuterCurve && root.borderStyle === "glow"
    color: "transparent"
    topLeftRadius: root.topLeftRadius
    topRightRadius: root.topRightRadius
    bottomLeftRadius: root.bottomLeftRadius
    bottomRightRadius: root.bottomRightRadius
    border.width: root.glowCoreWidth
    border.color: root.resolvedColor
  }

  Component {
    id: singleStrokeComponent

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.resolvedColor
        strokeWidth: root.borderWidth
        strokeStyle: (root.borderStyle === "dashed" || root.borderStyle === "dotted")
          ? ShapePath.DashLine
          : ShapePath.SolidLine
        capStyle: root.borderStyle === "dotted" ? ShapePath.RoundCap : ShapePath.FlatCap
        joinStyle: ShapePath.RoundJoin
        dashPattern: root.borderStyle === "dotted" ? [0.15, 2.2] : [4.0, 2.5]

        PathSvg {
          path: root.strokePath(root.borderWidth / 2)
        }
      }
    }
  }

  Component {
    id: doubleStrokeComponent

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.resolvedColor
        strokeWidth: root.doubleLineWidth
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath(root.doubleLineWidth / 2)
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.showDoubleInner ? root.resolvedColor : "transparent"
        strokeWidth: root.showDoubleInner ? root.doubleLineWidth : 0
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.showDoubleInner ? root.strokePath(root.doubleInnerInset + root.doubleLineWidth / 2) : ""
        }
      }
    }
  }

  Component {
    id: glowStrokeComponent

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: "transparent"
        strokeColor: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.08)))
        strokeWidth: root.glowBand3
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath(root.glowBand3 / 2)
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.18)))
        strokeWidth: root.glowBand2
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath(root.glowBand2 / 2)
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, Math.max(0, Math.min(1, root.borderOpacity * 0.36)))
        strokeWidth: root.glowBand1
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath(root.glowBand1 / 2)
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.resolvedColor
        strokeWidth: root.glowCoreWidth
        joinStyle: ShapePath.RoundJoin

        PathSvg {
          path: root.strokePath(root.glowCoreWidth / 2)
        }
      }
    }
  }

  // Lazy-loaded vector Shape renderer for dashed, dotted, and outer-curved
  // borders so unused styles allocate zero curve-renderer resources.
  Loader {
    id: vectorStrokeLoader
    anchors.fill: parent
    active: root.activeBorder && (root.useOuterCurve || root.borderStyle === "dashed" || root.borderStyle === "dotted")
    sourceComponent: root.borderStyle === "double"
      ? doubleStrokeComponent
      : (root.borderStyle === "glow" ? glowStrokeComponent : singleStrokeComponent)
  }
}

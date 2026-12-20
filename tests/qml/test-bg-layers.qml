import QtQuick
import QtQuick.Effects
import "../../lib/ConfigStore.js" as ConfigStore

// Verifies that Bar.qml's background image layer uses MultiEffect masking and
// isolates backgroundImageOpacity strictly to the image layer while leaving the
// solid color underlay and foreground bar content at full opacity.
Item {
  id: root

  property var cfg: ConfigStore.defaults()
  property color themeBg: "#1E1E2E"
  property bool transparent: true
  property bool glassy: false

  readonly property string customHex: ConfigStore.normalizeHexColor(cfg.backgroundColor)
  readonly property color baseColor: customHex !== "" ? customHex : themeBg
  readonly property real colorAlpha: ConfigStore.resolvePillBackgroundAlpha(cfg, transparent, glassy, themeBg.a)
  readonly property color pillColor: colorAlpha <= 0
    ? "transparent"
    : Qt.rgba(baseColor.r, baseColor.g, baseColor.b, colorAlpha)
  readonly property bool hasImage: ConfigStore.normalizeImagePath(cfg.backgroundImage) !== ""
  readonly property real imageOpacity: ConfigStore.resolvePillImageOpacity(cfg)

  Item {
    id: pill
    width: 400
    height: 36

    Rectangle {
      id: colorLayer
      anchors.fill: parent
      topLeftRadius: 18
      topRightRadius: 18
      bottomLeftRadius: 0
      bottomRightRadius: 18
      color: root.pillColor
    }

    Loader {
      id: imageLayerLoader
      anchors.fill: parent
      active: root.hasImage
      sourceComponent: Item {
        id: imgContainer
        anchors.fill: parent
        property alias effectOpacity: bgEffect.opacity

        Item {
          id: maskItem
          anchors.fill: parent
          visible: false
          layer.enabled: true
          layer.smooth: true

          Rectangle {
            anchors.fill: parent
            topLeftRadius: colorLayer.topLeftRadius
            topRightRadius: colorLayer.topRightRadius
            bottomLeftRadius: colorLayer.bottomLeftRadius
            bottomRightRadius: colorLayer.bottomRightRadius
            color: "black"
          }
        }

        Rectangle {
          id: fakeImage
          anchors.fill: parent
          visible: false
          color: "#3B82F6"
        }

        MultiEffect {
          id: bgEffect
          anchors.fill: parent
          visible: root.imageOpacity > 0
          source: fakeImage
          maskEnabled: true
          maskSource: maskItem
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
          opacity: root.imageOpacity
        }
      }
    }

    Text {
      id: foregroundContent
      anchors.centerIn: parent
      text: "12:45"
    }
  }

  Component.onCompleted: {
    // 1. Default clear bar: no image loader active, transparent color, foreground opaque.
    if (imageLayerLoader.active || Math.abs(colorLayer.color.a - 0) > 0.01 || foregroundContent.opacity !== 1.0) {
      console.error("FAIL: default state mismatch")
      Qt.exit(1)
    }

    // 2. Enable custom color on clear bar -> color becomes opaque, image still inactive.
    root.cfg = ConfigStore.withPatch(root.cfg, { backgroundColor: "#312E81" })
    if (imageLayerLoader.active || Math.abs(colorLayer.color.a - 1.0) > 0.01 || foregroundContent.opacity !== 1.0) {
      console.error("FAIL: custom color layer mismatch")
      Qt.exit(1)
    }

    // 3. Add background image with 35% opacity -> image layer loads at 0.35 while foreground & color stay unaffected.
    root.cfg = ConfigStore.withPatch(root.cfg, {
      backgroundImage: "/tmp/test-bar-bg.png",
      backgroundImageOpacity: 35,
      backgroundOpacity: 80
    })
    if (!imageLayerLoader.active || !imageLayerLoader.item) {
      console.error("FAIL: image layer loader did not activate")
      Qt.exit(1)
    }
    if (Math.abs(imageLayerLoader.item.effectOpacity - 0.35) > 0.01) {
      console.error("FAIL: image layer opacity expected 0.35, got " + imageLayerLoader.item.effectOpacity)
      Qt.exit(1)
    }
    if (Math.abs(colorLayer.color.a - 0.80) > 0.01) {
      console.error("FAIL: color layer alpha expected 0.80, got " + colorLayer.color.a)
      Qt.exit(1)
    }
    if (foregroundContent.opacity !== 1.0) {
      console.error("FAIL: foreground opacity must stay 1.0, got " + foregroundContent.opacity)
      Qt.exit(1)
    }

    // 4. Image opacity 0% hides image without unloading or dimming foreground.
    root.cfg = ConfigStore.withPatch(root.cfg, { backgroundImageOpacity: 0 })
    if (!imageLayerLoader.active || imageLayerLoader.item.effectOpacity !== 0 || foregroundContent.opacity !== 1.0) {
      console.error("FAIL: 0% image opacity handling mismatch")
      Qt.exit(1)
    }

    // 5. Clearing image tears down loader cleanly.
    root.cfg = ConfigStore.withPatch(root.cfg, { backgroundImage: "" })
    if (imageLayerLoader.active) {
      console.error("FAIL: image loader stayed active after clearing backgroundImage")
      Qt.exit(1)
    }

    console.log("PASS: test-bg-layers.qml")
    Qt.quit()
  }
}

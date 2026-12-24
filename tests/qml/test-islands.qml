import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../lib/BarModel.js" as BarModel
import "../../lib/ConfigStore.js" as ConfigStore

// Offscreen QML behavioral regression test verifying multi-island rendering:
//   - Independent per-island style resolution (global inheritance + sparse overrides)
//   - Independent orientation (horizontal Main + vertical Island 2 on same monitor)
//   - Per-island corner radii, flares & Shape SVG silhouette paths
//   - Exclusive widget partitioning between Main and extra islands via stable IDs
Item {
  id: harness
  width: 1920
  height: 1080

  property var cfg: ConfigStore.defaults()
  property var runtimeSections: ({
    left: ["omarchy.workspaces#1"],
    centerBegin: [],
    center: ["omarchy.clock#2"],
    centerEnd: [],
    right: ["omarchy.audio#3", "omarchy.battery#4"],
    tray: []
  })
  property var runtimeEntries: ({
    "omarchy.workspaces#1": { id: "omarchy.workspaces" },
    "omarchy.clock#2": { id: "omarchy.clock" },
    "omarchy.audio#3": { id: "omarchy.audio" },
    "omarchy.battery#4": { id: "omarchy.battery" }
  })
  readonly property var stableMap: ConfigStore.buildStableWidgetMap(runtimeSections, runtimeEntries)
  readonly property var mainSections: ConfigStore.filterSectionsForMain(runtimeSections, cfg, stableMap)
  readonly property var mainResolved: ConfigStore.resolveIslandConfig(cfg, "main", "top")
  readonly property var isl2Resolved: ConfigStore.resolveIslandConfig(cfg, "island-2", "top")
  readonly property var isl2Keys: ConfigStore.islandWidgetKeys(cfg, "island-2", runtimeEntries, stableMap)

  // Horizontal Main island surface
  Item {
    id: mainSurface
    width: 600
    height: ConfigStore.resolveThicknessPx(harness.mainResolved, harness.width, harness.height, 18)
    readonly property var radii: ConfigStore.resolveCornerRadii(harness.mainResolved, height)

    Rectangle {
      id: mainPill
      anchors.fill: parent
      topLeftRadius: mainSurface.radii.topLeft
      topRightRadius: mainSurface.radii.topRight
      bottomLeftRadius: mainSurface.radii.bottomLeft
      bottomRightRadius: mainSurface.radii.bottomRight
      color: harness.mainResolved.backgroundColor || "#1E1E2E"
      border.width: ConfigStore.resolveBorderWidthPx(harness.mainResolved, mainSurface.height)
      border.color: harness.mainResolved.borderColor || "#89B4FA"
    }
  }

  // Vertical extra island surface with distinct height, outer corner flare & silhouette Shape
  Item {
    id: isl2Surface
    readonly property bool isVert: harness.isl2Resolved.position === "left" || harness.isl2Resolved.position === "right"
    readonly property int thick: ConfigStore.resolveThicknessPx(harness.isl2Resolved, harness.width, harness.height, 18)
    width: isVert ? thick : 260
    height: isVert ? 260 : thick
    readonly property var radii: ConfigStore.resolveCornerRadii(harness.isl2Resolved, thick)
    readonly property var flares: ConfigStore.resolveOuterFlareMargins(harness.isl2Resolved, radii, isVert, width, height)
    readonly property string silhouette: flares.active
      ? ConfigStore.pillSilhouettePath(
          width, height, radii, isVert,
          harness.isl2Resolved.cornerTopLeft, harness.isl2Resolved.cornerTopRight,
          harness.isl2Resolved.cornerBottomRight, harness.isl2Resolved.cornerBottomLeft,
          0
        )
      : ""

    Shape {
      id: isl2Shape
      visible: isl2Surface.flares.active
      width: isl2Surface.width + isl2Surface.flares.left + isl2Surface.flares.right
      height: isl2Surface.height + isl2Surface.flares.top + isl2Surface.flares.bottom
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: harness.isl2Resolved.backgroundColor || "#313244"
        strokeColor: harness.isl2Resolved.borderColor || "#A6E3A1"
        strokeWidth: ConfigStore.resolveBorderWidthPx(harness.isl2Resolved, isl2Surface.thick)

        PathSvg {
          path: isl2Surface.silhouette
        }
      }
    }
  }

  // Cross-axis centering check inside a horizontal ModuleList GridLayout:
  // a shorter custom widget sits vertically centered against taller siblings.
  GridLayout {
    id: alignProbe
    flow: GridLayout.LeftToRight
    rowSpacing: 0
    columnSpacing: 0

    Item {
      id: tallSlot
      implicitWidth: 28
      implicitHeight: 46
      Layout.preferredWidth: implicitWidth
      Layout.preferredHeight: implicitHeight
      Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
    }

    Item {
      id: shortSlot
      implicitWidth: 28
      implicitHeight: 28
      Layout.preferredWidth: implicitWidth
      Layout.preferredHeight: implicitHeight
      Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
    }
  }

  function fail(msg) {
    console.error("FAIL: test-islands.qml - " + msg)
    Qt.exit(1)
  }

  Component.onCompleted: {
    // 1. Spawn Island 2 on vertical right edge with custom height, border, and visibility override.
    var next = ConfigStore.withPatch(ConfigStore.defaults(), {
      heightPercent: 3.0,
      backgroundColor: "#1E1E2E",
      borderStyle: "solid",
      borderColor: "#89B4FA",
      visibilityMode: "manual"
    })
    next = ConfigStore.createIsland(next, "top").cfg
    next = ConfigStore.updateIsland(next, "island-2", {
      name: "Side Controls",
      position: "right",
      visibilityOverride: "hover"
    })
    next = ConfigStore.patchIslandStyle(next, "island-2", {
      heightPercent: 5.0,
      autoHideDelay: 0.75,
      backgroundColor: "#313244",
      borderStyle: "glow",
      borderColor: "#A6E3A1",
      cornerTopLeft: "out"
    })
    next = ConfigStore.assignWidgetToIsland(next, "omarchy.audio", "island-2")
    next = ConfigStore.assignWidgetToIsland(next, "omarchy.battery", "island-2")
    harness.cfg = next

    // 2. Verify independent orientations, thicknesses, flares, look, timer & styles.
    if (mainSurface.height !== 32) {
      fail("expected main thickness 32px (3% of 1080), got " + mainSurface.height)
      return
    }
    if (!isl2Surface.isVert || isl2Surface.thick !== 54) {
      fail("expected vertical island-2 thickness 54px (5% of 1080), got vert=" + isl2Surface.isVert + " thick=" + isl2Surface.thick)
      return
    }
    if (harness.mainResolved.autoHideDelay !== 2.0 || harness.isl2Resolved.autoHideDelay !== 0.75) {
      fail("expected independent autoHideDelay 2.0 vs 0.75, got " + harness.mainResolved.autoHideDelay + " vs " + harness.isl2Resolved.autoHideDelay)
      return
    }

    // Verify Screen Cut maps two islands on the same monitor to their distinct screen slices.
    var cutMain = ConfigStore.resolveBackgroundImageGeometry({
      fitMode: "screen", boxWidth: 600, boxHeight: 32,
      imageWidth: 1920, imageHeight: 1080,
      screenWidth: 1920, screenHeight: 1080,
      screenX: 660, screenY: 8
    })
    var cutIsl2 = ConfigStore.resolveBackgroundImageGeometry({
      fitMode: "screen", boxWidth: 54, boxHeight: 260,
      imageWidth: 1920, imageHeight: 1080,
      screenWidth: 1920, screenHeight: 1080,
      screenX: 1858, screenY: 410
    })
    if (cutMain.x !== -660 || cutMain.y !== -8 || cutIsl2.x !== -1858 || cutIsl2.y !== -410) {
      fail("expected exact Screen Cut offsets (-660,-8) and (-1858,-410)")
      return
    }
    if (!isl2Surface.flares.active || isl2Surface.silhouette.length === 0) {
      fail("expected active outer corner flare SVG silhouette on island-2")
      return
    }
    if (harness.mainResolved.borderStyle !== "solid" || harness.isl2Resolved.borderStyle !== "glow") {
      fail("expected independent border styles solid vs glow, got " + harness.mainResolved.borderStyle + " vs " + harness.isl2Resolved.borderStyle)
      return
    }
    if (harness.mainResolved.effectiveVisibilityMode !== "manual" || harness.isl2Resolved.effectiveVisibilityMode !== "hover") {
      fail("expected visibility manual vs hover, got " + harness.mainResolved.effectiveVisibilityMode + " vs " + harness.isl2Resolved.effectiveVisibilityMode)
      return
    }

    // 3. Verify exclusive widget partitioning across islands via stable IDs.
    if (harness.mainSections.right.length !== 0) {
      fail("expected Main right section empty after moving audio+battery, got " + JSON.stringify(harness.mainSections.right))
      return
    }
    if (harness.isl2Keys.length !== 2 || harness.isl2Keys[0] !== "omarchy.audio#3" || harness.isl2Keys[1] !== "omarchy.battery#4") {
      fail("expected island-2 keys [omarchy.audio#3, omarchy.battery#4], got " + JSON.stringify(harness.isl2Keys))
      return
    }

    // 4. Delete Island 2 -> widgets return to Main automatically.
    harness.cfg = ConfigStore.deleteIsland(harness.cfg, "island-2")
    if (harness.mainSections.right.length !== 2) {
      fail("expected audio+battery back in Main right section after delete, got " + JSON.stringify(harness.mainSections.right))
      return
    }

    // 5. Verify per-display PluginBarApi cache keys never collide across monitors
    //    with different resolutions/thicknesses, and shorter slots center cleanly.
    var keyA = BarModel.pluginBarApiCacheKey("DP-1", "main", "ssupt.bluetooth-audio")
    var keyB = BarModel.pluginBarApiCacheKey("eDP-2", "main", "ssupt.bluetooth-audio")
    if (keyA === keyB) {
      fail("expected distinct PluginBarApi cache keys across monitors, got " + keyA)
      return
    }
    var thickA = ConfigStore.resolveThicknessPx(harness.mainResolved, 2560, 1440, 18)
    var thickB = ConfigStore.resolveThicknessPx(harness.mainResolved, 1366, 768, 18)
    if (thickA <= thickB) {
      fail("expected distinct per-monitor bar thicknesses, got " + thickA + " vs " + thickB)
      return
    }
    if (Math.abs((shortSlot.y + shortSlot.height / 2) - (tallSlot.y + tallSlot.height / 2)) > 1) {
      fail("expected shorter slot vertically centered (short y=" + shortSlot.y + " h=" + shortSlot.height + ", tall h=" + tallSlot.height + ")")
      return
    }

    console.log("PASS: test-islands.qml (multi-island style inheritance, mixed orientation, outer flare & widget partitioning)")
    Qt.quit()
  }
}

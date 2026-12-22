import QtQuick
import "../../lib/AppSearch.js" as AppSearch
import "../../lib/ConfigStore.js" as ConfigStore
import "../../lib/DesktopGridLogic.js" as DesktopGridLogic

// Offscreen QML behavioral regression test for the Wallpaper App Screen:
// verifies reactive compact slot positioning, horizontal page pagination,
// vertical scroll math, and drag-to-reorder live slot shifting in Qt 6 QML.
Item {
  id: root
  width: 1920
  height: 1080

  property var cfg: ConfigStore.withPatch(ConfigStore.defaults(), {
    desktopAppsEnabled: true,
    desktopAppsScrollDirection: "horizontal",
    desktopAppsTileStyle: "glass",
    desktopAppsColumns: 4,
    desktopAppsRows: 2,
    desktopAppsMarginTopPercent: 10,
    desktopAppsMarginBottomPercent: 10,
    desktopAppsMarginLeftPercent: 5,
    desktopAppsMarginRightPercent: 5
  })

  property var apps: [
    { id: "a1", name: "App 1" },
    { id: "a2", name: "App 2" },
    { id: "a3", name: "App 3" },
    { id: "a4", name: "App 4" },
    { id: "a5", name: "App 5" },
    { id: "a6", name: "App 6" },
    { id: "a7", name: "App 7" },
    { id: "a8", name: "App 8" },
    { id: "a9", name: "App 9" },
    { id: "a10", name: "App 10" }
  ]

  property var liveOrder: ["a1", "a2", "a3", "a4", "a5", "a6", "a7", "a8", "a9", "a10"]
  readonly property var slotMap: DesktopGridLogic.indexMapFromOrder(liveOrder)
  readonly property var metrics: DesktopGridLogic.computeGridMetrics(root.width, root.height, root.cfg)
  readonly property int pageCount: DesktopGridLogic.computePageCount(liveOrder.length, metrics.columns, metrics.rows)

  Item {
    id: canvas
    width: root.pageCount * root.metrics.gridWidth
    height: root.metrics.gridHeight

    Repeater {
      id: rep
      model: root.apps
      delegate: Item {
        required property var modelData
        required property int index
        readonly property int slotIdx: root.slotMap[modelData.id]
        readonly property var pos: DesktopGridLogic.slotPosition(slotIdx, root.metrics, root.cfg.desktopAppsScrollDirection)
        x: pos.x
        y: pos.y
        width: root.metrics.cellWidth
        height: root.metrics.cellHeight
      }
    }
  }

  function expect(cond, msg) {
    if (!cond) {
      console.log("FAIL: test-desktop-grid.qml -> " + msg)
      Qt.exit(1)
    }
  }

  Component.onCompleted: {
    // 10 apps in a 4x2 grid => 2 horizontal pages (8 on page 0, 2 on page 1).
    expect(root.pageCount === 2, "expected 2 pages, got " + root.pageCount)
    expect(root.metrics.tileWidth === root.metrics.tileHeight, "expected square tile focus area")
    const first = rep.itemAt(0)
    const ninth = rep.itemAt(8)
    expect(first.x === 0 && first.y === 0, "expected a1 at (0,0)")
    expect(ninth.x === root.metrics.gridWidth && ninth.y === 0, "expected a9 at start of page 2")

    // Compact drag-reorder: move a1 (slot 0) to slot 8 (start of page 2).
    root.liveOrder = DesktopGridLogic.moveAppInOrder(root.liveOrder, 0, 8)
    expect(rep.itemAt(1).x === 0 && rep.itemAt(1).y === 0, "expected a2 to shift compactly into slot 0")
    expect(rep.itemAt(0).x === root.metrics.gridWidth && rep.itemAt(0).y === 0, "expected dragged a1 to land on page 2 slot 0")

    // Switching to vertical mode stacks all 10 apps into 3 rows of 4 with zero horizontal pagination.
    root.cfg = ConfigStore.withPatch(root.cfg, { desktopAppsScrollDirection: "vertical" })
    const vHeight = DesktopGridLogic.computeVerticalContentHeight(root.liveOrder.length, root.metrics)
    expect(vHeight === 3 * root.metrics.cellHeight, "expected vertical content height for 3 rows")
    expect(rep.itemAt(0).x === 0 && rep.itemAt(0).y === 2 * root.metrics.cellHeight, "expected a1 at row 2 col 0 in vertical mode")

    // Enabling the wallpaper grid search trigger pill reserves centered non-overlapping top space
    // and respects desktopAppsSearchTopOffsetPercent.
    const yBeforeSearch = root.metrics.gridOffsetY
    root.cfg = ConfigStore.withPatch(root.cfg, { desktopAppsSearchEnabled: true, desktopAppsSearchTopOffsetPercent: 12.0 })
    expect(root.metrics.searchEnabled === true, "expected searchEnabled true")
    expect(root.metrics.searchBarWidth >= 180, "expected positive searchBarWidth")
    expect(root.metrics.searchBarY === Math.round(root.height * 0.12), "expected searchBarY to follow top offset")
    expect(root.metrics.gridOffsetY > yBeforeSearch, "expected gridOffsetY to shift below search pill")
    expect(root.metrics.gridOffsetY >= root.metrics.searchBarY + root.metrics.searchBarHeight + root.metrics.searchBarGap, "expected zero overlap between search pill and grid")
    const filtered = DesktopGridLogic.filterAppOrder(root.apps, root.slotMap, "App 10", AppSearch.fuzzyScore)
    expect(filtered.length === 1 && filtered[0] === "a10", "expected filterAppOrder to match only a10")

    console.log("PASS: test-desktop-grid.qml")
    Qt.quit()
  }
}

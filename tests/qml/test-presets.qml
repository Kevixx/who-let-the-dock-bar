import QtQuick
import "../../lib/ConfigStore.js" as ConfigStore
import "../../lib/PresetStore.js" as PresetStore

// Offscreen Qt 6 QML behavioral regression test verifying that PresetStore and
// nested Repeaters work cleanly with Qt 6's QVariantMap / QVariantList /
// QStringList wrappers created when passing JS preset objects through Repeater
// modelData (where JS Array.isArray() returns false).
Item {
  id: root
  width: 640
  height: 480

  property var library: PresetStore.emptyLibrary()
  property var fakeMapProbeModel: [{ fakeListObj: { length: 1000000000 }, realList: ["a", "b"] }]

  Repeater {
    id: probeRep
    model: root.fakeMapProbeModel
    delegate: Item {
      required property var modelData
      readonly property var fakeObj: modelData.fakeListObj
      readonly property var realSeq: modelData.realList
    }
  }

  Repeater {
    id: presetRep
    model: root.library ? PresetStore.toArray(root.library.presets) : []

    delegate: Item {
      id: card
      required property var modelData
      readonly property var categories: PresetStore.toArray(modelData.categories)
      readonly property bool wholeStudio: PresetStore.isWholeStudio(modelData.categories, modelData.scopeMode)
      readonly property bool hasBarCats: PresetStore.hasAnyBarCategory(modelData.categories)
      readonly property var sources: PresetStore.listPresetSourceIslands(modelData)

      Repeater {
        id: catRep
        model: card.categories
        delegate: Item {
          required property string modelData
          property string catId: modelData
        }
      }

      readonly property int renderedCatCount: catRep.count
    }
  }

  function expect(cond, msg) {
    if (!cond) {
      console.log("FAIL: test-presets.qml -> " + msg)
      Qt.exit(1)
    }
  }

  Component.onCompleted: {
    let base = ConfigStore.withPatch(ConfigStore.defaults(), {
      backgroundColor: "#1E1E2E",
      borderStyle: "glow",
      visibilityMode: "hover",
      desktopAppsEnabled: true,
      desktopAppsColumns: 8
    })
    const created = ConfigStore.createIsland(base, "bottom")
    base = ConfigStore.updateIsland(created.cfg, created.island.id, {
      name: "Side Pill",
      position: "right",
      widgets: ["omarchy.clock"]
    })
    base = ConfigStore.patchIslandStyle(base, created.island.id, {
      backgroundColor: "#4C1D24"
    })

    const captured = PresetStore.capturePreset(base, {
      name: "Qt6 Whole Studio",
      categories: PresetStore.CATEGORIES,
      scopeMode: "all",
      barPosition: "bottom"
    }, ConfigStore)
    expect(captured !== null, "capturePreset returned null")

    const up = PresetStore.upsertPreset(PresetStore.emptyLibrary(), captured, ConfigStore)
    expect(up.ok === true, "upsertPreset failed")
    root.library = up.library

    expect(presetRep.count === 1, "expected 1 preset card, got " + presetRep.count)
    const card = presetRep.itemAt(0)
    expect(card !== null, "expected card delegate")

    // Verify Qt 6 QVariantList/QStringList inside modelData does NOT break categories or scope detection.
    expect(card.categories.length === PresetStore.CATEGORIES.length, "expected all categories, got " + card.categories.length)
    expect(card.renderedCatCount === PresetStore.CATEGORIES.length, "expected all category chips rendered, got " + card.renderedCatCount)
    expect(card.wholeStudio === true, "expected isWholeStudio true for QVariantMap modelData")
    expect(card.hasBarCats === true, "expected hasAnyBarCategory true for QVariantMap modelData")
    expect(card.sources.length === 2, "expected 2 source islands (Main + Side Pill), got " + card.sources.length)

    // Verify applyPreset works directly on the Qt 6 Repeater modelData object.
    const fresh = ConfigStore.defaults()
    const fullApply = PresetStore.applyPreset(fresh, card.modelData, {
      categories: card.categories,
      targetMode: "original"
    }, ConfigStore)
    expect(fullApply.ok === true, "full applyPreset on QVariantMap modelData failed: " + fullApply.error)
    expect(fullApply.cfg.backgroundColor === "#1E1E2E", "expected global backgroundColor restored")
    expect(fullApply.cfg.islands.length === 1, "expected extra island restored")
    expect(fullApply.cfg.islands[0].style.backgroundColor === "#4C1D24", "expected island override restored")
    expect(fullApply.cfg.desktopAppsColumns === 8, "expected appGrid restored")

    // Verify selective styling-only load from Side Pill onto Main works on QVariantMap modelData.
    const partialApply = PresetStore.applyPreset(fresh, card.modelData, {
      categories: ["barStyling"],
      targetMode: "island",
      targetIslandId: "main",
      sourceIslandId: created.island.id
    }, ConfigStore)
    expect(partialApply.ok === true, "partial applyPreset failed")
    expect(partialApply.cfg.mainStyle.backgroundColor === "#4C1D24", "expected Side Pill color applied to Main")
    expect(partialApply.cfg.desktopAppsEnabled === false, "expected appGrid untouched on styling-only load")

    // Verify Qt 6 V4Sequence is treated as a list while QVariantMap/V4ReferenceObject
    // with a numeric `length` property is NEVER expanded as a list.
    const probeItem = probeRep.itemAt(0)
    expect(probeItem !== null, "expected probe item")
    expect(PresetStore.isArrayLike(probeItem.realSeq) === true, "expected Qt V4Sequence to be list-like")
    expect(PresetStore.toArray(probeItem.realSeq).length === 2, "expected Qt V4Sequence to convert to 2 items")
    expect(PresetStore.isArrayLike(probeItem.fakeObj) === false, "expected Qt QVariantMap with huge length NOT to be list-like")
    expect(PresetStore.toArray(probeItem.fakeObj).length === 0, "expected toArray on QVariantMap with huge length to return []")
    const plainFake = PresetStore.toPlain(probeItem.fakeObj)
    expect(!Array.isArray(plainFake) && plainFake.length === 1000000000, "expected toPlain to keep QVariantMap as plain object")

    console.log("PASS: test-presets.qml")
    Qt.quit()
  }
}

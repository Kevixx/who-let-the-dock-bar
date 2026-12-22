import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/ConfigStore.js" as ConfigStore
import "../lib/PresetStore.js" as PresetStore

// Modular Presets management pane for Omarchy Desktop Studio.
// Allows saving whole-studio snapshots or selective styling/behavior/feature
// presets scoped to all bars or specific islands, and selectively applying
// any preset (or built-in template) onto original, all, or specific islands.
ColumnLayout {
  id: root

  property var cfg: ConfigStore.defaults()
  property string barPosition: "bottom"
  property var library: PresetStore.emptyLibrary()
  property bool loadFailed: false
  property string loadErrorCode: ""
  property bool usingBackup: false
  property bool backupAvailable: false
  property bool sanitized: false
  property int droppedCount: 0
  property bool sanitizedDismissed: false
  property string presetsDisplayPath: "~/.config/omarchy/who-let-the-dock-bar-presets.json"
  property string presetsAbsolutePath: ""
  property var lastUndoSnapshot: null
  property string statusText: ""
  property bool statusError: false

  signal savePresetRequested(string name, var categories, string scopeMode, var islandIds)
  signal applyPresetRequested(var preset, var categories, string targetMode, string targetIslandId, string sourceIslandId)
  signal overwritePresetRequested(var preset)
  signal renamePresetRequested(string presetId, string nextName)
  signal deletePresetRequested(string presetId, string presetName)
  signal undoRequested()
  signal dismissUndoRequested()
  signal hoverIslandChanged(string islandId, bool hovered)
  signal reloadPresetsRequested()
  signal restorePresetsBackupRequested()
  signal cleanSavePresetsRequested()
  signal resetPresetsRequested()
  signal dismissSanitizedRequested()
  signal copyPathRequested(string absPath, string label)
  signal openFilesSectionRequested()

  property bool confirmingResetPresets: false
  onLoadFailedChanged: if (!loadFailed) confirmingResetPresets = false

  property string draftName: ""
  property var selectedSaveCategories: PresetStore.CATEGORIES.slice()
  property string saveScopeMode: "all"
  property var selectedSaveIslandIds: []
  property string expandedPresetId: ""
  property bool startersExpanded: false
  property bool startersTouched: false

  readonly property var savedPresets: root.library ? PresetStore.toArray(root.library.presets) : []
  readonly property bool showStarters: root.startersTouched
    ? root.startersExpanded
    : (root.savedPresets.length === 0)
  readonly property bool saveNeedsBarScope: PresetStore.hasAnyBarCategory(root.selectedSaveCategories)
  readonly property var availableIslands: {
    const out = [{
      id: "main",
      name: (root.cfg && root.cfg.mainName) ? root.cfg.mainName : strings.t("islandMain"),
      isMain: true
    }]
    const extras = root.cfg ? PresetStore.toArray(root.cfg.islands) : []
    for (let i = 0; i < extras.length; i++) {
      if (!extras[i] || !extras[i].id) continue
      out.push({
        id: extras[i].id,
        name: extras[i].name || extras[i].id,
        isMain: false
      })
    }
    return out
  }
  readonly property bool hasExtraIslands: availableIslands.length > 1

  onCfgChanged: root.pruneSelectedSaveIslands()

  Layout.fillWidth: true
  spacing: Style.space(12)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function categoryLabel(cat) {
    if (cat === "barStyling") return strings.t("presets.cat.barStyling")
    if (cat === "barPlacement") return strings.t("presets.cat.barPlacement")
    if (cat === "barBehavior") return strings.t("presets.cat.barBehavior")
    if (cat === "islandsLayout") return strings.t("presets.cat.islandsLayout")
    if (cat === "dock") return strings.t("presets.cat.dock")
    if (cat === "search") return strings.t("presets.cat.search")
    if (cat === "appGrid") return strings.t("presets.cat.appGrid")
    return cat
  }

  function categoryShortLabel(cat) {
    if (cat === "barStyling") return strings.t("presets.catShort.barStyling")
    if (cat === "barPlacement") return strings.t("presets.catShort.barPlacement")
    if (cat === "barBehavior") return strings.t("presets.catShort.barBehavior")
    if (cat === "islandsLayout") return strings.t("presets.catShort.islandsLayout")
    if (cat === "dock") return strings.t("presets.catShort.dock")
    if (cat === "search") return strings.t("presets.catShort.search")
    if (cat === "appGrid") return strings.t("presets.catShort.appGrid")
    return cat
  }

  function quickScopeLabel(id) {
    if (id === "wholeStudio") return strings.t("presets.quick.wholeStudio")
    if (id === "barStyling") return strings.t("presets.quick.barStyling")
    if (id === "barBehavior") return strings.t("presets.quick.barBehavior")
    if (id === "barStyleAndBehavior") return strings.t("presets.quick.barStyleAndBehavior")
    if (id === "barComplete") return strings.t("presets.quick.barComplete")
    return id
  }

  function arrayEqualsSet(a, b) {
    const la = PresetStore.toArray(a)
    const lb = PresetStore.toArray(b)
    if (la.length !== lb.length) return false
    for (let i = 0; i < la.length; i++) {
      if (lb.indexOf(la[i]) === -1) return false
    }
    return true
  }

  function isQuickScopeActive(scopeObj) {
    if (!scopeObj) return false
    if (scopeObj.id === "wholeStudio" && root.saveScopeMode !== "all") return false
    return root.arrayEqualsSet(root.selectedSaveCategories, scopeObj.categories)
  }

  function applyQuickScope(scopeObj) {
    if (!scopeObj) return
    root.selectedSaveCategories = scopeObj.categories.slice()
    if (scopeObj.id === "wholeStudio") {
      root.saveScopeMode = "all"
      root.selectedSaveIslandIds = []
    }
  }

  function toggleSaveCategory(cat) {
    const cur = PresetStore.toArray(root.selectedSaveCategories)
    const idx = cur.indexOf(cat)
    if (idx !== -1) cur.splice(idx, 1)
    else cur.push(cat)
    root.selectedSaveCategories = PresetStore.normalizeCategories(cur)
  }

  function pruneSelectedSaveIslands() {
    if (root.saveScopeMode !== "islands") return
    const valid = {}
    for (let i = 0; i < root.availableIslands.length; i++) {
      valid[root.availableIslands[i].id] = true
    }
    const kept = []
    for (let j = 0; j < root.selectedSaveIslandIds.length; j++) {
      const id = root.selectedSaveIslandIds[j]
      if (valid[id]) kept.push(id)
    }
    if (kept.length === 0) {
      root.saveScopeMode = "all"
      root.selectedSaveIslandIds = []
    } else if (kept.length !== root.selectedSaveIslandIds.length) {
      root.selectedSaveIslandIds = kept
    }
  }

  function toggleSaveIsland(islandId) {
    const id = String(islandId || "")
    if (!id) return
    if (root.saveScopeMode !== "islands") {
      root.saveScopeMode = "islands"
      root.selectedSaveIslandIds = [id]
      return
    }
    const next = root.selectedSaveIslandIds.slice()
    const idx = next.indexOf(id)
    if (idx !== -1) next.splice(idx, 1)
    else next.push(id)
    if (next.length === 0) {
      root.saveScopeMode = "all"
      root.selectedSaveIslandIds = []
    } else {
      root.selectedSaveIslandIds = next
    }
  }

  function islandNameById(islandId) {
    const id = String(islandId || "")
    for (let i = 0; i < root.availableIslands.length; i++) {
      if (root.availableIslands[i].id === id) return root.availableIslands[i].name
    }
    return id
  }

  function suggestedPresetName() {
    const cats = root.selectedSaveCategories
    if (PresetStore.isWholeStudio(cats, root.saveScopeMode)) {
      return strings.t("presets.defaultNameWholeStudio")
    }
    if (cats.length === 1 && cats[0] === "barStyling") return strings.t("presets.defaultNameStyling")
    if (cats.length === 1 && cats[0] === "barBehavior") return strings.t("presets.defaultNameBehavior")
    if (cats.length === 1) return root.categoryLabel(cats[0])
    return strings.t("presets.defaultNameCustom")
  }

  function captureSummaryText() {
    const cats = root.selectedSaveCategories
    if (!cats || cats.length === 0) return strings.t("presets.captureSummaryEmpty")
    if (PresetStore.isWholeStudio(cats, root.saveScopeMode)) {
      return strings.t("presets.captureSummaryWholeStudio")
    }
    const catNames = []
    for (let i = 0; i < cats.length; i++) catNames.push(root.categoryShortLabel(cats[i]))
    let scopeLabel = strings.t("presets.scopeGlobal")
    if (root.saveNeedsBarScope) {
      if (root.saveScopeMode === "all") {
        scopeLabel = strings.t("presets.scopeAll")
      } else {
        const names = []
        for (let j = 0; j < root.selectedSaveIslandIds.length; j++) {
          names.push(root.islandNameById(root.selectedSaveIslandIds[j]))
        }
        scopeLabel = names.join(", ")
      }
    }
    return strings.t("presets.captureSummaryParts").arg(catNames.join(" + ")).arg(scopeLabel)
  }

  function presetScopeBadge(preset) {
    if (!preset) return ""
    if (PresetStore.isWholeStudio(preset.categories, preset.scopeMode)) {
      return strings.t("presets.scopeWholeStudio")
    }
    if (!PresetStore.hasAnyBarCategory(preset.categories)) {
      return strings.t("presets.scopeGlobal")
    }
    if (preset.scopeMode === "all") {
      return strings.t("presets.scopeAll")
    }
    const snaps = preset.data ? PresetStore.toArray(preset.data.islands) : []
    if (snaps.length === 1) return snaps[0].name || snaps[0].id
    if (snaps.length > 1) return strings.t("presets.scopeIslandCount").arg(snaps.length)
    return strings.t("presets.scopeGlobal")
  }

  function submitNewPreset() {
    if (root.loadFailed) return
    const saveCats = PresetStore.toArray(root.selectedSaveCategories)
    if (saveCats.length === 0) return
    const trimmed = String(root.draftName || "").trim()
    const finalName = trimmed.length > 0 ? trimmed : root.suggestedPresetName()
    const scopeMode = root.saveNeedsBarScope ? root.saveScopeMode : "all"
    const islandIds = scopeMode === "islands" ? PresetStore.toArray(root.selectedSaveIslandIds) : []
    root.savePresetRequested(finalName, saveCats, scopeMode, islandIds)
    root.draftName = ""
    presetNameField.text = ""
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component PresetCard: Rectangle {
    id: card
    required property var preset
    property bool readOnly: false

    readonly property var presetCategories: preset ? PresetStore.toArray(preset.categories) : []
    readonly property bool expanded: root.expandedPresetId === (preset ? preset.id : "")
    readonly property var sourceIslands: preset ? PresetStore.listPresetSourceIslands(preset) : []
    readonly property var missingOriginalTargets: preset
      ? PresetStore.findMissingOriginalTargets(root.cfg, preset, ConfigStore)
      : []

    property var loadCategories: preset ? PresetStore.toArray(preset.categories) : []
    property string loadTargetMode: "original"
    property string loadTargetIslandId: "main"
    property string loadSourceIslandId: ""
    property string renameDraft: preset ? String(preset.name || "") : ""
    property bool confirmingOverwrite: false
    property bool confirmingDelete: false

    readonly property bool loadHasBarCats: PresetStore.hasAnyBarCategory(loadCategories)
    readonly property bool showSourcePicker: loadHasBarCats
      && (loadTargetMode === "all" || loadTargetMode === "island")
      && sourceIslands.length > 1

    function loadSummaryText() {
      const cats = PresetStore.toArray(card.loadCategories)
      if (cats.length === 0) return strings.t("presets.loadSummaryEmpty")
      const catNames = []
      for (let i = 0; i < cats.length; i++) catNames.push(root.categoryShortLabel(cats[i]))
      if (!card.loadHasBarCats) {
        return strings.t("presets.loadSummaryGlobal").arg(catNames.join(" + "))
      }
      let targetLabel = strings.t("presets.targetOriginal")
      if (card.loadTargetMode === "all") targetLabel = strings.t("presets.targetAll")
      else if (card.loadTargetMode === "island") targetLabel = root.islandNameById(card.loadTargetIslandId)
      return strings.t("presets.loadSummary").arg(catNames.join(" + ")).arg(targetLabel)
    }

    function resetDrawerState() {
      card.loadCategories = card.presetCategories.slice()
      card.loadTargetMode = "original"
      card.loadTargetIslandId = "main"
      card.loadSourceIslandId = sourceIslands.length > 0 ? sourceIslands[0].id : ""
      card.renameDraft = preset ? String(preset.name || "") : ""
      card.confirmingOverwrite = false
      card.confirmingDelete = false
    }

    onExpandedChanged: {
      if (expanded) resetDrawerState()
      else {
        card.confirmingOverwrite = false
        card.confirmingDelete = false
      }
    }

    function toggleLoadCategory(cat) {
      const next = PresetStore.toArray(card.loadCategories)
      const idx = next.indexOf(cat)
      if (idx !== -1) next.splice(idx, 1)
      else next.push(cat)
      card.loadCategories = PresetStore.normalizeCategories(next)
    }

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + Style.space(20)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: card.expanded
      ? Util.alpha(Commons.Color.accent, 0.055)
      : Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: card.expanded
      ? Util.alpha(Commons.Color.accent, 0.42)
      : Util.alpha(Commons.Color.popups.text, 0.14)

    ColumnLayout {
      id: cardCol
      anchors.fill: parent
      anchors.margins: Style.space(10)
      spacing: Style.space(8)

      // Top row: Name + scope pill + primary Apply / Customize buttons
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(6)

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(4)

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(6)

            PlainText {
              text: card.preset ? card.preset.name : ""
              font.bold: true
              elide: Text.ElideRight
              Layout.fillWidth: true
            }

            Rectangle {
              visible: card.readOnly
              implicitWidth: tmplLbl.implicitWidth + Style.space(10)
              implicitHeight: tmplLbl.implicitHeight + Style.space(3)
              radius: Math.round(implicitHeight / 2)
              color: Util.alpha(Commons.Color.popups.text, 0.09)

              PlainText {
                id: tmplLbl
                anchors.centerIn: parent
                text: strings.t("presets.starterBadge")
                font.pixelSize: Math.max(9, Style.font.caption - 1)
                color: Util.alpha(Commons.Color.popups.text, 0.68)
              }
            }

            Rectangle {
              implicitWidth: scopePillText.implicitWidth + Style.space(10)
              implicitHeight: scopePillText.implicitHeight + Style.space(3)
              radius: Math.round(implicitHeight / 2)
              color: Util.alpha(Commons.Color.accent, 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.accent, 0.36)

              PlainText {
                id: scopePillText
                anchors.centerIn: parent
                text: root.presetScopeBadge(card.preset)
                font.pixelSize: Math.max(9, Style.font.caption - 1)
                font.bold: true
                color: Commons.Color.accent
              }
            }
          }

          // Category chips
          Flow {
            Layout.fillWidth: true
            spacing: Style.space(4)

            Repeater {
              model: card.presetCategories
              delegate: Rectangle {
                required property string modelData
                implicitWidth: catChipText.implicitWidth + Style.space(10)
                implicitHeight: catChipText.implicitHeight + Style.space(2)
                radius: Math.round(implicitHeight / 2)
                color: Util.alpha(Commons.Color.popups.text, 0.08)

                PlainText {
                  id: catChipText
                  anchors.centerIn: parent
                  text: root.categoryShortLabel(modelData)
                  font.pixelSize: Math.max(9, Style.font.caption - 1)
                  color: Util.alpha(Commons.Color.popups.text, 0.78)
                }
              }
            }
          }
        }

        Button {
          text: strings.t("presets.apply")
          tooltipText: strings.t("presets.applyTooltip")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.applyPresetRequested(card.preset, card.presetCategories.slice(), "original", "", "")
        }

        Button {
          text: card.expanded ? strings.t("presets.hideCustomize") : strings.t("presets.customize")
          bordered: true
          selected: card.expanded
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: {
            root.expandedPresetId = card.expanded ? "" : card.preset.id
          }
        }
      }

      // Hint if an island-scoped preset's original target island was deleted
      PlainText {
        visible: card.missingOriginalTargets.length > 0 && !card.expanded
        text: strings.t("presets.missingTargetHint").arg(card.missingOriginalTargets.join(", "))
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
      }

      // Expanded inline selective-load & preset management drawer
      ColumnLayout {
        visible: card.expanded
        Layout.fillWidth: true
        spacing: Style.space(8)

        Rectangle {
          Layout.fillWidth: true
          height: 1
          color: Util.alpha(Commons.Color.popups.text, 0.12)
        }

        // 1. Choose which stored categories to apply
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(4)

          PlainText {
            text: strings.t("presets.loadCategoriesLabel")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.72)
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.space(5)

            Repeater {
              model: card.presetCategories
              delegate: Button {
                required property string modelData
                text: root.categoryLabel(modelData)
                bordered: true
                selected: PresetStore.hasCategory(card.loadCategories, modelData)
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onClicked: card.toggleLoadCategory(modelData)
              }
            }
          }
        }

        // 2. Choose target bar / island (when any bar category is selected to load)
        ColumnLayout {
          visible: card.loadHasBarCats
          Layout.fillWidth: true
          spacing: Style.space(4)

          PlainText {
            text: strings.t("presets.applyToLabel")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.72)
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.space(5)

            Button {
              text: strings.t("presets.targetOriginal")
              bordered: true
              selected: card.loadTargetMode === "original"
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: card.loadTargetMode = "original"
            }

            Button {
              text: strings.t("presets.targetAll")
              bordered: true
              selected: card.loadTargetMode === "all"
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onHovered: function(h) { root.hoverIslandChanged("all", h) }
              onClicked: card.loadTargetMode = "all"
            }

            Repeater {
              model: root.availableIslands
              delegate: Button {
                required property var modelData
                text: modelData.name
                bordered: true
                selected: card.loadTargetMode === "island" && card.loadTargetIslandId === modelData.id
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onHovered: function(h) { root.hoverIslandChanged(modelData.id, h) }
                onClicked: {
                  card.loadTargetMode = "island"
                  card.loadTargetIslandId = modelData.id
                }
              }
            }
          }
        }

        // 3. Source island picker (when applying a multi-island preset onto a single target or all)
        ColumnLayout {
          visible: card.showSourcePicker
          Layout.fillWidth: true
          spacing: Style.space(4)

          PlainText {
            text: strings.t("presets.sourceProfileLabel")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.72)
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.space(5)

            Repeater {
              model: card.sourceIslands
              delegate: Button {
                required property var modelData
                text: modelData.name
                bordered: true
                selected: card.loadSourceIslandId === modelData.id
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onClicked: card.loadSourceIslandId = modelData.id
              }
            }
          }
        }

        // 4. Live selective-load preview + Load Selected action
        PlainText {
          text: card.loadSummaryText()
          font.pixelSize: Style.font.caption
          color: Util.alpha(Commons.Color.popups.text, 0.66)
          wrapMode: Text.WordWrap
          Layout.fillWidth: true
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)

          Button {
            enabled: PresetStore.toArray(card.loadCategories).length > 0
            text: strings.t("presets.applySelected")
            tooltipText: strings.t("presets.applySelectedTooltip")
            bordered: true
            selected: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            fontSize: Style.font.caption
            onClicked: {
              root.applyPresetRequested(
                card.preset,
                PresetStore.toArray(card.loadCategories),
                card.loadTargetMode,
                card.loadTargetMode === "island" ? card.loadTargetIslandId : "",
                card.showSourcePicker ? card.loadSourceIslandId : ""
              )
            }
          }

          Item { Layout.fillWidth: true }
        }

        // 5. Manage Saved Preset (Overwrite, Rename & Delete — user presets only)
        ColumnLayout {
          visible: !card.readOnly
          Layout.fillWidth: true
          spacing: Style.space(8)

          Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Util.alpha(Commons.Color.popups.text, 0.12)
          }

          PlainText {
            text: strings.t("presets.manageHeader")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: Util.alpha(Commons.Color.popups.text, 0.78)
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(2)

              PlainText {
                text: strings.t("presets.overwriteTitle")
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              PlainText {
                text: strings.t("presets.overwriteHint")
                font.pixelSize: Math.max(9, Style.font.caption - 1)
                color: Util.alpha(Commons.Color.popups.text, 0.60)
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
              }
            }

            Button {
              visible: !card.confirmingOverwrite
              enabled: !root.loadFailed
              text: strings.t("presets.overwrite")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: card.confirmingOverwrite = true
            }

            Button {
              visible: card.confirmingOverwrite
              enabled: !root.loadFailed
              text: strings.t("presets.confirmOverwrite")
              bordered: true
              selected: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: {
                card.confirmingOverwrite = false
                root.overwritePresetRequested(card.preset)
              }
            }

            Button {
              visible: card.confirmingOverwrite
              text: strings.t("presets.cancel")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: card.confirmingOverwrite = false
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(6)

            TextField {
              id: renameField
              Layout.fillWidth: true
              text: card.renameDraft
              placeholderText: strings.t("presets.renamePlaceholder")
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              onTextEdited: card.renameDraft = text
              onAccepted: {
                if (!root.loadFailed && String(text || "").trim().length > 0) {
                  root.renamePresetRequested(card.preset.id, text)
                }
              }
            }

            Button {
              enabled: !root.loadFailed
                && String(card.renameDraft || "").trim().length > 0
                && String(card.renameDraft || "").trim() !== String(card.preset ? card.preset.name : "")
              text: strings.t("presets.rename")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: root.renamePresetRequested(card.preset.id, card.renameDraft)
            }

            Button {
              visible: !card.confirmingDelete
              enabled: !root.loadFailed
              text: strings.t("presets.delete")
              bordered: true
              foreground: Commons.Color.urgent
              accent: Commons.Color.urgent
              fontSize: Style.font.caption
              onClicked: card.confirmingDelete = true
            }

            Button {
              visible: card.confirmingDelete
              enabled: !root.loadFailed
              text: strings.t("presets.confirmDelete")
              bordered: true
              selected: true
              foreground: Commons.Color.urgent
              accent: Commons.Color.urgent
              fontSize: Style.font.caption
              onClicked: {
                card.confirmingDelete = false
                root.expandedPresetId = ""
                root.deletePresetRequested(card.preset.id, card.preset.name)
              }
            }

            Button {
              visible: card.confirmingDelete
              text: strings.t("presets.cancel")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: card.confirmingDelete = false
            }
          }
        }
      }
    }
  }

  // --- Section Header ---
  PanelSectionHeader {
    Layout.fillWidth: true
    text: strings.t("section.presets")
    foreground: Commons.Color.popups.text
  }

  function presetsErrorLabel(code) {
    if (code === "parse_error") return strings.t("files.err.parseError")
    if (code === "invalid_root") return strings.t("files.err.invalidRoot")
    if (code === "too_large") return strings.t("files.err.tooLarge").arg("256 KB")
    if (code === "empty") return strings.t("files.err.empty")
    if (code === "read_error") return strings.t("files.err.readError")
    return strings.t("files.err.generic")
  }

  // --- Read-only File Error & Recovery Banner ---
  Rectangle {
    visible: root.loadFailed
    Layout.fillWidth: true
    implicitHeight: loadErrCol.implicitHeight + Style.space(16)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.urgent, 0.14)
    border.width: 1
    border.color: Util.alpha(Commons.Color.urgent, 0.55)

    ColumnLayout {
      id: loadErrCol
      anchors.fill: parent
      anchors.margins: Style.space(8)
      spacing: Style.space(6)

      PlainText {
        Layout.fillWidth: true
        text: (root.usingBackup
          ? strings.t("presets.loadErrorBannerWithBackup")
          : strings.t("presets.loadErrorBannerEmpty")
        ).arg(root.presetsDisplayPath).arg(root.presetsErrorLabel(root.loadErrorCode))
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.space(6)

        Button {
          text: strings.t("files.reload")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.reloadPresetsRequested()
        }

        Button {
          visible: root.backupAvailable
          text: strings.t("files.restoreBackup")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.restorePresetsBackupRequested()
        }

        Button {
          visible: !root.confirmingResetPresets
          text: strings.t("files.resetPresets")
          bordered: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: root.confirmingResetPresets = true
        }

        Button {
          visible: root.confirmingResetPresets
          text: strings.t("files.confirmReset")
          bordered: true
          selected: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: {
            root.confirmingResetPresets = false
            root.resetPresetsRequested()
          }
        }

        Button {
          visible: root.confirmingResetPresets
          text: strings.t("presets.cancel")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.confirmingResetPresets = false
        }
      }
    }
  }

  // --- Partial Sanitization Notice Banner ---
  Rectangle {
    visible: !root.loadFailed && (root.droppedCount > 0 || root.sanitized) && !root.sanitizedDismissed
    Layout.fillWidth: true
    implicitHeight: sanCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.accent, 0.10)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.38)

    ColumnLayout {
      id: sanCol
      anchors.fill: parent
      anchors.margins: Style.space(8)
      spacing: Style.space(6)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(6)

        PlainText {
          Layout.fillWidth: true
          text: root.droppedCount > 0
            ? strings.t("presets.sanitizedBannerDropped").arg(root.droppedCount).arg(root.presetsDisplayPath)
            : strings.t("presets.sanitizedBannerAdjusted").arg(root.presetsDisplayPath)
          font.pixelSize: Style.font.caption
          color: Commons.Color.accent
          wrapMode: Text.WordWrap
        }

        Button {
          text: "×"
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.dismissSanitizedRequested()
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.space(6)

        Button {
          text: strings.t("files.cleanSave")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.cleanSavePresetsRequested()
        }

        Button {
          visible: root.backupAvailable
          text: strings.t("files.restoreBackup")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.restorePresetsBackupRequested()
        }
      }
    }
  }

  // --- Undo Last Load Banner ---
  Rectangle {
    visible: root.lastUndoSnapshot !== null
    Layout.fillWidth: true
    implicitHeight: undoRow.implicitHeight + Style.space(14)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.accent, 0.12)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.45)

    RowLayout {
      id: undoRow
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(8)
      anchors.topMargin: Style.space(7)
      anchors.bottomMargin: Style.space(7)
      spacing: Style.space(8)

      PlainText {
        Layout.fillWidth: true
        text: root.lastUndoSnapshot
          ? strings.t("presets.undoBanner").arg(String(root.lastUndoSnapshot.presetName || ""))
          : ""
        font.pixelSize: Style.font.caption
        font.bold: true
        color: Commons.Color.accent
        elide: Text.ElideRight
      }

      Button {
        text: strings.t("presets.undo")
        bordered: true
        selected: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.undoRequested()
      }

      Button {
        text: "×"
        bordered: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.dismissUndoRequested()
      }
    }
  }

  // --- Status Feedback Line ---
  PlainText {
    visible: root.statusText.length > 0
    text: root.statusText
    font.pixelSize: Style.font.caption
    color: root.statusError ? Commons.Color.urgent : Commons.Color.accent
    wrapMode: Text.WordWrap
    Layout.fillWidth: true
  }

  // --- Save New Preset Card ---
  Rectangle {
    Layout.fillWidth: true
    implicitHeight: saveCol.implicitHeight + Style.space(20)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.14)

    ColumnLayout {
      id: saveCol
      anchors.fill: parent
      anchors.margins: Style.space(10)
      spacing: Style.space(8)

      PlainText {
        text: strings.t("presets.saveCardTitle")
        font.bold: true
        Layout.fillWidth: true
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(6)

        TextField {
          id: presetNameField
          Layout.fillWidth: true
          text: root.draftName
          placeholderText: strings.t("presets.namePlaceholder")
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          onTextEdited: root.draftName = text
          onAccepted: root.submitNewPreset()
        }

        Button {
          enabled: !root.loadFailed
            && root.selectedSaveCategories.length > 0
            && (!root.saveNeedsBarScope || root.saveScopeMode === "all" || root.selectedSaveIslandIds.length > 0)
          text: strings.t("presets.save")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          onClicked: root.submitNewPreset()
        }
      }

      // Quick pick chips
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)

        PlainText {
          text: strings.t("presets.quickScopeLabel")
          font.pixelSize: Style.font.caption
          color: Util.alpha(Commons.Color.popups.text, 0.68)
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.space(5)

          Repeater {
            model: PresetStore.QUICK_SCOPES
            delegate: Button {
              required property var modelData
              text: root.quickScopeLabel(modelData.id)
              bordered: true
              selected: root.isQuickScopeActive(modelData)
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: root.applyQuickScope(modelData)
            }
          }
        }
      }

      // Granular category checkboxes (selectable toggle pills)
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)

        PlainText {
          text: strings.t("presets.includeLabel")
          font.pixelSize: Style.font.caption
          color: Util.alpha(Commons.Color.popups.text, 0.68)
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.space(5)

          Repeater {
            model: PresetStore.CATEGORIES
            delegate: Button {
              required property string modelData
              text: root.categoryLabel(modelData)
              bordered: true
              selected: root.selectedSaveCategories.indexOf(modelData) !== -1
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: root.toggleSaveCategory(modelData)
            }
          }
        }
      }

      // Bar / Island Scope selector (shown whenever bar categories are selected)
      ColumnLayout {
        visible: root.saveNeedsBarScope
        Layout.fillWidth: true
        spacing: Style.space(4)

        PlainText {
          text: strings.t("presets.captureFromLabel")
          font.pixelSize: Style.font.caption
          color: Util.alpha(Commons.Color.popups.text, 0.68)
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.space(5)

          Button {
            text: strings.t("presets.scopeAll")
            bordered: true
            selected: root.saveScopeMode === "all"
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            fontSize: Style.font.caption
            onHovered: function(h) { root.hoverIslandChanged("all", h) }
            onClicked: {
              root.saveScopeMode = "all"
              root.selectedSaveIslandIds = []
            }
          }

          Repeater {
            model: root.availableIslands
            delegate: Button {
              required property var modelData
              text: modelData.name
              bordered: true
              selected: root.saveScopeMode === "islands"
                && root.selectedSaveIslandIds.indexOf(modelData.id) !== -1
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onHovered: function(h) { root.hoverIslandChanged(modelData.id, h) }
              onClicked: root.toggleSaveIsland(modelData.id)
            }
          }
        }
      }

      PlainText {
        text: root.captureSummaryText()
        font.pixelSize: Style.font.caption
        color: Util.alpha(Commons.Color.popups.text, 0.64)
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
      }
    }
  }

  // --- Saved Presets Section ---
  RowLayout {
    Layout.fillWidth: true
    spacing: Style.space(8)

    PlainText {
      text: strings.t("presets.savedHeader")
      font.bold: true
      Layout.fillWidth: true
    }

    PlainText {
      visible: root.savedPresets.length > 0
      text: strings.t("presets.savedCount").arg(root.savedPresets.length).arg(PresetStore.MAX_PRESETS)
      font.pixelSize: Style.font.caption
      color: Util.alpha(Commons.Color.popups.text, 0.60)
    }
  }

  Rectangle {
    visible: root.savedPresets.length === 0
    Layout.fillWidth: true
    implicitHeight: emptyHintText.implicitHeight + Style.space(20)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.popups.text, 0.025)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.10)

    PlainText {
      id: emptyHintText
      anchors.fill: parent
      anchors.margins: Style.space(10)
      text: strings.t("presets.emptyHint")
      font.pixelSize: Style.font.caption
      color: Util.alpha(Commons.Color.popups.text, 0.64)
      wrapMode: Text.WordWrap
    }
  }

  Repeater {
    model: root.savedPresets
    delegate: PresetCard {
      required property var modelData
      preset: modelData
      readOnly: false
    }
  }

  // --- Starter Templates Section ---
  RowLayout {
    Layout.fillWidth: true
    Layout.topMargin: Style.space(4)
    spacing: Style.space(8)

    PlainText {
      text: strings.t("presets.startersHeader")
      font.bold: true
      color: Util.alpha(Commons.Color.popups.text, 0.80)
      Layout.fillWidth: true
    }

    Button {
      text: root.showStarters ? strings.t("presets.startersHide") : strings.t("presets.startersShow")
      bordered: true
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      fontSize: Style.font.caption
      onClicked: {
        root.startersTouched = true
        root.startersExpanded = !root.showStarters
      }
    }
  }

  ColumnLayout {
    visible: root.showStarters
    Layout.fillWidth: true
    spacing: Style.space(8)

    Repeater {
      model: PresetStore.BUILTIN_PRESETS
      delegate: PresetCard {
        required property var modelData
        preset: modelData
        readOnly: true
      }
    }
  }

  // --- Presets Storage Location Footer ---
  Rectangle {
    Layout.fillWidth: true
    Layout.topMargin: Style.space(4)
    implicitHeight: storageFooterRow.implicitHeight + Style.space(14)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.popups.text, 0.025)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.10)

    RowLayout {
      id: storageFooterRow
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(8)
      anchors.topMargin: Style.space(7)
      anchors.bottomMargin: Style.space(7)
      spacing: Style.space(6)

      PlainText {
        Layout.fillWidth: true
        text: strings.t("presets.storageFooter").arg(root.presetsDisplayPath)
        font.pixelSize: Style.font.caption
        color: Util.alpha(Commons.Color.popups.text, 0.64)
        elide: Text.ElideMiddle
      }

      Button {
        text: strings.t("files.copyPath")
        bordered: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.copyPathRequested(root.presetsAbsolutePath, strings.t("files.presetsTitle"))
      }

      Button {
        text: strings.t("presets.openFiles")
        bordered: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.openFilesSectionRequested()
      }
    }
  }
}

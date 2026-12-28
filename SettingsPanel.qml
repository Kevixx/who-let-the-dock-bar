import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "lib/ConfigStore.js" as ConfigStore
import "lib/DockLogic.js" as DockLogic
import "lib/PresetStore.js" as PresetStore
import "lib/ShortcutHelper.js" as ShortcutHelper
import "components"

// Live customization panel for Nav Bar.
// Summoned via:
//   - Clicking the tune icon in the bar
//   - Right-clicking empty bar space
//   - IPC: omarchy-shell shell toggle io.github.kevixx.who-let-the-dock-bar
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  property bool opened: false
  property var cfg: ConfigStore.defaults()
  property bool configLoaded: false
  property bool configLoadFailed: false
  property bool configSymlink: false
  property bool configBrokenLink: false
  property bool configBackupSymlink: false
  property bool configBackupBrokenLink: false
  property string configLoadErrorCode: ""
  property bool configUsingBackup: false
  property bool configBackupAvailable: false
  property var configBackupCfg: null
  property string lastSyncedConfigBackupText: ""
  property bool configSanitized: false
  property int configSanitizedCount: 0
  property bool configSanitizedDismissed: false
  property bool confirmingConfigBannerReset: false
  property string configSaveError: ""
  property var presetsLibrary: PresetStore.emptyLibrary()
  property bool presetsLoaded: false
  property bool presetsLoadFailed: false
  property bool presetsSymlink: false
  property bool presetsBrokenLink: false
  property bool presetsBackupSymlink: false
  property bool presetsBackupBrokenLink: false
  property string presetsLoadErrorCode: ""
  property bool presetsUsingBackup: false
  property bool presetsBackupAvailable: false
  property var presetsBackupLibrary: null
  property string lastSyncedPresetsBackupText: ""
  property bool presetsSanitized: false
  property int presetsDroppedCount: 0
  property bool presetsSanitizedDismissed: false
  property string presetsStatus: ""
  property bool presetsStatusError: false
  property var lastPresetUndo: null
  property var bindingsInspection: ShortcutHelper.inspectManagedBlock("")
  property var lastGoodBindingsState: null
  property bool savingBindingsRepair: false
  property bool lastRepairUsedFallback: false
  property string filesFeedback: ""
  property bool filesFeedbackError: false
  readonly property bool hasAnySymlinkIssue: configSymlink
    || configBackupSymlink
    || presetsSymlink
    || presetsBackupSymlink
  readonly property bool hasAnyFileIssue: configLoadFailed
    || presetsLoadFailed
    || hasAnySymlinkIssue
    || bindingsLoadState === "error"
    || (bindingsLoadState === "loaded" && bindingsInspection && !bindingsInspection.ok)
  onConfigLoadFailedChanged: if (!configLoadFailed) confirmingConfigBannerReset = false
  property string activeSection: "styling"
  property var selectedIslandIds: []
  property string pendingSelectedIsland: ""
  property bool lastPressWasCtrl: false
  property bool ctrlKeyHeld: false
  property var shellLayoutWidgets: []
  property string detectedShortcut: ""
  property bool defaultShortcutActive: true
  property string detectedSearchShortcut: ""
  property string detectedDesktopAppsShortcut: ""
  property var detectedIslandShortcuts: ({})
  property string shortcutDraft: ""
  property string shortcutStatus: ""
  property bool shortcutStatusError: false
  property string searchShortcutDraft: ""
  property string searchShortcutStatus: ""
  property bool searchShortcutStatusError: false
  property string desktopAppsShortcutDraft: ""
  property string desktopAppsShortcutStatus: ""
  property bool desktopAppsShortcutStatusError: false
  property bool previewingHide: false
  property bool recordingShortcut: false
  property bool recordingSearchShortcut: false
  property bool recordingDesktopAppsShortcut: false
  property bool pickingImage: false
  property string imagePickerError: ""
  property var activeSlider: null
  property string bindingsLoadState: "idle"
  property string bindingsContent: ""
  property var liveHyprBinds: ({})
  property bool liveHyprBindsLoaded: false
  property var checkingShortcutOp: null
  property var queuedCheckOp: null
  property var pendingConfirmOp: null
  property var pendingShortcutOp: null
  property var savingShortcutOp: null
  readonly property bool applyingShortcut: checkingShortcutOp !== null || queuedCheckOp !== null || pendingShortcutOp !== null || savingShortcutOp !== null
  readonly property string effectiveGlobalShortcut: detectedShortcut
    || (defaultShortcutActive ? ShortcutHelper.DEFAULT_SHORTCUT : "")
  readonly property string activeDetectedShortcut: editingAll
    ? detectedShortcut
    : (editingSingle ? String((detectedIslandShortcuts && detectedIslandShortcuts[selectedIslandId]) || "") : "")
  readonly property var activeShortcutPresets: editingAll ? ShortcutHelper.PRESETS : ShortcutHelper.ISLAND_PRESETS
  readonly property var shortcutConflictInfo: editingMulti
    ? null
    : root.liveConflictFor(
        root.selectedIslandId,
        root.shortcutDraft,
        root.editingAll ? "" : (root.activeCfg.islandName || strings.t("islandMain")),
        root.liveHyprBinds
      )
  readonly property string shortcutConflictOwner: shortcutConflictInfo ? shortcutConflictInfo.summary : ""
  readonly property var searchShortcutConflictInfo: root.liveConflictFor(
    "search",
    root.searchShortcutDraft,
    "",
    root.liveHyprBinds
  )
  readonly property string searchShortcutConflictOwner: searchShortcutConflictInfo ? searchShortcutConflictInfo.summary : ""
  readonly property var desktopAppsShortcutConflictInfo: root.liveConflictFor(
    "desktopApps",
    root.desktopAppsShortcutDraft,
    "",
    root.liveHyprBinds
  )
  readonly property string desktopAppsShortcutConflictOwner: desktopAppsShortcutConflictInfo ? desktopAppsShortcutConflictInfo.summary : ""

  onSelectedIslandIdsChanged: {
    root.recordingShortcut = false
    root.recordingSearchShortcut = false
    root.recordingDesktopAppsShortcut = false
    root.shortcutStatus = ""
    root.shortcutStatusError = false
    root.shortcutDraft = root.editingMulti
      ? ""
      : (root.activeDetectedShortcut || (root.editingAll ? (root.effectiveGlobalShortcut || ShortcutHelper.DEFAULT_SHORTCUT) : ""))
  }

  readonly property string home: Quickshell.env("HOME")
  readonly property string omarchyConfigDir: home + "/.config/omarchy"
  readonly property string studioConfigDir: omarchyConfigDir + "/" + ConfigStore.STUDIO_DIRNAME
  readonly property string studioDisplayDir: "~/.config/omarchy/" + ConfigStore.STUDIO_DIRNAME
  readonly property string hyprConfigDir: home + "/.config/hypr"
  readonly property string configPath: studioConfigDir + "/" + ConfigStore.CONFIG_FILENAME
  readonly property string configBackupPath: studioConfigDir + "/" + ConfigStore.BACKUP_FILENAME
  readonly property string configDisplayPath: studioDisplayDir + "/" + ConfigStore.CONFIG_FILENAME
  readonly property string configBackupDisplayPath: studioDisplayDir + "/" + ConfigStore.BACKUP_FILENAME
  readonly property string presetsPath: studioConfigDir + "/" + PresetStore.PRESETS_FILENAME
  readonly property string presetsBackupPath: studioConfigDir + "/" + PresetStore.PRESETS_BACKUP_FILENAME
  readonly property string presetsDisplayPath: studioDisplayDir + "/" + PresetStore.PRESETS_FILENAME
  readonly property string presetsBackupDisplayPath: studioDisplayDir + "/" + PresetStore.PRESETS_BACKUP_FILENAME
  readonly property string shellConfigPath: omarchyConfigDir + "/shell.json"
  readonly property string bindingsPath: hyprConfigDir + "/bindings.lua"
  readonly property string bindingsDisplayPath: "~/.config/hypr/bindings.lua"
  property bool studioStorageReady: false
  readonly property string barPosition: root.shell && root.shell.bar ? String(root.shell.bar.position || "bottom") : "bottom"
  readonly property bool barVertical: barPosition === "left" || barPosition === "right"
  readonly property bool hasExtraIslands: Array.isArray(root.cfg.islands) && root.cfg.islands.length > 0
  readonly property bool editingAll: !Array.isArray(selectedIslandIds) || selectedIslandIds.length === 0
  readonly property bool editingMulti: Array.isArray(selectedIslandIds) && selectedIslandIds.length > 1
  readonly property bool editingSingle: Array.isArray(selectedIslandIds) && selectedIslandIds.length === 1
  readonly property string selectedIslandId: editingAll ? "all" : String(selectedIslandIds[0] || "all")
  readonly property bool editingMain: editingSingle && selectedIslandId === "main"
  readonly property bool editingExtraIsland: editingSingle && selectedIslandId !== "main"
  readonly property bool editingIncludesMain: editingAll
    || (Array.isArray(selectedIslandIds) && selectedIslandIds.indexOf("main") !== -1)
  readonly property string selectedScopeTargetSpec: editingAll ? "all" : selectedIslandIds.join(",")
  readonly property var selectedTargetIdsForCompare: editingAll
    ? ConfigStore.allIslandIds(root.cfg)
    : selectedIslandIds
  readonly property var activeCfg: editingAll ? root.cfg : ConfigStore.resolveIslandConfig(root.cfg, selectedIslandId, barPosition)
  readonly property string activeBarPosition: (!editingAll && selectedIslandId !== "main")
    ? String(activeCfg.position || "top")
    : barPosition
  readonly property bool activeBarVertical: activeBarPosition === "left" || activeBarPosition === "right"
  readonly property string activeEffectiveVisibilityMode: editingAll
    ? String(root.cfg.visibilityMode || "manual")
    : String(activeCfg.effectiveVisibilityMode || root.cfg.visibilityMode || "manual")
  readonly property bool selectedAnyTimedOrHover: {
    if (!editingMulti) {
      return activeEffectiveVisibilityMode === "hover" || activeEffectiveVisibilityMode === "timed"
    }
    for (let i = 0; i < selectedIslandIds.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, selectedIslandIds[i], barPosition)
      const eff = String(r.effectiveVisibilityMode || root.cfg.visibilityMode || "manual")
      if (eff === "hover" || eff === "timed") return true
    }
    return false
  }
  readonly property bool activeHasCustomAutoHideDelay: {
    if (editingAll) return false
    if (editingSingle) return !!(activeCfg.overriddenKeys && activeCfg.overriddenKeys.autoHideDelay)
    for (let i = 0; i < selectedIslandIds.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, selectedIslandIds[i], barPosition)
      if (r.overriddenKeys && r.overriddenKeys.autoHideDelay) return true
    }
    return false
  }
  readonly property bool selectedPositionsMixed: {
    const ids = selectedTargetIdsForCompare
    if (!Array.isArray(ids) || ids.length < 2) return false
    let firstPos = ""
    for (let i = 0; i < ids.length; i++) {
      const id = ids[i]
      let pos = barPosition
      if (id !== "main") {
        const isl = ConfigStore.findIsland(root.cfg, id)
        pos = isl ? String(isl.position || "top") : barPosition
      }
      if (i === 0) firstPos = pos
      else if (pos !== firstPos) return true
    }
    return false
  }
  readonly property bool selectedVisibilityMixed: {
    if (!editingMulti) return false
    let firstVis = ""
    for (let i = 0; i < selectedIslandIds.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, selectedIslandIds[i], barPosition)
      const v = String(r.visibilityOverride || "inherit")
      if (i === 0) firstVis = v
      else if (v !== firstVis) return true
    }
    return false
  }
  readonly property bool selectedHasAnyStyleOverrides: {
    if (editingAll) return false
    for (let i = 0; i < selectedIslandIds.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, selectedIslandIds[i], barPosition)
      if ((r.overrideCount || 0) > 0) return true
    }
    return false
  }
  readonly property int selectedOverrideIslandCount: {
    if (editingAll) return 0
    let cnt = 0
    for (let i = 0; i < selectedIslandIds.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, selectedIslandIds[i], barPosition)
      const hasVis = String(r.visibilityOverride || "inherit") !== "inherit"
      if ((r.overrideCount || 0) > 0 || hasVis) cnt++
    }
    return cnt
  }
  readonly property string selectedScopeSummary: {
    if (editingAll) return strings.t("scopeBadgeAll")
    if (editingSingle) return root.islandDisplayName(selectedIslandId)
    if (selectedIslandIds.length === 2) {
      return root.islandDisplayName(selectedIslandIds[0]) + " + " + root.islandDisplayName(selectedIslandIds[1])
    }
    return strings.t("islandScopeCount").arg(selectedIslandIds.length)
  }
  readonly property string selectedScopeFullNames: {
    if (editingAll) return strings.t("islandAll")
    const names = []
    for (let i = 0; i < selectedIslandIds.length; i++) {
      names.push(root.islandDisplayName(selectedIslandIds[i]))
    }
    return names.join(", ")
  }
  readonly property int mainOverrideCount: (root.cfg && root.cfg.mainStyle ? Object.keys(root.cfg.mainStyle).length : 0)
    + (root.cfg && root.cfg.mainVisibilityOverride && root.cfg.mainVisibilityOverride !== "inherit" ? 1 : 0)
  readonly property var copyStyleSources: {
    if (editingAll) return []
    const out = []
    const mainStyleCount = root.cfg && root.cfg.mainStyle ? Object.keys(root.cfg.mainStyle).length : 0
    if ((editingMulti || selectedIslandId !== "main") && mainStyleCount > 0) {
      out.push({ id: "main", name: root.cfg.mainName || strings.t("islandMain") })
    }
    const list = Array.isArray(root.cfg.islands) ? root.cfg.islands : []
    for (let i = 0; i < list.length; i++) {
      const isl = list[i]
      if (!isl) continue
      if (!editingMulti && isl.id === selectedIslandId) continue
      const cnt = isl.style ? Object.keys(isl.style).length : 0
      if (cnt > 0) out.push({ id: isl.id, name: isl.name })
    }
    return out
  }
  readonly property var connectedScreenList: {
    const out = []
    const list = Quickshell.screens
    for (let i = 0; i < list.length; i++) {
      const s = list[i]
      if (!s || !s.name) continue
      out.push({
        name: String(s.name),
        x: Number(s.x) || 0,
        y: Number(s.y) || 0,
        width: Number(s.width) || 0,
        height: Number(s.height) || 0
      })
    }
    return out
  }
  readonly property string primaryScreenName: ConfigStore.resolvePrimaryScreenName(connectedScreenList)
  readonly property bool selectedDisplaysMixed: {
    const ids = selectedTargetIdsForCompare
    if (!Array.isArray(ids) || ids.length < 2) return false
    let firstDisplays = null
    for (let i = 0; i < ids.length; i++) {
      const r = ConfigStore.resolveIslandConfig(root.cfg, ids[i], barPosition)
      const d = r.displays || []
      if (i === 0) firstDisplays = d
      else if (!ConfigStore.displaysEqual(firstDisplays, d)) return true
    }
    return false
  }
  readonly property var activeDisplays: selectedDisplaysMixed
    ? []
    : (editingAll ? (root.cfg.mainDisplays || []) : (activeCfg.displays || []))
  readonly property bool activeDisplaysIsAll: !selectedDisplaysMixed && activeDisplays.length === 0
  readonly property bool activeDisplaysIsPrimary: !selectedDisplaysMixed
    && activeDisplays.length === 1
    && activeDisplays[0] === ConfigStore.PRIMARY_DISPLAY_TOKEN
  readonly property var displayPickerEntries: {
    const out = []
    const seen = {}
    const screens = root.connectedScreenList
    for (let i = 0; i < screens.length; i++) {
      const s = screens[i]
      seen[s.name] = true
      out.push({
        name: s.name,
        isPrimary: s.name === root.primaryScreenName,
        connected: true,
        width: s.width,
        height: s.height
      })
    }
    const saved = root.activeDisplays || []
    for (let j = 0; j < saved.length; j++) {
      const n = saved[j]
      if (!n || n === ConfigStore.PRIMARY_DISPLAY_TOKEN || seen[n]) continue
      seen[n] = true
      out.push({
        name: n,
        isPrimary: false,
        connected: false,
        width: 0,
        height: 0
      })
    }
    return out
  }
  readonly property var desktopAppsDisplayList: root.cfg && Array.isArray(root.cfg.desktopAppsDisplays)
    ? root.cfg.desktopAppsDisplays
    : [ConfigStore.PRIMARY_DISPLAY_TOKEN]
  readonly property bool desktopAppsDisplaysIsAll: desktopAppsDisplayList.length === 0
  readonly property bool desktopAppsDisplaysIsPrimary: desktopAppsDisplayList.length === 1
    && desktopAppsDisplayList[0] === ConfigStore.PRIMARY_DISPLAY_TOKEN
  readonly property var desktopAppsDisplayPickerEntries: {
    const out = []
    const seen = {}
    const screens = root.connectedScreenList
    for (let i = 0; i < screens.length; i++) {
      const s = screens[i]
      seen[s.name] = true
      out.push({
        name: s.name,
        isPrimary: s.name === root.primaryScreenName,
        connected: true,
        width: s.width,
        height: s.height
      })
    }
    const saved = root.desktopAppsDisplayList || []
    for (let j = 0; j < saved.length; j++) {
      const n = saved[j]
      if (!n || n === ConfigStore.PRIMARY_DISPLAY_TOKEN || seen[n]) continue
      seen[n] = true
      out.push({
        name: n,
        isPrimary: false,
        connected: false,
        width: 0,
        height: 0
      })
    }
    return out
  }

  readonly property var refScreen: {
    const list = Quickshell.screens
    if (!list || list.length === 0) return null
    const displays = root.selectedDisplaysMixed ? [] : root.activeDisplays
    for (let i = 0; i < list.length; i++) {
      const s = list[i]
      if (s && s.name && ConfigStore.islandVisibleOnScreen(displays, s.name, root.connectedScreenList)) return s
    }
    return list[0]
  }
  readonly property real refScreenWidth: refScreen && refScreen.width > 0 ? refScreen.width : 1920
  readonly property real refScreenHeight: refScreen && refScreen.height > 0 ? refScreen.height : 1080
  readonly property int resolvedBarThicknessPx: ConfigStore.resolveThicknessPx(root.activeCfg, refScreenWidth, refScreenHeight, Style.space(18))
  readonly property string effectiveBarPosition: ConfigStore.resolveAnchoredEdge(root.activeCfg, activeBarPosition, refScreenWidth, refScreenHeight, resolvedBarThicknessPx).edge
  readonly property var activeOffsets: ConfigStore.resolveComplementaryOffsets(root.activeCfg, root.activeBarPosition)
  readonly property var activeAnchors: ConfigStore.resolveAnchorAxes(root.activeCfg, root.activeBarPosition)
  readonly property int resolvedSectionGapPx: ConfigStore.resolveSectionGapPx(root.activeCfg, resolvedBarThicknessPx)
  readonly property int resolvedEndPaddingPx: ConfigStore.resolveEndPaddingPx(root.activeCfg, resolvedBarThicknessPx)
  readonly property int resolvedBorderWidthPx: ConfigStore.resolveBorderWidthPx(root.activeCfg, resolvedBarThicknessPx)
  readonly property bool allCornerRadiiEqual:
    Math.abs(root.activeCfg.cornerTopLeftRadiusPercent - root.activeCfg.cornerTopRightRadiusPercent) < 0.005
    && Math.abs(root.activeCfg.cornerTopLeftRadiusPercent - root.activeCfg.cornerBottomLeftRadiusPercent) < 0.005
    && Math.abs(root.activeCfg.cornerTopLeftRadiusPercent - root.activeCfg.cornerBottomRightRadiusPercent) < 0.005
  readonly property var resolvedDockMetrics: ConfigStore.resolveDockIconMetrics(root.activeCfg, resolvedBarThicknessPx)
  property string shellDockVisibility: "first-app"
  property string shellBarBackground: "none"
  property bool settingsWidgetInBar: false
  readonly property string customBackgroundHex: ConfigStore.normalizeHexColor(root.activeCfg.backgroundColor)
  readonly property bool hasCustomBackgroundColor: customBackgroundHex !== ""
  readonly property string customIconHex: ConfigStore.normalizeHexColor(root.activeCfg.iconColor)
  readonly property color effectiveIconColor: customIconHex !== "" ? customIconHex : Commons.Color.bar.text
  readonly property int activeTextWeight: ConfigStore.normalizeTextWeight(root.activeCfg.textWeight, 600)
  readonly property real activeTextShadow: Math.max(0, Math.min(100, Number(root.activeCfg.textShadow || 0)))
  readonly property color effectivePreviewShadowColor: {
    if (activeTextShadow <= 0) return "transparent"
    const fg = effectiveIconColor
    const isLight = ConfigStore.rgbRelativeLuminance(fg.r, fg.g, fg.b) > 0.35
    return isLight ? Qt.rgba(0, 0, 0, activeTextShadow / 100) : Qt.rgba(1, 1, 1, activeTextShadow / 100)
  }
  readonly property bool hasBorder: root.activeCfg.borderStyle !== "none"
  readonly property string customBorderHex: ConfigStore.normalizeHexColor(root.activeCfg.borderColor)
  readonly property color effectiveBorderColor: customBorderHex !== "" ? customBorderHex : Commons.Color.popups.border
  readonly property string resolvedBackgroundImagePath: ConfigStore.resolveImageFilePath(root.activeCfg.backgroundImage, root.home)
  readonly property url backgroundImageUrl: resolvedBackgroundImagePath !== "" ? ConfigStore.toFileUrl(resolvedBackgroundImagePath) : ""
  readonly property bool hasBackgroundImage: resolvedBackgroundImagePath !== ""
  readonly property real autoBackgroundOpacity: hasCustomBackgroundColor
    ? 100.0
    : (shellBarBackground === "opaque" ? 100.0 : (shellBarBackground === "glassy" ? 35.0 : 0.0))
  readonly property real effectiveBackgroundOpacity: root.activeCfg.backgroundOpacity >= 0 ? root.activeCfg.backgroundOpacity : root.autoBackgroundOpacity
  readonly property color effectivePreviewBaseColor: hasCustomBackgroundColor ? customBackgroundHex : Commons.Color.bar.background
  readonly property color effectivePreviewColor: effectiveBackgroundOpacity <= 0
    ? "transparent"
    : Qt.rgba(effectivePreviewBaseColor.r, effectivePreviewBaseColor.g, effectivePreviewBaseColor.b, effectiveBackgroundOpacity / 100)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  DefaultBrowserProbe {
    id: browserProbe
  }

  function islandDisplayName(islandId) {
    const id = String(islandId || "main")
    if (id === "main") return root.cfg.mainName || strings.t("islandMain")
    const isl = ConfigStore.findIsland(root.cfg, id)
    return isl ? isl.name : id
  }

  function isIslandPillSelected(islandId) {
    const id = String(islandId || "all")
    if (id === "all") return root.editingAll
    return !root.editingAll && root.selectedIslandIds.indexOf(id) !== -1
  }

  function selectSingleScope(islandId) {
    const id = String(islandId || "all")
    if (id === "all") {
      root.selectedIslandIds = []
      return
    }
    root.selectedIslandIds = ConfigStore.normalizeTargetIds(root.cfg, [id])
  }

  function toggleMultiScope(islandId) {
    const id = String(islandId || "all")
    const next = ConfigStore.toggleSelectionTarget(root.cfg, root.selectedIslandIds, id)
    root.selectedIslandIds = next
    if (root.hoveredIslandPillId === id) {
      const previewTarget = next.length > 1 ? next.join(",") : (next.length === 1 ? next[0] : "all")
      root.flushIslandHighlight(previewTarget)
    }
  }

  function clickIslandPill(islandId) {
    const useMulti = root.lastPressWasCtrl || root.ctrlKeyHeld
    root.lastPressWasCtrl = false
    if (useMulti) {
      root.toggleMultiScope(islandId)
    } else {
      root.selectSingleScope(islandId)
    }
  }

  function validateSelectedIsland() {
    if (root.pendingSelectedIsland.length > 0) {
      const target = root.pendingSelectedIsland
      root.pendingSelectedIsland = ""
      if (target === "all") {
        root.selectedIslandIds = []
        return
      }
      const parsed = ConfigStore.normalizeTargetIds(root.cfg, target.split(","))
      if (parsed.length > 0) {
        root.selectedIslandIds = parsed
        return
      }
    }
    if (root.selectedIslandIds.length > 0) {
      const valid = ConfigStore.normalizeTargetIds(root.cfg, root.selectedIslandIds)
      if (valid.length !== root.selectedIslandIds.length) {
        root.selectedIslandIds = valid
      }
    }
  }

  // Ensures ~/.config/omarchy/omarchy-studio exists and safely migrates any
  // legacy ~/.config/omarchy/who-let-the-dock-bar*.json(.bak) files once
  // without relocating symlinks, while flagging any dangling destination links.
  Process {
    id: studioStorageInitProc
    property string outputText: ""
    property int exitCode: -1
    property bool streamDone: false
    property bool exitedDone: false
    command: ConfigStore.buildStorageMigrationArgv(
      root.studioConfigDir,
      root.omarchyConfigDir,
      [
        [ConfigStore.LEGACY_CONFIG_FILENAME, ConfigStore.CONFIG_FILENAME],
        [ConfigStore.LEGACY_BACKUP_FILENAME, ConfigStore.BACKUP_FILENAME],
        [PresetStore.LEGACY_PRESETS_FILENAME, PresetStore.PRESETS_FILENAME],
        [PresetStore.LEGACY_PRESETS_BACKUP_FILENAME, PresetStore.PRESETS_BACKUP_FILENAME]
      ]
    )
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        studioStorageInitProc.outputText = String(text || "")
        studioStorageInitProc.streamDone = true
        studioStorageInitProc.maybeFinalize()
      }
    }
    onExited: function(code) {
      studioStorageInitProc.exitCode = code
      studioStorageInitProc.exitedDone = true
      studioStorageInitProc.maybeFinalize()
      if (!studioStorageInitProc.streamDone && code === 0) {
        studioStorageFinalizeFallback.restart()
      }
    }
    function maybeFinalize() {
      if (!exitedDone) return
      if (!streamDone && exitCode === 0) return
      studioStorageFinalizeFallback.stop()
      if (exitCode !== 0) {
        root.studioStorageReady = false
        return
      }
      const diag = ConfigStore.parseStorageMigrationOutput(outputText)
      root.configSymlink = diag.configSymlink
      root.configBrokenLink = diag.configBroken
      root.configBackupSymlink = diag.configBackupSymlink
      root.configBackupBrokenLink = diag.configBackupBroken
      root.presetsSymlink = diag.presetsSymlink
      root.presetsBrokenLink = diag.presetsBroken
      root.presetsBackupSymlink = diag.presetsBackupSymlink
      root.presetsBackupBrokenLink = diag.presetsBackupBroken
      root.studioStorageReady = true
      if (!diag.configBackupBroken) configBackupFile.reload()
      if (!diag.presetsBackupBroken) presetsBackupFile.reload()
      if (diag.configBroken) {
        root.configLoadFailed = true
        root.configLoadErrorCode = "broken_symlink"
        root.configSanitized = false
        root.configSanitizedCount = 0
        if (!root.configLoaded) {
          if (root.configBackupCfg !== null) {
            root.cfg = root.configBackupCfg
            root.configUsingBackup = true
          } else {
            root.cfg = ConfigStore.defaults()
            root.configUsingBackup = false
          }
          root.configLoaded = true
          root.validateSelectedIsland()
        } else {
          root.configUsingBackup = true
        }
      } else {
        configFile.reload()
      }
      if (diag.presetsBroken) {
        root.presetsLoadFailed = true
        root.presetsLoadErrorCode = "broken_symlink"
        root.presetsSanitized = false
        root.presetsDroppedCount = 0
        if (root.presetsBackupLibrary !== null) {
          root.presetsLibrary = root.presetsBackupLibrary
          root.presetsUsingBackup = true
        } else if (!root.presetsLoaded) {
          root.presetsLibrary = PresetStore.emptyLibrary()
          root.presetsUsingBackup = false
        }
        root.presetsLoaded = true
      } else {
        presetsFile.reload()
      }
    }
  }

  SafeFileWriter {
    id: configWriter
    targetPath: root.configPath
    onSymlinkRejected: {
      root.configSymlink = true
      root.configSaveError = strings.t("files.err.symlinkSaveBlocked").arg(root.configDisplayPath)
      root.filesFeedback = root.configSaveError
      root.filesFeedbackError = true
    }
    onWritten: function(replacedSymlink) {
      if (replacedSymlink) {
        root.configSymlink = false
        root.configBrokenLink = false
        root.configSaveError = ""
        root.filesFeedback = strings.t("files.configSymlinkRecovered")
        root.filesFeedbackError = false
        configFile.reload()
      }
    }
  }

  SafeFileWriter {
    id: configBackupWriter
    targetPath: root.configBackupPath
    onSymlinkRejected: {
      root.configBackupSymlink = true
      root.lastSyncedConfigBackupText = ""
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.configBackupDisplayPath)
      root.filesFeedbackError = true
    }
    onWritten: function(replacedSymlink) {
      if (replacedSymlink) {
        root.configBackupSymlink = false
        root.configBackupBrokenLink = false
        root.filesFeedback = strings.t("files.configBackupSymlinkRecovered")
        root.filesFeedbackError = false
        configBackupFile.reload()
      }
    }
  }

  SafeFileWriter {
    id: presetsWriter
    targetPath: root.presetsPath
    onSymlinkRejected: {
      root.presetsSymlink = true
      root.presetsStatus = strings.t("files.err.symlinkSaveBlocked").arg(root.presetsDisplayPath)
      root.presetsStatusError = true
      root.filesFeedback = root.presetsStatus
      root.filesFeedbackError = true
    }
    onWritten: function(replacedSymlink) {
      if (replacedSymlink) {
        root.presetsSymlink = false
        root.presetsBrokenLink = false
        root.presetsStatus = strings.t("files.presetsSymlinkRecovered")
        root.presetsStatusError = false
        root.filesFeedback = root.presetsStatus
        root.filesFeedbackError = false
        presetsFile.reload()
      }
    }
    onWriteFailed: {
      root.presetsStatus = strings.t("presets.errorSaveFailed")
      root.presetsStatusError = true
    }
  }

  SafeFileWriter {
    id: presetsBackupWriter
    targetPath: root.presetsBackupPath
    onSymlinkRejected: {
      root.presetsBackupSymlink = true
      root.lastSyncedPresetsBackupText = ""
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.presetsBackupDisplayPath)
      root.filesFeedbackError = true
    }
    onWritten: function(replacedSymlink) {
      if (replacedSymlink) {
        root.presetsBackupSymlink = false
        root.presetsBackupBrokenLink = false
        root.filesFeedback = strings.t("files.presetsBackupSymlinkRecovered")
        root.filesFeedbackError = false
        presetsBackupFile.reload()
      }
    }
  }

  Process {
    id: detachSymlinkProc
    property string targetKind: ""
    onExited: function(code) {
      const kind = targetKind
      targetKind = ""
      if (code === 0) {
        if (kind === "configBackup") {
          root.configBackupSymlink = false
          root.configBackupBrokenLink = false
          root.configBackupAvailable = false
          root.configBackupCfg = null
          root.lastSyncedConfigBackupText = ""
          root.filesFeedback = strings.t("files.configBackupSymlinkDetached")
          root.filesFeedbackError = false
        } else if (kind === "presetsBackup") {
          root.presetsBackupSymlink = false
          root.presetsBackupBrokenLink = false
          root.presetsBackupAvailable = false
          root.presetsBackupLibrary = null
          root.lastSyncedPresetsBackupText = ""
          root.filesFeedback = strings.t("files.presetsBackupSymlinkDetached")
          root.filesFeedbackError = false
          root.presetsStatus = root.filesFeedback
          root.presetsStatusError = false
        }
      }
      root.runStudioStorageInit()
    }
  }

  Timer {
    id: studioStorageFinalizeFallback
    interval: 150
    repeat: false
    onTriggered: {
      studioStorageInitProc.streamDone = true
      studioStorageInitProc.maybeFinalize()
    }
  }

  function runStudioStorageInit() {
    if (studioStorageInitProc.running) return
    studioStorageFinalizeFallback.stop()
    studioStorageInitProc.outputText = ""
    studioStorageInitProc.exitCode = -1
    studioStorageInitProc.streamDone = false
    studioStorageInitProc.exitedDone = false
    studioStorageInitProc.running = true
  }

  Component.onCompleted: root.runStudioStorageInit()

  FileView {
    id: configBackupFile
    path: root.configBackupPath
    blockLoading: true
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const rawText = String(text() || "")
      const res = ConfigStore.parseJsonResult(rawText)
      if (!res.ok) {
        root.configBackupAvailable = false
        root.configBackupCfg = null
        return
      }
      root.configBackupAvailable = true
      root.configBackupCfg = res.config
      root.lastSyncedConfigBackupText = rawText
      if (root.configLoadFailed && !root.configUsingBackup) {
        root.cfg = res.config
        root.configUsingBackup = true
        root.validateSelectedIsland()
      }
    }
    onLoadFailed: {
      root.configBackupAvailable = false
      root.configBackupCfg = null
    }
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const res = ConfigStore.parseJsonResult(text())
      if (!res.ok) {
        root.configLoadFailed = true
        root.configLoadErrorCode = res.error
        root.configSanitized = false
        root.configSanitizedCount = 0
        if (!root.configLoaded) {
          if (root.configBackupCfg !== null) {
            root.cfg = root.configBackupCfg
            root.configUsingBackup = true
          } else {
            root.cfg = ConfigStore.defaults()
            root.configUsingBackup = false
          }
          root.configLoaded = true
          root.validateSelectedIsland()
        } else {
          root.configUsingBackup = true
        }
        return
      }
      root.configBrokenLink = false
      root.configLoadFailed = false
      root.configLoadErrorCode = ""
      root.configUsingBackup = false
      root.configLoaded = true
      root.cfg = res.config
      root.configSanitized = res.sanitized
      root.configSanitizedCount = res.sanitizedCount
      if (!res.sanitized && !root.configSymlink) {
        root.configSanitizedDismissed = false
        const ser = ConfigStore.serializeResult(res.config)
        if (ser.ok) root.maybeSyncConfigBackup(ser.text, ser.config)
      }
      root.validateSelectedIsland()
    }
    onLoadFailed: function(error) {
      const isMissing = (error === FileViewError.FileNotFound) && !root.configBrokenLink
      if (!isMissing) {
        root.configLoadFailed = true
        root.configLoadErrorCode = root.configBrokenLink ? "broken_symlink" : "read_error"
        root.configSanitized = false
        root.configSanitizedCount = 0
        if (!root.configLoaded) {
          if (root.configBackupCfg !== null) {
            root.cfg = root.configBackupCfg
            root.configUsingBackup = true
          } else {
            root.cfg = ConfigStore.defaults()
            root.configUsingBackup = false
          }
          root.configLoaded = true
          root.validateSelectedIsland()
        } else {
          root.configUsingBackup = true
        }
        return
      }
      if (!root.studioStorageReady) return
      root.configBrokenLink = false
      root.configLoadFailed = false
      root.configLoadErrorCode = ""
      root.configUsingBackup = false
      root.configSanitized = false
      root.configSanitizedCount = 0
      root.configLoaded = true
      root.cfg = ConfigStore.defaults()
      root.validateSelectedIsland()
    }
    onFileChanged: reload()
  }

  FileView {
    id: presetsBackupFile
    path: root.presetsBackupPath
    blockLoading: true
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const rawText = String(text() || "")
      const res = PresetStore.parseLibraryResult(rawText, ConfigStore)
      if (!res.ok) {
        root.presetsBackupAvailable = false
        root.presetsBackupLibrary = null
        return
      }
      root.presetsBackupAvailable = true
      root.presetsBackupLibrary = res.library
      root.lastSyncedPresetsBackupText = rawText
      if (root.presetsLoadFailed && !root.presetsUsingBackup) {
        root.presetsLibrary = res.library
        root.presetsUsingBackup = true
      }
    }
    onLoadFailed: {
      root.presetsBackupAvailable = false
      root.presetsBackupLibrary = null
    }
  }

  FileView {
    id: presetsFile
    path: root.presetsPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const res = PresetStore.parseLibraryResult(text(), ConfigStore)
      if (!res.ok) {
        root.presetsLoadFailed = true
        root.presetsLoadErrorCode = res.error
        root.presetsSanitized = false
        root.presetsDroppedCount = 0
        if (root.presetsBackupLibrary !== null) {
          root.presetsLibrary = root.presetsBackupLibrary
          root.presetsUsingBackup = true
        } else if (!root.presetsLoaded) {
          root.presetsLibrary = PresetStore.emptyLibrary()
          root.presetsUsingBackup = false
        }
        root.presetsLoaded = true
        return
      }
      root.presetsBrokenLink = false
      root.presetsLoadFailed = false
      root.presetsLoadErrorCode = ""
      root.presetsUsingBackup = false
      root.presetsLoaded = true
      root.presetsLibrary = res.library
      root.presetsSanitized = res.sanitized
      root.presetsDroppedCount = res.droppedPresets
      if (!res.sanitized && res.droppedPresets === 0 && !root.presetsSymlink) {
        root.presetsSanitizedDismissed = false
        const ser = PresetStore.serializeLibraryResult(res.library, ConfigStore)
        if (ser.ok) root.maybeSyncPresetsBackup(ser.text, res.library)
      }
    }
    onLoadFailed: function(error) {
      const isMissing = (error === FileViewError.FileNotFound) && !root.presetsBrokenLink
      if (!isMissing) {
        root.presetsLoadFailed = true
        root.presetsLoadErrorCode = root.presetsBrokenLink ? "broken_symlink" : "read_error"
        root.presetsSanitized = false
        root.presetsDroppedCount = 0
        if (root.presetsBackupLibrary !== null) {
          root.presetsLibrary = root.presetsBackupLibrary
          root.presetsUsingBackup = true
        } else if (!root.presetsLoaded) {
          root.presetsLibrary = PresetStore.emptyLibrary()
          root.presetsUsingBackup = false
        }
        root.presetsLoaded = true
        return
      }
      if (!root.studioStorageReady) return
      root.presetsBrokenLink = false
      root.presetsLoadFailed = false
      root.presetsLoadErrorCode = ""
      root.presetsUsingBackup = false
      root.presetsSanitized = false
      root.presetsDroppedCount = 0
      root.presetsLoaded = true
      root.presetsLibrary = PresetStore.emptyLibrary()
    }
    onSaveFailed: {
      root.presetsStatus = strings.t("presets.errorSaveFailed")
      root.presetsStatusError = true
    }
    onFileChanged: reload()
  }

  function parseStandaloneDockVisibility(raw) {
    try {
      const parsed = JSON.parse(String(raw || ""))
      const dock = parsed && parsed.dock && typeof parsed.dock === "object" ? parsed.dock : null
      if (!dock) return "first-app"
      const vis = String(dock.visibility || "")
      if (vis === "always" || vis === "first-app" || vis === "hidden" || vis === "off") return vis
      return dock.autohide === true ? "hidden" : "first-app"
    } catch (e) {
      return "first-app"
    }
  }

  function parseSettingsWidgetInBar(raw) {
    try {
      const parsed = JSON.parse(String(raw || ""))
      const layout = parsed && parsed.bar && typeof parsed.bar.layout === "object" ? parsed.bar.layout : null
      if (!layout) return false
      const sections = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
      for (let i = 0; i < sections.length; i++) {
        const entries = layout[sections[i]]
        if (!Array.isArray(entries)) continue
        for (let j = 0; j < entries.length; j++) {
          const entry = entries[j]
          const id = typeof entry === "string" ? entry : (entry && typeof entry === "object" ? String(entry.id || "") : "")
          if (id === ConfigStore.PLUGIN_ID) return true
        }
      }
    } catch (e) {}
    return false
  }

  function parseBarBackground(raw) {
    try {
      const parsed = JSON.parse(String(raw || ""))
      const bar = parsed && parsed.bar && typeof parsed.bar === "object" ? parsed.bar : null
      if (!bar) return "none"
      if (bar.background === "opaque" || bar.background === "glassy" || bar.background === "none") return bar.background
      return bar.transparent === false ? "opaque" : "none"
    } catch (e) {
      return "none"
    }
  }

  function parseShellLayoutWidgets(raw) {
    try {
      const parsed = JSON.parse(String(raw || ""))
      const layout = parsed && parsed.bar && typeof parsed.bar.layout === "object" ? parsed.bar.layout : null
      if (!layout) return []
      return ConfigStore.listLayoutWidgets(layout)
    } catch (e) {
      return []
    }
  }

  function friendlyWidgetLabel(item) {
    if (!item) return ""
    const rawId = String(item.id || "")
    const stableId = String(item.stableId || rawId)
    let base = rawId
    if (rawId === ConfigStore.PLUGIN_ID) {
      base = "Nav Bar"
    } else if (rawId.indexOf("omarchy.") === 0) {
      const tail = rawId.slice(8).replace(/[_-]+/g, " ")
      base = tail.length > 0 ? (tail.charAt(0).toUpperCase() + tail.slice(1)) : rawId
    } else if (rawId.indexOf(".") !== -1) {
      const parts = rawId.split(".")
      const last = parts[parts.length - 1].replace(/[_-]+/g, " ")
      base = last.length > 0 ? (last.charAt(0).toUpperCase() + last.slice(1)) : rawId
    }
    const dupMatch = /@(\d+)$/.exec(stableId)
    return dupMatch ? (base + " #" + dupMatch[1]) : base
  }

  FileView {
    id: shellConfigFile
    path: root.shellConfigPath
    watchChanges: true
    printErrors: false
    onLoaded: {
      const raw = text()
      root.shellDockVisibility = root.parseStandaloneDockVisibility(raw)
      root.shellBarBackground = root.parseBarBackground(raw)
      root.settingsWidgetInBar = root.parseSettingsWidgetInBar(raw)
      root.shellLayoutWidgets = root.parseShellLayoutWidgets(raw)
    }
    onLoadFailed: {
      root.shellDockVisibility = "first-app"
      root.shellBarBackground = "none"
      root.settingsWidgetInBar = false
      root.shellLayoutWidgets = []
    }
    onFileChanged: reload()
  }

  FileView {
    id: bindingsFile
    path: root.bindingsPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const content = String(text())
      root.bindingsLoadState = "loaded"
      root.bindingsContent = content
      root.detectedShortcut = ShortcutHelper.detectToggleBinding(content)
      root.detectedSearchShortcut = ShortcutHelper.detectSearchBinding(content)
      root.detectedDesktopAppsShortcut = ShortcutHelper.detectDesktopAppsBinding(content)
      root.detectedIslandShortcuts = ShortcutHelper.detectIslandBindings(content)
      root.defaultShortcutActive = ShortcutHelper.isDefaultToggleActive(content)
      const insp = ShortcutHelper.inspectManagedBlock(content)
      root.bindingsInspection = insp
      if (insp.ok && insp.hasBlock && insp.validCount > 0) {
        root.lastGoodBindingsState = insp.validEntries
      }
      if (!root.shortcutDraft && !root.editingMulti) {
        root.shortcutDraft = root.activeDetectedShortcut || (root.editingAll ? (root.effectiveGlobalShortcut || ShortcutHelper.DEFAULT_SHORTCUT) : "")
      }
      if (!root.searchShortcutDraft && root.detectedSearchShortcut) {
        root.searchShortcutDraft = root.detectedSearchShortcut
      }
      if (!root.desktopAppsShortcutDraft && root.detectedDesktopAppsShortcut) {
        root.desktopAppsShortcutDraft = root.detectedDesktopAppsShortcut
      }
      if (root.pendingShortcutOp) {
        const op = root.pendingShortcutOp
        root.pendingShortcutOp = null
        const postLoadConflict = op.action === "set"
          ? root.liveConflictFor(op.scope, op.combo, op.label, root.liveHyprBinds)
          : null
        if (postLoadConflict && !ShortcutHelper.isConflictConfirmed(postLoadConflict, op.confirmedConflict)) {
          shortcutOpTimer.stop()
          root.pendingConfirmOp = {
            op: {
              scope: op.scope,
              action: op.action,
              combo: op.combo,
              label: op.label,
              silent: op.silent,
              confirmedConflict: null
            },
            conflict: postLoadConflict,
            ownerChanged: !!op.confirmedConflict
          }
          shortcutConfirmDialog.selectedIndex = 0
          Qt.callLater(function() { if (root.opened && root.pendingConfirmOp) keyScope.forceActiveFocus() })
        } else {
          root.savingShortcutOp = op
          // Defer setText out of FileView.onLoaded so Quickshell finishes clearing
          // the read operation first; otherwise it drops the write's saved signal.
          Qt.callLater(function() { root.commitShortcutOp(content, op) })
        }
      }
    }
    onLoadFailed: function(error) {
      const isMissing = (error === FileViewError.FileNotFound)
      root.bindingsLoadState = isMissing ? "missing" : "error"
      root.bindingsContent = ""
      root.bindingsInspection = ShortcutHelper.inspectManagedBlock("")
      if (isMissing) {
        root.detectedShortcut = ""
        root.detectedSearchShortcut = ""
        root.detectedDesktopAppsShortcut = ""
        root.detectedIslandShortcuts = ({})
        root.defaultShortcutActive = true
        if (!root.shortcutDraft && !root.editingMulti) {
          root.shortcutDraft = root.editingAll ? ShortcutHelper.DEFAULT_SHORTCUT : ""
        }
        if (root.pendingShortcutOp) {
          const op = root.pendingShortcutOp
          root.savingShortcutOp = op
          root.pendingShortcutOp = null
          Qt.callLater(function() { root.commitShortcutOp("", op) })
        }
      } else if (root.pendingShortcutOp) {
        shortcutOpTimer.stop()
        const failedOp = root.pendingShortcutOp
        root.pendingShortcutOp = null
        if (!failedOp.silent) {
          root.setShortcutStatus(failedOp.scope, strings.t("shortcutReadError"), true)
        }
      }
    }
    onSaved: {
      shortcutOpTimer.stop()
      if (root.savingBindingsRepair) {
        root.savingBindingsRepair = false
        root.detectedShortcut = ShortcutHelper.detectToggleBinding(root.bindingsContent)
        root.detectedSearchShortcut = ShortcutHelper.detectSearchBinding(root.bindingsContent)
        root.detectedDesktopAppsShortcut = ShortcutHelper.detectDesktopAppsBinding(root.bindingsContent)
        root.detectedIslandShortcuts = ShortcutHelper.detectIslandBindings(root.bindingsContent)
        root.defaultShortcutActive = ShortcutHelper.isDefaultToggleActive(root.bindingsContent)
        const insp = ShortcutHelper.inspectManagedBlock(root.bindingsContent)
        root.bindingsInspection = insp
        if (insp.ok && insp.hasBlock && insp.validCount > 0) {
          root.lastGoodBindingsState = insp.validEntries
        }
        root.filesFeedback = root.lastRepairUsedFallback
          ? strings.t("files.bindingsRestored")
          : strings.t("files.bindingsRepaired")
        root.filesFeedbackError = false
        root.lastRepairUsedFallback = false
        Util.execArgv(["hyprctl", "reload"])
        hyprBindsRefreshTimer.restart()
        return
      }
      if (root.savingShortcutOp) {
        const op = root.savingShortcutOp
        root.savingShortcutOp = null
        root.detectedShortcut = ShortcutHelper.detectToggleBinding(root.bindingsContent)
        root.detectedSearchShortcut = ShortcutHelper.detectSearchBinding(root.bindingsContent)
        root.detectedDesktopAppsShortcut = ShortcutHelper.detectDesktopAppsBinding(root.bindingsContent)
        root.detectedIslandShortcuts = ShortcutHelper.detectIslandBindings(root.bindingsContent)
        root.defaultShortcutActive = ShortcutHelper.isDefaultToggleActive(root.bindingsContent)
        const savedInsp = ShortcutHelper.inspectManagedBlock(root.bindingsContent)
        root.bindingsInspection = savedInsp
        if (savedInsp.ok && savedInsp.hasBlock && savedInsp.validCount > 0) {
          root.lastGoodBindingsState = savedInsp.validEntries
        }
        if (op.scope === "search") {
          root.searchShortcutDraft = op.action === "remove" ? "" : op.combo
          if (!op.silent) {
            root.setShortcutStatus(
              "search",
              op.action === "remove" ? strings.t("searchShortcutCleared") : strings.t("shortcutApplied"),
              false
            )
          }
        } else if (op.scope === "desktopApps") {
          root.desktopAppsShortcutDraft = op.action === "remove" ? "" : op.combo
          if (op.action === "remove" && root.cfg.desktopAppsShortcutMode === "timed") {
            root.patchConfig({ desktopAppsShortcutMode: "toggle" })
          }
          if (!op.silent) {
            root.setShortcutStatus(
              "desktopApps",
              op.action === "remove" ? strings.t("desktopAppsShortcutCleared") : strings.t("shortcutApplied"),
              false
            )
          }
        } else {
          if (!root.editingMulti && op.scope === root.selectedIslandId) {
            root.shortcutDraft = op.action === "remove" ? "" : op.combo
          }
          if (!op.silent) {
            root.setShortcutStatus(
              op.scope,
              op.action === "remove" ? strings.t("shortcutCleared") : strings.t("shortcutApplied"),
              false
            )
          }
        }
        Util.execArgv(["hyprctl", "reload"])
        hyprBindsRefreshTimer.restart()
      }
    }
    onSaveFailed: function(error) {
      shortcutOpTimer.stop()
      if (root.savingBindingsRepair) {
        root.savingBindingsRepair = false
        root.lastRepairUsedFallback = false
        root.filesFeedback = strings.t("shortcutWriteError")
        root.filesFeedbackError = true
        return
      }
      if (root.savingShortcutOp) {
        const failedOp = root.savingShortcutOp
        root.savingShortcutOp = null
        if (!failedOp.silent) {
          root.setShortcutStatus(failedOp.scope, strings.t("shortcutWriteError"), true)
        }
      }
    }
    onFileChanged: {
      if (!root.applyingShortcut && !root.savingBindingsRepair) reload()
    }
  }

  Timer {
    id: shortcutOpTimer
    interval: 5000
    repeat: false
    onTriggered: {
      if (root.pendingShortcutOp) {
        const failedOp = root.pendingShortcutOp
        root.pendingShortcutOp = null
        if (!failedOp.silent) {
          root.setShortcutStatus(failedOp.scope, strings.t("shortcutReadError"), true)
        }
      } else if (root.savingShortcutOp) {
        const failedOp = root.savingShortcutOp
        root.savingShortcutOp = null
        if (!failedOp.silent) {
          root.setShortcutStatus(failedOp.scope, strings.t("shortcutWriteError"), true)
        }
      }
    }
  }

  Timer {
    id: hyprBindsRefreshTimer
    interval: 350
    repeat: false
    onTriggered: root.refreshLiveHyprBinds(null)
  }

  Timer {
    id: hyprBindsFinalizeFallback
    interval: 200
    repeat: false
    onTriggered: hyprBindsProc.maybeFinalize(true)
  }

  Process {
    id: hyprBindsProc
    property string collected: ""
    property int exitCode: -1
    property bool streamDone: false
    property bool exitedDone: false
    command: ["hyprctl", "binds", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        hyprBindsProc.collected = String(text || "")
        hyprBindsProc.streamDone = true
        hyprBindsProc.maybeFinalize(false)
      }
    }
    onExited: function(code) {
      hyprBindsProc.exitCode = code
      hyprBindsProc.exitedDone = true
      hyprBindsProc.maybeFinalize(false)
      if (!hyprBindsProc.streamDone) {
        hyprBindsFinalizeFallback.restart()
      }
    }
    function maybeFinalize(force) {
      if (!exitedDone) return
      if (!force && !streamDone && exitCode === 0) return
      hyprBindsFinalizeFallback.stop()
      const op = root.checkingShortcutOp
      root.checkingShortcutOp = null
      const parsed = exitCode === 0
        ? ShortcutHelper.parseHyprlandBindsJson(collected)
        : { ok: false, bindsBySig: ({}) }
      if (parsed.ok) {
        root.liveHyprBinds = parsed.bindsBySig
        root.liveHyprBindsLoaded = true
      }
      if (op) {
        if (!parsed.ok) {
          if (!op.silent) root.setShortcutStatus(op.scope, strings.t("shortcutProbeError"), true)
        } else {
          const conflict = root.liveConflictFor(op.scope, op.combo, op.label, parsed.bindsBySig)
          if (conflict && !ShortcutHelper.isConflictConfirmed(conflict, op.confirmedConflict)) {
            root.pendingConfirmOp = {
              op: {
                scope: op.scope,
                action: op.action,
                combo: op.combo,
                label: op.label,
                silent: op.silent,
                confirmedConflict: null
              },
              conflict: conflict,
              ownerChanged: !!op.confirmedConflict
            }
            shortcutConfirmDialog.selectedIndex = 0
            Qt.callLater(function() { if (root.opened && root.pendingConfirmOp) keyScope.forceActiveFocus() })
          } else {
            root.startWriteShortcutOp(op)
          }
        }
      }
      if (root.queuedCheckOp) {
        const nextOp = root.queuedCheckOp
        root.queuedCheckOp = null
        Qt.callLater(function() { root.refreshLiveHyprBinds(nextOp) })
      }
    }
  }

  function jsonErrorLabel(code, limitLabel) {
    if (code === "parse_error") return strings.t("files.err.parseError")
    if (code === "invalid_root") return strings.t("files.err.invalidRoot")
    if (code === "too_large") return strings.t("files.err.tooLarge").arg(limitLabel)
    if (code === "empty") return strings.t("files.err.empty")
    if (code === "read_error") return strings.t("files.err.readError")
    if (code === "broken_symlink") return strings.t("files.err.brokenSymlink")
    return strings.t("files.err.generic")
  }

  function maybeSyncConfigBackup(serializedText, normCfg) {
    if (!root.studioStorageReady || root.configBackupSymlink || root.configBackupBrokenLink || !serializedText || !normCfg) return
    root.configBackupCfg = normCfg
    root.configBackupAvailable = true
    if (serializedText === root.lastSyncedConfigBackupText) return
    root.lastSyncedConfigBackupText = serializedText
    configBackupWriter.writeText(serializedText, false)
  }

  function maybeSyncPresetsBackup(serializedText, normLib) {
    if (!root.studioStorageReady || root.presetsBackupSymlink || root.presetsBackupBrokenLink || !serializedText || !normLib) return
    root.presetsBackupLibrary = normLib
    root.presetsBackupAvailable = true
    if (serializedText === root.lastSyncedPresetsBackupText) return
    root.lastSyncedPresetsBackupText = serializedText
    presetsBackupWriter.writeText(serializedText, false)
  }

  function copyPathToClipboard(absPath, label) {
    const val = String(absPath || "")
    if (!val) return
    Util.execArgv(["wl-copy", "--", val])
    root.filesFeedback = strings.t("files.copiedPath").arg(String(label || val))
    root.filesFeedbackError = false
    if (root.activeSection === "presets") {
      root.presetsStatus = root.filesFeedback
      root.presetsStatusError = false
    }
  }

  function openFolderPath(folderPath) {
    const val = String(folderPath || "")
    if (!val) return
    Util.execArgv(["xdg-open", val])
  }

  function reloadConfigFile() {
    root.filesFeedback = ""
    root.filesFeedbackError = false
    root.runStudioStorageInit()
  }

  function recoverConfigSymlink(sourceMode) {
    if (!root.configSymlink) return
    const mode = String(sourceMode || "current")
    let sourceCfg = ConfigStore.defaults()
    if (mode === "current" && !root.configLoadFailed && root.configLoaded) {
      sourceCfg = root.cfg
    } else if (mode === "backup" && root.configBackupAvailable && root.configBackupCfg) {
      sourceCfg = root.configBackupCfg
    }
    const ser = ConfigStore.serializeResult(sourceCfg)
    if (!ser.ok) {
      root.configSaveError = strings.t("configSaveTooLargeError")
      return
    }
    root.configSaveError = ""
    root.configLoadFailed = false
    root.configLoadErrorCode = ""
    root.configUsingBackup = false
    root.configSanitized = false
    root.configSanitizedCount = 0
    root.configSanitizedDismissed = false
    root.confirmingConfigBannerReset = false
    root.cfg = ser.config
    root.configLoaded = true
    if (mode === "defaults") root.selectedIslandIds = []
    configWriter.writeText(ser.text, true)
    root.maybeSyncConfigBackup(ser.text, ser.config)
    root.validateSelectedIsland()
  }

  function recoverConfigBackupSymlink() {
    if (!root.configBackupSymlink) return
    if (!root.configLoadFailed && root.configLoaded) {
      const ser = ConfigStore.serializeResult(root.cfg)
      if (ser.ok) {
        root.configBackupCfg = ser.config
        root.configBackupAvailable = true
        root.lastSyncedConfigBackupText = ser.text
        configBackupWriter.writeText(ser.text, true)
        return
      }
    }
    if (detachSymlinkProc.running) return
    detachSymlinkProc.targetKind = "configBackup"
    detachSymlinkProc.command = ConfigStore.buildDetachSymlinkArgv(root.configBackupPath)
    detachSymlinkProc.running = true
  }

  function restoreConfigFromBackup() {
    if (root.configSymlink) {
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.configDisplayPath)
      root.filesFeedbackError = true
      return
    }
    if (!root.configBackupAvailable || !root.configBackupCfg) return
    const ser = ConfigStore.serializeResult(root.configBackupCfg)
    if (!ser.ok) {
      root.configSaveError = strings.t("configSaveTooLargeError")
      return
    }
    root.configSaveError = ""
    root.configLoadFailed = false
    root.configLoadErrorCode = ""
    root.configUsingBackup = false
    root.configSanitized = false
    root.configSanitizedCount = 0
    root.configSanitizedDismissed = false
    root.confirmingConfigBannerReset = false
    root.cfg = ser.config
    root.configLoaded = true
    configWriter.writeText(ser.text, false)
    root.maybeSyncConfigBackup(ser.text, ser.config)
    root.validateSelectedIsland()
    root.filesFeedback = strings.t("files.configRestored")
    root.filesFeedbackError = false
  }

  function cleanSaveConfig() {
    if (root.configLoadFailed || root.configSymlink) return
    if (root.saveConfig(root.cfg)) {
      root.filesFeedback = strings.t("files.configCleaned")
      root.filesFeedbackError = false
    }
  }

  function forceResetConfigDefaults() {
    if (root.configSymlink) {
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.configDisplayPath)
      root.filesFeedbackError = true
      return
    }
    const ser = ConfigStore.serializeResult(ConfigStore.defaults())
    if (!ser.ok) return
    root.configSaveError = ""
    root.configLoadFailed = false
    root.configLoadErrorCode = ""
    root.configUsingBackup = false
    root.configSanitized = false
    root.configSanitizedCount = 0
    root.configSanitizedDismissed = false
    root.confirmingConfigBannerReset = false
    root.cfg = ser.config
    root.configLoaded = true
    root.selectedIslandIds = []
    configWriter.writeText(ser.text, false)
    root.maybeSyncConfigBackup(ser.text, ser.config)
    root.filesFeedback = strings.t("files.configReset")
    root.filesFeedbackError = false
  }

  function reloadPresetsFile() {
    root.filesFeedback = ""
    root.filesFeedbackError = false
    root.runStudioStorageInit()
  }

  function recoverPresetsSymlink(sourceMode) {
    if (!root.presetsSymlink) return
    const mode = String(sourceMode || "current")
    let sourceLib = PresetStore.emptyLibrary()
    if (mode === "current" && !root.presetsLoadFailed && root.presetsLoaded) {
      sourceLib = root.presetsLibrary
    } else if (mode === "backup" && root.presetsBackupAvailable && root.presetsBackupLibrary) {
      sourceLib = root.presetsBackupLibrary
    }
    const ser = PresetStore.serializeLibraryResult(sourceLib, ConfigStore)
    if (!ser.ok) {
      root.presetsStatus = strings.t("presets.errorTooLarge")
      root.presetsStatusError = true
      return
    }
    const normLib = PresetStore.normalizeLibrary(sourceLib, ConfigStore)
    root.presetsLoadFailed = false
    root.presetsLoadErrorCode = ""
    root.presetsUsingBackup = false
    root.presetsSanitized = false
    root.presetsDroppedCount = 0
    root.presetsSanitizedDismissed = false
    root.presetsLibrary = normLib
    root.presetsLoaded = true
    presetsWriter.writeText(ser.text, true)
    root.maybeSyncPresetsBackup(ser.text, normLib)
  }

  function recoverPresetsBackupSymlink() {
    if (!root.presetsBackupSymlink) return
    if (!root.presetsLoadFailed && root.presetsLoaded) {
      const ser = PresetStore.serializeLibraryResult(root.presetsLibrary, ConfigStore)
      if (ser.ok) {
        const normLib = PresetStore.normalizeLibrary(root.presetsLibrary, ConfigStore)
        root.presetsBackupLibrary = normLib
        root.presetsBackupAvailable = true
        root.lastSyncedPresetsBackupText = ser.text
        presetsBackupWriter.writeText(ser.text, true)
        return
      }
    }
    if (detachSymlinkProc.running) return
    detachSymlinkProc.targetKind = "presetsBackup"
    detachSymlinkProc.command = ConfigStore.buildDetachSymlinkArgv(root.presetsBackupPath)
    detachSymlinkProc.running = true
  }

  function restorePresetsFromBackup() {
    if (root.presetsSymlink) {
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.presetsDisplayPath)
      root.filesFeedbackError = true
      root.presetsStatus = root.filesFeedback
      root.presetsStatusError = true
      return
    }
    if (!root.presetsBackupAvailable || !root.presetsBackupLibrary) return
    const ser = PresetStore.serializeLibraryResult(root.presetsBackupLibrary, ConfigStore)
    if (!ser.ok) {
      root.presetsStatus = strings.t("presets.errorTooLarge")
      root.presetsStatusError = true
      return
    }
    root.presetsLoadFailed = false
    root.presetsLoadErrorCode = ""
    root.presetsUsingBackup = false
    root.presetsSanitized = false
    root.presetsDroppedCount = 0
    root.presetsSanitizedDismissed = false
    root.presetsLibrary = PresetStore.normalizeLibrary(root.presetsBackupLibrary, ConfigStore)
    root.presetsLoaded = true
    presetsWriter.writeText(ser.text, false)
    root.maybeSyncPresetsBackup(ser.text, root.presetsLibrary)
    root.presetsStatus = strings.t("files.presetsRestored")
    root.presetsStatusError = false
    root.filesFeedback = root.presetsStatus
    root.filesFeedbackError = false
  }

  function cleanSavePresets() {
    if (root.presetsLoadFailed || root.presetsSymlink) return
    if (root.savePresetsLibrary(root.presetsLibrary)) {
      root.presetsStatus = strings.t("files.presetsCleaned")
      root.presetsStatusError = false
      root.filesFeedback = root.presetsStatus
      root.filesFeedbackError = false
    }
  }

  function forceResetPresetsLibrary() {
    if (root.presetsSymlink) {
      root.filesFeedback = strings.t("files.err.symlinkSaveBlocked").arg(root.presetsDisplayPath)
      root.filesFeedbackError = true
      root.presetsStatus = root.filesFeedback
      root.presetsStatusError = true
      return
    }
    const empty = PresetStore.emptyLibrary()
    const ser = PresetStore.serializeLibraryResult(empty, ConfigStore)
    if (!ser.ok) return
    root.presetsLoadFailed = false
    root.presetsLoadErrorCode = ""
    root.presetsUsingBackup = false
    root.presetsSanitized = false
    root.presetsDroppedCount = 0
    root.presetsSanitizedDismissed = false
    root.presetsLibrary = empty
    root.presetsLoaded = true
    presetsWriter.writeText(ser.text, false)
    root.maybeSyncPresetsBackup(ser.text, empty)
    root.presetsStatus = strings.t("files.presetsReset")
    root.presetsStatusError = false
    root.filesFeedback = root.presetsStatus
    root.filesFeedbackError = false
  }

  function reloadBindingsFile() {
    root.filesFeedback = ""
    root.filesFeedbackError = false
    bindingsFile.reload()
    root.refreshLiveHyprBinds(null)
  }

  function repairBindingsBlock(useLastGood) {
    if (root.applyingShortcut || root.pendingConfirmOp || root.savingBindingsRepair) return
    const fallback = useLastGood ? root.lastGoodBindingsState : null
    const res = ShortcutHelper.repairManagedBlock(root.bindingsContent, fallback)
    if (!res.ok) {
      root.filesFeedback = strings.t("files.bindingsCannotAutoRepair")
      root.filesFeedbackError = true
      return
    }
    if (!res.changed) {
      root.filesFeedback = strings.t("files.bindingsAlreadyClean")
      root.filesFeedbackError = false
      return
    }
    root.savingBindingsRepair = true
    root.lastRepairUsedFallback = !!(useLastGood && fallback)
    root.bindingsContent = res.content
    bindingsFile.setText(res.content)
  }

  function saveConfig(next) {
    if (!root.studioStorageReady || !root.configLoaded || root.configLoadFailed || root.configSymlink || root.configBrokenLink) {
      if (root.configSymlink) {
        root.configSaveError = strings.t("files.err.symlinkSaveBlocked").arg(root.configDisplayPath)
      }
      return false
    }
    const res = ConfigStore.serializeResult(next)
    if (!res.ok) {
      root.configSaveError = strings.t("configSaveTooLargeError")
      return false
    }
    root.configSaveError = ""
    root.configSanitized = false
    root.configSanitizedCount = 0
    root.configSanitizedDismissed = false
    root.cfg = res.config
    configWriter.writeText(res.text, false)
    root.maybeSyncConfigBackup(res.text, res.config)
    return true
  }

  function patchConfig(patch) {
    return root.saveConfig(ConfigStore.withPatch(root.cfg, patch))
  }

  function patchActiveStyle(patch) {
    if (root.editingMulti) {
      return root.saveConfig(ConfigStore.patchIslandsStyle(root.cfg, root.selectedIslandIds, patch))
    }
    return root.saveConfig(ConfigStore.patchIslandStyle(root.cfg, root.selectedIslandId, patch))
  }

  function setMainBarPosition(pos) {
    if (root.shell && typeof root.shell.mutateShellConfig === "function") {
      root.shell.mutateShellConfig(function(config) {
        if (!config || typeof config !== "object") return
        if (!config.bar || typeof config.bar !== "object") config.bar = {}
        config.bar.position = pos
      })
    } else {
      Util.execArgv(["omarchy-bar", "position", pos])
    }
  }

  function patchActivePlacement(patch) {
    const nextPos = patch && patch.position !== undefined ? String(patch.position) : ""
    const nextCfg = root.editingMulti
      ? ConfigStore.updateIslands(root.cfg, root.selectedIslandIds, patch)
      : ConfigStore.updateIsland(root.cfg, root.selectedIslandId, patch)
    if (!root.saveConfig(nextCfg)) return false
    if (nextPos && root.editingIncludesMain) {
      root.setMainBarPosition(nextPos)
    }
    return true
  }

  function switchActiveEdge(newPosition) {
    const nextPos = String(newPosition || "")
    if (!nextPos) return false
    const nextCfg = root.editingMulti
      ? ConfigStore.switchIslandsEdge(root.cfg, root.selectedIslandIds, nextPos, root.barPosition)
      : ConfigStore.switchIslandEdge(root.cfg, root.selectedIslandId, nextPos, root.barPosition)
    if (!root.saveConfig(nextCfg)) return false
    if (root.editingIncludesMain) {
      root.setMainBarPosition(nextPos)
    }
    return true
  }

  function setActiveAnchor(axis, anchorValue) {
    const nextCfg = root.editingMulti
      ? ConfigStore.updateIslandsAnchor(root.cfg, root.selectedIslandIds, axis, anchorValue, root.barPosition)
      : ConfigStore.updateIslandAnchor(root.cfg, root.selectedIslandId, axis, anchorValue, root.barPosition)
    return root.saveConfig(nextCfg)
  }

  function setActiveAnchorPoint(horizontalAnchor, verticalAnchor) {
    const nextCfg = root.editingMulti
      ? ConfigStore.updateIslandsAnchorPoint(root.cfg, root.selectedIslandIds, horizontalAnchor, verticalAnchor, root.barPosition)
      : ConfigStore.updateIslandAnchorPoint(root.cfg, root.selectedIslandId, horizontalAnchor, verticalAnchor, root.barPosition)
    return root.saveConfig(nextCfg)
  }

  function toggleDisplayOnSelectedScope(screenName) {
    const base = root.selectedDisplaysMixed ? [] : root.activeDisplays
    const next = ConfigStore.toggleIslandDisplay(base, screenName)
    root.patchActivePlacement({ displays: next })
  }

  function toggleDesktopAppsDisplay(screenName) {
    const next = ConfigStore.toggleIslandDisplay(root.desktopAppsDisplayList, screenName)
    root.patchConfig({ desktopAppsDisplays: next })
  }

  function createNewIsland() {
    const res = ConfigStore.createIsland(root.cfg, root.barPosition)
    if (!res || !res.island) return
    if (!root.saveConfig(res.cfg)) return
    root.selectSingleScope(res.island.id)
  }

  function deleteSelectedIsland() {
    if (!root.editingExtraIsland) return
    root.clearIslandHighlight()
    const removedId = root.selectedIslandId
    const next = ConfigStore.deleteIsland(root.cfg, removedId)
    if (!root.saveConfig(next)) return
    root.selectSingleScope(next.islands.length > 0 ? "main" : "all")
    if (root.detectedIslandShortcuts && root.detectedIslandShortcuts[removedId]) {
      root.clearIslandShortcut(removedId, true)
    }
  }

  function resetSelectedIslandStyle() {
    if (root.editingAll) return
    const nextCfg = root.editingMulti
      ? ConfigStore.resetIslandsStyle(root.cfg, root.selectedIslandIds)
      : ConfigStore.resetIslandStyle(root.cfg, root.selectedIslandId)
    root.saveConfig(nextCfg)
  }

  function copyStyleFrom(sourceId) {
    if (root.editingAll || !sourceId) return
    if (root.editingSingle && sourceId === root.selectedIslandId) return
    const nextCfg = root.editingMulti
      ? ConfigStore.copyStyleToIslands(root.cfg, sourceId, root.selectedIslandIds, root.barPosition)
      : ConfigStore.copyIslandStyle(root.cfg, sourceId, root.selectedIslandId, root.barPosition)
    root.saveConfig(nextCfg)
  }

  function setSelectedIslandVisibility(mode) {
    if (root.editingAll) {
      root.setVisibilityMode(mode)
      return
    }
    const saved = root.editingMulti
      ? root.patchActivePlacement({ visibilityOverride: mode })
      : (root.editingMain
        ? root.patchConfig({ mainVisibilityOverride: mode })
        : root.patchActivePlacement({ visibilityOverride: mode }))
    if (saved && (mode === "always" || mode === "manual" || mode === "hover")) {
      Util.execArgv(["omarchy", "toggle", "bar", "off"])
    }
  }

  function widgetCountForIsland(islandId) {
    const id = String(islandId || "main")
    let count = 0
    const list = Array.isArray(root.shellLayoutWidgets) ? root.shellLayoutWidgets : []
    for (let i = 0; i < list.length; i++) {
      if (ConfigStore.ownerIslandOfWidget(root.cfg, list[i].stableId) === id) count++
    }
    if (root.cfg.dockEnabled && root.cfg.dockIslandId === id) count++
    if (root.cfg.searchEnabled && root.cfg.searchIslandId === id) count++
    return count
  }

  function toggleWidgetOnSelectedIsland(stableId) {
    if (!root.editingSingle || !stableId) return
    const owner = ConfigStore.ownerIslandOfWidget(root.cfg, stableId)
    if (root.editingMain) {
      if (owner !== "main") {
        root.saveConfig(ConfigStore.assignWidgetToIsland(root.cfg, stableId, "main"))
      }
      return
    }
    const dest = owner === root.selectedIslandId ? "main" : root.selectedIslandId
    root.saveConfig(ConfigStore.assignWidgetToIsland(root.cfg, stableId, dest))
  }

  function setDockIsland(islandId) {
    root.saveConfig(ConfigStore.assignDockToIsland(root.cfg, islandId))
  }

  function setSearchIsland(islandId) {
    root.saveConfig(ConfigStore.assignSearchToIsland(root.cfg, islandId))
  }

  function setSettingsWidgetInBar(show) {
    const nextShow = !!show
    root.settingsWidgetInBar = nextShow
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    root.shell.mutateShellConfig(function(config) {
      if (!config || typeof config !== "object") return
      if (!config.bar || typeof config.bar !== "object") config.bar = {}
      if (!config.bar.layout || typeof config.bar.layout !== "object") config.bar.layout = {}
      const sections = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
      if (nextShow) {
        for (let i = 0; i < sections.length; i++) {
          const entries = config.bar.layout[sections[i]]
          if (!Array.isArray(entries)) continue
          for (let j = 0; j < entries.length; j++) {
            const entry = entries[j]
            const id = typeof entry === "string" ? entry : (entry && typeof entry === "object" ? String(entry.id || "") : "")
            if (id === ConfigStore.PLUGIN_ID) return
          }
        }
        if (!Array.isArray(config.bar.layout.right)) config.bar.layout.right = []
        config.bar.layout.right.push({ id: ConfigStore.PLUGIN_ID })
        return
      }
      for (let i = 0; i < sections.length; i++) {
        const entries = config.bar.layout[sections[i]]
        if (!Array.isArray(entries)) continue
        config.bar.layout[sections[i]] = entries.filter(function(entry) {
          const id = typeof entry === "string" ? entry : (entry && typeof entry === "object" ? String(entry.id || "") : "")
          return id !== ConfigStore.PLUGIN_ID
        })
      }
    })
  }

  function setDockIntegration(enabled) {
    const nextEnabled = !!enabled
    if (nextEnabled) {
      const curVis = ConfigStore.normalizeStandaloneDockVisibility(root.shellDockVisibility)
      const shouldHide = curVis !== "off"
      if (!root.patchConfig({
        dockEnabled: true,
        standaloneDockVisibility: curVis,
        standaloneDockManaged: shouldHide
      })) return
      if (shouldHide) {
        root.shellDockVisibility = "off"
        Util.execArgv(["omarchy-dock", "visibility", "off"])
      }
      return
    }
    const restoreVis = ConfigStore.standaloneDockRestoreTarget(root.cfg)
    if (!root.patchConfig({
      dockEnabled: false,
      standaloneDockManaged: false
    })) return
    if (restoreVis && root.shellDockVisibility === "off") {
      root.shellDockVisibility = restoreVis
      Util.execArgv(["omarchy-dock", "visibility", restoreVis])
    }
  }

  function resetDefaults() {
    const wasEnabled = root.cfg.dockEnabled
    const restoreVis = ConfigStore.standaloneDockRestoreTarget(root.cfg)
    const savedStandalone = root.cfg.standaloneDockVisibility
    const wasSeeded = root.cfg.settingsWidgetSeeded
    const next = ConfigStore.withPatch(ConfigStore.defaults(), {
      standaloneDockVisibility: savedStandalone,
      standaloneDockManaged: false,
      settingsWidgetSeeded: wasSeeded
    })
    if (!root.saveConfig(next)) return
    root.selectedIslandIds = []
    if (wasEnabled && !next.dockEnabled && restoreVis && root.shellDockVisibility === "off") {
      root.shellDockVisibility = restoreVis
      Util.execArgv(["omarchy-dock", "visibility", restoreVis])
    }
  }

  function setVisibilityMode(mode) {
    if (!root.saveConfig(ConfigStore.updateIsland(root.cfg, "all", { visibilityMode: mode }))) return
    // Ensure bar-off is cleared when entering always, manual, or hover mode so
    // the bar or edge hover sensor becomes active right away.
    if (mode === "always" || mode === "manual" || mode === "hover") {
      Util.execArgv(["omarchy", "toggle", "bar", "off"])
    }
  }

  function savePresetsLibrary(nextLib) {
    if (!root.studioStorageReady || !root.presetsLoaded || root.presetsLoadFailed || root.presetsSymlink || root.presetsBrokenLink) {
      if (root.presetsSymlink) {
        root.presetsStatus = strings.t("files.err.symlinkSaveBlocked").arg(root.presetsDisplayPath)
        root.presetsStatusError = true
      }
      return false
    }
    const ser = PresetStore.serializeLibraryResult(nextLib, ConfigStore)
    if (!ser.ok) {
      root.presetsStatus = strings.t("presets.errorTooLarge")
      root.presetsStatusError = true
      return false
    }
    const normLib = PresetStore.normalizeLibrary(nextLib, ConfigStore)
    root.presetsSanitized = false
    root.presetsDroppedCount = 0
    root.presetsSanitizedDismissed = false
    root.presetsLibrary = normLib
    presetsWriter.writeText(ser.text, false)
    root.maybeSyncPresetsBackup(ser.text, normLib)
    return true
  }

  function saveNewPreset(name, categories, scopeMode, islandIds) {
    if (root.presetsLoadFailed) return
    const cleanName = PresetStore.normalizePresetName(name, "")
    if (!cleanName) {
      root.presetsStatus = strings.t("presets.errorInvalidName")
      root.presetsStatusError = true
      return
    }
    const captured = PresetStore.capturePreset(root.cfg, {
      name: cleanName,
      categories: categories,
      scopeMode: scopeMode,
      islandIds: islandIds,
      barPosition: root.barPosition,
      existingPresets: root.presetsLibrary ? root.presetsLibrary.presets : []
    }, ConfigStore)
    if (!captured) return
    const up = PresetStore.upsertPreset(root.presetsLibrary, captured, ConfigStore)
    if (!up.ok) {
      if (up.error === "limit_reached") {
        root.presetsStatus = strings.t("presets.errorLimitReached").arg(PresetStore.MAX_PRESETS)
        root.presetsStatusError = true
      }
      return
    }
    if (root.savePresetsLibrary(up.library)) {
      root.presetsStatus = strings.t("presets.statusSaved").arg(captured.name)
      root.presetsStatusError = false
    }
  }

  function overwriteExistingPreset(preset) {
    if (!preset || preset.builtin || root.presetsLoadFailed) return
    const captured = PresetStore.capturePreset(root.cfg, {
      id: preset.id,
      name: preset.name,
      createdAt: preset.createdAt,
      categories: preset.categories,
      scopeMode: preset.scopeMode,
      islandIds: preset.islandIds,
      barPosition: root.barPosition,
      existingPresets: root.presetsLibrary ? root.presetsLibrary.presets : []
    }, ConfigStore)
    if (!captured) {
      const missing = PresetStore.findMissingOriginalTargets(root.cfg, preset, ConfigStore)
      if (missing.length > 0) {
        root.presetsStatus = strings.t("presets.errorMissingTarget").arg(missing.join(", "))
        root.presetsStatusError = true
      }
      return
    }
    const up = PresetStore.upsertPreset(root.presetsLibrary, captured, ConfigStore)
    if (!up.ok) return
    if (root.savePresetsLibrary(up.library)) {
      root.presetsStatus = strings.t("presets.statusUpdated").arg(captured.name)
      root.presetsStatusError = false
    }
  }

  function renameExistingPreset(presetId, nextName) {
    if (root.presetsLoadFailed) return
    const clean = PresetStore.normalizePresetName(nextName, "")
    if (!clean) {
      root.presetsStatus = strings.t("presets.errorInvalidName")
      root.presetsStatusError = true
      return
    }
    const res = PresetStore.renamePreset(root.presetsLibrary, presetId, clean, new Date().toISOString(), ConfigStore)
    if (!res.ok) return
    if (root.savePresetsLibrary(res.library)) {
      root.presetsStatus = strings.t("presets.statusRenamed").arg(clean)
      root.presetsStatusError = false
    }
  }

  function deleteExistingPreset(presetId, presetName) {
    if (root.presetsLoadFailed) return
    const res = PresetStore.deletePreset(root.presetsLibrary, presetId, ConfigStore)
    if (!res.ok) return
    if (root.savePresetsLibrary(res.library)) {
      root.presetsStatus = strings.t("presets.statusDeleted").arg(String(presetName || ""))
      root.presetsStatusError = false
    }
  }

  function planDockTransitionAfterPreset(prevCfg, nextCfg) {
    if (!prevCfg || !nextCfg) return { cfg: nextCfg, nextShellVis: "", command: null }
    if (!prevCfg.dockEnabled && nextCfg.dockEnabled) {
      const curVis = ConfigStore.normalizeStandaloneDockVisibility(root.shellDockVisibility)
      const shouldHide = curVis !== "off"
      return {
        cfg: ConfigStore.withPatch(nextCfg, {
          standaloneDockVisibility: curVis,
          standaloneDockManaged: shouldHide
        }),
        nextShellVis: shouldHide ? "off" : "",
        command: shouldHide ? ["omarchy-dock", "visibility", "off"] : null
      }
    }
    if (prevCfg.dockEnabled && !nextCfg.dockEnabled) {
      const restoreVis = ConfigStore.standaloneDockRestoreTarget(prevCfg)
      const shouldRestore = !!(restoreVis && root.shellDockVisibility === "off")
      return {
        cfg: ConfigStore.withPatch(nextCfg, {
          standaloneDockManaged: false
        }),
        nextShellVis: shouldRestore ? restoreVis : "",
        command: shouldRestore ? ["omarchy-dock", "visibility", restoreVis] : null
      }
    }
    return { cfg: nextCfg, nextShellVis: "", command: null }
  }

  function applyStudioPreset(preset, categories, targetMode, targetIslandId, sourceIslandId) {
    if (!preset) return
    const prevCfg = ConfigStore.normalize(root.cfg)
    const prevBarPosition = root.barPosition
    const res = PresetStore.applyPreset(prevCfg, preset, {
      categories: categories,
      targetMode: targetMode,
      targetIslandId: targetIslandId,
      sourceIslandId: sourceIslandId
    }, ConfigStore)
    if (!res.ok) {
      if (res.error === "no_matching_targets" && res.missingTargets.length > 0) {
        root.presetsStatus = strings.t("presets.errorMissingTarget").arg(res.missingTargets.join(", "))
        root.presetsStatusError = true
      }
      return
    }
    const dockPlan = root.planDockTransitionAfterPreset(prevCfg, res.cfg)
    if (!root.saveConfig(dockPlan.cfg)) {
      root.presetsStatus = strings.t("configSaveTooLargeError")
      root.presetsStatusError = true
      return
    }
    if (dockPlan.nextShellVis) root.shellDockVisibility = dockPlan.nextShellVis
    if (dockPlan.command) Util.execArgv(dockPlan.command)
    root.lastPresetUndo = {
      cfg: prevCfg,
      barPosition: prevBarPosition,
      presetName: String(preset.name || "")
    }
    root.validateSelectedIsland()
    if (res.barPosition && res.barPosition !== prevBarPosition) {
      root.setMainBarPosition(res.barPosition)
    }
    if (PresetStore.hasCategory(res.appliedCategories, "barBehavior")) {
      const vis = dockPlan.cfg.visibilityMode
      if (vis === "always" || vis === "manual" || vis === "hover") {
        Util.execArgv(["omarchy", "toggle", "bar", "off"])
      }
    }
    if (res.missingTargets && res.missingTargets.length > 0) {
      root.presetsStatus = strings.t("presets.statusAppliedPartialMissing")
        .arg(String(preset.name || ""))
        .arg(res.missingTargets.join(", "))
      root.presetsStatusError = false
    } else {
      root.presetsStatus = strings.t("presets.statusApplied").arg(String(preset.name || ""))
      root.presetsStatusError = false
    }
  }

  function undoLastPresetLoad() {
    if (!root.lastPresetUndo || !root.lastPresetUndo.cfg) return
    const snap = root.lastPresetUndo
    const prevCfg = ConfigStore.normalize(root.cfg)
    const restoredBase = ConfigStore.withPatch(snap.cfg, {
      standaloneDockVisibility: prevCfg.standaloneDockVisibility,
      standaloneDockManaged: prevCfg.standaloneDockManaged,
      settingsWidgetSeeded: prevCfg.settingsWidgetSeeded,
      desktopAppsOrder: Array.isArray(prevCfg.desktopAppsOrder) ? prevCfg.desktopAppsOrder.slice() : []
    })
    const dockPlan = root.planDockTransitionAfterPreset(prevCfg, restoredBase)
    if (!root.saveConfig(dockPlan.cfg)) {
      root.presetsStatus = strings.t("configSaveTooLargeError")
      root.presetsStatusError = true
      return
    }
    root.lastPresetUndo = null
    if (dockPlan.nextShellVis) root.shellDockVisibility = dockPlan.nextShellVis
    if (dockPlan.command) Util.execArgv(dockPlan.command)
    root.validateSelectedIsland()
    if (snap.barPosition && snap.barPosition !== root.barPosition) {
      root.setMainBarPosition(snap.barPosition)
    }
    root.presetsStatus = strings.t("presets.undone")
    root.presetsStatusError = false
  }

  function keyNameFromEvent(event) {
    const k = event.key
    if (k === Qt.Key_Super_L || k === Qt.Key_Super_R || k === Qt.Key_Meta
        || k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_AltGr) {
      return ""
    }
    if (k === Qt.Key_Space) return "SPACE"
    if (k === Qt.Key_Tab) return "TAB"
    if (k === Qt.Key_Return || k === Qt.Key_Enter) return "RETURN"
    if (k === Qt.Key_Backspace) return "BACKSPACE"
    if (k === Qt.Key_QuoteLeft || k === Qt.Key_AsciiTilde) return "GRAVE"
    if (k === Qt.Key_Slash) return "SLASH"
    if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + String(k - Qt.Key_F1 + 1)
    if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k)
    if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k)
    return ""
  }

  function captureShortcutEvent(event) {
    if (!root.recordingShortcut && !root.recordingSearchShortcut && !root.recordingDesktopAppsShortcut) return false
    const forSearch = root.recordingSearchShortcut
    const forDesktopApps = root.recordingDesktopAppsShortcut
    if (event.key === Qt.Key_Escape) {
      root.recordingShortcut = false
      root.recordingSearchShortcut = false
      root.recordingDesktopAppsShortcut = false
      event.accepted = true
      return true
    }
    const keyName = root.keyNameFromEvent(event)
    if (!keyName) {
      event.accepted = true
      return true
    }
    const parts = []
    if (event.modifiers & Qt.MetaModifier) parts.push("SUPER")
    if (event.modifiers & Qt.ControlModifier) parts.push("CTRL")
    if (event.modifiers & Qt.AltModifier) parts.push("ALT")
    if (event.modifiers & Qt.ShiftModifier) parts.push("SHIFT")
    parts.push(keyName)
    const combo = ShortcutHelper.sanitizeCombo(parts.join(" + "))
    root.recordingShortcut = false
    root.recordingSearchShortcut = false
    root.recordingDesktopAppsShortcut = false
    if (forSearch) {
      if (combo) {
        root.searchShortcutDraft = combo
        root.searchShortcutStatus = ""
        root.searchShortcutStatusError = false
      } else {
        root.searchShortcutStatusError = true
        root.searchShortcutStatus = strings.t("shortcutInvalid")
      }
    } else if (forDesktopApps) {
      if (combo) {
        root.desktopAppsShortcutDraft = combo
        root.desktopAppsShortcutStatus = ""
        root.desktopAppsShortcutStatusError = false
      } else {
        root.desktopAppsShortcutStatusError = true
        root.desktopAppsShortcutStatus = strings.t("shortcutInvalid")
      }
    } else {
      if (combo) {
        root.shortcutDraft = combo
        root.shortcutStatus = ""
        root.shortcutStatusError = false
      } else {
        root.shortcutStatusError = true
        root.shortcutStatus = strings.t("shortcutInvalid")
      }
    }
    event.accepted = true
    return true
  }

  function setShortcutStatus(scope, msg, isError) {
    if (scope === "search") {
      root.searchShortcutStatusError = !!isError
      root.searchShortcutStatus = String(msg || "")
    } else if (scope === "desktopApps") {
      root.desktopAppsShortcutStatusError = !!isError
      root.desktopAppsShortcutStatus = String(msg || "")
    } else {
      root.shortcutStatusError = !!isError
      root.shortcutStatus = String(msg || "")
    }
  }

  function pluginOwnersBySigExcluding(excludeScope) {
    const owners = ({})
    if (excludeScope !== "all" && root.effectiveGlobalShortcut) {
      const gSpec = ShortcutHelper.comboToSpec(root.effectiveGlobalShortcut)
      if (gSpec) owners[gSpec.sig] = strings.t("shortcutTargetGlobal")
    }
    if (excludeScope !== "search" && root.detectedSearchShortcut) {
      const sSpec = ShortcutHelper.comboToSpec(root.detectedSearchShortcut)
      if (sSpec) owners[sSpec.sig] = strings.t("section.search")
    }
    if (excludeScope !== "desktopApps" && root.detectedDesktopAppsShortcut) {
      const dSpec = ShortcutHelper.comboToSpec(root.detectedDesktopAppsShortcut)
      if (dSpec) owners[dSpec.sig] = strings.t("shortcutTargetDesktopApps")
    }
    const map = root.detectedIslandShortcuts || ({})
    for (const id in map) {
      if (id === excludeScope) continue
      const iSpec = ShortcutHelper.comboToSpec(map[id])
      if (!iSpec) continue
      const name = id === "main"
        ? (root.cfg.mainName || strings.t("islandMain"))
        : (function() {
            const isl = ConfigStore.findIsland(root.cfg, id)
            return isl ? isl.name : id
          })()
      owners[iSpec.sig] = strings.t("shortcutTargetIsland").arg(name)
    }
    return owners
  }

  function currentOwnComboForScope(scope) {
    if (scope === "all") return root.effectiveGlobalShortcut
    if (scope === "search") return root.detectedSearchShortcut
    if (scope === "desktopApps") return root.detectedDesktopAppsShortcut
    return String((root.detectedIslandShortcuts && root.detectedIslandShortcuts[scope]) || "")
  }

  function ownActionNamesForScope(scope, label) {
    if (scope === "all") return ["Toggle Bar", "Toggle top bar"]
    if (scope === "search") return ["Search Bar"]
    if (scope === "desktopApps") return ["Toggle App Grid"]
    const names = ["Toggle Bar Island"]
    if (label) names.push("Toggle " + label)
    return names
  }

  function targetActionLabelForScope(scope, label) {
    if (scope === "all") return strings.t("shortcutTargetGlobal")
    if (scope === "search") return strings.t("section.search")
    if (scope === "desktopApps") return strings.t("shortcutTargetDesktopApps")
    return label ? strings.t("shortcutTargetIsland").arg(label) : strings.t("shortcutTargetIslandFallback")
  }

  function ownCommandForScope(scope) {
    if (scope === "all") return "omarchy toggle bar"
    if (scope === "search") return ShortcutHelper.searchToggleCommand()
    if (scope === "desktopApps") return ShortcutHelper.desktopAppsToggleCommand()
    return ShortcutHelper.islandToggleCommand(scope)
  }

  function liveConflictFor(scope, rawCombo, label, bindsMap) {
    return ShortcutHelper.findLiveBindingConflict(bindsMap || root.liveHyprBinds, rawCombo, {
      currentOwnCombo: root.currentOwnComboForScope(scope),
      ownActionNames: root.ownActionNamesForScope(scope, label),
      ownCommand: root.ownCommandForScope(scope),
      pluginOwnersBySig: root.pluginOwnersBySigExcluding(scope)
    })
  }

  function refreshLiveHyprBinds(checkOp) {
    if (checkOp) {
      if (hyprBindsProc.running) {
        root.queuedCheckOp = checkOp
        return
      }
      root.checkingShortcutOp = checkOp
    } else if (hyprBindsProc.running) {
      return
    }
    hyprBindsProc.collected = ""
    hyprBindsProc.exitCode = -1
    hyprBindsProc.streamDone = false
    hyprBindsProc.exitedDone = false
    hyprBindsProc.running = true
  }

  function startWriteShortcutOp(op) {
    if (!op) return
    root.pendingShortcutOp = op
    root.bindingsLoadState = "loading"
    shortcutOpTimer.restart()
    bindingsFile.reload()
  }

  function cancelShortcutConfirm() {
    const pending = root.pendingConfirmOp
    root.pendingConfirmOp = null
    if (pending && pending.op && pending.conflict) {
      root.setShortcutStatus(
        pending.op.scope,
        strings.t("shortcutPreserved").arg(pending.conflict.combo).arg(pending.conflict.summary),
        false
      )
    }
    Qt.callLater(function() { if (root.opened) keyScope.forceActiveFocus() })
  }

  function confirmShortcutReplace() {
    const pending = root.pendingConfirmOp
    root.pendingConfirmOp = null
    Qt.callLater(function() { if (root.opened) keyScope.forceActiveFocus() })
    if (!pending || !pending.op || !pending.conflict) return
    const recheckOp = {
      scope: pending.op.scope,
      action: pending.op.action,
      combo: pending.op.combo,
      label: pending.op.label,
      silent: pending.op.silent,
      confirmedConflict: pending.conflict
    }
    // Recheck live Hyprland bindings before writing so any new or changed owner
    // that appeared while the dialog was open triggers a fresh confirmation.
    root.refreshLiveHyprBinds(recheckOp)
  }

  function commitShortcutOp(existingText, op) {
    if (!op) return
    let res = null
    if (op.scope === "all") {
      res = ShortcutHelper.applyToggleBinding(existingText, op.combo)
    } else if (op.scope === "search") {
      res = op.action === "remove"
        ? ShortcutHelper.removeSearchToggleBinding(existingText)
        : ShortcutHelper.applySearchToggleBinding(existingText, op.combo)
    } else if (op.scope === "desktopApps") {
      res = op.action === "remove"
        ? ShortcutHelper.removeDesktopAppsToggleBinding(existingText)
        : ShortcutHelper.applyDesktopAppsToggleBinding(existingText, op.combo)
    } else if (op.action === "remove") {
      res = ShortcutHelper.removeIslandToggleBinding(existingText, op.scope)
    } else {
      res = ShortcutHelper.applyIslandToggleBinding(existingText, op.scope, op.combo, op.label)
    }
    if (!res || !res.ok) {
      shortcutOpTimer.stop()
      root.savingShortcutOp = null
      if (!op.silent) {
        const msg = (res && res.error === "ambiguous_markers")
          ? strings.t("shortcutAmbiguousMarkers")
          : strings.t("shortcutInvalid")
        root.setShortcutStatus(op.scope, msg, true)
      }
      return
    }
    root.bindingsContent = res.content
    if (res.content === existingText) {
      shortcutOpTimer.stop()
      root.savingShortcutOp = null
      root.detectedShortcut = ShortcutHelper.detectToggleBinding(res.content)
      root.detectedSearchShortcut = ShortcutHelper.detectSearchBinding(res.content)
      root.detectedDesktopAppsShortcut = ShortcutHelper.detectDesktopAppsBinding(res.content)
      root.detectedIslandShortcuts = ShortcutHelper.detectIslandBindings(res.content)
      root.defaultShortcutActive = ShortcutHelper.isDefaultToggleActive(res.content)
      root.bindingsInspection = ShortcutHelper.inspectManagedBlock(res.content)
      if (op.scope === "search") {
        root.searchShortcutDraft = op.action === "remove" ? "" : op.combo
        if (!op.silent) {
          root.setShortcutStatus(
            "search",
            op.action === "remove" ? strings.t("searchShortcutCleared") : strings.t("shortcutApplied"),
            false
          )
        }
      } else if (op.scope === "desktopApps") {
        root.desktopAppsShortcutDraft = op.action === "remove" ? "" : op.combo
        if (op.action === "remove" && root.cfg.desktopAppsShortcutMode === "timed") {
          root.patchConfig({ desktopAppsShortcutMode: "toggle" })
        }
        if (!op.silent) {
          root.setShortcutStatus(
            "desktopApps",
            op.action === "remove" ? strings.t("desktopAppsShortcutCleared") : strings.t("shortcutApplied"),
            false
          )
        }
      } else {
        if (!root.editingMulti && op.scope === root.selectedIslandId) {
          root.shortcutDraft = op.action === "remove" ? "" : op.combo
        }
        if (!op.silent) {
          root.setShortcutStatus(
            op.scope,
            op.action === "remove" ? strings.t("shortcutCleared") : strings.t("shortcutApplied"),
            false
          )
        }
      }
      Util.execArgv(["hyprctl", "reload"])
      hyprBindsRefreshTimer.restart()
      return
    }
    root.savingShortcutOp = op
    shortcutOpTimer.restart()
    bindingsFile.setText(res.content)
  }

  function applySearchShortcut(rawCombo) {
    if (root.applyingShortcut || root.pendingConfirmOp) return
    const clean = ShortcutHelper.sanitizeCombo(rawCombo)
    if (!clean) {
      root.setShortcutStatus("search", strings.t("shortcutInvalid"), true)
      return
    }
    root.setShortcutStatus("search", "", false)
    root.refreshLiveHyprBinds({
      scope: "search",
      action: "set",
      combo: clean,
      label: "",
      silent: false,
      confirmedConflict: null
    })
  }

  function clearSearchShortcut() {
    if (root.applyingShortcut || root.pendingConfirmOp) return
    root.setShortcutStatus("search", "", false)
    root.startWriteShortcutOp({
      scope: "search",
      action: "remove",
      combo: "",
      label: "",
      silent: false
    })
  }

  function applyDesktopAppsShortcut(rawCombo) {
    if (root.applyingShortcut || root.pendingConfirmOp) return
    const clean = ShortcutHelper.sanitizeCombo(rawCombo)
    if (!clean) {
      root.setShortcutStatus("desktopApps", strings.t("shortcutInvalid"), true)
      return
    }
    root.setShortcutStatus("desktopApps", "", false)
    root.refreshLiveHyprBinds({
      scope: "desktopApps",
      action: "set",
      combo: clean,
      label: "",
      silent: false,
      confirmedConflict: null
    })
  }

  function clearDesktopAppsShortcut() {
    if (root.applyingShortcut || root.pendingConfirmOp) return
    root.setShortcutStatus("desktopApps", "", false)
    root.startWriteShortcutOp({
      scope: "desktopApps",
      action: "remove",
      combo: "",
      label: "",
      silent: false
    })
  }

  function applyShortcut(rawCombo) {
    if (root.applyingShortcut || root.pendingConfirmOp || root.editingMulti) return
    const clean = ShortcutHelper.sanitizeCombo(rawCombo)
    if (!clean) {
      root.setShortcutStatus(root.selectedIslandId, strings.t("shortcutInvalid"), true)
      return
    }
    root.setShortcutStatus(root.selectedIslandId, "", false)
    root.refreshLiveHyprBinds({
      scope: root.selectedIslandId,
      action: "set",
      combo: clean,
      label: root.editingAll ? "" : (root.activeCfg.islandName || strings.t("islandMain")),
      silent: false,
      confirmedConflict: null
    })
  }

  function clearIslandShortcut(islandId, silent) {
    if (root.applyingShortcut || root.pendingConfirmOp) return
    if (!islandId && root.editingMulti) return
    const targetId = String(islandId || root.selectedIslandId)
    if (!targetId || targetId === "all") return
    if (!silent) {
      root.setShortcutStatus(targetId, "", false)
    }
    root.startWriteShortcutOp({
      scope: targetId,
      action: "remove",
      combo: "",
      label: "",
      silent: !!silent
    })
  }

  Process {
    id: imagePickerProc
    property string pickedLine: ""
    property int exitCode: -1
    property bool streamDone: false
    property bool exitedDone: false
    command: [
      "omarchy-file-select",
      "--title", strings.t("backgroundImagePickerTitle"),
      "--extensions", "png jpg jpeg webp bmp gif svg"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        const lines = String(text || "").split(/\r?\n/)
        let chosen = ""
        for (let i = 0; i < lines.length; i++) {
          const trimmed = lines[i].trim()
          if (trimmed.length > 0) {
            chosen = trimmed
            break
          }
        }
        imagePickerProc.pickedLine = chosen
        imagePickerProc.streamDone = true
        imagePickerProc.maybeFinalize()
      }
    }
    onExited: function(code) {
      imagePickerProc.exitCode = code
      imagePickerProc.exitedDone = true
      imagePickerProc.maybeFinalize()
      if (!imagePickerProc.streamDone) {
        imagePickerFinalizeFallback.restart()
      }
    }
    function maybeFinalize() {
      if (!exitedDone) return
      if (!streamDone && exitCode === 0) return
      imagePickerFinalizeFallback.stop()
      root.pickingImage = false
      if (exitCode === 0 && pickedLine.length > 0) {
        const normalized = ConfigStore.normalizeImagePath(pickedLine)
        if (normalized) {
          root.imagePickerError = ""
          root.patchActiveStyle({ backgroundImage: normalized })
        } else {
          root.imagePickerError = strings.t("backgroundImageInvalidPath")
        }
      } else if (exitCode !== 0 && exitCode !== 1) {
        root.imagePickerError = strings.t("backgroundImagePickerError")
      }
      if (root.opened) {
        Qt.callLater(function() { if (root.opened) keyScope.forceActiveFocus() })
      }
    }
  }

  Timer {
    id: imagePickerFinalizeFallback
    interval: 150
    repeat: false
    onTriggered: {
      imagePickerProc.streamDone = true
      imagePickerProc.maybeFinalize()
    }
  }

  function pickBackgroundImage() {
    if (imagePickerProc.running) return
    root.imagePickerError = ""
    imagePickerProc.pickedLine = ""
    imagePickerProc.exitCode = -1
    imagePickerProc.streamDone = false
    imagePickerProc.exitedDone = false
    root.pickingImage = true
    imagePickerProc.running = true
  }

  function commitBackgroundImagePath(rawText) {
    const trimmed = String(rawText || "").trim()
    if (!trimmed) {
      root.imagePickerError = ""
      root.patchActiveStyle({ backgroundImage: "" })
      return
    }
    const normalized = ConfigStore.normalizeImagePath(trimmed)
    if (!normalized) {
      root.imagePickerError = strings.t("backgroundImageInvalidPath")
      return
    }
    root.imagePickerError = ""
    root.patchActiveStyle({ backgroundImage: normalized })
  }

  property bool previewUsedGlobalToggle: false

  function previewAnimation() {
    if (root.previewingHide) return
    root.previewingHide = true
    if (!root.editingAll) {
      root.previewUsedGlobalToggle = false
      Util.execArgv(["omarchy-shell", ConfigStore.PLUGIN_ID, "previewIsland", root.selectedScopeTargetSpec])
      previewRestoreTimer.restart()
      return
    }
    root.previewUsedGlobalToggle = true
    Util.execArgv(["omarchy", "toggle", "bar"])
    previewRestoreTimer.restart()
  }

  Timer {
    id: previewRestoreTimer
    interval: Math.max(450, Number(root.activeCfg.slideDuration || 200) + 420)
    repeat: false
    onTriggered: {
      if (root.previewUsedGlobalToggle) Util.execArgv(["omarchy", "toggle", "bar"])
      root.previewUsedGlobalToggle = false
      root.previewingHide = false
    }
  }

  function selectSection(sectionId) {
    const next = String(sectionId || "styling")
    root.activeSlider = null
    root.recordingShortcut = false
    root.recordingSearchShortcut = false
    root.recordingDesktopAppsShortcut = false
    if (root.activeSection !== next) {
      root.activeSection = next
    }
    bodyScroll.contentY = 0
  }

  function open(payloadJson) {
    root.pendingSelectedIsland = ""
    if (payloadJson) {
      try {
        const parsed = typeof payloadJson === "string" ? JSON.parse(payloadJson) : payloadJson
        if (parsed && typeof parsed.island === "string" && parsed.island.length > 0) {
          root.pendingSelectedIsland = parsed.island
          if (parsed.island === "all") {
            root.selectedIslandIds = []
          } else {
            const parsedIds = ConfigStore.normalizeTargetIds(root.cfg, parsed.island.split(","))
            if (parsedIds.length > 0) root.selectedIslandIds = parsedIds
          }
          if (root.activeSection !== "islands" && root.activeSection !== "styling" && root.activeSection !== "behavior") {
            root.activeSection = "styling"
          }
        }
      } catch (e) {}
    }
    root.runStudioStorageInit()
    shellConfigFile.reload()
    bindingsFile.reload()
    root.refreshLiveHyprBinds(null)
    root.activeSlider = null
    root.pendingConfirmOp = null
    root.confirmingConfigBannerReset = false
    root.filesFeedback = ""
    root.filesFeedbackError = false
    root.shortcutStatus = ""
    root.shortcutStatusError = false
    root.searchShortcutStatus = ""
    root.searchShortcutStatusError = false
    root.desktopAppsShortcutStatus = ""
    root.desktopAppsShortcutStatusError = false
    root.presetsStatus = ""
    root.presetsStatusError = false
    root.configSaveError = ""
    root.imagePickerError = ""
    bodyScroll.contentY = 0
    root.opened = true
    Qt.callLater(function() {
      if (root.opened) keyScope.forceActiveFocus()
    })
  }

  property string hoveredIslandPillId: ""
  property string sentHighlightIslandId: ""

  function setHoveredIslandPill(islandId, isHovered) {
    if (!root.opened) return
    const id = String(islandId || "")
    if (isHovered) {
      root.hoveredIslandPillId = id
      highlightLeaveTimer.stop()
      root.flushIslandHighlight(id)
    } else if (root.hoveredIslandPillId === id) {
      root.hoveredIslandPillId = ""
      highlightLeaveTimer.restart()
    }
  }

  function clearIslandHighlight() {
    highlightLeaveTimer.stop()
    root.hoveredIslandPillId = ""
    root.flushIslandHighlight("")
  }

  function flushIslandHighlight(targetId) {
    const next = String(targetId || "")
    if (next === root.sentHighlightIslandId) return
    root.sentHighlightIslandId = next
    Util.execArgv(["omarchy-shell", ConfigStore.PLUGIN_ID, "highlightIsland", next])
  }

  Timer {
    id: highlightLeaveTimer
    interval: 45
    repeat: false
    onTriggered: root.flushIslandHighlight(root.hoveredIslandPillId)
  }

  onOpenedChanged: {
    if (opened) browserProbe.refresh()
    else {
      keyScope.cardDragging = false
      root.lastPressWasCtrl = false
      root.ctrlKeyHeld = false
      root.clearIslandHighlight()
    }
  }
  Component.onDestruction: root.clearIslandHighlight()

  function close() {
    root.clearIslandHighlight()
    root.opened = false
    root.lastPressWasCtrl = false
    root.ctrlKeyHeld = false
    root.recordingShortcut = false
    root.recordingSearchShortcut = false
    root.recordingDesktopAppsShortcut = false
    root.pickingImage = false
    root.imagePickerError = ""
    if (imagePickerProc.running) imagePickerProc.running = false
    imagePickerFinalizeFallback.stop()
    root.activeSlider = null
    root.pendingConfirmOp = null
    root.checkingShortcutOp = null
    root.queuedCheckOp = null
    root.pendingShortcutOp = null
    root.shortcutStatus = ""
    root.searchShortcutStatus = ""
    root.desktopAppsShortcutStatus = ""
    root.presetsStatus = ""
    root.presetsStatusError = false
    root.configSaveError = ""
    hyprBindsRefreshTimer.stop()
    hyprBindsFinalizeFallback.stop()
  }

  function dismiss() {
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || ConfigStore.PLUGIN_ID)
    else
      close()
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component ScopedSectionHeader: RowLayout {
    id: scopedHeader
    required property string text
    property bool globalOnly: false
    readonly property string badgeLabel: globalOnly
      ? strings.t("scopeBadgeGlobal")
      : root.selectedScopeSummary
    readonly property bool isIslandScoped: !globalOnly && !root.editingAll

    Layout.fillWidth: true
    spacing: Style.space(8)

    PanelSectionHeader {
      Layout.fillWidth: true
      text: scopedHeader.text
      foreground: Commons.Color.popups.text
    }

    Rectangle {
      visible: root.hasExtraIslands || !root.editingAll
      implicitWidth: scopeBadgeText.implicitWidth + Style.space(12)
      implicitHeight: scopeBadgeText.implicitHeight + Style.space(4)
      radius: Math.round(implicitHeight / 2)
      color: scopedHeader.isIslandScoped
        ? Util.alpha(Commons.Color.accent, scopeBadgeMouse.containsMouse ? 0.24 : 0.16)
        : Util.alpha(Commons.Color.popups.text, scopeBadgeMouse.containsMouse ? 0.14 : 0.08)
      border.width: 1
      border.color: scopedHeader.isIslandScoped
        ? Util.alpha(Commons.Color.accent, 0.55)
        : Util.alpha(Commons.Color.popups.text, 0.18)

      PlainText {
        id: scopeBadgeText
        anchors.centerIn: parent
        text: scopedHeader.badgeLabel
        font.pixelSize: Style.font.caption
        font.bold: scopedHeader.isIslandScoped
        color: scopedHeader.isIslandScoped
          ? Commons.Color.accent
          : Util.alpha(Commons.Color.popups.text, 0.68)
      }

      MouseArea {
        id: scopeBadgeMouse
        anchors.fill: parent
        enabled: !scopedHeader.globalOnly
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = false }
        onEntered: root.setHoveredIslandPill(root.selectedScopeTargetSpec, true)
        onExited: root.setHoveredIslandPill(root.selectedScopeTargetSpec, false)
      }
    }
  }

  component SliderRow: ColumnLayout {
    id: sliderRow
    required property string label
    required property string valueText
    required property real value
    required property real minimum
    required property real maximum
    property real hardMinimum: minimum
    property real hardMaximum: maximum
    property real editValue: value
    property real step: 1
    property bool integer: false
    property int decimals: integer ? 0 : 2
    property bool compact: false
    property bool editableValue: true
    property bool editingNumber: false
    property string resetText: ""
    readonly property bool unlocked: root.activeSlider === sliderRow
    signal valueEdited(real nextValue)
    signal resetClicked()

    function beginEdit() {
      if (!sliderRow.editableValue) return
      root.activeSlider = sliderRow
      sliderRow.editingNumber = true
      valueInput.text = sliderRow.integer
        ? String(Math.round(sliderRow.editValue))
        : Number(sliderRow.editValue).toFixed(sliderRow.decimals)
      Qt.callLater(function() {
        if (sliderRow.editingNumber) {
          valueInput.forceActiveFocus()
          valueInput.selectAll()
        }
      })
    }

    function cancelEdit() {
      if (!sliderRow.editingNumber) return
      sliderRow.editingNumber = false
      if (root.opened) Qt.callLater(function() { if (root.opened) keyScope.forceActiveFocus() })
    }

    function commitEdit() {
      if (!sliderRow.editingNumber) return
      const cleaned = String(valueInput.text || "").trim().replace(",", ".").replace(/[^0-9.\-]/g, "")
      sliderRow.editingNumber = false
      if (cleaned.length > 0) {
        const parsed = Number(cleaned)
        if (isFinite(parsed)) {
          const clamped = Math.max(sliderRow.hardMinimum, Math.min(sliderRow.hardMaximum, parsed))
          const rounded = sliderRow.integer
            ? Math.round(clamped)
            : Math.round(clamped * Math.pow(10, sliderRow.decimals)) / Math.pow(10, sliderRow.decimals)
          sliderRow.valueEdited(rounded)
        }
      }
      if (root.opened) Qt.callLater(function() { if (root.opened) keyScope.forceActiveFocus() })
    }

    Connections {
      target: root
      function onOpenedChanged() {
        if (!root.opened) sliderRow.editingNumber = false
      }
    }
    onUnlockedChanged: if (!unlocked && editingNumber) commitEdit()

    Layout.fillWidth: true
    spacing: Style.space(2)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Item {
        Layout.fillWidth: true
        implicitHeight: Math.max(headerLeft.implicitHeight, Style.space(20))

        RowLayout {
          id: headerLeft
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          anchors.right: parent.right
          spacing: Style.space(6)

          PlainText {
            text: sliderRow.label
            Layout.fillWidth: true
            elide: Text.ElideRight
          }
          PlainText {
            visible: sliderRow.unlocked && !sliderRow.compact && !sliderRow.editingNumber
            text: strings.t("sliderUnlockedHint")
            color: Util.alpha(Commons.Color.accent, 0.78)
            font.pixelSize: Style.font.caption
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onWheel: function(wheel) { wheel.accepted = false }
          onClicked: root.activeSlider = sliderRow.unlocked ? null : sliderRow
        }
      }

      // Clickable value badge that switches into an inline numeric input for
      // exact values (including beyond the slider's ergonomic range up to hardMaximum).
      Rectangle {
        visible: !sliderRow.editingNumber
        implicitWidth: valueLabel.implicitWidth + Style.space(10)
        implicitHeight: Math.max(valueLabel.implicitHeight + Style.space(4), Style.space(20))
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(5)) : 0
        color: valueBadgeMouse.containsMouse && sliderRow.editableValue
          ? Util.alpha(Commons.Color.accent, 0.14)
          : (sliderRow.unlocked ? Util.alpha(Commons.Color.accent, 0.08) : "transparent")
        border.width: (valueBadgeMouse.containsMouse && sliderRow.editableValue) || sliderRow.unlocked ? 1 : 0
        border.color: valueBadgeMouse.containsMouse && sliderRow.editableValue
          ? Util.alpha(Commons.Color.accent, 0.55)
          : Util.alpha(Commons.Color.accent, 0.28)

        PlainText {
          id: valueLabel
          anchors.centerIn: parent
          text: sliderRow.valueText
          font.bold: sliderRow.unlocked
          color: (sliderRow.unlocked || (valueBadgeMouse.containsMouse && sliderRow.editableValue))
            ? Commons.Color.accent
            : Util.alpha(Commons.Color.popups.text, 0.78)
          font.pixelSize: Style.font.caption
        }

        MouseArea {
          id: valueBadgeMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: sliderRow.editableValue ? Qt.IBeamCursor : Qt.PointingHandCursor
          onWheel: function(wheel) { wheel.accepted = false }
          onClicked: {
            if (sliderRow.editableValue) sliderRow.beginEdit()
            else root.activeSlider = sliderRow.unlocked ? null : sliderRow
          }
        }
      }

      Rectangle {
        visible: sliderRow.editingNumber
        Layout.preferredWidth: Style.space(74)
        implicitHeight: Math.max(valueInput.implicitHeight + Style.space(4), Style.space(20))
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(5)) : 0
        color: Util.alpha(Commons.Color.popups.text, 0.08)
        border.width: 1
        border.color: Commons.Color.accent

        TextInput {
          id: valueInput
          anchors.fill: parent
          anchors.leftMargin: Style.space(5)
          anchors.rightMargin: Style.space(5)
          verticalAlignment: TextInput.AlignVCenter
          horizontalAlignment: TextInput.AlignRight
          color: Commons.Color.popups.text
          selectionColor: Style.selectionFillFor(Commons.Color.popups.text, Commons.Color.accent)
          selectedTextColor: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          clip: true
          selectByMouse: true
          onAccepted: sliderRow.commitEdit()
          onActiveFocusChanged: if (!activeFocus && sliderRow.editingNumber) sliderRow.commitEdit()
          Keys.onEscapePressed: function(event) {
            sliderRow.cancelEdit()
            event.accepted = true
          }
        }
      }

      PlainText {
        visible: sliderRow.resetText.length > 0
        text: sliderRow.resetText
        color: resetMouse.containsMouse ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.56)
        font.pixelSize: Style.font.caption
        font.underline: resetMouse.containsMouse

        MouseArea {
          id: resetMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onWheel: function(wheel) { wheel.accepted = false }
          onClicked: sliderRow.resetClicked()
        }
      }
    }

    Item {
      Layout.fillWidth: true
      implicitHeight: sliderControl.implicitHeight + Style.space(4)

      Rectangle {
        anchors.fill: parent
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
        color: sliderRow.unlocked ? Util.alpha(Commons.Color.accent, 0.08) : "transparent"
        border.width: sliderRow.unlocked ? 1 : 0
        border.color: Util.alpha(Commons.Color.accent, 0.38)

        Behavior on color {
          ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }
      }

      PanelSlider {
        id: sliderControl
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.space(4)
        anchors.rightMargin: Style.space(4)
        enabled: sliderRow.unlocked
        opacity: sliderRow.unlocked ? 1.0 : 0.62
        value: sliderRow.value
        minimum: sliderRow.minimum
        maximum: sliderRow.maximum
        step: sliderRow.step
        integer: sliderRow.integer
        fillColor: Commons.Color.accent
        knobColor: Commons.Color.popups.text
        trackColor: Util.alpha(Commons.Color.popups.text, 0.16)
        onMoved: function(v) { sliderRow.valueEdited(v) }
        onReleased: function(v) { sliderRow.valueEdited(v) }

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }
      }

      // Locked shield: lets wheel events pass through to bodyScroll so scrolling
      // the panel never changes a slider until the user clicks to unlock it.
      MouseArea {
        anchors.fill: parent
        visible: !sliderRow.unlocked
        cursorShape: Qt.PointingHandCursor
        onWheel: function(wheel) { wheel.accepted = false }
        onClicked: root.activeSlider = sliderRow
      }
    }
  }

  component ToggleRow: RowLayout {
    id: toggleRow
    required property string label
    property string hint: ""
    required property bool checked
    signal toggled()

    Layout.fillWidth: true
    spacing: Style.space(10)

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.space(2)

      PlainText {
        text: toggleRow.label
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
      }
      PlainText {
        visible: toggleRow.hint.length > 0
        text: toggleRow.hint
        color: Util.alpha(Commons.Color.popups.text, 0.58)
        font.pixelSize: Style.font.caption
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
      }
    }

    ToggleSwitch {
      checked: toggleRow.checked
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      onToggled: toggleRow.toggled()
    }
  }

  component CornerToggleButton: Button {
    id: cornerBtn
    required property string corner
    property string mode: "in"
    property real radiusPercent: 100
    property bool verticalBar: false
    readonly property bool isRight: corner === "topRight" || corner === "bottomRight"
    readonly property bool isBottom: corner === "bottomLeft" || corner === "bottomRight"
    readonly property bool showOuter: mode === "out"
    readonly property bool showStraight: mode === "straight" || radiusPercent <= 0.01
    readonly property bool arcRight: showOuter && !verticalBar ? !isRight : isRight
    readonly property bool arcBottom: showOuter && verticalBar ? !isBottom : isBottom
    readonly property real markSize: Style.space(9)
    readonly property real markRadius: showStraight
      ? 0
      : Math.max(1, Math.round(markSize * 0.72 * Math.max(0, Math.min(100, radiusPercent)) / 100))

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    bordered: true
    selected: mode !== "straight"
    foreground: Commons.Color.popups.text
    accent: Commons.Color.accent
    fontSize: Style.font.caption
    horizontalPadding: Style.space(22)
    tooltipText: strings.t("cornerCycleHint")

    Item {
      width: cornerBtn.markSize
      height: cornerBtn.markSize
      clip: true
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: cornerBtn.isRight ? undefined : parent.left
      anchors.leftMargin: cornerBtn.isRight ? 0 : Style.space(10)
      anchors.right: cornerBtn.isRight ? parent.right : undefined
      anchors.rightMargin: cornerBtn.isRight ? Style.space(10) : 0

      Rectangle {
        width: cornerBtn.markSize * 2
        height: cornerBtn.markSize * 2
        x: cornerBtn.arcRight ? -cornerBtn.markSize : 0
        y: cornerBtn.arcBottom ? -cornerBtn.markSize : 0
        radius: cornerBtn.markRadius
        color: "transparent"
        border.width: Math.max(1.5, Style.space(1.5))
        border.color: cornerBtn.selected
          ? Style.selectedStateColor(cornerBtn.foreground, cornerBtn.accent)
          : Util.alpha(cornerBtn.foreground, 0.72)
      }
    }
  }

  component CornerControlCell: ColumnLayout {
    id: cell
    required property string corner
    required property string cornerLabel
    required property string mode
    required property real radiusPercent
    property bool verticalBar: false

    signal cycleNext()
    signal cyclePrev()
    signal radiusEdited(real val)

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    spacing: Style.space(4)

    CornerToggleButton {
      corner: cell.corner
      mode: cell.mode
      radiusPercent: cell.radiusPercent
      verticalBar: cell.verticalBar
      text: cell.cornerLabel + " · " + strings.t("cornerMode." + cell.mode)
      onClicked: cell.cycleNext()
      onRightClicked: cell.cyclePrev()
    }

    SliderRow {
      compact: true
      label: strings.t("cornerAngle")
      valueText: Commons.I18n.formatNumber(cell.radiusPercent, 2) + "%"
      value: cell.radiusPercent
      minimum: 0.0
      maximum: 100.0
      hardMinimum: 0.0
      hardMaximum: 100.0
      step: 1.0
      opacity: cell.mode === "straight" ? 0.42 : 1.0
      onValueEdited: function(v) { cell.radiusEdited(Math.round(v * 100) / 100) }
    }
  }

  component NavTabItem: Rectangle {
    id: navTab

    property string sectionId: ""
    property string icon: ""
    property string label: ""
    property bool activeDot: false
    property bool alertDot: false
    property string badgeText: ""
    readonly property bool selected: root.activeSection === sectionId

    Layout.fillWidth: true
    implicitHeight: Style.space(36)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(7)) : Style.space(6)
    color: selected
      ? Util.alpha(Commons.Color.accent, 0.14)
      : (navMouse.containsMouse ? Style.hoverFill : "transparent")

    Behavior on color {
      ColorAnimation { duration: Style.duration(120) }
    }

    // Left accent wedge indicating the active section.
    Rectangle {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(2)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(3)
      height: navTab.selected ? Math.max(Style.space(16), parent.height - Style.space(14)) : 0
      radius: width / 2
      color: Commons.Color.accent
      opacity: navTab.selected ? 1.0 : 0.0

      Behavior on height {
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
      }
      Behavior on opacity {
        NumberAnimation { duration: Style.duration(140) }
      }
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(11)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      Text {
        text: navTab.icon
        textFormat: Text.PlainText
        color: navTab.selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.72)
        font.family: Style.font.family
        font.pixelSize: Style.font.body + Style.space(1)
        Layout.alignment: Qt.AlignVCenter
      }

      PlainText {
        text: navTab.label
        font.pixelSize: Style.font.body
        font.bold: navTab.selected
        color: navTab.selected ? Commons.Color.accent : Commons.Color.popups.text
        elide: Text.ElideRight
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
      }

      Rectangle {
        visible: navTab.badgeText.length > 0
        implicitWidth: Math.max(Style.space(18), badgeLbl.implicitWidth + Style.space(8))
        implicitHeight: Style.space(18)
        radius: implicitHeight / 2
        color: navTab.selected ? Util.alpha(Commons.Color.accent, 0.24) : Util.alpha(Commons.Color.popups.text, 0.10)
        Layout.alignment: Qt.AlignVCenter

        PlainText {
          id: badgeLbl
          anchors.centerIn: parent
          text: navTab.badgeText
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          font.bold: true
          color: navTab.selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.78)
        }
      }

      Rectangle {
        visible: navTab.alertDot
        width: Style.space(7)
        height: Style.space(7)
        radius: width / 2
        color: Commons.Color.urgent
        Layout.alignment: Qt.AlignVCenter
      }

      Rectangle {
        visible: !navTab.alertDot && navTab.activeDot && navTab.badgeText.length === 0
        width: Style.space(6)
        height: Style.space(6)
        radius: width / 2
        color: Commons.Color.accent
        opacity: navTab.selected ? 1.0 : 0.78
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: navMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.selectSection(navTab.sectionId)
    }
  }

  OverlayWindow {
    id: overlay
    shown: root.opened && !root.pickingImage
    WlrLayershell.namespace: "omarchy-keyboard-panel"
    // Float on Top layer with OnDemand keyboard focus and a card-scoped input
    // mask so clicks and typing outside the card pass straight through to the
    // bar, islands, wallpaper app grid, and other windows — while bar popups
    // and overlays on WlrLayer.Overlay still appear cleanly above Settings.
    shownLayer: WlrLayer.Top
    shownKeyboardFocus: WlrKeyboardFocus.OnDemand
    mask: Region {
      item: overlay.shown
        ? ((keyScope.cardDragging || root.pendingConfirmOp !== null) ? keyScope : card)
        : null
    }

    onTargetScreenChanged: {
      const scrName = targetScreen && targetScreen.name ? String(targetScreen.name) : ""
      if (scrName && scrName !== keyScope.lastCardScreenName) {
        keyScope.hasCustomCardPos = false
        keyScope.lastCardScreenName = scrName
      }
    }

    Item {
      id: keyScope
      anchors.fill: parent
      focus: root.opened
      onActiveFocusChanged: if (!activeFocus) root.ctrlKeyHeld = false
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Control) {
          root.ctrlKeyHeld = true
        }
        if (shortcutConfirmDialog.opened) {
          if (shortcutConfirmDialog.handleKey(event)) event.accepted = true
          return
        }
        if (root.recordingShortcut || root.recordingSearchShortcut || root.recordingDesktopAppsShortcut) {
          root.captureShortcutEvent(event)
          return
        }
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
          event.accepted = true
        }
      }
      Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Control) {
          root.ctrlKeyHeld = false
        }
      }

      property bool hasCustomCardPos: false
      property real customCardX: 0
      property real customCardY: 0
      property bool cardDragging: false
      property string lastCardScreenName: ""

      readonly property real cardWidth: Math.min(Style.space(680), Math.max(Style.space(480), parent.width - Style.space(48)))
      readonly property real cardHeight: Math.min(Style.space(650), Math.max(Style.space(360), parent.height - Style.space(96)))
      readonly property real sidebarWidth: Math.min(Style.space(174), Math.max(Style.space(138), Math.round(cardWidth * 0.265)))
      readonly property real maxCardX: Math.max(0, parent.width - cardWidth)
      readonly property real maxCardY: Math.max(0, parent.height - cardHeight)
      readonly property real defaultCardX: Math.round((parent.width - cardWidth) / 2)
      // Offset slightly away from the bar edge by default so the user can watch
      // the live bar morph while dragging sliders.
      readonly property real defaultCardY: Math.round(
        root.effectiveBarPosition === "bottom"
          ? Math.max(Style.space(24), (parent.height - cardHeight) / 2 - Style.space(28))
          : (root.effectiveBarPosition === "top"
            ? Math.min(parent.height - cardHeight - Style.space(24), (parent.height - cardHeight) / 2 + Style.space(28))
            : (parent.height - cardHeight) / 2)
      )

      BorderSurface {
        id: card
        width: keyScope.cardWidth
        height: keyScope.cardHeight
        x: Math.round(Math.max(0, Math.min(keyScope.maxCardX, keyScope.hasCustomCardPos ? keyScope.customCardX : keyScope.defaultCardX)))
        y: Math.round(Math.max(0, Math.min(keyScope.maxCardY, keyScope.hasCustomCardPos ? keyScope.customCardY : keyScope.defaultCardY)))
        radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
        color: Commons.Color.popups.background
        borderSpec: Border.surfaceSpec("panel", "border", Commons.Color.popups.border, 1)

        opacity: overlay.contentRevealed && root.opened ? 1 : 0
        scale: overlay.contentRevealed && root.opened ? 1 : 0.96

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }

        // Re-lock any active slider and restore keyboard focus to keyScope
        // when clicking empty space inside the card.
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          onClicked: {
            root.activeSlider = null
            keyScope.forceActiveFocus()
          }
        }

        // Passive press observer sitting above Flickable and all child controls:
        // sees every click anywhere inside the card without stealing grabs,
        // re-locks any active slider when clicking outside it, and captures
        // Ctrl+Left-Click even before keyboard focus reaches keyScope.
        Item {
          anchors.fill: parent
          z: 999

          PointHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            grabPermissions: PointerHandler.TakeOverForbidden
            onActiveChanged: {
              if (!active || !root.activeSlider) return
              const p = point.position
              const local = root.activeSlider.mapFromItem(card, p.x, p.y)
              if (local.x < 0 || local.y < 0 || local.x > root.activeSlider.width || local.y > root.activeSlider.height) {
                root.activeSlider = null
              }
            }
          }

          PointHandler {
            acceptedButtons: Qt.LeftButton
            acceptedModifiers: Qt.ControlModifier
            grabPermissions: PointerHandler.TakeOverForbidden
            onActiveChanged: if (active) root.lastPressWasCtrl = true
          }

          PointHandler {
            acceptedButtons: Qt.LeftButton
            acceptedModifiers: Qt.NoModifier
            grabPermissions: PointerHandler.TakeOverForbidden
            onActiveChanged: if (active) root.lastPressWasCtrl = false
          }
        }

        // --- Header (drag handle; double-click to re-center) ---
        Item {
          id: headerBar
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: Style.space(58)

          MouseArea {
            id: headerDragArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            hoverEnabled: true
            cursorShape: keyScope.cardDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            property real pressOffsetX: 0
            property real pressOffsetY: 0

            onPressed: function(mouse) {
              root.activeSlider = null
              keyScope.forceActiveFocus()
              const pt = mapToItem(keyScope, mouse.x, mouse.y)
              pressOffsetX = pt.x - card.x
              pressOffsetY = pt.y - card.y
              keyScope.cardDragging = true
            }

            onPositionChanged: function(mouse) {
              if (!keyScope.cardDragging) return
              const pt = mapToItem(keyScope, mouse.x, mouse.y)
              keyScope.hasCustomCardPos = true
              keyScope.customCardX = pt.x - pressOffsetX
              keyScope.customCardY = pt.y - pressOffsetY
            }

            onReleased: keyScope.cardDragging = false
            onCanceled: keyScope.cardDragging = false
            onDoubleClicked: {
              keyScope.cardDragging = false
              keyScope.hasCustomCardPos = false
            }
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(14)
            anchors.rightMargin: Style.space(14)
            spacing: Style.space(8)

            PlainText {
              text: "⠿"
              font.pixelSize: Style.font.body
              color: Util.alpha(
                Commons.Color.popups.text,
                keyScope.cardDragging ? 0.85 : (headerDragArea.containsMouse ? 0.65 : 0.30)
              )
              Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(2)

              PlainText {
                text: strings.t("title")
                font.pixelSize: Style.font.subtitle
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
              }
              PlainText {
                text: strings.t("subtitle")
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.62)
                elide: Text.ElideRight
                Layout.fillWidth: true
              }
            }

            Button {
              text: "×"
              tooltipText: strings.t("close")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              onClicked: root.dismiss()
            }
          }

          PanelSeparator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
          }
        }

        // --- Left Section Navigation Wedge / Rail ---
        Rectangle {
          id: sidebarRail
          anchors.top: headerBar.bottom
          anchors.bottom: parent.bottom
          anchors.bottomMargin: card.contentBottomInset
          anchors.left: parent.left
          anchors.leftMargin: card.contentLeftInset
          width: keyScope.sidebarWidth
          bottomLeftRadius: Math.max(0, card.radius - 1)
          color: Util.alpha(Commons.Color.popups.text, 0.028)

          ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: Style.space(10)
            anchors.bottomMargin: Style.space(12)
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            spacing: Style.space(4)

            NavTabItem {
              sectionId: "islands"
              icon: "󰕮"
              label: strings.t("nav.islands")
              badgeText: root.hasExtraIslands ? String(1 + root.cfg.islands.length) : ""
            }

            NavTabItem {
              sectionId: "styling"
              icon: "󰏘"
              label: strings.t("nav.styling")
            }

            NavTabItem {
              sectionId: "behavior"
              icon: "󰒓"
              label: strings.t("nav.behavior")
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.topMargin: Style.space(4)
              Layout.bottomMargin: Style.space(4)
              Layout.leftMargin: Style.space(6)
              Layout.rightMargin: Style.space(6)
              height: 1
              color: Util.alpha(Commons.Color.popups.text, 0.10)
            }

            NavTabItem {
              sectionId: "dock"
              icon: "󰀻"
              label: strings.t("nav.dock")
              activeDot: root.cfg.dockEnabled
            }

            NavTabItem {
              sectionId: "search"
              icon: "󰍉"
              label: strings.t("nav.search")
              activeDot: root.cfg.searchEnabled || root.cfg.desktopAppsSearchEnabled
            }

            NavTabItem {
              sectionId: "appgrid"
              icon: "󰕰"
              label: strings.t("nav.appgrid")
              activeDot: root.cfg.desktopAppsEnabled
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.topMargin: Style.space(4)
              Layout.bottomMargin: Style.space(4)
              Layout.leftMargin: Style.space(6)
              Layout.rightMargin: Style.space(6)
              height: 1
              color: Util.alpha(Commons.Color.popups.text, 0.10)
            }

            NavTabItem {
              sectionId: "presets"
              icon: "󰆓"
              label: strings.t("nav.presets")
              badgeText: root.presetsLibrary && root.presetsLibrary.presets && root.presetsLibrary.presets.length > 0
                ? String(root.presetsLibrary.presets.length)
                : ""
            }

            NavTabItem {
              sectionId: "files"
              icon: "󰈔"
              label: strings.t("nav.files")
              alertDot: root.hasAnyFileIssue
            }

            Item { Layout.fillHeight: true }

            Rectangle {
              Layout.fillWidth: true
              Layout.bottomMargin: Style.space(4)
              height: 1
              color: Util.alpha(Commons.Color.popups.text, 0.10)
            }

            Button {
              Layout.fillWidth: true
              text: strings.t("resetDefaults")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: root.resetDefaults()
            }
          }
        }

        // Crisp vertical divider separating the left section rail from content.
        Rectangle {
          id: sidebarDivider
          anchors.top: headerBar.bottom
          anchors.bottom: parent.bottom
          anchors.bottomMargin: card.contentBottomInset
          anchors.left: sidebarRail.right
          width: 1
          color: Util.alpha(Commons.Color.popups.text, 0.12)
        }

        // --- Sticky Island Scope Bar (shown on Bar Styling & Bar Behavior tabs) ---
        Item {
          id: scopeStrip
          readonly property bool shown: root.activeSection === "styling" || root.activeSection === "behavior"
          visible: shown
          anchors.top: headerBar.bottom
          anchors.left: sidebarDivider.right
          anchors.right: parent.right
          height: shown ? (scopeStripFlow.implicitHeight + Style.space(16)) : 0

          Flow {
            id: scopeStripFlow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(16)
            anchors.rightMargin: Style.space(16)
            spacing: Style.space(6)

            PlainText {
              text: strings.t("nav.scopeLabel") + ":"
              font.pixelSize: Style.font.caption
              color: Util.alpha(Commons.Color.popups.text, 0.58)
              height: Style.space(26)
              verticalAlignment: Text.AlignVCenter
            }

            Button {
              text: strings.t("islandAll")
              bordered: true
              selected: root.editingAll
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onHovered: function(h) { root.setHoveredIslandPill("all", h) }
              onClicked: root.selectSingleScope("all")
              onRightClicked: root.selectSingleScope("all")
            }

            Button {
              text: root.cfg.mainName || strings.t("islandMain")
              tooltipText: root.hasExtraIslands ? strings.t("islandMultiSelectHint") : ""
              bordered: true
              selected: root.isIslandPillSelected("main")
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onHovered: function(h) { root.setHoveredIslandPill("main", h) }
              onClicked: root.clickIslandPill("main")
              onRightClicked: root.toggleMultiScope("main")
            }

            Repeater {
              model: root.cfg.islands

              Button {
                required property var modelData
                text: modelData.name
                tooltipText: strings.t("islandMultiSelectHint")
                bordered: true
                selected: root.isIslandPillSelected(modelData.id)
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onHovered: function(h) { root.setHoveredIslandPill(modelData.id, h) }
                onClicked: root.clickIslandPill(modelData.id)
                onRightClicked: root.toggleMultiScope(modelData.id)
              }
            }

            Rectangle {
              visible: root.editingMulti
              implicitWidth: multiCountLbl.implicitWidth + Style.space(12)
              implicitHeight: Style.space(24)
              radius: Math.round(implicitHeight / 2)
              color: Util.alpha(Commons.Color.accent, multiBadgeMouse.containsMouse ? 0.24 : 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.accent, 0.55)

              PlainText {
                id: multiCountLbl
                anchors.centerIn: parent
                text: strings.t("islandMultiSelectedBadge").arg(root.selectedIslandIds.length)
                font.pixelSize: Style.font.caption
                font.bold: true
                color: Commons.Color.accent
              }

              MouseArea {
                id: multiBadgeMouse
                anchors.fill: parent
                hoverEnabled: true
                onEntered: root.setHoveredIslandPill(root.selectedScopeTargetSpec, true)
                onExited: root.setHoveredIslandPill(root.selectedScopeTargetSpec, false)
              }
            }

            Button {
              text: "+"
              tooltipText: strings.t("nav.manageIslandsTooltip")
              bordered: true
              foreground: Commons.Color.accent
              accent: Commons.Color.accent
              fontSize: Style.font.caption
              onClicked: root.selectSection("islands")
            }
          }

          PanelSeparator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
          }
        }

        // --- Scrollable body ---
        Flickable {
          id: bodyScroll
          anchors.top: scopeStrip.shown ? scopeStrip.bottom : headerBar.bottom
          anchors.bottom: parent.bottom
          anchors.left: sidebarDivider.right
          anchors.right: parent.right
          anchors.topMargin: Style.space(12)
          anchors.bottomMargin: Style.space(14)
          anchors.leftMargin: Style.space(16)
          anchors.rightMargin: Style.space(22)
          contentWidth: width
          contentHeight: contentCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          ColumnLayout {
            id: contentCol
            width: bodyScroll.width
            spacing: Style.space(12)

            Rectangle {
              visible: (root.configSymlink || root.configBackupSymlink) && root.activeSection !== "files"
              Layout.fillWidth: true
              implicitHeight: configSymlinkBannerCol.implicitHeight + Style.space(16)
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.urgent, 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.urgent, 0.5)

              ColumnLayout {
                id: configSymlinkBannerCol
                anchors.fill: parent
                anchors.margins: Style.space(8)
                spacing: Style.space(6)

                PlainText {
                  Layout.fillWidth: true
                  text: root.configSymlink
                    ? (root.configBrokenLink
                      ? strings.t("files.symlinkConfigBroken")
                      : strings.t("files.symlinkConfigLive")
                    ).arg(root.configDisplayPath)
                    : strings.t("files.symlinkBackupWarning").arg(root.configBackupDisplayPath)
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.urgent
                  wrapMode: Text.WordWrap
                }

                Flow {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Button {
                    visible: root.configSymlink && !root.configLoadFailed
                    text: strings.t("files.replaceLinkWithLocal")
                    tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
                    bordered: true
                    selected: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.recoverConfigSymlink("current")
                  }

                  Button {
                    visible: root.configSymlink && root.configLoadFailed && root.configBackupAvailable
                    text: strings.t("files.replaceLinkWithBackup")
                    tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
                    bordered: true
                    selected: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.recoverConfigSymlink("backup")
                  }

                  Button {
                    visible: root.configSymlink && root.configLoadFailed
                    text: strings.t("files.replaceLinkWithDefaults")
                    tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
                    bordered: true
                    selected: !root.configBackupAvailable
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.recoverConfigSymlink("defaults")
                  }

                  Button {
                    visible: root.configBackupSymlink
                    text: strings.t("files.replaceBackupLink")
                    tooltipText: strings.t("files.replaceBackupLinkTooltip")
                    bordered: true
                    selected: !root.configSymlink
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.recoverConfigBackupSymlink()
                  }

                  Button {
                    text: strings.t("files.details")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSection("files")
                  }
                }
              }
            }

            Rectangle {
              visible: root.configLoadFailed && !root.configSymlink && root.activeSection !== "files"
              Layout.fillWidth: true
              implicitHeight: configErrorBannerCol.implicitHeight + Style.space(16)
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.urgent, 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.urgent, 0.5)

              ColumnLayout {
                id: configErrorBannerCol
                anchors.fill: parent
                anchors.margins: Style.space(8)
                spacing: Style.space(6)

                PlainText {
                  Layout.fillWidth: true
                  text: (root.configUsingBackup
                    ? strings.t("files.configBannerWithBackup")
                    : strings.t("files.configBannerDefaults")
                  ).arg(root.configDisplayPath).arg(root.jsonErrorLabel(root.configLoadErrorCode, "64 KB"))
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
                    onClicked: root.reloadConfigFile()
                  }

                  Button {
                    visible: root.configBackupAvailable
                    text: strings.t("files.restoreBackup")
                    bordered: true
                    selected: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.restoreConfigFromBackup()
                  }

                  Button {
                    visible: !root.confirmingConfigBannerReset
                    text: strings.t("files.resetDefaults")
                    bordered: true
                    foreground: Commons.Color.urgent
                    accent: Commons.Color.urgent
                    fontSize: Style.font.caption
                    onClicked: root.confirmingConfigBannerReset = true
                  }

                  Button {
                    visible: root.confirmingConfigBannerReset
                    text: strings.t("files.confirmReset")
                    bordered: true
                    selected: true
                    foreground: Commons.Color.urgent
                    accent: Commons.Color.urgent
                    fontSize: Style.font.caption
                    onClicked: root.forceResetConfigDefaults()
                  }

                  Button {
                    visible: root.confirmingConfigBannerReset
                    text: strings.t("presets.cancel")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.confirmingConfigBannerReset = false
                  }

                  Button {
                    text: strings.t("files.details")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSection("files")
                  }
                }
              }
            }

            Rectangle {
              visible: !root.configLoadFailed && root.configSanitized && !root.configSanitizedDismissed && root.activeSection !== "files"
              Layout.fillWidth: true
              implicitHeight: configSanBannerCol.implicitHeight + Style.space(14)
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.accent, 0.10)
              border.width: 1
              border.color: Util.alpha(Commons.Color.accent, 0.38)

              ColumnLayout {
                id: configSanBannerCol
                anchors.fill: parent
                anchors.margins: Style.space(8)
                spacing: Style.space(6)

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  PlainText {
                    Layout.fillWidth: true
                    text: strings.t("files.configSanitizedBanner")
                      .arg(root.configSanitizedCount)
                      .arg(root.configDisplayPath)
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
                    onClicked: root.configSanitizedDismissed = true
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
                    onClicked: root.cleanSaveConfig()
                  }

                  Button {
                    visible: root.configBackupAvailable
                    text: strings.t("files.restoreBackup")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.restoreConfigFromBackup()
                  }

                  Button {
                    text: strings.t("files.details")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSection("files")
                  }
                }
              }
            }

            Rectangle {
              id: bindingsIssueBanner
              readonly property var bindIssues: root.bindingsInspection ? PresetStore.toArray(root.bindingsInspection.issues) : []
              readonly property int firstIssueLine: bindIssues.length > 0 ? Number(bindIssues[0].lineNumber || 0) : 0
              visible: root.bindingsLoadState === "loaded"
                && root.bindingsInspection
                && !root.bindingsInspection.ok
                && root.activeSection !== "files"
              Layout.fillWidth: true
              implicitHeight: bindErrBannerCol.implicitHeight + Style.space(16)
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.urgent, 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.urgent, 0.5)

              ColumnLayout {
                id: bindErrBannerCol
                anchors.fill: parent
                anchors.margins: Style.space(8)
                spacing: Style.space(6)

                PlainText {
                  Layout.fillWidth: true
                  text: root.bindingsInspection && root.bindingsInspection.status === "broken_markers"
                    ? strings.t("files.bindingsBannerBrokenMarkers")
                        .arg(root.bindingsDisplayPath)
                        .arg(bindingsIssueBanner.firstIssueLine)
                    : strings.t("files.bindingsBannerMalformed")
                        .arg(root.bindingsDisplayPath)
                        .arg(bindingsIssueBanner.bindIssues.length)
                        .arg(bindingsIssueBanner.firstIssueLine)
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.urgent
                  wrapMode: Text.WordWrap
                }

                Flow {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Button {
                    visible: root.bindingsInspection && root.bindingsInspection.canRepair === true
                    enabled: !root.applyingShortcut && !root.savingBindingsRepair
                    text: strings.t("files.repairBlock")
                    bordered: true
                    selected: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.repairBindingsBlock(false)
                  }

                  Button {
                    visible: root.bindingsInspection && root.bindingsInspection.canRepair === true && root.lastGoodBindingsState !== null
                    enabled: !root.applyingShortcut && !root.savingBindingsRepair
                    text: strings.t("files.restoreLastValid")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.repairBindingsBlock(true)
                  }

                  Button {
                    text: strings.t("files.details")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSection("files")
                  }

                  Button {
                    text: strings.t("files.reload")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.reloadBindingsFile()
                  }
                }
              }
            }

            Rectangle {
              visible: root.configSaveError.length > 0
              Layout.fillWidth: true
              implicitHeight: configSaveErrorRow.implicitHeight + Style.space(14)
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.urgent, 0.14)
              border.width: 1
              border.color: Util.alpha(Commons.Color.urgent, 0.5)

              RowLayout {
                id: configSaveErrorRow
                anchors.fill: parent
                anchors.margins: Style.space(8)
                spacing: Style.space(8)

                PlainText {
                  Layout.fillWidth: true
                  text: root.configSaveError
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.urgent
                  wrapMode: Text.WordWrap
                }

                Button {
                  text: "×"
                  bordered: true
                  foreground: Commons.Color.urgent
                  accent: Commons.Color.urgent
                  fontSize: Style.font.caption
                  onClicked: root.configSaveError = ""
                }
              }
            }

            // === Tab 0: Bar Islands ===
            ColumnLayout {
              visible: root.activeSection === "islands"
              Layout.fillWidth: true
              spacing: Style.space(12)

            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.islands")
              foreground: Commons.Color.popups.text
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.space(6)

              Button {
                text: strings.t("islandAll")
                bordered: true
                selected: root.editingAll
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onHovered: function(h) { root.setHoveredIslandPill("all", h) }
                onClicked: root.selectSingleScope("all")
                onRightClicked: root.selectSingleScope("all")
              }

              Button {
                readonly property string baseName: root.cfg.mainName || strings.t("islandMain")
                readonly property int widgetCnt: root.widgetCountForIsland("main")
                text: root.hasExtraIslands
                  ? (baseName + " (" + widgetCnt + ")")
                  : baseName
                tooltipText: root.hasExtraIslands ? strings.t("islandMultiSelectHint") : ""
                bordered: true
                selected: root.isIslandPillSelected("main")
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onHovered: function(h) { root.setHoveredIslandPill("main", h) }
                onClicked: root.clickIslandPill("main")
                onRightClicked: root.toggleMultiScope("main")
              }

              Repeater {
                model: root.cfg.islands

                Button {
                  required property var modelData
                  readonly property int widgetCnt: root.widgetCountForIsland(modelData ? modelData.id : "")
                  text: modelData.name + " (" + widgetCnt + ")"
                  tooltipText: strings.t("islandMultiSelectHint")
                  bordered: true
                  selected: root.isIslandPillSelected(modelData.id)
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onHovered: function(h) { root.setHoveredIslandPill(modelData.id, h) }
                  onClicked: root.clickIslandPill(modelData.id)
                  onRightClicked: root.toggleMultiScope(modelData.id)
                }
              }

              Button {
                visible: root.cfg.islands.length < ConfigStore.MAX_ISLANDS
                text: strings.t("islandNew")
                bordered: true
                foreground: Commons.Color.accent
                accent: Commons.Color.accent
                fontSize: Style.font.caption
                onClicked: root.createNewIsland()
              }
            }

            PlainText {
              visible: root.editingAll
              text: strings.t("islandScopeAll")
              font.pixelSize: Style.font.caption
              color: Util.alpha(Commons.Color.popups.text, 0.62)
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
            }

            PlainText {
              visible: root.hasExtraIslands && !root.editingMulti
              text: strings.t("islandMultiSelectTip")
              font.pixelSize: Style.font.caption
              color: Util.alpha(Commons.Color.popups.text, 0.52)
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
            }

            // Per-island identity, placement, style actions & widget assignment card.
            // Supports both single-island and multi-island selections cleanly.
            BorderSurface {
              visible: !root.editingAll
              Layout.fillWidth: true
              implicitHeight: islandCardCol.implicitHeight + Style.space(20)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(4)
              color: Util.alpha(Commons.Color.popups.text, 0.04)
              borderSpec: Border.flat(Util.alpha(Commons.Color.accent, 0.45), 1)

              ColumnLayout {
                id: islandCardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(10)
                spacing: Style.space(8)

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(1)

                    PlainText {
                      text: root.editingMulti
                        ? strings.t("islandScopeMulti").arg(root.selectedIslandIds.length).arg(root.selectedScopeFullNames)
                        : strings.t("islandScopeOne").arg(root.activeCfg.islandName || strings.t("islandMain"))
                      font.bold: true
                      wrapMode: Text.WordWrap
                      Layout.fillWidth: true
                    }

                    PlainText {
                      readonly property bool hasCustomVis: String(root.activeCfg.visibilityOverride || "inherit") !== "inherit"
                      readonly property int styleCnt: root.activeCfg.overrideCount || 0
                      text: root.editingMulti
                        ? (root.selectedOverrideIslandCount > 0
                          ? strings.t("islandMultiOverridesCount").arg(root.selectedOverrideIslandCount).arg(root.selectedIslandIds.length)
                          : strings.t("islandMultiInheriting"))
                        : (styleCnt > 0 && hasCustomVis
                          ? (strings.t("islandBehaviorCustom") + " · " + strings.t("islandOverridesCount").arg(styleCnt))
                          : (styleCnt > 0
                            ? strings.t("islandOverridesCount").arg(styleCnt)
                            : (hasCustomVis ? strings.t("islandBehaviorCustom") : strings.t("islandInheriting"))))
                      font.pixelSize: Style.font.caption
                      wrapMode: Text.WordWrap
                      Layout.fillWidth: true
                      color: (root.editingMulti ? root.selectedOverrideIslandCount > 0 : (styleCnt > 0 || hasCustomVis))
                        ? Commons.Color.accent
                        : Util.alpha(Commons.Color.popups.text, 0.58)
                    }
                  }

                  Button {
                    visible: root.selectedHasAnyStyleOverrides
                    text: strings.t("islandResetStyle")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.resetSelectedIslandStyle()
                  }

                  Button {
                    visible: root.editingMulti
                    text: strings.t("islandClearSelection")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSingleScope("all")
                  }

                  Button {
                    visible: root.editingExtraIsland
                    text: strings.t("islandDelete")
                    tooltipText: strings.t("islandDeleteHint")
                    bordered: true
                    foreground: Commons.Color.urgent
                    accent: Commons.Color.urgent
                    fontSize: Style.font.caption
                    onClicked: root.deleteSelectedIsland()
                  }
                }

                RowLayout {
                  visible: root.copyStyleSources.length > 0
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  PlainText {
                    text: strings.t("islandCopyStyleFrom") + ":"
                    font.pixelSize: Style.font.caption
                    color: Util.alpha(Commons.Color.popups.text, 0.72)
                  }

                  Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(5)

                    Repeater {
                      model: root.copyStyleSources

                      Button {
                        required property var modelData
                        text: modelData.name
                        bordered: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.caption
                        onClicked: root.copyStyleFrom(modelData.id)
                      }
                    }
                  }
                }

                PlainText {
                  visible: root.editingMulti
                  text: strings.t("islandMultiSingleOnlyNote")
                  font.pixelSize: Style.font.caption
                  color: Util.alpha(Commons.Color.popups.text, 0.58)
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                }

                RowLayout {
                  visible: root.editingSingle
                  Layout.fillWidth: true
                  spacing: Style.space(8)

                  PlainText {
                    text: strings.t("islandName")
                    font.pixelSize: Style.font.caption
                    color: Util.alpha(Commons.Color.popups.text, 0.72)
                  }

                  TextField {
                    id: islandNameInput
                    Layout.fillWidth: true
                    placeholderText: root.editingMain ? strings.t("islandNameMainPlaceholder") : strings.t("islandNamePlaceholder")
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    Component.onCompleted: text = root.activeCfg.islandName || ""
                    onAccepted: {
                      if (root.editingSingle) root.patchActivePlacement({ name: text })
                    }
                    onEditingFinished: {
                      if (root.editingSingle && text !== (root.activeCfg.islandName || "")) {
                        root.patchActivePlacement({ name: text })
                      }
                    }

                    Connections {
                      target: root
                      function onActiveCfgChanged() {
                        const targetName = root.activeCfg.islandName || ""
                        if (!islandNameInput.activeFocus && islandNameInput.text !== targetName) {
                          islandNameInput.text = targetName
                        }
                      }
                    }
                  }
                }

                ColumnLayout {
                  visible: root.editingExtraIsland || (root.editingMain && root.hasExtraIslands)
                  Layout.fillWidth: true
                  spacing: Style.space(5)

                  PlainText {
                    text: strings.t("islandWidgets")
                    font.pixelSize: Style.font.caption
                    color: Util.alpha(Commons.Color.popups.text, 0.72)
                  }

                  Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(5)

                    Repeater {
                      model: root.shellLayoutWidgets

                      Button {
                        required property var modelData
                        readonly property string ownerId: ConfigStore.ownerIslandOfWidget(root.cfg, modelData.stableId)
                        readonly property bool onThisIsland: ownerId === root.selectedIslandId
                        readonly property var otherIsland: (!onThisIsland && ownerId !== "main") ? ConfigStore.findIsland(root.cfg, ownerId) : null
                        text: otherIsland
                          ? (root.friendlyWidgetLabel(modelData) + " (" + otherIsland.name + ")")
                          : root.friendlyWidgetLabel(modelData)
                        bordered: true
                        selected: onThisIsland
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.caption
                        onClicked: root.toggleWidgetOnSelectedIsland(modelData.stableId)
                      }
                    }

                    Button {
                      visible: root.cfg.dockEnabled
                      readonly property bool dockOnThisIsland: root.cfg.dockIslandId === root.selectedIslandId
                      readonly property var dockOtherIsland: (!dockOnThisIsland && root.cfg.dockIslandId !== "main")
                        ? ConfigStore.findIsland(root.cfg, root.cfg.dockIslandId)
                        : null
                      text: dockOtherIsland
                        ? (strings.t("islandAppDockChip") + " (" + dockOtherIsland.name + ")")
                        : strings.t("islandAppDockChip")
                      bordered: true
                      selected: dockOnThisIsland
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: {
                        if (root.editingMain) {
                          if (!dockOnThisIsland) root.setDockIsland("main")
                        } else {
                          root.setDockIsland(dockOnThisIsland ? "main" : root.selectedIslandId)
                        }
                      }
                    }

                    Button {
                      visible: root.cfg.searchEnabled
                      readonly property bool searchOnThisIsland: root.cfg.searchIslandId === root.selectedIslandId
                      readonly property var searchOtherIsland: (!searchOnThisIsland && root.cfg.searchIslandId !== "main")
                        ? ConfigStore.findIsland(root.cfg, root.cfg.searchIslandId)
                        : null
                      text: searchOtherIsland
                        ? (strings.t("islandSearchBarChip") + " (" + searchOtherIsland.name + ")")
                        : strings.t("islandSearchBarChip")
                      bordered: true
                      selected: searchOnThisIsland
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: {
                        if (root.editingMain) {
                          if (!searchOnThisIsland) root.setSearchIsland("main")
                        } else {
                          root.setSearchIsland(searchOnThisIsland ? "main" : root.selectedIslandId)
                        }
                      }
                    }
                  }

                  PlainText {
                    text: root.editingMain ? strings.t("islandWidgetsHintMain") : strings.t("islandWidgetsHint")
                    font.pixelSize: Style.font.caption
                    color: Util.alpha(Commons.Color.popups.text, 0.56)
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                  }
                }
              }
            }
            }

            // === Tab 2: Bar Behavior (Visibility, Animation & Shortcut) ===
            ColumnLayout {
              visible: root.activeSection === "behavior"
              Layout.fillWidth: true
              spacing: Style.space(12)

            ScopedSectionHeader {
              text: strings.t("section.visibility")
            }

            // Quick Preview Action (scoped to active island(s) or all islands)
            Button {
              Layout.fillWidth: true
              text: root.editingAll
                ? strings.t("testAnimation")
                : strings.t("testAnimationIsland").arg(root.selectedScopeSummary)
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              onClicked: root.previewAnimation()
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("visibilityMode") }

              ButtonGroup {
                visible: root.editingAll
                value: root.cfg.visibilityMode
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "always", label: strings.t("islandVisibility.always") },
                  { value: "manual", label: strings.t("islandVisibility.manual") },
                  { value: "hover", label: strings.t("islandVisibility.hover") },
                  { value: "timed", label: strings.t("islandVisibility.timed") }
                ]
                onChanged: function(val) { root.setSelectedIslandVisibility(val) }
              }

              ButtonGroup {
                visible: !root.editingAll
                value: root.selectedVisibilityMixed ? "" : (root.activeCfg.visibilityOverride || "inherit")
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "inherit", label: strings.t("islandVisibility.inherit") },
                  { value: "always", label: strings.t("islandVisibility.always") },
                  { value: "manual", label: strings.t("islandVisibility.manual") },
                  { value: "hover", label: strings.t("islandVisibility.hover") },
                  { value: "timed", label: strings.t("islandVisibility.timed") }
                ]
                onChanged: function(val) { root.setSelectedIslandVisibility(val) }
              }

              PlainText {
                text: root.selectedVisibilityMixed
                  ? strings.t("visibilityHint.mixed")
                  : ((!root.editingAll && String(root.activeCfg.visibilityOverride || "inherit") === "inherit")
                    ? strings.t("visibilityHint.synced").arg(strings.t("visibilityMode." + root.cfg.visibilityMode))
                    : strings.t("visibilityHint." + root.activeEffectiveVisibilityMode))
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.62)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("islandDisplays") }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Button {
                  text: strings.t("islandDisplays.all")
                  bordered: true
                  selected: root.activeDisplaysIsAll
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: root.patchActivePlacement({ displays: [] })
                }

                Button {
                  text: strings.t("islandDisplays.primary")
                  tooltipText: root.primaryScreenName.length > 0
                    ? strings.t("islandDisplays.primaryTooltip").arg(root.primaryScreenName)
                    : ""
                  bordered: true
                  selected: root.activeDisplaysIsPrimary
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: root.patchActivePlacement({ displays: [ConfigStore.PRIMARY_DISPLAY_TOKEN] })
                }

                Repeater {
                  model: root.displayPickerEntries

                  Button {
                    required property var modelData
                    readonly property bool displaySelected: !root.selectedDisplaysMixed
                      && !root.activeDisplaysIsAll
                      && !root.activeDisplaysIsPrimary
                      && root.activeDisplays.indexOf(modelData.name) !== -1
                    text: !modelData.connected
                      ? strings.t("islandDisplays.offlineTag").arg(modelData.name)
                      : (modelData.isPrimary && root.connectedScreenList.length > 1
                        ? strings.t("islandDisplays.mainTag").arg(modelData.name)
                        : modelData.name)
                    tooltipText: modelData.connected && modelData.width > 0 && modelData.height > 0
                      ? (modelData.name + " (" + modelData.width + "×" + modelData.height + ")")
                      : modelData.name
                    bordered: true
                    selected: displaySelected
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.toggleDisplayOnSelectedScope(modelData.name)
                  }
                }
              }

              PlainText {
                text: root.selectedDisplaysMixed
                  ? (root.editingAll ? strings.t("islandDisplaysHint.mixed") : strings.t("islandDisplaysHint.mixedSelected"))
                  : (root.activeDisplaysIsAll
                    ? strings.t("islandDisplaysHint.all")
                    : (root.activeDisplaysIsPrimary
                      ? (root.primaryScreenName.length > 0
                        ? strings.t("islandDisplaysHint.primary").arg(root.primaryScreenName)
                        : strings.t("islandDisplaysHint.primaryGeneric"))
                      : strings.t("islandDisplaysHint.specific").arg(root.activeDisplays.join(", "))))
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.62)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            SliderRow {
              visible: root.selectedAnyTimedOrHover
              label: strings.t("autoHideDelay")
              valueText: Commons.I18n.formatNumber(root.activeCfg.autoHideDelay, 2) + " s"
              value: root.activeCfg.autoHideDelay
              minimum: 0.0
              maximum: 30.0
              hardMinimum: 0.0
              hardMaximum: 300.0
              step: 0.25
              resetText: root.activeHasCustomAutoHideDelay ? strings.t("autoHideDelayReset") : ""
              onValueEdited: function(v) { root.patchActiveStyle({ autoHideDelay: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchActiveStyle({ autoHideDelay: null })
            }

            ToggleRow {
              label: strings.t("slideAnimation")
              checked: root.activeCfg.slideAnimation
              onToggled: root.patchActiveStyle({ slideAnimation: !root.activeCfg.slideAnimation })
            }

            ColumnLayout {
              visible: root.activeCfg.slideAnimation
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("slideDirection") }

              ButtonGroup {
                value: root.activeCfg.slideDirection
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "auto", label: strings.t("slideDirection.auto") },
                  { value: "up", label: "↑", tooltip: strings.t("slideDirection.up") },
                  { value: "down", label: "↓", tooltip: strings.t("slideDirection.down") },
                  { value: "left", label: "←", tooltip: strings.t("slideDirection.left") },
                  { value: "right", label: "→", tooltip: strings.t("slideDirection.right") }
                ]
                onChanged: function(val) { root.patchActiveStyle({ slideDirection: val }) }
              }
            }

            SliderRow {
              visible: root.activeCfg.slideAnimation
              label: strings.t("slideDuration")
              valueText: Commons.I18n.formatNumber(root.activeCfg.slideDuration, 2) + " ms"
              value: root.activeCfg.slideDuration
              minimum: 0.0
              maximum: 800.0
              hardMinimum: 0.0
              hardMaximum: 2000.0
              step: 10.0
              onValueEdited: function(v) { root.patchActiveStyle({ slideDuration: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              visible: root.activeCfg.slideAnimation
              label: strings.t("fadeOnHide")
              checked: root.activeCfg.fadeOnHide
              onToggled: root.patchActiveStyle({ fadeOnHide: !root.activeCfg.fadeOnHide })
            }

            // Per-scope shortcut editor: global toggle under All Islands, or a
            // dedicated per-island Hyprland shortcut under Main / Island 2 / etc.
            PlainText {
              visible: root.editingMulti
              text: strings.t("shortcutMultiHint")
              font.pixelSize: Style.font.caption
              color: Util.alpha(Commons.Color.popups.text, 0.58)
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
            }

            ColumnLayout {
              visible: !root.editingMulti
              Layout.fillWidth: true
              spacing: Style.space(10)

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                PlainText {
                  text: (root.editingAll ? strings.t("shortcutCurrent") : strings.t("shortcutIslandCurrent")) + ":"
                  color: Util.alpha(Commons.Color.popups.text, 0.72)
                }
                PlainText {
                  text: root.editingAll
                    ? (root.detectedShortcut
                      ? root.detectedShortcut
                      : (root.defaultShortcutActive ? strings.t("shortcutDefault") : strings.t("shortcutUnbound")))
                    : (root.activeDetectedShortcut.length > 0
                      ? root.activeDetectedShortcut
                      : (root.effectiveGlobalShortcut.length > 0
                        ? strings.t("shortcutIslandUsesGlobal").arg(root.effectiveGlobalShortcut)
                        : strings.t("shortcutIslandNoGlobal")))
                  font.bold: root.editingAll || root.activeDetectedShortcut.length > 0
                  color: root.editingAll
                    ? ((root.detectedShortcut || root.defaultShortcutActive) ? Commons.Color.accent : Commons.Color.urgent)
                    : (root.activeDetectedShortcut.length > 0
                      ? Commons.Color.accent
                      : (root.effectiveGlobalShortcut.length > 0
                        ? Util.alpha(Commons.Color.popups.text, 0.62)
                        : Commons.Color.urgent))
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                }
                Button {
                  visible: !root.editingAll && root.activeDetectedShortcut.length > 0
                  text: strings.t("shortcutClear")
                  bordered: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: {
                    root.recordingShortcut = false
                    root.clearIslandShortcut(root.selectedIslandId, false)
                  }
                }
              }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Repeater {
                  model: root.activeShortcutPresets
                  delegate: Button {
                    required property string modelData
                    text: modelData
                    bordered: true
                    selected: root.shortcutDraft === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: {
                      root.recordingShortcut = false
                      root.shortcutDraft = modelData
                    }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)

                TextField {
                  id: shortcutInput
                  Layout.fillWidth: true
                  text: root.shortcutDraft
                  placeholderText: root.editingAll ? strings.t("shortcutPlaceholder") : strings.t("shortcutIslandPlaceholder")
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onTextEdited: {
                    root.recordingShortcut = false
                    root.shortcutDraft = text
                  }
                  onAccepted: root.applyShortcut(text)
                }

                Button {
                  text: root.recordingShortcut ? strings.t("shortcutRecording") : strings.t("shortcutRecord")
                  bordered: true
                  selected: root.recordingShortcut
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingSearchShortcut = false
                    root.recordingDesktopAppsShortcut = false
                    root.recordingShortcut = !root.recordingShortcut
                    if (root.recordingShortcut) keyScope.forceActiveFocus()
                  }
                }

                Button {
                  text: root.applyingShortcut ? strings.t("shortcutSaving") : strings.t("shortcutApply")
                  bordered: true
                  selected: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingShortcut = false
                    root.applyShortcut(shortcutInput.text)
                  }
                }
              }

              PlainText {
                visible: root.shortcutConflictOwner.length > 0
                text: strings.t("shortcutConflict").arg(root.shortcutConflictOwner)
                font.pixelSize: Style.font.caption
                color: Commons.Color.urgent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                visible: root.shortcutStatus.length > 0
                text: root.shortcutStatus
                font.pixelSize: Style.font.caption
                color: root.shortcutStatusError ? Commons.Color.urgent : Commons.Color.accent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                text: strings.t("shortcutBackupNote")
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.54)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }
            }

            // === Tab 1: Bar Styling (Geometry, Colors & Background, Border) ===
            ColumnLayout {
              visible: root.activeSection === "styling"
              Layout.fillWidth: true
              spacing: Style.space(12)

            ScopedSectionHeader {
              text: strings.t("section.geometry")
            }

            SliderRow {
              label: strings.t("height")
              valueText: Commons.I18n.formatNumber(root.activeCfg.heightPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedBarThicknessPx) + " px"
              value: root.activeCfg.heightPercent
              minimum: 1.5
              maximum: 15.0
              hardMinimum: 0.0
              hardMaximum: 40.0
              step: 0.1
              onValueEdited: function(v) { root.patchActiveStyle({ heightPercent: Math.round(v * 100) / 100 }) }
            }

            AnchorMatrixPicker {
              horizontalAnchor: root.activeAnchors.horizontal
              verticalAnchor: root.activeAnchors.vertical
              verticalBar: root.activeBarVertical
              onAnchorSelected: function(h, v) { root.setActiveAnchorPoint(h, v) }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("offset") }

              GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Style.space(12)
                rowSpacing: Style.space(6)

                SliderRow {
                  compact: true
                  label: strings.t("offset.top")
                  valueText: Commons.I18n.formatNumber(root.activeOffsets.top, 2) + "%"
                  value: root.activeOffsets.top
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) {
                    root.patchActivePlacement(ConfigStore.buildComplementaryOffsetPatch("top", v))
                  }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.bottom")
                  valueText: Commons.I18n.formatNumber(root.activeOffsets.bottom, 2) + "%"
                  value: root.activeOffsets.bottom
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) {
                    root.patchActivePlacement(ConfigStore.buildComplementaryOffsetPatch("bottom", v))
                  }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.left")
                  valueText: Commons.I18n.formatNumber(root.activeOffsets.left, 2) + "%"
                  value: root.activeOffsets.left
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) {
                    root.patchActivePlacement(ConfigStore.buildComplementaryOffsetPatch("left", v))
                  }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.right")
                  valueText: Commons.I18n.formatNumber(root.activeOffsets.right, 2) + "%"
                  value: root.activeOffsets.right
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) {
                    root.patchActivePlacement(ConfigStore.buildComplementaryOffsetPatch("right", v))
                  }
                }
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("islandEdge") }

              ButtonGroup {
                value: root.selectedPositionsMixed ? "" : root.activeBarPosition
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "top", label: strings.t("offset.top") },
                  { value: "bottom", label: strings.t("offset.bottom") },
                  { value: "left", label: strings.t("offset.left") },
                  { value: "right", label: strings.t("offset.right") }
                ]
                onChanged: function(val) {
                  root.switchActiveEdge(val)
                }
              }

              PlainText {
                visible: root.selectedPositionsMixed
                text: strings.t("islandEdgeMixedHint")
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.58)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("lengthMode") }

              ButtonGroup {
                value: root.activeCfg.lengthMode
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "auto", label: strings.t("lengthMode.auto") },
                  { value: "fixed", label: strings.t("lengthMode.fixed") }
                ]
                onChanged: function(val) { root.patchActivePlacement({ lengthMode: val }) }
              }
            }

            SliderRow {
              visible: root.activeCfg.lengthMode === "fixed"
              label: strings.t("lengthPercent")
              valueText: Commons.I18n.formatNumber(root.activeCfg.lengthPercent, 2) + "%"
              value: root.activeCfg.lengthPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) { root.patchActivePlacement({ lengthPercent: Math.round(v * 100) / 100 }) }
            }

            SliderRow {
              label: strings.t("cornerRadius")
              valueText: root.allCornerRadiiEqual
                ? Commons.I18n.formatNumber(root.activeCfg.cornerTopLeftRadiusPercent, 2) + "%"
                : strings.t("cornerRadiusCustom")
              value: root.allCornerRadiiEqual ? root.activeCfg.cornerTopLeftRadiusPercent : root.activeCfg.cornerRadiusPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) {
                var r = Math.round(v * 100) / 100
                root.patchActiveStyle({
                  cornerRadiusPercent: r,
                  cornerTopLeftRadiusPercent: r,
                  cornerTopRightRadiusPercent: r,
                  cornerBottomLeftRadiusPercent: r,
                  cornerBottomRightRadiusPercent: r
                })
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("roundedCorners") }

              GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Style.space(10)
                rowSpacing: Style.space(8)

                CornerControlCell {
                  corner: "topLeft"
                  cornerLabel: strings.t("corner.topLeft")
                  mode: root.activeCfg.cornerTopLeft
                  radiusPercent: root.activeCfg.cornerTopLeftRadiusPercent
                  verticalBar: root.activeBarVertical
                  onCycleNext: root.patchActiveStyle({ cornerTopLeft: ConfigStore.nextCornerMode(root.activeCfg.cornerTopLeft) })
                  onCyclePrev: root.patchActiveStyle({ cornerTopLeft: ConfigStore.prevCornerMode(root.activeCfg.cornerTopLeft) })
                  onRadiusEdited: function(v) { root.patchActiveStyle({ cornerTopLeftRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "topRight"
                  cornerLabel: strings.t("corner.topRight")
                  mode: root.activeCfg.cornerTopRight
                  radiusPercent: root.activeCfg.cornerTopRightRadiusPercent
                  verticalBar: root.activeBarVertical
                  onCycleNext: root.patchActiveStyle({ cornerTopRight: ConfigStore.nextCornerMode(root.activeCfg.cornerTopRight) })
                  onCyclePrev: root.patchActiveStyle({ cornerTopRight: ConfigStore.prevCornerMode(root.activeCfg.cornerTopRight) })
                  onRadiusEdited: function(v) { root.patchActiveStyle({ cornerTopRightRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "bottomLeft"
                  cornerLabel: strings.t("corner.bottomLeft")
                  mode: root.activeCfg.cornerBottomLeft
                  radiusPercent: root.activeCfg.cornerBottomLeftRadiusPercent
                  verticalBar: root.activeBarVertical
                  onCycleNext: root.patchActiveStyle({ cornerBottomLeft: ConfigStore.nextCornerMode(root.activeCfg.cornerBottomLeft) })
                  onCyclePrev: root.patchActiveStyle({ cornerBottomLeft: ConfigStore.prevCornerMode(root.activeCfg.cornerBottomLeft) })
                  onRadiusEdited: function(v) { root.patchActiveStyle({ cornerBottomLeftRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "bottomRight"
                  cornerLabel: strings.t("corner.bottomRight")
                  mode: root.activeCfg.cornerBottomRight
                  radiusPercent: root.activeCfg.cornerBottomRightRadiusPercent
                  verticalBar: root.activeBarVertical
                  onCycleNext: root.patchActiveStyle({ cornerBottomRight: ConfigStore.nextCornerMode(root.activeCfg.cornerBottomRight) })
                  onCyclePrev: root.patchActiveStyle({ cornerBottomRight: ConfigStore.prevCornerMode(root.activeCfg.cornerBottomRight) })
                  onRadiusEdited: function(v) { root.patchActiveStyle({ cornerBottomRightRadiusPercent: v }) }
                }
              }
            }

            SliderRow {
              label: strings.t("sectionGap")
              valueText: Commons.I18n.formatNumber(root.activeCfg.sectionGapPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedSectionGapPx) + " px"
              value: root.activeCfg.sectionGapPercent
              minimum: 0.0
              maximum: 200.0
              hardMinimum: 0.0
              hardMaximum: 500.0
              step: 1.0
              onValueEdited: function(v) { root.patchActiveStyle({ sectionGapPercent: Math.round(v * 100) / 100 }) }
            }

            SliderRow {
              label: strings.t("endPadding")
              valueText: Commons.I18n.formatNumber(root.activeCfg.endPaddingPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedEndPaddingPx) + " px"
              value: root.activeCfg.endPaddingPercent
              minimum: 0.0
              maximum: 150.0
              hardMinimum: 0.0
              hardMaximum: 400.0
              step: 1.0
              onValueEdited: function(v) { root.patchActiveStyle({ endPaddingPercent: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              label: strings.t("reserveSpace")
              hint: strings.t("reserveSpaceHint")
              checked: root.activeCfg.reserveSpace
              onToggled: root.patchActiveStyle({ reserveSpace: !root.activeCfg.reserveSpace })
            }

            ToggleRow {
              visible: root.editingAll
              label: strings.t("showSettingsButton")
              checked: root.settingsWidgetInBar
              onToggled: root.setSettingsWidgetInBar(!root.settingsWidgetInBar)
            }

            PanelSeparator { Layout.fillWidth: true }

            // === 3. Bar Colors & Background ===
            ScopedSectionHeader {
              text: strings.t("section.background")
            }

            ColorPickerField {
              label: strings.t("iconColor")
              placeholder: strings.t("iconColorPlaceholder")
              colorValue: root.activeCfg.iconColor
              themeColor: Commons.Color.bar.text
              accentColor: Commons.Color.accent
              presets: ConfigStore.ACCENT_COLOR_PRESETS
              onColorSelected: function(hex) { root.patchActiveStyle({ iconColor: hex }) }
            }

            SliderRow {
              label: strings.t("textWeight")
              valueText: String(root.activeTextWeight) + " · " + strings.t("textWeight." + ConfigStore.textWeightName(root.activeTextWeight))
              value: root.activeTextWeight
              minimum: 100
              maximum: 900
              hardMinimum: 100
              hardMaximum: 900
              step: 100
              integer: true
              resetText: root.activeTextWeight !== 600 ? strings.t("textWeightReset") : ""
              onValueEdited: function(v) { root.patchActiveStyle({ textWeight: ConfigStore.normalizeTextWeight(v, 600) }) }
              onResetClicked: root.patchActiveStyle({ textWeight: 600 })
            }

            SliderRow {
              label: strings.t("textShadow")
              valueText: Commons.I18n.formatNumber(root.activeTextShadow, 2) + "%"
              value: root.activeTextShadow
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 5.0
              resetText: root.activeTextShadow > 0 ? strings.t("textShadowReset") : ""
              onValueEdited: function(v) { root.patchActiveStyle({ textShadow: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchActiveStyle({ textShadow: 0 })
            }

            ColorPickerField {
              colorValue: root.activeCfg.backgroundColor
              themeColor: Commons.Color.bar.background
              accentColor: Commons.Color.accent
              presets: ConfigStore.COLOR_PRESETS
              onColorSelected: function(hex) { root.patchActiveStyle({ backgroundColor: hex }) }
            }

            SliderRow {
              label: strings.t("backgroundOpacity")
              valueText: root.activeCfg.backgroundOpacity < 0
                ? strings.t("backgroundOpacityAuto").arg(Commons.I18n.formatNumber(root.autoBackgroundOpacity, 2))
                : (Commons.I18n.formatNumber(root.activeCfg.backgroundOpacity, 2) + "%")
              value: root.effectiveBackgroundOpacity
              minimum: 0.0
              maximum: 100.0
              step: 1.0
              resetText: root.activeCfg.backgroundOpacity >= 0 ? strings.t("backgroundOpacityReset") : ""
              onValueEdited: function(v) { root.patchActiveStyle({ backgroundOpacity: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchActiveStyle({ backgroundOpacity: -1 })
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)

                PlainText {
                  text: strings.t("backgroundImage")
                  Layout.fillWidth: true
                }

                PlainText {
                  visible: root.activeCfg.backgroundImage.length > 0
                  text: strings.t("backgroundImageClear")
                  color: clearImgMouse.containsMouse ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.56)
                  font.pixelSize: Style.font.caption
                  font.underline: clearImgMouse.containsMouse

                  MouseArea {
                    id: clearImgMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onWheel: function(wheel) { wheel.accepted = false }
                    onClicked: {
                      root.imagePickerError = ""
                      root.patchActiveStyle({ backgroundImage: "" })
                    }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)

                TextField {
                  id: imagePathField
                  Layout.fillWidth: true
                  placeholderText: strings.t("backgroundImagePlaceholder")
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  Component.onCompleted: text = root.activeCfg.backgroundImage
                  onAccepted: root.commitBackgroundImagePath(text)
                  onEditingFinished: root.commitBackgroundImagePath(text)

                  Connections {
                    target: root
                    function onActiveCfgChanged() {
                      if (!imagePathField.activeFocus && imagePathField.text !== root.activeCfg.backgroundImage) {
                        imagePathField.text = root.activeCfg.backgroundImage
                      }
                    }
                  }
                }

                Button {
                  text: root.hasBackgroundImage ? strings.t("backgroundImageChange") : strings.t("backgroundImageChoose")
                  bordered: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: root.pickBackgroundImage()
                }
              }

              // Live pill preview showing background color + image opacity
              // isolated behind crisp 100%-opacity sample bar labels.
              Item {
                id: bgImagePreview
                visible: root.hasBackgroundImage
                Layout.fillWidth: true
                Layout.preferredHeight: Style.space(40)
                property int previewStatus: Image.Null
                readonly property var previewRadii: ConfigStore.resolveCornerRadii(root.activeCfg, height)
                readonly property real tlRadius: root.activeCfg.cornerTopLeft === "in" ? previewRadii.topLeft : 0
                readonly property real trRadius: root.activeCfg.cornerTopRight === "in" ? previewRadii.topRight : 0
                readonly property real blRadius: root.activeCfg.cornerBottomLeft === "in" ? previewRadii.bottomLeft : 0
                readonly property real brRadius: root.activeCfg.cornerBottomRight === "in" ? previewRadii.bottomRight : 0
                readonly property var previewFlares: ConfigStore.resolveOuterFlareMargins(root.activeCfg, previewRadii, false)
                readonly property bool hasOuterCurve: previewFlares.active
                readonly property real previewBodyWidth: Math.max(1, width - previewFlares.left - previewFlares.right)
                readonly property string silhouettePath: hasOuterCurve
                  ? ConfigStore.pillSilhouettePath(
                      previewBodyWidth, height, previewRadii, false,
                      root.activeCfg.cornerTopLeft, root.activeCfg.cornerTopRight,
                      root.activeCfg.cornerBottomRight, root.activeCfg.cornerBottomLeft,
                      0
                    )
                  : ""

                // Subtle backdrop so transparent/semi-transparent image alpha is easy to inspect.
                Rectangle {
                  anchors.fill: parent
                  visible: !bgImagePreview.hasOuterCurve
                  topLeftRadius: bgImagePreview.tlRadius
                  topRightRadius: bgImagePreview.trRadius
                  bottomLeftRadius: bgImagePreview.blRadius
                  bottomRightRadius: bgImagePreview.brRadius
                  color: Util.alpha(Commons.Color.popups.text, 0.08)
                  border.width: 1
                  border.color: Util.alpha(Commons.Color.popups.text, 0.18)
                }

                // Color underlay layer (controlled by Background Opacity).
                Rectangle {
                  anchors.fill: parent
                  visible: !bgImagePreview.hasOuterCurve
                  topLeftRadius: bgImagePreview.tlRadius
                  topRightRadius: bgImagePreview.trRadius
                  bottomLeftRadius: bgImagePreview.blRadius
                  bottomRightRadius: bgImagePreview.brRadius
                  color: root.effectivePreviewColor
                }

                Loader {
                  anchors.fill: parent
                  active: bgImagePreview.hasOuterCurve
                  sourceComponent: Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                      fillColor: Util.alpha(Commons.Color.popups.text, 0.08)
                      strokeWidth: 1
                      strokeColor: Util.alpha(Commons.Color.popups.text, 0.18)

                      PathSvg {
                        path: bgImagePreview.silhouettePath
                      }
                    }

                    ShapePath {
                      fillColor: root.effectivePreviewColor
                      strokeWidth: 0
                      strokeColor: "transparent"

                      PathSvg {
                        path: bgImagePreview.silhouettePath
                      }
                    }
                  }
                }

                // Background image layer (controlled strictly by Image Opacity).
                Loader {
                  id: previewImgLoader
                  anchors.fill: parent
                  active: root.hasBackgroundImage
                  onActiveChanged: if (!active) bgImagePreview.previewStatus = Image.Null
                  sourceComponent: Item {
                    anchors.fill: parent

                    Rectangle {
                      id: previewRectMask
                      anchors.fill: parent
                      visible: false
                      layer.enabled: true
                      layer.smooth: true
                      topLeftRadius: bgImagePreview.tlRadius
                      topRightRadius: bgImagePreview.trRadius
                      bottomLeftRadius: bgImagePreview.blRadius
                      bottomRightRadius: bgImagePreview.brRadius
                      color: "black"
                    }

                    Loader {
                      id: previewOuterMaskLoader
                      anchors.fill: parent
                      active: bgImagePreview.hasOuterCurve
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
                              path: bgImagePreview.silhouettePath
                            }
                          }
                        }
                      }
                    }

                    Item {
                      id: previewImgViewport
                      anchors.fill: parent
                      visible: false
                      clip: true
                      layer.enabled: true
                      layer.smooth: true

                      readonly property real estScreenX: {
                        const sw = root.refScreenWidth
                        const sh = root.refScreenHeight
                        if (root.activeBarVertical) {
                          const m = ConfigStore.resolveFloatEdgeMarginPx(root.activeCfg, root.activeBarPosition, sw, sh, width)
                          return root.activeBarPosition === "right" ? Math.max(0, sw - width - m) : m
                        }
                        return Math.round(ConfigStore.resolveAlongAxisPosition(root.activeCfg, root.activeBarPosition, sw, width, 0, 0))
                      }
                      readonly property real estScreenY: {
                        const sw = root.refScreenWidth
                        const sh = root.refScreenHeight
                        if (!root.activeBarVertical) {
                          const m = ConfigStore.resolveFloatEdgeMarginPx(root.activeCfg, root.activeBarPosition, sw, sh, height)
                          return root.activeBarPosition === "bottom" ? Math.max(0, sh - height - m) : m
                        }
                        return Math.round(ConfigStore.resolveAlongAxisPosition(root.activeCfg, root.activeBarPosition, sh, height, 0, 0))
                      }
                      readonly property var imgGeo: ConfigStore.resolveBackgroundImageGeometry({
                        fitMode: root.activeCfg.backgroundImageFit || "cover",
                        boxWidth: width,
                        boxHeight: height,
                        imageWidth: previewImg.implicitWidth,
                        imageHeight: previewImg.implicitHeight,
                        screenWidth: root.refScreenWidth,
                        screenHeight: root.refScreenHeight,
                        screenX: estScreenX,
                        screenY: estScreenY
                      })

                      Image {
                        id: previewImg
                        x: previewImgViewport.imgGeo.x
                        y: previewImgViewport.imgGeo.y
                        width: previewImgViewport.imgGeo.width
                        height: previewImgViewport.imgGeo.height
                        transformOrigin: Item.TopLeft
                        scale: previewImgViewport.imgGeo.scale
                        source: root.backgroundImageUrl
                        fillMode: previewImgViewport.imgGeo.fillMode === "stretch"
                          ? Image.Stretch
                          : (previewImgViewport.imgGeo.fillMode === "tile"
                            ? Image.Tile
                            : (previewImgViewport.imgGeo.fillMode === "preserveAspectFit"
                              ? Image.PreserveAspectFit
                              : Image.PreserveAspectCrop))
                        asynchronous: true
                        cache: false
                        smooth: true
                        mipmap: previewImgViewport.imgGeo.scale < 1
                        Component.onCompleted: bgImagePreview.previewStatus = status
                        onStatusChanged: bgImagePreview.previewStatus = status
                      }
                    }

                    MultiEffect {
                      anchors.fill: parent
                      visible: previewImg.status === Image.Ready && root.activeCfg.backgroundImageOpacity > 0
                      source: previewImgViewport
                      maskEnabled: true
                      maskSource: bgImagePreview.hasOuterCurve && previewOuterMaskLoader.item
                        ? previewOuterMaskLoader.item
                        : previewRectMask
                      maskThresholdMin: 0.5
                      maskSpreadAtMin: 1.0
                      opacity: root.activeCfg.backgroundImageOpacity / 100
                    }
                  }
                }

                BarBorderOverlay {
                  anchors.fill: parent
                  borderStyle: root.activeCfg.borderStyle
                  borderColor: root.effectiveBorderColor
                  borderOpacity: ConfigStore.resolveBorderOpacity(root.activeCfg)
                  borderWidth: ConfigStore.resolveBorderWidthPx(root.activeCfg, bgImagePreview.height)
                  topLeftRadius: bgImagePreview.tlRadius
                  topRightRadius: bgImagePreview.trRadius
                  bottomLeftRadius: bgImagePreview.blRadius
                  bottomRightRadius: bgImagePreview.brRadius
                  vertical: false
                  bodyWidth: bgImagePreview.previewBodyWidth
                  bodyHeight: bgImagePreview.height
                  cornerTopLeftRadius: bgImagePreview.previewRadii.topLeft
                  cornerTopRightRadius: bgImagePreview.previewRadii.topRight
                  cornerBottomLeftRadius: bgImagePreview.previewRadii.bottomLeft
                  cornerBottomRightRadius: bgImagePreview.previewRadii.bottomRight
                  cornerTopLeft: root.activeCfg.cornerTopLeft
                  cornerTopRight: root.activeCfg.cornerTopRight
                  cornerBottomLeft: root.activeCfg.cornerBottomLeft
                  cornerBottomRight: root.activeCfg.cornerBottomRight
                }

                // Crisp foreground preview (always 100% opacity).
                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(14) + bgImagePreview.previewFlares.left
                  anchors.rightMargin: Style.space(14) + bgImagePreview.previewFlares.right
                  spacing: Style.space(8)

                  PlainText {
                    text: "1  2  3"
                    color: root.effectiveIconColor
                    font.pixelSize: Style.font.caption
                    font.weight: root.activeTextWeight
                    style: root.activeTextShadow > 0 ? Text.Raised : Text.Normal
                    styleColor: root.effectivePreviewShadowColor
                  }
                  Item { Layout.fillWidth: true }
                  PlainText {
                    text: strings.t("backgroundImagePreviewLabel")
                    color: root.effectiveIconColor
                    font.pixelSize: Style.font.caption
                    font.weight: root.activeTextWeight
                    style: root.activeTextShadow > 0 ? Text.Raised : Text.Normal
                    styleColor: root.effectivePreviewShadowColor
                  }
                  Item { Layout.fillWidth: true }
                  PlainText {
                    text: "100%"
                    color: root.effectiveIconColor
                    font.pixelSize: Style.font.caption
                    font.weight: root.activeTextWeight
                    style: root.activeTextShadow > 0 ? Text.Raised : Text.Normal
                    styleColor: root.effectivePreviewShadowColor
                  }
                }
              }

              PlainText {
                visible: root.imagePickerError.length > 0
                  || (root.hasBackgroundImage && bgImagePreview.previewStatus === Image.Error)
                text: root.imagePickerError.length > 0
                  ? root.imagePickerError
                  : strings.t("backgroundImageLoadError")
                color: Commons.Color.urgent
                font.pixelSize: Style.font.caption
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            ColumnLayout {
              visible: root.hasBackgroundImage
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("backgroundImageFit") }

              GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Style.space(6)
                rowSpacing: Style.space(6)

                Repeater {
                  model: ConfigStore.IMAGE_FIT_MODES

                  Button {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: strings.t("backgroundImageFit." + modelData)
                    bordered: true
                    selected: (root.activeCfg.backgroundImageFit || "cover") === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.patchActiveStyle({ backgroundImageFit: modelData })
                  }
                }
              }

              PlainText {
                visible: (root.activeCfg.backgroundImageFit || "cover") === "screen"
                text: strings.t("backgroundImageFitHint.screen")
                color: Util.alpha(Commons.Color.popups.text, 0.58)
                font.pixelSize: Style.font.caption
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            ColumnLayout {
              visible: root.hasBackgroundImage
              Layout.fillWidth: true
              spacing: Style.space(2)

              SliderRow {
                label: strings.t("backgroundImageOpacity")
                valueText: Commons.I18n.formatNumber(root.activeCfg.backgroundImageOpacity, 2) + "%"
                value: root.activeCfg.backgroundImageOpacity
                minimum: 0.0
                maximum: 100.0
                step: 1.0
                resetText: root.activeCfg.backgroundImageOpacity !== 100 ? strings.t("backgroundImageOpacityReset") : ""
                onValueEdited: function(v) { root.patchActiveStyle({ backgroundImageOpacity: Math.round(v * 100) / 100 }) }
                onResetClicked: root.patchActiveStyle({ backgroundImageOpacity: 100 })
              }

              PlainText {
                text: strings.t("backgroundImageOpacityHint")
                color: Util.alpha(Commons.Color.popups.text, 0.58)
                font.pixelSize: Style.font.caption
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            PanelSeparator { Layout.fillWidth: true }

            // === 4. Bar Border ===
            ScopedSectionHeader {
              text: strings.t("section.border")
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("borderStyle") }

              GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Style.space(6)
                rowSpacing: Style.space(6)

                Repeater {
                  model: ConfigStore.BORDER_STYLES

                  Button {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: strings.t("borderStyle." + modelData)
                    bordered: true
                    selected: root.activeCfg.borderStyle === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.patchActiveStyle({ borderStyle: modelData })
                  }
                }
              }
            }

            // Live pill border preview reflecting active style, color, width,
            // opacity, and 4-corner radii.
            Item {
              id: borderPreview
              visible: root.hasBorder
              Layout.fillWidth: true
              Layout.preferredHeight: Style.space(36)
              readonly property var previewRadii: ConfigStore.resolveCornerRadii(root.activeCfg, height)
              readonly property real tlRadius: root.activeCfg.cornerTopLeft === "in" ? previewRadii.topLeft : 0
              readonly property real trRadius: root.activeCfg.cornerTopRight === "in" ? previewRadii.topRight : 0
              readonly property real blRadius: root.activeCfg.cornerBottomLeft === "in" ? previewRadii.bottomLeft : 0
              readonly property real brRadius: root.activeCfg.cornerBottomRight === "in" ? previewRadii.bottomRight : 0
              readonly property var previewFlares: ConfigStore.resolveOuterFlareMargins(root.activeCfg, previewRadii, false)
              readonly property bool hasOuterCurve: previewFlares.active
              readonly property real previewBodyWidth: Math.max(1, width - previewFlares.left - previewFlares.right)
              readonly property string silhouettePath: hasOuterCurve
                ? ConfigStore.pillSilhouettePath(
                    previewBodyWidth, height, previewRadii, false,
                    root.activeCfg.cornerTopLeft, root.activeCfg.cornerTopRight,
                    root.activeCfg.cornerBottomRight, root.activeCfg.cornerBottomLeft,
                    0
                  )
                : ""

              Rectangle {
                anchors.fill: parent
                visible: !borderPreview.hasOuterCurve
                topLeftRadius: borderPreview.tlRadius
                topRightRadius: borderPreview.trRadius
                bottomLeftRadius: borderPreview.blRadius
                bottomRightRadius: borderPreview.brRadius
                color: Util.alpha(Commons.Color.popups.text, 0.06)
              }

              Rectangle {
                anchors.fill: parent
                visible: !borderPreview.hasOuterCurve
                topLeftRadius: borderPreview.tlRadius
                topRightRadius: borderPreview.trRadius
                bottomLeftRadius: borderPreview.blRadius
                bottomRightRadius: borderPreview.brRadius
                color: root.effectivePreviewColor
              }

              Loader {
                anchors.fill: parent
                active: borderPreview.hasOuterCurve
                sourceComponent: Shape {
                  anchors.fill: parent
                  preferredRendererType: Shape.CurveRenderer

                  ShapePath {
                    fillColor: Util.alpha(Commons.Color.popups.text, 0.06)
                    strokeWidth: 0
                    strokeColor: "transparent"

                    PathSvg {
                      path: borderPreview.silhouettePath
                    }
                  }

                  ShapePath {
                    fillColor: root.effectivePreviewColor
                    strokeWidth: 0
                    strokeColor: "transparent"

                    PathSvg {
                      path: borderPreview.silhouettePath
                    }
                  }
                }
              }

              BarBorderOverlay {
                anchors.fill: parent
                borderStyle: root.activeCfg.borderStyle
                borderColor: root.effectiveBorderColor
                borderOpacity: ConfigStore.resolveBorderOpacity(root.activeCfg)
                borderWidth: ConfigStore.resolveBorderWidthPx(root.activeCfg, borderPreview.height)
                topLeftRadius: borderPreview.tlRadius
                topRightRadius: borderPreview.trRadius
                bottomLeftRadius: borderPreview.blRadius
                bottomRightRadius: borderPreview.brRadius
                vertical: false
                bodyWidth: borderPreview.previewBodyWidth
                bodyHeight: borderPreview.height
                cornerTopLeftRadius: borderPreview.previewRadii.topLeft
                cornerTopRightRadius: borderPreview.previewRadii.topRight
                cornerBottomLeftRadius: borderPreview.previewRadii.bottomLeft
                cornerBottomRightRadius: borderPreview.previewRadii.bottomRight
                cornerTopLeft: root.activeCfg.cornerTopLeft
                cornerTopRight: root.activeCfg.cornerTopRight
                cornerBottomLeft: root.activeCfg.cornerBottomLeft
                cornerBottomRight: root.activeCfg.cornerBottomRight
              }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(14) + borderPreview.previewFlares.left
                anchors.rightMargin: Style.space(14) + borderPreview.previewFlares.right
                spacing: Style.space(8)

                PlainText {
                  text: "1  2  3"
                  color: root.effectiveIconColor
                  font.pixelSize: Style.font.caption
                }
                Item { Layout.fillWidth: true }
                PlainText {
                  text: strings.t("borderPreviewLabel")
                  color: root.effectiveIconColor
                  font.pixelSize: Style.font.caption
                }
                Item { Layout.fillWidth: true }
                PlainText {
                  text: Commons.I18n.formatNumber(root.resolvedBorderWidthPx) + " px"
                  color: root.effectiveIconColor
                  font.pixelSize: Style.font.caption
                }
              }
            }

            ColorPickerField {
              visible: root.hasBorder
              label: strings.t("borderColor")
              placeholder: strings.t("borderColorPlaceholder")
              colorValue: root.activeCfg.borderColor
              themeColor: Commons.Color.popups.border
              accentColor: Commons.Color.accent
              presets: ConfigStore.ACCENT_COLOR_PRESETS
              onColorSelected: function(hex) { root.patchActiveStyle({ borderColor: hex }) }
            }

            SliderRow {
              visible: root.hasBorder
              label: strings.t("borderWidth")
              valueText: Commons.I18n.formatNumber(root.activeCfg.borderWidthPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedBorderWidthPx) + " px"
              value: root.activeCfg.borderWidthPercent
              minimum: 0.0
              maximum: 25.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 0.5
              onValueEdited: function(v) { root.patchActiveStyle({ borderWidthPercent: Math.round(v * 100) / 100 }) }
            }

            SliderRow {
              visible: root.hasBorder
              label: strings.t("borderOpacity")
              valueText: Commons.I18n.formatNumber(root.activeCfg.borderOpacity, 2) + "%"
              value: root.activeCfg.borderOpacity
              minimum: 0.0
              maximum: 100.0
              step: 1.0
              resetText: root.activeCfg.borderOpacity !== 100 ? strings.t("borderOpacityReset") : ""
              onValueEdited: function(v) { root.patchActiveStyle({ borderOpacity: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchActiveStyle({ borderOpacity: 100 })
            }
            }

            // === Tab 3: Merged App Dock ===
            ColumnLayout {
              visible: root.activeSection === "dock"
              Layout.fillWidth: true
              spacing: Style.space(12)

            ScopedSectionHeader {
              text: strings.t("section.dock")
              globalOnly: true
            }

            ToggleRow {
              label: strings.t("dockEnabled")
              hint: strings.t("dockEnabledHint")
              checked: root.cfg.dockEnabled
              onToggled: root.setDockIntegration(!root.cfg.dockEnabled)
            }

            ColumnLayout {
              visible: root.cfg.dockEnabled && root.hasExtraIslands
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("dockHostIsland") }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Button {
                  text: root.cfg.mainName || strings.t("islandMain")
                  bordered: true
                  selected: root.cfg.dockIslandId === "main"
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onHovered: function(h) { root.setHoveredIslandPill("main", h) }
                  onClicked: root.setDockIsland("main")
                }

                Repeater {
                  model: root.cfg.islands

                  Button {
                    required property var modelData
                    text: modelData.name
                    bordered: true
                    selected: root.cfg.dockIslandId === modelData.id
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onHovered: function(h) { root.setHoveredIslandPill(modelData.id, h) }
                    onClicked: root.setDockIsland(modelData.id)
                  }
                }
              }
            }

            ColumnLayout {
              visible: root.cfg.dockEnabled && root.cfg.dockIslandId === "main"
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("dockSection") }

              ButtonGroup {
                value: root.cfg.dockSection
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "left", label: strings.t("dockSection.left") },
                  { value: "centerBegin", label: strings.t("dockSection.centerBegin") },
                  { value: "centerEnd", label: strings.t("dockSection.centerEnd") },
                  { value: "right", label: strings.t("dockSection.right") }
                ]
                onChanged: function(val) { root.patchConfig({ dockSection: val }) }
              }
            }

            SliderRow {
              visible: root.cfg.dockEnabled
              label: strings.t("dockIconScale")
              valueText: Commons.I18n.formatNumber(Math.round(root.activeCfg.dockIconScale * 10000) / 100, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedDockMetrics.iconSize) + " px"
              value: Math.round(root.activeCfg.dockIconScale * 10000) / 100
              minimum: 25.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) { root.patchActiveStyle({ dockIconScale: Math.round(v * 100) / 10000 }) }
            }

            SliderRow {
              visible: root.cfg.dockEnabled
              label: strings.t("dockIconGap")
              valueText: Commons.I18n.formatNumber(root.activeCfg.dockIconGapPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedDockMetrics.iconGap) + " px"
              value: root.activeCfg.dockIconGapPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 200.0
              step: 1.0
              onValueEdited: function(v) { root.patchActiveStyle({ dockIconGapPercent: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              visible: root.cfg.dockEnabled
              label: strings.t("dockShowRunning")
              checked: root.cfg.dockShowRunning
              onToggled: root.patchConfig({ dockShowRunning: !root.cfg.dockShowRunning })
            }

            ToggleRow {
              visible: root.cfg.dockEnabled
              label: strings.t("dockShowAppsButton")
              checked: root.cfg.dockShowAppsButton
              onToggled: root.patchConfig({ dockShowAppsButton: !root.cfg.dockShowAppsButton })
            }
            }

            // === Tab 4: Multifunctional Search Bar ===
            ColumnLayout {
              visible: root.activeSection === "search"
              Layout.fillWidth: true
              spacing: Style.space(12)

            ScopedSectionHeader {
              text: strings.t("section.search")
              globalOnly: true
            }

            ToggleRow {
              label: strings.t("searchEnabled")
              hint: strings.t("searchEnabledHint")
              checked: root.cfg.searchEnabled
              onToggled: root.patchConfig({ searchEnabled: !root.cfg.searchEnabled })
            }

            ToggleRow {
              label: strings.t("desktopAppsSearchEnabled")
              hint: root.cfg.desktopAppsEnabled
                ? strings.t("desktopAppsSearchEnabledHint")
                : strings.t("desktopAppsSearchRequiresGridHint")
              checked: root.cfg.desktopAppsSearchEnabled
              onToggled: root.patchConfig({ desktopAppsSearchEnabled: !root.cfg.desktopAppsSearchEnabled })
            }

            RowLayout {
              visible: root.cfg.desktopAppsSearchEnabled
              Layout.fillWidth: true
              spacing: Style.space(10)

              PlainText {
                text: strings.t("desktopAppsSearchPosition")
                Layout.fillWidth: true
              }

              ButtonGroup {
                value: root.cfg.desktopAppsSearchPosition
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "top", label: strings.t("desktopAppsSearchPosition.top") },
                  { value: "bottom", label: strings.t("desktopAppsSearchPosition.bottom") }
                ]
                onChanged: function(val) { root.patchConfig({ desktopAppsSearchPosition: val }) }
              }
            }

            ToggleRow {
              visible: root.cfg.desktopAppsSearchEnabled
              label: strings.t("desktopAppsSearchFixed")
              hint: strings.t("desktopAppsSearchFixedHint")
              checked: root.cfg.desktopAppsSearchFixed
              onToggled: root.patchConfig({ desktopAppsSearchFixed: !root.cfg.desktopAppsSearchFixed })
            }

            SliderRow {
              visible: root.cfg.desktopAppsSearchEnabled
              label: root.cfg.desktopAppsSearchPosition === "bottom"
                ? strings.t("desktopAppsSearchBottomOffset")
                : strings.t("desktopAppsSearchTopOffset")
              valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsSearchTopOffsetPercent, 2) + "%"
              value: root.cfg.desktopAppsSearchTopOffsetPercent
              minimum: 0.0
              maximum: 40.0
              step: 0.5
              onValueEdited: function(v) { root.patchConfig({ desktopAppsSearchTopOffsetPercent: v }) }
            }

            ToggleRow {
              label: strings.t("searchFilesEnabled")
              hint: strings.t("searchFilesEnabledHint")
              checked: root.cfg.searchFilesEnabled
              onToggled: root.patchConfig({ searchFilesEnabled: !root.cfg.searchFilesEnabled })
            }

            ToggleRow {
              visible: root.cfg.searchFilesEnabled
              label: strings.t("searchFilesShowHidden")
              hint: strings.t("searchFilesShowHiddenHint")
              checked: root.cfg.searchFilesShowHidden
              onToggled: root.patchConfig({ searchFilesShowHidden: !root.cfg.searchFilesShowHidden })
            }

            BorderSurface {
              visible: root.cfg.searchEnabled || root.cfg.desktopAppsSearchEnabled
              Layout.fillWidth: true
              implicitHeight: searchEngineInfoText.implicitHeight + Style.space(14)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
              color: Util.alpha(Commons.Color.popups.text, 0.04)
              borderSpec: Border.flat(Util.alpha(Commons.Color.popups.text, 0.14), 1)

              PlainText {
                id: searchEngineInfoText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                text: strings.t("searchDefaultBrowserInfo").arg(browserProbe.summaryLabel)
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.72)
                wrapMode: Text.WordWrap
              }
            }

            ColumnLayout {
              visible: root.cfg.searchEnabled && root.hasExtraIslands
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("searchHostIsland") }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Button {
                  text: root.cfg.mainName || strings.t("islandMain")
                  bordered: true
                  selected: root.cfg.searchIslandId === "main"
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onHovered: function(h) { root.setHoveredIslandPill("main", h) }
                  onClicked: root.setSearchIsland("main")
                }

                Repeater {
                  model: root.cfg.islands

                  Button {
                    required property var modelData
                    text: modelData.name
                    bordered: true
                    selected: root.cfg.searchIslandId === modelData.id
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onHovered: function(h) { root.setHoveredIslandPill(modelData.id, h) }
                    onClicked: root.setSearchIsland(modelData.id)
                  }
                }
              }
            }

            ColumnLayout {
              visible: root.cfg.searchEnabled && root.cfg.searchIslandId === "main"
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("searchSection") }

              ButtonGroup {
                value: root.cfg.searchSection
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "left", label: strings.t("dockSection.left") },
                  { value: "centerBegin", label: strings.t("dockSection.centerBegin") },
                  { value: "centerEnd", label: strings.t("dockSection.centerEnd") },
                  { value: "right", label: strings.t("dockSection.right") }
                ]
                onChanged: function(val) { root.patchConfig({ searchSection: val }) }
              }
            }

            ColumnLayout {
              visible: root.cfg.searchEnabled || root.cfg.desktopAppsSearchEnabled
              Layout.fillWidth: true
              spacing: Style.space(8)

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                PlainText {
                  text: strings.t("searchShortcutCurrent") + ":"
                  color: Util.alpha(Commons.Color.popups.text, 0.72)
                }
                PlainText {
                  text: root.detectedSearchShortcut.length > 0
                    ? root.detectedSearchShortcut
                    : strings.t("searchShortcutUnset")
                  font.bold: root.detectedSearchShortcut.length > 0
                  color: root.detectedSearchShortcut.length > 0
                    ? Commons.Color.accent
                    : Util.alpha(Commons.Color.popups.text, 0.58)
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                }
                Button {
                  visible: root.detectedSearchShortcut.length > 0
                  text: strings.t("shortcutClear")
                  bordered: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: {
                    root.recordingSearchShortcut = false
                    root.clearSearchShortcut()
                  }
                }
              }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Repeater {
                  model: ShortcutHelper.SEARCH_PRESETS
                  delegate: Button {
                    required property string modelData
                    text: modelData
                    bordered: true
                    selected: root.searchShortcutDraft === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: {
                      root.recordingSearchShortcut = false
                      root.searchShortcutDraft = modelData
                    }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)

                TextField {
                  id: searchShortcutInput
                  Layout.fillWidth: true
                  text: root.searchShortcutDraft
                  placeholderText: strings.t("searchShortcutPlaceholder")
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onTextEdited: {
                    root.recordingSearchShortcut = false
                    root.searchShortcutDraft = text
                  }
                  onAccepted: root.applySearchShortcut(text)
                }

                Button {
                  text: root.recordingSearchShortcut ? strings.t("shortcutRecording") : strings.t("shortcutRecord")
                  bordered: true
                  selected: root.recordingSearchShortcut
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingShortcut = false
                    root.recordingDesktopAppsShortcut = false
                    root.recordingSearchShortcut = !root.recordingSearchShortcut
                    if (root.recordingSearchShortcut) keyScope.forceActiveFocus()
                  }
                }

                Button {
                  text: root.applyingShortcut ? strings.t("shortcutSaving") : strings.t("shortcutApply")
                  bordered: true
                  selected: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingSearchShortcut = false
                    root.applySearchShortcut(searchShortcutInput.text)
                  }
                }
              }

              PlainText {
                visible: root.searchShortcutConflictOwner.length > 0
                text: strings.t("shortcutConflict").arg(root.searchShortcutConflictOwner)
                font.pixelSize: Style.font.caption
                color: Commons.Color.urgent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                visible: root.searchShortcutStatus.length > 0
                text: root.searchShortcutStatus
                font.pixelSize: Style.font.caption
                color: root.searchShortcutStatusError ? Commons.Color.urgent : Commons.Color.accent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }
            }

            // === Tab 5: Wallpaper App Screen ===
            ColumnLayout {
              visible: root.activeSection === "appgrid"
              Layout.fillWidth: true
              spacing: Style.space(12)

            PanelSectionHeader {
              text: strings.t("section.desktopApps")
              foreground: Commons.Color.popups.text
            }

            ToggleRow {
              label: strings.t("desktopAppsEnabled")
              hint: strings.t("desktopAppsEnabledHint")
              checked: root.cfg.desktopAppsEnabled
              onToggled: root.patchConfig({ desktopAppsEnabled: !root.cfg.desktopAppsEnabled })
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                PlainText {
                  text: strings.t("desktopAppsShortcutCurrent") + ":"
                  color: Util.alpha(Commons.Color.popups.text, 0.72)
                }
                PlainText {
                  text: root.detectedDesktopAppsShortcut.length > 0
                    ? root.detectedDesktopAppsShortcut
                    : strings.t("desktopAppsShortcutUnset")
                  font.bold: root.detectedDesktopAppsShortcut.length > 0
                  color: root.detectedDesktopAppsShortcut.length > 0
                    ? Commons.Color.accent
                    : Util.alpha(Commons.Color.popups.text, 0.58)
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                }
                Button {
                  visible: root.detectedDesktopAppsShortcut.length > 0
                  text: strings.t("shortcutClear")
                  bordered: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: {
                    root.recordingDesktopAppsShortcut = false
                    root.clearDesktopAppsShortcut()
                  }
                }
              }

              Flow {
                Layout.fillWidth: true
                spacing: Style.space(6)

                Repeater {
                  model: ShortcutHelper.DESKTOP_APPS_PRESETS
                  delegate: Button {
                    required property string modelData
                    text: modelData
                    bordered: true
                    selected: root.desktopAppsShortcutDraft === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: {
                      root.recordingDesktopAppsShortcut = false
                      root.desktopAppsShortcutDraft = modelData
                    }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)

                TextField {
                  id: desktopAppsShortcutInput
                  Layout.fillWidth: true
                  text: root.desktopAppsShortcutDraft
                  placeholderText: strings.t("desktopAppsShortcutPlaceholder")
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onTextEdited: {
                    root.recordingDesktopAppsShortcut = false
                    root.desktopAppsShortcutDraft = text
                  }
                  onAccepted: root.applyDesktopAppsShortcut(text)
                }

                Button {
                  text: root.recordingDesktopAppsShortcut ? strings.t("shortcutRecording") : strings.t("shortcutRecord")
                  bordered: true
                  selected: root.recordingDesktopAppsShortcut
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingShortcut = false
                    root.recordingSearchShortcut = false
                    root.recordingDesktopAppsShortcut = !root.recordingDesktopAppsShortcut
                    if (root.recordingDesktopAppsShortcut) keyScope.forceActiveFocus()
                  }
                }

                Button {
                  text: root.applyingShortcut ? strings.t("shortcutSaving") : strings.t("shortcutApply")
                  bordered: true
                  selected: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  onClicked: {
                    root.recordingDesktopAppsShortcut = false
                    root.applyDesktopAppsShortcut(desktopAppsShortcutInput.text)
                  }
                }
              }

              PlainText {
                visible: root.desktopAppsShortcutConflictOwner.length > 0
                text: strings.t("shortcutConflict").arg(root.desktopAppsShortcutConflictOwner)
                font.pixelSize: Style.font.caption
                color: Commons.Color.urgent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                visible: root.desktopAppsShortcutStatus.length > 0
                text: root.desktopAppsShortcutStatus
                font.pixelSize: Style.font.caption
                color: root.desktopAppsShortcutStatusError ? Commons.Color.urgent : Commons.Color.accent
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                visible: root.detectedDesktopAppsShortcut.length === 0 && root.cfg.desktopAppsShortcutMode !== "timed"
                text: strings.t("desktopAppsShortcutBehaviorUnboundHint")
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.58)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              ColumnLayout {
                visible: root.detectedDesktopAppsShortcut.length > 0 || root.cfg.desktopAppsShortcutMode === "timed"
                Layout.fillWidth: true
                spacing: Style.space(6)

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(10)

                  PlainText {
                    text: strings.t("desktopAppsShortcutMode")
                    Layout.fillWidth: true
                  }

                  ButtonGroup {
                    options: [
                      { label: strings.t("desktopAppsShortcutMode.toggle"), value: "toggle" },
                      { label: strings.t("desktopAppsShortcutMode.timed"), value: "timed" }
                    ]
                    value: root.cfg.desktopAppsShortcutMode
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    onChanged: function(val) {
                      const nextMode = val === "timed" ? "timed" : "toggle"
                      root.patchConfig({ desktopAppsShortcutMode: nextMode })
                    }
                  }
                }

                PlainText {
                  text: root.cfg.desktopAppsShortcutMode === "timed"
                    ? strings.t("desktopAppsShortcutHint.timed")
                    : strings.t("desktopAppsShortcutHint.toggle")
                  font.pixelSize: Style.font.caption
                  color: Util.alpha(Commons.Color.popups.text, 0.62)
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                }

                SliderRow {
                  visible: root.cfg.desktopAppsShortcutMode === "timed"
                  label: strings.t("desktopAppsAutoHideDelay")
                  valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsAutoHideDelay, 2) + " s"
                  value: root.cfg.desktopAppsAutoHideDelay
                  minimum: 0.0
                  maximum: 30.0
                  hardMinimum: 0.0
                  hardMaximum: 300.0
                  step: 0.25
                  onValueEdited: function(v) {
                    root.patchConfig({ desktopAppsAutoHideDelay: Math.round(v * 100) / 100 })
                  }
                }
              }
            }

            ColumnLayout {
              visible: root.cfg.desktopAppsEnabled
              Layout.fillWidth: true
              spacing: Style.space(10)

              BorderSurface {
                Layout.fillWidth: true
                implicitHeight: gridSearchMirrorRow.implicitHeight + Style.space(14)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
                color: Util.alpha(Commons.Color.popups.text, 0.04)
                borderSpec: Border.flat(Util.alpha(Commons.Color.popups.text, 0.14), 1)

                RowLayout {
                  id: gridSearchMirrorRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(8)

                  PlainText {
                    Layout.fillWidth: true
                    text: strings.t("desktopAppsSearchMirrorHint")
                    font.pixelSize: Style.font.caption
                    color: Util.alpha(Commons.Color.popups.text, 0.72)
                    wrapMode: Text.WordWrap
                  }

                  Button {
                    text: strings.t("nav.openSearchSettings")
                    bordered: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.selectSection("search")
                  }
                }
              }

              RowLayout {
                visible: root.cfg.desktopAppsSearchEnabled
                Layout.fillWidth: true
                spacing: Style.space(10)

                PlainText {
                  text: strings.t("desktopAppsSearchPosition")
                  Layout.fillWidth: true
                }

                ButtonGroup {
                  value: root.cfg.desktopAppsSearchPosition
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  options: [
                    { value: "top", label: strings.t("desktopAppsSearchPosition.top") },
                    { value: "bottom", label: strings.t("desktopAppsSearchPosition.bottom") }
                  ]
                  onChanged: function(val) { root.patchConfig({ desktopAppsSearchPosition: val }) }
                }
              }

              ToggleRow {
                visible: root.cfg.desktopAppsSearchEnabled
                label: strings.t("desktopAppsSearchFixed")
                hint: strings.t("desktopAppsSearchFixedHint")
                checked: root.cfg.desktopAppsSearchFixed
                onToggled: root.patchConfig({ desktopAppsSearchFixed: !root.cfg.desktopAppsSearchFixed })
              }

              SliderRow {
                visible: root.cfg.desktopAppsSearchEnabled
                compact: true
                label: root.cfg.desktopAppsSearchPosition === "bottom"
                  ? strings.t("desktopAppsSearchBottomOffset")
                  : strings.t("desktopAppsSearchTopOffset")
                valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsSearchTopOffsetPercent, 2) + "%"
                value: root.cfg.desktopAppsSearchTopOffsetPercent
                minimum: 0.0
                maximum: 40.0
                step: 0.5
                onValueEdited: function(v) { root.patchConfig({ desktopAppsSearchTopOffsetPercent: v }) }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                PlainText { text: strings.t("desktopAppsScrollDirection") }
                ButtonGroup {
                  Layout.fillWidth: true
                  value: root.cfg.desktopAppsScrollDirection
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  options: [
                    { value: "horizontal", label: strings.t("desktopAppsScroll.horizontal") },
                    { value: "vertical", label: strings.t("desktopAppsScroll.vertical") }
                  ]
                  onChanged: function(val) { root.patchConfig({ desktopAppsScrollDirection: val }) }
                }
              }

              RowLayout {
                visible: root.cfg.desktopAppsScrollDirection === "vertical"
                Layout.fillWidth: true
                spacing: Style.space(10)

                PlainText {
                  text: strings.t("desktopAppsScrollbarPosition")
                  Layout.fillWidth: true
                }

                ButtonGroup {
                  value: root.cfg.desktopAppsScrollbarPosition
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  options: [
                    { value: "left", label: strings.t("desktopAppsScrollbarPosition.left") },
                    { value: "right", label: strings.t("desktopAppsScrollbarPosition.right") }
                  ]
                  onChanged: function(val) { root.patchConfig({ desktopAppsScrollbarPosition: val }) }
                }
              }

              RowLayout {
                visible: root.cfg.desktopAppsScrollDirection === "horizontal"
                Layout.fillWidth: true
                spacing: Style.space(10)

                PlainText {
                  text: strings.t("desktopAppsPageIndicatorPosition")
                  Layout.fillWidth: true
                }

                ButtonGroup {
                  value: root.cfg.desktopAppsPageIndicatorPosition
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  options: [
                    { value: "top", label: strings.t("desktopAppsPageIndicatorPosition.top") },
                    { value: "bottom", label: strings.t("desktopAppsPageIndicatorPosition.bottom") }
                  ]
                  onChanged: function(val) { root.patchConfig({ desktopAppsPageIndicatorPosition: val }) }
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                PlainText { text: strings.t("desktopAppsTileStyle") }
                ButtonGroup {
                  Layout.fillWidth: true
                  value: root.cfg.desktopAppsTileStyle
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  options: [
                    { value: "clean", label: strings.t("desktopAppsStyle.clean") },
                    { value: "glass", label: strings.t("desktopAppsStyle.glass") },
                    { value: "iconOnly", label: strings.t("desktopAppsStyle.iconOnly") }
                  ]
                  onChanged: function(val) { root.patchConfig({ desktopAppsTileStyle: val }) }
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                PlainText { text: strings.t("desktopAppsDisplays") }

                Flow {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Button {
                    text: strings.t("islandDisplays.all")
                    bordered: true
                    selected: root.desktopAppsDisplaysIsAll
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.patchConfig({ desktopAppsDisplays: [] })
                  }

                  Button {
                    text: strings.t("islandDisplays.primary")
                    tooltipText: root.primaryScreenName.length > 0
                      ? strings.t("islandDisplays.primaryTooltip").arg(root.primaryScreenName)
                      : ""
                    bordered: true
                    selected: root.desktopAppsDisplaysIsPrimary
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.patchConfig({ desktopAppsDisplays: [ConfigStore.PRIMARY_DISPLAY_TOKEN] })
                  }

                  Repeater {
                    model: root.desktopAppsDisplayPickerEntries

                    Button {
                      required property var modelData
                      readonly property bool displaySelected: !root.desktopAppsDisplaysIsAll
                        && !root.desktopAppsDisplaysIsPrimary
                        && root.desktopAppsDisplayList.indexOf(modelData.name) !== -1
                      text: !modelData.connected
                        ? strings.t("islandDisplays.offlineTag").arg(modelData.name)
                        : (modelData.isPrimary && root.connectedScreenList.length > 1
                          ? strings.t("islandDisplays.mainTag").arg(modelData.name)
                          : modelData.name)
                      tooltipText: modelData.connected && modelData.width > 0 && modelData.height > 0
                        ? (modelData.name + " (" + modelData.width + "×" + modelData.height + ")")
                        : modelData.name
                      bordered: true
                      selected: displaySelected
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.toggleDesktopAppsDisplay(modelData.name)
                    }
                  }
                }

                PlainText {
                  text: root.desktopAppsDisplaysIsAll
                    ? strings.t("islandDisplaysHint.all")
                    : (root.desktopAppsDisplaysIsPrimary
                      ? (root.primaryScreenName.length > 0
                        ? strings.t("islandDisplaysHint.primary").arg(root.primaryScreenName)
                        : strings.t("islandDisplaysHint.primaryGeneric"))
                      : strings.t("islandDisplaysHint.specific").arg(root.desktopAppsDisplayList.join(", ")))
                  font.pixelSize: Style.font.caption
                  color: Util.alpha(Commons.Color.popups.text, 0.62)
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                }
              }

              SliderRow {
                label: strings.t("desktopAppsColumns")
                valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsColumns, 0)
                value: root.cfg.desktopAppsColumns
                minimum: 2
                maximum: 16
                step: 1
                integer: true
                onValueEdited: function(v) { root.patchConfig({ desktopAppsColumns: Math.round(v) }) }
              }

              SliderRow {
                label: strings.t("desktopAppsRows")
                valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsRows, 0)
                value: root.cfg.desktopAppsRows
                minimum: 2
                maximum: 10
                step: 1
                integer: true
                onValueEdited: function(v) { root.patchConfig({ desktopAppsRows: Math.round(v) }) }
              }

              SliderRow {
                label: strings.t("desktopAppsIconSize")
                valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsIconSizePercent, 2) + "%"
                value: root.cfg.desktopAppsIconSizePercent
                minimum: 2.0
                maximum: 14.0
                step: 0.25
                onValueEdited: function(v) { root.patchConfig({ desktopAppsIconSizePercent: v }) }
              }

              SliderRow {
                label: strings.t("desktopAppsTilePadding")
                valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsTilePaddingPercent, 2) + "%"
                value: root.cfg.desktopAppsTilePaddingPercent
                minimum: 0.0
                maximum: 150.0
                hardMinimum: 0.0
                hardMaximum: 300.0
                step: 1.0
                onValueEdited: function(v) { root.patchConfig({ desktopAppsTilePaddingPercent: v }) }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                PlainText { text: strings.t("desktopAppsMargins") }

                SliderRow {
                  compact: true
                  label: strings.t("offset.top")
                  valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsMarginTopPercent, 2) + "%"
                  value: root.cfg.desktopAppsMarginTopPercent
                  minimum: 0.0
                  maximum: 40.0
                  step: 0.5
                  onValueEdited: function(v) { root.patchConfig({ desktopAppsMarginTopPercent: v }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.bottom")
                  valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsMarginBottomPercent, 2) + "%"
                  value: root.cfg.desktopAppsMarginBottomPercent
                  minimum: 0.0
                  maximum: 40.0
                  step: 0.5
                  onValueEdited: function(v) { root.patchConfig({ desktopAppsMarginBottomPercent: v }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.left")
                  valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsMarginLeftPercent, 2) + "%"
                  value: root.cfg.desktopAppsMarginLeftPercent
                  minimum: 0.0
                  maximum: 40.0
                  step: 0.5
                  onValueEdited: function(v) { root.patchConfig({ desktopAppsMarginLeftPercent: v }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.right")
                  valueText: Commons.I18n.formatNumber(root.cfg.desktopAppsMarginRightPercent, 2) + "%"
                  value: root.cfg.desktopAppsMarginRightPercent
                  minimum: 0.0
                  maximum: 40.0
                  step: 0.5
                  onValueEdited: function(v) { root.patchConfig({ desktopAppsMarginRightPercent: v }) }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                PlainText {
                  Layout.fillWidth: true
                  text: root.cfg.desktopAppsOrder.length > 0
                    ? strings.t("desktopAppsCustomOrderCount").arg(root.cfg.desktopAppsOrder.length)
                    : strings.t("desktopAppsResetOrderHint")
                  font.pixelSize: Style.font.caption
                  color: Util.alpha(Commons.Color.popups.text, 0.62)
                  wrapMode: Text.WordWrap
                }

                Button {
                  enabled: root.cfg.desktopAppsOrder.length > 0
                  text: strings.t("desktopAppsResetOrder")
                  tooltipText: strings.t("desktopAppsResetOrderHint")
                  bordered: true
                  foreground: Commons.Color.popups.text
                  accent: Commons.Color.accent
                  fontSize: Style.font.caption
                  onClicked: root.patchConfig({ desktopAppsOrder: [] })
                }
              }
            }
            }

            // --- Studio Presets ---
            PresetsPane {
              visible: root.activeSection === "presets"
              cfg: root.cfg
              barPosition: root.barPosition
              library: root.presetsLibrary
              loadFailed: root.presetsLoadFailed
              loadErrorCode: root.presetsLoadErrorCode
              usingBackup: root.presetsUsingBackup
              backupAvailable: root.presetsBackupAvailable
              sanitized: root.presetsSanitized
              droppedCount: root.presetsDroppedCount
              sanitizedDismissed: root.presetsSanitizedDismissed
              presetsDisplayPath: root.presetsDisplayPath
              presetsAbsolutePath: root.presetsPath
              lastUndoSnapshot: root.lastPresetUndo
              statusText: root.presetsStatus
              statusError: root.presetsStatusError
              onSavePresetRequested: function(name, categories, scopeMode, islandIds) {
                root.saveNewPreset(name, categories, scopeMode, islandIds)
              }
              onApplyPresetRequested: function(preset, categories, targetMode, targetIslandId, sourceIslandId) {
                root.applyStudioPreset(preset, categories, targetMode, targetIslandId, sourceIslandId)
              }
              onOverwritePresetRequested: function(preset) {
                root.overwriteExistingPreset(preset)
              }
              onRenamePresetRequested: function(presetId, nextName) {
                root.renameExistingPreset(presetId, nextName)
              }
              onDeletePresetRequested: function(presetId, presetName) {
                root.deleteExistingPreset(presetId, presetName)
              }
              onUndoRequested: root.undoLastPresetLoad()
              onDismissUndoRequested: root.lastPresetUndo = null
              onHoverIslandChanged: function(islandId, hovered) {
                root.setHoveredIslandPill(islandId, hovered)
              }
              onReloadPresetsRequested: root.reloadPresetsFile()
              onRestorePresetsBackupRequested: root.restorePresetsFromBackup()
              onCleanSavePresetsRequested: root.cleanSavePresets()
              onResetPresetsRequested: root.forceResetPresetsLibrary()
              onDismissSanitizedRequested: root.presetsSanitizedDismissed = true
              onCopyPathRequested: function(absPath, label) { root.copyPathToClipboard(absPath, label) }
              onOpenFilesSectionRequested: root.selectSection("files")
            }

            // --- Config Files & Recovery ---
            ConfigFilesPane {
              visible: root.activeSection === "files"
              configDisplayPath: root.configDisplayPath
              configAbsolutePath: root.configPath
              configBackupDisplayPath: root.configBackupDisplayPath
              studioConfigDir: root.studioConfigDir
              configLoadFailed: root.configLoadFailed
              configSymlink: root.configSymlink
              configBrokenLink: root.configBrokenLink
              configBackupSymlink: root.configBackupSymlink
              configBackupBrokenLink: root.configBackupBrokenLink
              configLoadErrorCode: root.configLoadErrorCode
              configUsingBackup: root.configUsingBackup
              configBackupAvailable: root.configBackupAvailable
              configSanitized: root.configSanitized
              configSanitizedCount: root.configSanitizedCount
              presetsDisplayPath: root.presetsDisplayPath
              presetsAbsolutePath: root.presetsPath
              presetsBackupDisplayPath: root.presetsBackupDisplayPath
              presetsLoadFailed: root.presetsLoadFailed
              presetsSymlink: root.presetsSymlink
              presetsBrokenLink: root.presetsBrokenLink
              presetsBackupSymlink: root.presetsBackupSymlink
              presetsBackupBrokenLink: root.presetsBackupBrokenLink
              presetsLoadErrorCode: root.presetsLoadErrorCode
              presetsUsingBackup: root.presetsUsingBackup
              presetsBackupAvailable: root.presetsBackupAvailable
              presetsSanitized: root.presetsSanitized
              presetsDroppedCount: root.presetsDroppedCount
              presetsCount: root.presetsLibrary && root.presetsLibrary.presets ? root.presetsLibrary.presets.length : 0
              bindingsDisplayPath: root.bindingsDisplayPath
              bindingsAbsolutePath: root.bindingsPath
              hyprConfigDir: root.hyprConfigDir
              bindingsLoadState: root.bindingsLoadState
              bindingsInspection: root.bindingsInspection
              bindingsLastGoodAvailable: root.lastGoodBindingsState !== null
              bindingsBusy: root.applyingShortcut || root.savingBindingsRepair
              feedbackText: root.filesFeedback
              feedbackError: root.filesFeedbackError
              onCopyPathRequested: function(absPath, label) { root.copyPathToClipboard(absPath, label) }
              onOpenFolderRequested: function(folderPath) { root.openFolderPath(folderPath) }
              onReloadConfigRequested: root.reloadConfigFile()
              onRestoreConfigBackupRequested: root.restoreConfigFromBackup()
              onCleanSaveConfigRequested: root.cleanSaveConfig()
              onResetConfigDefaultsRequested: root.forceResetConfigDefaults()
              onRecoverConfigSymlinkRequested: function(mode) { root.recoverConfigSymlink(mode) }
              onRecoverConfigBackupSymlinkRequested: root.recoverConfigBackupSymlink()
              onReloadPresetsRequested: root.reloadPresetsFile()
              onRestorePresetsBackupRequested: root.restorePresetsFromBackup()
              onCleanSavePresetsRequested: root.cleanSavePresets()
              onResetPresetsLibraryRequested: root.forceResetPresetsLibrary()
              onRecoverPresetsSymlinkRequested: function(mode) { root.recoverPresetsSymlink(mode) }
              onRecoverPresetsBackupSymlinkRequested: root.recoverPresetsBackupSymlink()
              onReloadBindingsRequested: root.reloadBindingsFile()
              onRepairBindingsRequested: function(useLastGood) { root.repairBindingsBlock(useLastGood) }
            }

            Item { Layout.preferredHeight: Style.space(4) }
          }
        }

        // --- Interactive Side Scrollbar ---
        Item {
          id: sideScroller
          readonly property var geom: DockLogic.scrollbarGeometry(
            bodyScroll.contentY,
            bodyScroll.contentHeight,
            bodyScroll.height,
            height,
            Style.space(28)
          )
          readonly property bool active: scrollTrackMouse.containsMouse || scrollTrackMouse.dragging

          visible: geom.scrollable
          anchors.top: bodyScroll.top
          anchors.bottom: bodyScroll.bottom
          anchors.right: parent.right
          anchors.rightMargin: Style.space(4)
          width: Style.space(14)
          z: 50

          // Subtle background rail.
          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: sideScroller.active ? Style.space(6) : Style.space(4)
            radius: width / 2
            color: Util.alpha(Commons.Color.popups.text, sideScroller.active ? 0.14 : 0.06)

            Behavior on width {
              NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }
            Behavior on color {
              ColorAnimation { duration: Style.duration(120) }
            }
          }

          // Draggable thumb.
          Rectangle {
            id: scrollThumb
            anchors.horizontalCenter: parent.horizontalCenter
            y: sideScroller.geom.thumbPos
            width: sideScroller.active ? Style.space(6) : Style.space(4)
            height: sideScroller.geom.thumbLength
            radius: width / 2
            color: scrollTrackMouse.dragging
              ? Commons.Color.accent
              : (scrollTrackMouse.containsMouse
                ? Util.alpha(Commons.Color.accent, 0.80)
                : Util.alpha(Commons.Color.popups.text, bodyScroll.moving ? 0.58 : 0.34))

            Behavior on width {
              NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }
            Behavior on color {
              ColorAnimation { duration: Style.duration(120) }
            }
          }

          WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            target: null
            onWheel: function(event) {
              Util.wheelScroll(bodyScroll, event, Style.space(96))
            }
          }

          MouseArea {
            id: scrollTrackMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            preventStealing: true

            property bool dragging: false
            property real grabOffsetY: 0

            function scrollToThumbY(targetThumbY) {
              const g = sideScroller.geom
              if (!g.scrollable) return
              bodyScroll.contentY = DockLogic.scrollOffsetFromThumb(targetThumbY, g.maxThumbTravel, g.maxScroll)
            }

            onPressed: function(mouse) {
              const g = sideScroller.geom
              if (!g.scrollable) return
              dragging = true
              if (mouse.y >= g.thumbPos && mouse.y <= g.thumbPos + g.thumbLength) {
                grabOffsetY = mouse.y - g.thumbPos
              } else {
                grabOffsetY = g.thumbLength / 2
                scrollToThumbY(mouse.y - grabOffsetY)
              }
            }

            onPositionChanged: function(mouse) {
              if (!dragging) return
              scrollToThumbY(mouse.y - grabOffsetY)
            }

            onReleased: dragging = false
            onCanceled: dragging = false
          }
        }
      }

      // Explicit confirmation before replacing any live Hyprland keybinding.
      ConfirmDialog {
        id: shortcutConfirmDialog
        anchors.fill: parent
        z: 100
        opened: root.pendingConfirmOp !== null
        selectedIndex: 0
        background: Commons.Color.popups.background
        foreground: Commons.Color.popups.text
        scrim: Util.alpha(Commons.Color.menu.scrim, 0.55)
        selectedBackground: Util.alpha(Commons.Color.popups.text, 0.10)
        selectedText: Commons.Color.accent
        cancelText: strings.t("shortcutConfirmKeep")
        confirmText: strings.t("shortcutConfirmReplace")
        message: root.pendingConfirmOp && root.pendingConfirmOp.conflict && root.pendingConfirmOp.op
          ? strings.t(
              root.pendingConfirmOp.ownerChanged && root.pendingConfirmOp.conflict.ambiguous
                ? "shortcutConfirmReplaceAmbiguousMessage"
                : (root.pendingConfirmOp.ownerChanged ? "shortcutConfirmReplaceChangedMessage" : "shortcutConfirmReplaceMessage")
            )
              .arg(root.pendingConfirmOp.conflict.combo)
              .arg(root.pendingConfirmOp.conflict.summary)
              .arg(root.targetActionLabelForScope(root.pendingConfirmOp.op.scope, root.pendingConfirmOp.op.label))
          : ""
        onCanceled: root.cancelShortcutConfirm()
        onConfirmed: root.confirmShortcutReplace()
      }
    }
  }
}

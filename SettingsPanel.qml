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
  property string detectedShortcut: ""
  property string shortcutDraft: ""
  property string shortcutStatus: ""
  property bool shortcutStatusError: false
  property bool previewingHide: false
  property bool recordingShortcut: false
  property bool pickingImage: false
  property string imagePickerError: ""
  property var activeSlider: null
  property string bindingsLoadState: "idle"
  property string bindingsContent: ""
  property string pendingApplyCombo: ""
  property string savingCombo: ""
  readonly property bool applyingShortcut: pendingApplyCombo.length > 0 || savingCombo.length > 0

  readonly property string home: Quickshell.env("HOME")
  readonly property string configPath: home + "/.config/omarchy/" + ConfigStore.CONFIG_FILENAME
  readonly property string shellConfigPath: home + "/.config/omarchy/shell.json"
  readonly property string bindingsPath: home + "/.config/hypr/bindings.lua"
  readonly property string barPosition: root.shell && root.shell.bar ? String(root.shell.bar.position || "bottom") : "bottom"
  readonly property bool barVertical: barPosition === "left" || barPosition === "right"
  readonly property real refScreenWidth: Quickshell.screens.length > 0 && Quickshell.screens[0].width > 0 ? Quickshell.screens[0].width : 1920
  readonly property real refScreenHeight: Quickshell.screens.length > 0 && Quickshell.screens[0].height > 0 ? Quickshell.screens[0].height : 1080
  readonly property int resolvedBarThicknessPx: ConfigStore.resolveThicknessPx(root.cfg, refScreenWidth, refScreenHeight, Style.space(18))
  readonly property string effectiveBarPosition: ConfigStore.resolveAnchoredEdge(root.cfg, barPosition, refScreenWidth, refScreenHeight, resolvedBarThicknessPx).edge
  readonly property int resolvedSectionGapPx: ConfigStore.resolveSectionGapPx(root.cfg, resolvedBarThicknessPx)
  readonly property int resolvedEndPaddingPx: ConfigStore.resolveEndPaddingPx(root.cfg, resolvedBarThicknessPx)
  readonly property int resolvedBorderWidthPx: ConfigStore.resolveBorderWidthPx(root.cfg, resolvedBarThicknessPx)
  readonly property bool allCornerRadiiEqual:
    Math.abs(root.cfg.cornerTopLeftRadiusPercent - root.cfg.cornerTopRightRadiusPercent) < 0.005
    && Math.abs(root.cfg.cornerTopLeftRadiusPercent - root.cfg.cornerBottomLeftRadiusPercent) < 0.005
    && Math.abs(root.cfg.cornerTopLeftRadiusPercent - root.cfg.cornerBottomRightRadiusPercent) < 0.005
  readonly property var resolvedDockMetrics: ConfigStore.resolveDockIconMetrics(root.cfg, resolvedBarThicknessPx)
  property string shellDockVisibility: "first-app"
  property string shellBarBackground: "none"
  property bool settingsWidgetInBar: false
  readonly property string customBackgroundHex: ConfigStore.normalizeHexColor(root.cfg.backgroundColor)
  readonly property bool hasCustomBackgroundColor: customBackgroundHex !== ""
  readonly property string customIconHex: ConfigStore.normalizeHexColor(root.cfg.iconColor)
  readonly property color effectiveIconColor: customIconHex !== "" ? customIconHex : Commons.Color.bar.text
  readonly property bool hasBorder: root.cfg.borderStyle !== "none"
  readonly property string customBorderHex: ConfigStore.normalizeHexColor(root.cfg.borderColor)
  readonly property color effectiveBorderColor: customBorderHex !== "" ? customBorderHex : Commons.Color.popups.border
  readonly property string resolvedBackgroundImagePath: ConfigStore.resolveImageFilePath(root.cfg.backgroundImage, root.home)
  readonly property url backgroundImageUrl: resolvedBackgroundImagePath !== "" ? ConfigStore.toFileUrl(resolvedBackgroundImagePath) : ""
  readonly property bool hasBackgroundImage: resolvedBackgroundImagePath !== ""
  readonly property real autoBackgroundOpacity: hasCustomBackgroundColor
    ? 100.0
    : (shellBarBackground === "opaque" ? 100.0 : (shellBarBackground === "glassy" ? 35.0 : 0.0))
  readonly property real effectiveBackgroundOpacity: root.cfg.backgroundOpacity >= 0 ? root.cfg.backgroundOpacity : root.autoBackgroundOpacity
  readonly property color effectivePreviewBaseColor: hasCustomBackgroundColor ? customBackgroundHex : Commons.Color.bar.background
  readonly property color effectivePreviewColor: effectiveBackgroundOpacity <= 0
    ? "transparent"
    : Qt.rgba(effectivePreviewBaseColor.r, effectivePreviewBaseColor.g, effectivePreviewBaseColor.b, effectiveBackgroundOpacity / 100)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.cfg = ConfigStore.parseJson(text())
    onLoadFailed: root.cfg = ConfigStore.defaults()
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
    }
    onLoadFailed: {
      root.shellDockVisibility = "first-app"
      root.shellBarBackground = "none"
      root.settingsWidgetInBar = false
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
      const detected = ShortcutHelper.detectToggleBinding(content)
      root.detectedShortcut = detected
      if (!root.shortcutDraft) root.shortcutDraft = detected || ShortcutHelper.DEFAULT_SHORTCUT
      if (root.pendingApplyCombo.length > 0) {
        const combo = root.pendingApplyCombo
        root.savingCombo = combo
        root.pendingApplyCombo = ""
        // Defer setText out of FileView.onLoaded so Quickshell finishes clearing
        // the read operation first; otherwise it drops the write's saved signal.
        Qt.callLater(function() { root.commitShortcutWrite(content, combo) })
      }
    }
    onLoadFailed: function(error) {
      const isMissing = (error === FileViewError.FileNotFound)
      root.bindingsLoadState = isMissing ? "missing" : "error"
      root.bindingsContent = ""
      if (isMissing) {
        root.detectedShortcut = ""
        if (!root.shortcutDraft) root.shortcutDraft = ShortcutHelper.DEFAULT_SHORTCUT
        if (root.pendingApplyCombo.length > 0) {
          const combo = root.pendingApplyCombo
          root.savingCombo = combo
          root.pendingApplyCombo = ""
          Qt.callLater(function() { root.commitShortcutWrite("", combo) })
        }
      } else if (root.pendingApplyCombo.length > 0) {
        shortcutOpTimer.stop()
        root.pendingApplyCombo = ""
        root.shortcutStatusError = true
        root.shortcutStatus = strings.t("shortcutReadError")
      }
    }
    onSaved: {
      shortcutOpTimer.stop()
      if (root.savingCombo.length > 0) {
        const applied = root.savingCombo
        root.savingCombo = ""
        root.detectedShortcut = applied
        root.shortcutDraft = applied
        root.shortcutStatusError = false
        root.shortcutStatus = strings.t("shortcutApplied")
        Util.execArgv(["hyprctl", "reload"])
      }
    }
    onSaveFailed: function(error) {
      shortcutOpTimer.stop()
      if (root.savingCombo.length > 0) {
        root.savingCombo = ""
        root.shortcutStatusError = true
        root.shortcutStatus = strings.t("shortcutWriteError")
      }
    }
    onFileChanged: {
      if (!root.applyingShortcut) reload()
    }
  }

  Timer {
    id: shortcutOpTimer
    interval: 5000
    repeat: false
    onTriggered: {
      if (root.pendingApplyCombo.length > 0) {
        root.pendingApplyCombo = ""
        root.shortcutStatusError = true
        root.shortcutStatus = strings.t("shortcutReadError")
      } else if (root.savingCombo.length > 0) {
        root.savingCombo = ""
        root.shortcutStatusError = true
        root.shortcutStatus = strings.t("shortcutWriteError")
      }
    }
  }

  function patchConfig(patch) {
    const next = ConfigStore.withPatch(root.cfg, patch)
    root.cfg = next
    configFile.setText(ConfigStore.serialize(next))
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
      root.patchConfig({
        dockEnabled: true,
        standaloneDockVisibility: curVis,
        standaloneDockManaged: shouldHide
      })
      if (shouldHide) {
        root.shellDockVisibility = "off"
        Util.execArgv(["omarchy-dock", "visibility", "off"])
      }
      return
    }
    const restoreVis = ConfigStore.standaloneDockRestoreTarget(root.cfg)
    root.patchConfig({
      dockEnabled: false,
      standaloneDockManaged: false
    })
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
    root.cfg = next
    configFile.setText(ConfigStore.serialize(next))
    if (wasEnabled && !next.dockEnabled && restoreVis && root.shellDockVisibility === "off") {
      root.shellDockVisibility = restoreVis
      Util.execArgv(["omarchy-dock", "visibility", restoreVis])
    }
  }

  function setVisibilityMode(mode) {
    root.patchConfig({ visibilityMode: mode })
    // Ensure bar-off is cleared when entering manual or hover mode so the bar
    // or edge hover sensor becomes active right away.
    if (mode === "manual" || mode === "hover") {
      Util.execArgv(["omarchy", "toggle", "bar", "off"])
    }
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
    if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + String(k - Qt.Key_F1 + 1)
    if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k)
    if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k)
    return ""
  }

  function captureShortcutEvent(event) {
    if (!root.recordingShortcut) return false
    if (event.key === Qt.Key_Escape) {
      root.recordingShortcut = false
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
    if (combo) {
      root.shortcutDraft = combo
      root.shortcutStatus = ""
      root.shortcutStatusError = false
    } else {
      root.shortcutStatusError = true
      root.shortcutStatus = strings.t("shortcutInvalid")
    }
    event.accepted = true
    return true
  }

  function commitShortcutWrite(existingText, combo) {
    const res = ShortcutHelper.applyToggleBinding(existingText, combo)
    if (!res || !res.ok) {
      shortcutOpTimer.stop()
      root.savingCombo = ""
      root.shortcutStatusError = true
      root.shortcutStatus = (res && res.error === "ambiguous_markers")
        ? strings.t("shortcutAmbiguousMarkers")
        : strings.t("shortcutInvalid")
      return
    }
    if (res.content === existingText) {
      shortcutOpTimer.stop()
      root.savingCombo = ""
      root.detectedShortcut = combo
      root.shortcutDraft = combo
      root.shortcutStatusError = false
      root.shortcutStatus = strings.t("shortcutApplied")
      Util.execArgv(["hyprctl", "reload"])
      return
    }
    root.savingCombo = combo
    shortcutOpTimer.restart()
    bindingsFile.setText(res.content)
  }

  function applyShortcut(rawCombo) {
    if (root.applyingShortcut) return
    const clean = ShortcutHelper.sanitizeCombo(rawCombo)
    if (!clean) {
      root.shortcutStatusError = true
      root.shortcutStatus = strings.t("shortcutInvalid")
      return
    }
    root.shortcutStatusError = false
    root.shortcutStatus = ""
    root.pendingApplyCombo = clean
    root.bindingsLoadState = "loading"
    shortcutOpTimer.restart()
    bindingsFile.reload()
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
          root.patchConfig({ backgroundImage: normalized })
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
      root.patchConfig({ backgroundImage: "" })
      return
    }
    const normalized = ConfigStore.normalizeImagePath(trimmed)
    if (!normalized) {
      root.imagePickerError = strings.t("backgroundImageInvalidPath")
      return
    }
    root.imagePickerError = ""
    root.patchConfig({ backgroundImage: normalized })
  }

  function previewAnimation() {
    if (root.previewingHide) return
    root.previewingHide = true
    Util.execArgv(["omarchy", "toggle", "bar"])
    previewRestoreTimer.restart()
  }

  Timer {
    id: previewRestoreTimer
    interval: Math.max(450, Number(root.cfg.slideDuration || 200) + 420)
    repeat: false
    onTriggered: {
      Util.execArgv(["omarchy", "toggle", "bar"])
      root.previewingHide = false
    }
  }

  function open(payloadJson) {
    configFile.reload()
    shellConfigFile.reload()
    bindingsFile.reload()
    root.activeSlider = null
    root.shortcutStatus = ""
    root.shortcutStatusError = false
    root.imagePickerError = ""
    root.opened = true
    Qt.callLater(function() {
      if (root.opened) keyScope.forceActiveFocus()
    })
  }

  function close() {
    root.opened = false
    root.recordingShortcut = false
    root.pickingImage = false
    root.imagePickerError = ""
    if (imagePickerProc.running) imagePickerProc.running = false
    imagePickerFinalizeFallback.stop()
    root.activeSlider = null
    root.pendingApplyCombo = ""
    root.shortcutStatus = ""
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

  OverlayWindow {
    id: overlay
    shown: root.opened && !root.pickingImage
    WlrLayershell.namespace: "omarchy-keyboard-panel"
    shownLayer: WlrLayer.Overlay
    shownKeyboardFocus: WlrKeyboardFocus.Exclusive

    // Transparent scrim click dismisses the settings card.
    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    Item {
      id: keyScope
      anchors.fill: parent
      focus: root.opened
      Keys.onPressed: function(event) {
        if (root.recordingShortcut) {
          root.captureShortcutEvent(event)
          return
        }
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
          event.accepted = true
        }
      }

      readonly property real cardWidth: Math.min(Style.space(460), Math.max(Style.space(320), parent.width - Style.space(48)))
      readonly property real maxCardHeight: Math.min(Style.space(660), Math.max(Style.space(320), parent.height - Style.space(110)))

      BorderSurface {
        id: card
        width: keyScope.cardWidth
        height: Math.min(keyScope.maxCardHeight, contentCol.implicitHeight + headerBar.height + Style.space(38))
        x: Math.round((parent.width - width) / 2)
        // Offset slightly away from the bar edge so the user can watch the
        // live bar morph while dragging sliders.
        y: Math.round(
          root.effectiveBarPosition === "bottom"
            ? Math.max(Style.space(24), (parent.height - height) / 2 - Style.space(28))
            : (root.effectiveBarPosition === "top"
              ? Math.min(parent.height - height - Style.space(24), (parent.height - height) / 2 + Style.space(28))
              : (parent.height - height) / 2)
        )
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

        // Prevent clicks inside the card from closing the scrim, and re-lock any
        // active slider when clicking empty space.
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          onClicked: root.activeSlider = null
        }

        // Passive press observer sitting above Flickable and all child controls:
        // sees every click anywhere inside the card without stealing grabs,
        // and immediately re-locks any active slider when clicking outside it.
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
        }

        // --- Header ---
        Item {
          id: headerBar
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: Style.space(58)

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(18)
            anchors.rightMargin: Style.space(14)
            spacing: Style.space(8)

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
              text: strings.t("resetDefaults")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              onClicked: root.resetDefaults()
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

        // --- Scrollable body ---
        Flickable {
          id: bodyScroll
          anchors.top: headerBar.bottom
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.topMargin: Style.space(10)
          anchors.bottomMargin: Style.space(14)
          anchors.leftMargin: Style.space(18)
          anchors.rightMargin: Style.space(18)
          contentWidth: width
          contentHeight: contentCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          ColumnLayout {
            id: contentCol
            width: bodyScroll.width
            spacing: Style.space(12)

            // === Quick Preview Action ===
            Button {
              Layout.fillWidth: true
              text: strings.t("testAnimation")
              bordered: true
              foreground: Commons.Color.popups.text
              accent: Commons.Color.accent
              onClicked: root.previewAnimation()
            }

            PanelSeparator { Layout.fillWidth: true }

            // === 1. Visibility, Animation & Shortcut ===
            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.visibility")
              foreground: Commons.Color.popups.text
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("visibilityMode") }

              ButtonGroup {
                value: root.cfg.visibilityMode
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "manual", label: strings.t("visibilityMode.manual") },
                  { value: "hover", label: strings.t("visibilityMode.hover") },
                  { value: "timed", label: strings.t("visibilityMode.timed") }
                ]
                onChanged: function(val) { root.setVisibilityMode(val) }
              }

              PlainText {
                text: strings.t("visibilityHint." + root.cfg.visibilityMode)
                font.pixelSize: Style.font.caption
                color: Util.alpha(Commons.Color.popups.text, 0.62)
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }
            }

            SliderRow {
              visible: root.cfg.visibilityMode === "hover" || root.cfg.visibilityMode === "timed"
              label: strings.t("autoHideDelay")
              valueText: Commons.I18n.formatNumber(root.cfg.autoHideDelay, 2) + " s"
              value: root.cfg.autoHideDelay
              minimum: 0.0
              maximum: 30.0
              hardMinimum: 0.0
              hardMaximum: 300.0
              step: 0.25
              onValueEdited: function(v) { root.patchConfig({ autoHideDelay: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              label: strings.t("slideAnimation")
              checked: root.cfg.slideAnimation
              onToggled: root.patchConfig({ slideAnimation: !root.cfg.slideAnimation })
            }

            ColumnLayout {
              visible: root.cfg.slideAnimation
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("slideDirection") }

              ButtonGroup {
                value: root.cfg.slideDirection
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "auto", label: strings.t("slideDirection.auto") },
                  { value: "up", label: "↑", tooltip: strings.t("slideDirection.up") },
                  { value: "down", label: "↓", tooltip: strings.t("slideDirection.down") },
                  { value: "left", label: "←", tooltip: strings.t("slideDirection.left") },
                  { value: "right", label: "→", tooltip: strings.t("slideDirection.right") }
                ]
                onChanged: function(val) { root.patchConfig({ slideDirection: val }) }
              }
            }

            SliderRow {
              visible: root.cfg.slideAnimation
              label: strings.t("slideDuration")
              valueText: Commons.I18n.formatNumber(root.cfg.slideDuration, 2) + " ms"
              value: root.cfg.slideDuration
              minimum: 0.0
              maximum: 800.0
              hardMinimum: 0.0
              hardMaximum: 2000.0
              step: 10.0
              onValueEdited: function(v) { root.patchConfig({ slideDuration: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              visible: root.cfg.slideAnimation
              label: strings.t("fadeOnHide")
              checked: root.cfg.fadeOnHide
              onToggled: root.patchConfig({ fadeOnHide: !root.cfg.fadeOnHide })
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              PlainText {
                text: strings.t("shortcutCurrent") + ":"
                color: Util.alpha(Commons.Color.popups.text, 0.72)
              }
              PlainText {
                text: root.detectedShortcut || strings.t("shortcutDefault")
                font.bold: true
                color: Commons.Color.accent
                Layout.fillWidth: true
                elide: Text.ElideRight
              }
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.space(6)

              Repeater {
                model: ShortcutHelper.PRESETS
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
                placeholderText: strings.t("shortcutPlaceholder")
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

            PanelSeparator { Layout.fillWidth: true }

            // === 2. Bar Geometry ===
            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.geometry")
              foreground: Commons.Color.popups.text
            }

            SliderRow {
              label: strings.t("height")
              valueText: Commons.I18n.formatNumber(root.cfg.heightPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedBarThicknessPx) + " px"
              value: root.cfg.heightPercent
              minimum: 1.5
              maximum: 15.0
              hardMinimum: 0.0
              hardMaximum: 40.0
              step: 0.1
              onValueEdited: function(v) { root.patchConfig({ heightPercent: Math.round(v * 100) / 100 }) }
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
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetTopPercent, 2) + "%"
                  value: root.cfg.offsetTopPercent
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) { root.patchConfig({ offsetTopPercent: Math.round(v * 100) / 100 }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.bottom")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetBottomPercent, 2) + "%"
                  value: root.cfg.offsetBottomPercent
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) { root.patchConfig({ offsetBottomPercent: Math.round(v * 100) / 100 }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.left")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetLeftPercent, 2) + "%"
                  value: root.cfg.offsetLeftPercent
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) { root.patchConfig({ offsetLeftPercent: Math.round(v * 100) / 100 }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.right")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetRightPercent, 2) + "%"
                  value: root.cfg.offsetRightPercent
                  minimum: 0.0
                  maximum: 100.0
                  hardMinimum: 0.0
                  hardMaximum: 100.0
                  step: 0.25
                  onValueEdited: function(v) { root.patchConfig({ offsetRightPercent: Math.round(v * 100) / 100 }) }
                }
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("lengthMode") }

              ButtonGroup {
                value: root.cfg.lengthMode
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "auto", label: strings.t("lengthMode.auto") },
                  { value: "fixed", label: strings.t("lengthMode.fixed") }
                ]
                onChanged: function(val) { root.patchConfig({ lengthMode: val }) }
              }
            }

            SliderRow {
              visible: root.cfg.lengthMode === "fixed"
              label: strings.t("lengthPercent")
              valueText: Commons.I18n.formatNumber(root.cfg.lengthPercent, 2) + "%"
              value: root.cfg.lengthPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) { root.patchConfig({ lengthPercent: Math.round(v * 100) / 100 }) }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("barAlignment") }

              ButtonGroup {
                value: root.cfg.barAlignment
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                options: [
                  { value: "start", label: root.barVertical ? strings.t("barAlignment.top") : strings.t("barAlignment.left") },
                  { value: "center", label: strings.t("barAlignment.center") },
                  { value: "end", label: root.barVertical ? strings.t("barAlignment.bottom") : strings.t("barAlignment.right") }
                ]
                onChanged: function(val) { root.patchConfig({ barAlignment: val }) }
              }
            }

            SliderRow {
              label: strings.t("cornerRadius")
              valueText: root.allCornerRadiiEqual
                ? Commons.I18n.formatNumber(root.cfg.cornerTopLeftRadiusPercent, 2) + "%"
                : strings.t("cornerRadiusCustom")
              value: root.allCornerRadiiEqual ? root.cfg.cornerTopLeftRadiusPercent : root.cfg.cornerRadiusPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) {
                var r = Math.round(v * 100) / 100
                root.patchConfig({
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
                  mode: root.cfg.cornerTopLeft
                  radiusPercent: root.cfg.cornerTopLeftRadiusPercent
                  verticalBar: root.barVertical
                  onCycleNext: root.patchConfig({ cornerTopLeft: ConfigStore.nextCornerMode(root.cfg.cornerTopLeft) })
                  onCyclePrev: root.patchConfig({ cornerTopLeft: ConfigStore.prevCornerMode(root.cfg.cornerTopLeft) })
                  onRadiusEdited: function(v) { root.patchConfig({ cornerTopLeftRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "topRight"
                  cornerLabel: strings.t("corner.topRight")
                  mode: root.cfg.cornerTopRight
                  radiusPercent: root.cfg.cornerTopRightRadiusPercent
                  verticalBar: root.barVertical
                  onCycleNext: root.patchConfig({ cornerTopRight: ConfigStore.nextCornerMode(root.cfg.cornerTopRight) })
                  onCyclePrev: root.patchConfig({ cornerTopRight: ConfigStore.prevCornerMode(root.cfg.cornerTopRight) })
                  onRadiusEdited: function(v) { root.patchConfig({ cornerTopRightRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "bottomLeft"
                  cornerLabel: strings.t("corner.bottomLeft")
                  mode: root.cfg.cornerBottomLeft
                  radiusPercent: root.cfg.cornerBottomLeftRadiusPercent
                  verticalBar: root.barVertical
                  onCycleNext: root.patchConfig({ cornerBottomLeft: ConfigStore.nextCornerMode(root.cfg.cornerBottomLeft) })
                  onCyclePrev: root.patchConfig({ cornerBottomLeft: ConfigStore.prevCornerMode(root.cfg.cornerBottomLeft) })
                  onRadiusEdited: function(v) { root.patchConfig({ cornerBottomLeftRadiusPercent: v }) }
                }

                CornerControlCell {
                  corner: "bottomRight"
                  cornerLabel: strings.t("corner.bottomRight")
                  mode: root.cfg.cornerBottomRight
                  radiusPercent: root.cfg.cornerBottomRightRadiusPercent
                  verticalBar: root.barVertical
                  onCycleNext: root.patchConfig({ cornerBottomRight: ConfigStore.nextCornerMode(root.cfg.cornerBottomRight) })
                  onCyclePrev: root.patchConfig({ cornerBottomRight: ConfigStore.prevCornerMode(root.cfg.cornerBottomRight) })
                  onRadiusEdited: function(v) { root.patchConfig({ cornerBottomRightRadiusPercent: v }) }
                }
              }
            }

            SliderRow {
              label: strings.t("sectionGap")
              valueText: Commons.I18n.formatNumber(root.cfg.sectionGapPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedSectionGapPx) + " px"
              value: root.cfg.sectionGapPercent
              minimum: 0.0
              maximum: 200.0
              hardMinimum: 0.0
              hardMaximum: 500.0
              step: 1.0
              onValueEdited: function(v) { root.patchConfig({ sectionGapPercent: Math.round(v * 100) / 100 }) }
            }

            SliderRow {
              label: strings.t("endPadding")
              valueText: Commons.I18n.formatNumber(root.cfg.endPaddingPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedEndPaddingPx) + " px"
              value: root.cfg.endPaddingPercent
              minimum: 0.0
              maximum: 150.0
              hardMinimum: 0.0
              hardMaximum: 400.0
              step: 1.0
              onValueEdited: function(v) { root.patchConfig({ endPaddingPercent: Math.round(v * 100) / 100 }) }
            }

            ToggleRow {
              label: strings.t("reserveSpace")
              hint: strings.t("reserveSpaceHint")
              checked: root.cfg.reserveSpace
              onToggled: root.patchConfig({ reserveSpace: !root.cfg.reserveSpace })
            }

            ToggleRow {
              label: strings.t("showSettingsButton")
              checked: root.settingsWidgetInBar
              onToggled: root.setSettingsWidgetInBar(!root.settingsWidgetInBar)
            }

            PanelSeparator { Layout.fillWidth: true }

            // === 3. Bar Colors & Background ===
            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.background")
              foreground: Commons.Color.popups.text
            }

            ColorPickerField {
              label: strings.t("iconColor")
              placeholder: strings.t("iconColorPlaceholder")
              colorValue: root.cfg.iconColor
              themeColor: Commons.Color.bar.text
              accentColor: Commons.Color.accent
              presets: ConfigStore.ACCENT_COLOR_PRESETS
              onColorSelected: function(hex) { root.patchConfig({ iconColor: hex }) }
            }

            ColorPickerField {
              colorValue: root.cfg.backgroundColor
              themeColor: Commons.Color.bar.background
              accentColor: Commons.Color.accent
              presets: ConfigStore.COLOR_PRESETS
              onColorSelected: function(hex) { root.patchConfig({ backgroundColor: hex }) }
            }

            SliderRow {
              label: strings.t("backgroundOpacity")
              valueText: root.cfg.backgroundOpacity < 0
                ? strings.t("backgroundOpacityAuto").arg(Commons.I18n.formatNumber(root.autoBackgroundOpacity, 2))
                : (Commons.I18n.formatNumber(root.cfg.backgroundOpacity, 2) + "%")
              value: root.effectiveBackgroundOpacity
              minimum: 0.0
              maximum: 100.0
              step: 1.0
              resetText: root.cfg.backgroundOpacity >= 0 ? strings.t("backgroundOpacityReset") : ""
              onValueEdited: function(v) { root.patchConfig({ backgroundOpacity: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchConfig({ backgroundOpacity: -1 })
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
                  visible: root.cfg.backgroundImage.length > 0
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
                      root.patchConfig({ backgroundImage: "" })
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
                  Component.onCompleted: text = root.cfg.backgroundImage
                  onAccepted: root.commitBackgroundImagePath(text)
                  onEditingFinished: root.commitBackgroundImagePath(text)

                  Connections {
                    target: root
                    function onCfgChanged() {
                      if (!imagePathField.activeFocus && imagePathField.text !== root.cfg.backgroundImage) {
                        imagePathField.text = root.cfg.backgroundImage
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
                readonly property var previewRadii: ConfigStore.resolveCornerRadii(root.cfg, height)
                readonly property real tlRadius: root.cfg.cornerTopLeft === "in" ? previewRadii.topLeft : 0
                readonly property real trRadius: root.cfg.cornerTopRight === "in" ? previewRadii.topRight : 0
                readonly property real blRadius: root.cfg.cornerBottomLeft === "in" ? previewRadii.bottomLeft : 0
                readonly property real brRadius: root.cfg.cornerBottomRight === "in" ? previewRadii.bottomRight : 0
                readonly property var previewFlares: ConfigStore.resolveOuterFlareMargins(root.cfg, previewRadii, false)
                readonly property bool hasOuterCurve: previewFlares.active
                readonly property real previewBodyWidth: Math.max(1, width - previewFlares.left - previewFlares.right)
                readonly property string silhouettePath: hasOuterCurve
                  ? ConfigStore.pillSilhouettePath(
                      previewBodyWidth, height, previewRadii, false,
                      root.cfg.cornerTopLeft, root.cfg.cornerTopRight,
                      root.cfg.cornerBottomRight, root.cfg.cornerBottomLeft,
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

                    Image {
                      id: previewImg
                      anchors.fill: parent
                      visible: false
                      clip: true
                      source: root.backgroundImageUrl
                      fillMode: Image.PreserveAspectCrop
                      asynchronous: true
                      cache: false
                      smooth: true
                      Component.onCompleted: bgImagePreview.previewStatus = status
                      onStatusChanged: bgImagePreview.previewStatus = status
                    }

                    MultiEffect {
                      anchors.fill: parent
                      visible: previewImg.status === Image.Ready && root.cfg.backgroundImageOpacity > 0
                      source: previewImg
                      maskEnabled: true
                      maskSource: bgImagePreview.hasOuterCurve && previewOuterMaskLoader.item
                        ? previewOuterMaskLoader.item
                        : previewRectMask
                      maskThresholdMin: 0.5
                      maskSpreadAtMin: 1.0
                      opacity: root.cfg.backgroundImageOpacity / 100
                    }
                  }
                }

                BarBorderOverlay {
                  anchors.fill: parent
                  borderStyle: root.cfg.borderStyle
                  borderColor: root.effectiveBorderColor
                  borderOpacity: ConfigStore.resolveBorderOpacity(root.cfg)
                  borderWidth: ConfigStore.resolveBorderWidthPx(root.cfg, bgImagePreview.height)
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
                  cornerTopLeft: root.cfg.cornerTopLeft
                  cornerTopRight: root.cfg.cornerTopRight
                  cornerBottomLeft: root.cfg.cornerBottomLeft
                  cornerBottomRight: root.cfg.cornerBottomRight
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
                  }
                  Item { Layout.fillWidth: true }
                  PlainText {
                    text: strings.t("backgroundImagePreviewLabel")
                    color: root.effectiveIconColor
                    font.pixelSize: Style.font.caption
                  }
                  Item { Layout.fillWidth: true }
                  PlainText {
                    text: "100%"
                    color: root.effectiveIconColor
                    font.pixelSize: Style.font.caption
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
              spacing: Style.space(2)

              SliderRow {
                label: strings.t("backgroundImageOpacity")
                valueText: Commons.I18n.formatNumber(root.cfg.backgroundImageOpacity, 2) + "%"
                value: root.cfg.backgroundImageOpacity
                minimum: 0.0
                maximum: 100.0
                step: 1.0
                resetText: root.cfg.backgroundImageOpacity !== 100 ? strings.t("backgroundImageOpacityReset") : ""
                onValueEdited: function(v) { root.patchConfig({ backgroundImageOpacity: Math.round(v * 100) / 100 }) }
                onResetClicked: root.patchConfig({ backgroundImageOpacity: 100 })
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
            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.border")
              foreground: Commons.Color.popups.text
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
                    selected: root.cfg.borderStyle === modelData
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.caption
                    onClicked: root.patchConfig({ borderStyle: modelData })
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
              readonly property var previewRadii: ConfigStore.resolveCornerRadii(root.cfg, height)
              readonly property real tlRadius: root.cfg.cornerTopLeft === "in" ? previewRadii.topLeft : 0
              readonly property real trRadius: root.cfg.cornerTopRight === "in" ? previewRadii.topRight : 0
              readonly property real blRadius: root.cfg.cornerBottomLeft === "in" ? previewRadii.bottomLeft : 0
              readonly property real brRadius: root.cfg.cornerBottomRight === "in" ? previewRadii.bottomRight : 0
              readonly property var previewFlares: ConfigStore.resolveOuterFlareMargins(root.cfg, previewRadii, false)
              readonly property bool hasOuterCurve: previewFlares.active
              readonly property real previewBodyWidth: Math.max(1, width - previewFlares.left - previewFlares.right)
              readonly property string silhouettePath: hasOuterCurve
                ? ConfigStore.pillSilhouettePath(
                    previewBodyWidth, height, previewRadii, false,
                    root.cfg.cornerTopLeft, root.cfg.cornerTopRight,
                    root.cfg.cornerBottomRight, root.cfg.cornerBottomLeft,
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
                borderStyle: root.cfg.borderStyle
                borderColor: root.effectiveBorderColor
                borderOpacity: ConfigStore.resolveBorderOpacity(root.cfg)
                borderWidth: ConfigStore.resolveBorderWidthPx(root.cfg, borderPreview.height)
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
                cornerTopLeft: root.cfg.cornerTopLeft
                cornerTopRight: root.cfg.cornerTopRight
                cornerBottomLeft: root.cfg.cornerBottomLeft
                cornerBottomRight: root.cfg.cornerBottomRight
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
              colorValue: root.cfg.borderColor
              themeColor: Commons.Color.popups.border
              accentColor: Commons.Color.accent
              presets: ConfigStore.ACCENT_COLOR_PRESETS
              onColorSelected: function(hex) { root.patchConfig({ borderColor: hex }) }
            }

            SliderRow {
              visible: root.hasBorder
              label: strings.t("borderWidth")
              valueText: Commons.I18n.formatNumber(root.cfg.borderWidthPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedBorderWidthPx) + " px"
              value: root.cfg.borderWidthPercent
              minimum: 0.0
              maximum: 25.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 0.5
              onValueEdited: function(v) { root.patchConfig({ borderWidthPercent: Math.round(v * 100) / 100 }) }
            }

            SliderRow {
              visible: root.hasBorder
              label: strings.t("borderOpacity")
              valueText: Commons.I18n.formatNumber(root.cfg.borderOpacity, 2) + "%"
              value: root.cfg.borderOpacity
              minimum: 0.0
              maximum: 100.0
              step: 1.0
              resetText: root.cfg.borderOpacity !== 100 ? strings.t("borderOpacityReset") : ""
              onValueEdited: function(v) { root.patchConfig({ borderOpacity: Math.round(v * 100) / 100 }) }
              onResetClicked: root.patchConfig({ borderOpacity: 100 })
            }

            PanelSeparator { Layout.fillWidth: true }

            // === 5. Merged App Dock ===
            PanelSectionHeader {
              Layout.fillWidth: true
              text: strings.t("section.dock")
              foreground: Commons.Color.popups.text
            }

            ToggleRow {
              label: strings.t("dockEnabled")
              hint: strings.t("dockEnabledHint")
              checked: root.cfg.dockEnabled
              onToggled: root.setDockIntegration(!root.cfg.dockEnabled)
            }

            ColumnLayout {
              visible: root.cfg.dockEnabled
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
              valueText: Commons.I18n.formatNumber(Math.round(root.cfg.dockIconScale * 10000) / 100, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedDockMetrics.iconSize) + " px"
              value: Math.round(root.cfg.dockIconScale * 10000) / 100
              minimum: 25.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 100.0
              step: 1.0
              onValueEdited: function(v) { root.patchConfig({ dockIconScale: Math.round(v * 100) / 10000 }) }
            }

            SliderRow {
              visible: root.cfg.dockEnabled
              label: strings.t("dockIconGap")
              valueText: Commons.I18n.formatNumber(root.cfg.dockIconGapPercent, 2) + "% · " + Commons.I18n.formatNumber(root.resolvedDockMetrics.iconGap) + " px"
              value: root.cfg.dockIconGapPercent
              minimum: 0.0
              maximum: 100.0
              hardMinimum: 0.0
              hardMaximum: 200.0
              step: 1.0
              onValueEdited: function(v) { root.patchConfig({ dockIconGapPercent: Math.round(v * 100) / 100 }) }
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

            Item { Layout.preferredHeight: Style.space(4) }
          }
        }
      }
    }
  }
}

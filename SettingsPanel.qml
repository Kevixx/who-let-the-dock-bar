import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "lib/ConfigStore.js" as ConfigStore
import "lib/ShortcutHelper.js" as ShortcutHelper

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
  property string shellDockVisibility: "first-app"
  property string shellBarBackground: "none"
  property bool settingsWidgetInBar: false
  readonly property int autoBackgroundOpacity: shellBarBackground === "opaque" ? 100 : (shellBarBackground === "glassy" ? 35 : 0)
  readonly property int effectiveBackgroundOpacity: root.cfg.backgroundOpacity >= 0 ? root.cfg.backgroundOpacity : root.autoBackgroundOpacity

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
    root.opened = true
    Qt.callLater(function() {
      if (root.opened) keyScope.forceActiveFocus()
    })
  }

  function close() {
    root.opened = false
    root.recordingShortcut = false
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
    property real step: 1
    property bool integer: true
    property bool compact: false
    property string resetText: ""
    readonly property bool unlocked: root.activeSlider === sliderRow
    signal valueEdited(real nextValue)
    signal resetClicked()

    Layout.fillWidth: true
    spacing: Style.space(2)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Item {
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight

        RowLayout {
          id: headerRow
          anchors.fill: parent
          spacing: Style.space(6)

          PlainText {
            text: sliderRow.label
            Layout.fillWidth: true
          }
          PlainText {
            visible: sliderRow.unlocked && !sliderRow.compact
            text: strings.t("sliderUnlockedHint")
            color: Util.alpha(Commons.Color.accent, 0.78)
            font.pixelSize: Style.font.caption
          }
          PlainText {
            text: sliderRow.valueText
            font.bold: sliderRow.unlocked
            color: sliderRow.unlocked ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.72)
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
    readonly property bool isRight: corner === "topRight" || corner === "bottomRight"
    readonly property bool isBottom: corner === "bottomLeft" || corner === "bottomRight"
    readonly property real markSize: Style.space(9)

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    bordered: true
    foreground: Commons.Color.popups.text
    accent: Commons.Color.accent
    fontSize: Style.font.caption
    horizontalPadding: Style.space(22)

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
        x: cornerBtn.isRight ? -cornerBtn.markSize : 0
        y: cornerBtn.isBottom ? -cornerBtn.markSize : 0
        radius: Math.max(3, Math.round(cornerBtn.markSize * 0.55))
        color: "transparent"
        border.width: Math.max(1.5, Style.space(1.5))
        border.color: cornerBtn.selected
          ? Style.selectedStateColor(cornerBtn.foreground, cornerBtn.accent)
          : Util.alpha(cornerBtn.foreground, 0.72)
      }
    }
  }

  OverlayWindow {
    id: overlay
    shown: root.opened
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
          root.barPosition === "bottom"
            ? Math.max(Style.space(24), (parent.height - height) / 2 - Style.space(28))
            : (root.barPosition === "top"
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
              valueText: Commons.I18n.formatNumber(root.cfg.autoHideDelay, 1) + " s"
              value: root.cfg.autoHideDelay
              minimum: 0.5
              maximum: 15.0
              step: 0.5
              integer: false
              onValueEdited: function(v) { root.patchConfig({ autoHideDelay: Math.round(v * 2) / 2 }) }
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
              valueText: Commons.I18n.formatNumber(root.cfg.slideDuration) + " ms"
              value: root.cfg.slideDuration
              minimum: 80
              maximum: 300
              step: 10
              onValueEdited: function(v) { root.patchConfig({ slideDuration: Math.round(v) }) }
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
              valueText: Commons.I18n.formatNumber(root.cfg.height) + " px"
              value: root.cfg.height
              minimum: 24
              maximum: 56
              step: 1
              onValueEdited: function(v) { root.patchConfig({ height: Math.round(v) }) }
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
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetTop) + " px"
                  value: root.cfg.offsetTop
                  minimum: 0
                  maximum: 48
                  step: 1
                  onValueEdited: function(v) { root.patchConfig({ offsetTop: Math.round(v) }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.bottom")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetBottom) + " px"
                  value: root.cfg.offsetBottom
                  minimum: 0
                  maximum: 48
                  step: 1
                  onValueEdited: function(v) { root.patchConfig({ offsetBottom: Math.round(v) }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.left")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetLeft) + " px"
                  value: root.cfg.offsetLeft
                  minimum: 0
                  maximum: 48
                  step: 1
                  onValueEdited: function(v) { root.patchConfig({ offsetLeft: Math.round(v) }) }
                }

                SliderRow {
                  compact: true
                  label: strings.t("offset.right")
                  valueText: Commons.I18n.formatNumber(root.cfg.offsetRight) + " px"
                  value: root.cfg.offsetRight
                  minimum: 0
                  maximum: 48
                  step: 1
                  onValueEdited: function(v) { root.patchConfig({ offsetRight: Math.round(v) }) }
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
              valueText: Commons.I18n.formatNumber(root.cfg.lengthPercent) + "%"
              value: root.cfg.lengthPercent
              minimum: 35
              maximum: 100
              step: 1
              onValueEdited: function(v) { root.patchConfig({ lengthPercent: Math.round(v) }) }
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
              valueText: Commons.I18n.formatNumber(root.cfg.cornerRadius) + " px"
              value: root.cfg.cornerRadius
              minimum: 0
              maximum: 28
              step: 1
              onValueEdited: function(v) { root.patchConfig({ cornerRadius: Math.round(v) }) }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              PlainText { text: strings.t("roundedCorners") }

              GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Style.space(6)
                rowSpacing: Style.space(6)

                CornerToggleButton {
                  corner: "topLeft"
                  text: strings.t("corner.topLeft")
                  selected: root.cfg.cornerTopLeft
                  onClicked: root.patchConfig({ cornerTopLeft: !root.cfg.cornerTopLeft })
                }

                CornerToggleButton {
                  corner: "topRight"
                  text: strings.t("corner.topRight")
                  selected: root.cfg.cornerTopRight
                  onClicked: root.patchConfig({ cornerTopRight: !root.cfg.cornerTopRight })
                }

                CornerToggleButton {
                  corner: "bottomLeft"
                  text: strings.t("corner.bottomLeft")
                  selected: root.cfg.cornerBottomLeft
                  onClicked: root.patchConfig({ cornerBottomLeft: !root.cfg.cornerBottomLeft })
                }

                CornerToggleButton {
                  corner: "bottomRight"
                  text: strings.t("corner.bottomRight")
                  selected: root.cfg.cornerBottomRight
                  onClicked: root.patchConfig({ cornerBottomRight: !root.cfg.cornerBottomRight })
                }
              }
            }

            SliderRow {
              label: strings.t("backgroundOpacity")
              valueText: root.cfg.backgroundOpacity < 0
                ? strings.t("backgroundOpacityAuto").arg(Commons.I18n.formatNumber(root.autoBackgroundOpacity))
                : (Commons.I18n.formatNumber(root.cfg.backgroundOpacity) + "%")
              value: root.effectiveBackgroundOpacity
              minimum: 0
              maximum: 100
              step: 1
              resetText: root.cfg.backgroundOpacity >= 0 ? strings.t("backgroundOpacityReset") : ""
              onValueEdited: function(v) { root.patchConfig({ backgroundOpacity: Math.round(v) }) }
              onResetClicked: root.patchConfig({ backgroundOpacity: -1 })
            }

            SliderRow {
              label: strings.t("sectionGap")
              valueText: Commons.I18n.formatNumber(root.cfg.sectionGap) + " px"
              value: root.cfg.sectionGap
              minimum: 0
              maximum: 32
              step: 1
              onValueEdited: function(v) { root.patchConfig({ sectionGap: Math.round(v) }) }
            }

            SliderRow {
              label: strings.t("endPadding")
              valueText: Commons.I18n.formatNumber(root.cfg.endPadding) + " px"
              value: root.cfg.endPadding
              minimum: 4
              maximum: 24
              step: 1
              onValueEdited: function(v) { root.patchConfig({ endPadding: Math.round(v) }) }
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

            // === 3. Merged App Dock ===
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
              valueText: Commons.I18n.formatNumber(Math.round(root.cfg.dockIconScale * 100)) + "%"
              value: Math.round(root.cfg.dockIconScale * 100)
              minimum: 50
              maximum: 82
              step: 2
              onValueEdited: function(v) { root.patchConfig({ dockIconScale: Math.round(v) / 100 }) }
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

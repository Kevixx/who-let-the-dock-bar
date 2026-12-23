import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/PresetStore.js" as PresetStore

// Config Files & Recovery pane for Omarchy Desktop Studio.
// Displays the exact on-disk paths of the Studio JSON config, Presets JSON
// library, their automatic `.bak` backups, and the managed Hyprland bindings
// block, with live health status and safe recovery actions if manipulated.
ColumnLayout {
  id: root

  property string configDisplayPath: "~/.config/omarchy/omarchy-studio/config.json"
  property string configAbsolutePath: ""
  property string configBackupDisplayPath: "~/.config/omarchy/omarchy-studio/config.json.bak"
  property string studioConfigDir: ""
  property bool configLoadFailed: false
  property bool configSymlink: false
  property bool configBrokenLink: false
  property bool configBackupSymlink: false
  property bool configBackupBrokenLink: false
  property string configLoadErrorCode: ""
  property bool configUsingBackup: false
  property bool configBackupAvailable: false
  property bool configSanitized: false
  property int configSanitizedCount: 0

  property string presetsDisplayPath: "~/.config/omarchy/omarchy-studio/presets.json"
  property string presetsAbsolutePath: ""
  property string presetsBackupDisplayPath: "~/.config/omarchy/omarchy-studio/presets.json.bak"
  property bool presetsLoadFailed: false
  property bool presetsSymlink: false
  property bool presetsBrokenLink: false
  property bool presetsBackupSymlink: false
  property bool presetsBackupBrokenLink: false
  property string presetsLoadErrorCode: ""
  property bool presetsUsingBackup: false
  property bool presetsBackupAvailable: false
  property bool presetsSanitized: false
  property int presetsDroppedCount: 0
  property int presetsCount: 0

  property string bindingsDisplayPath: "~/.config/hypr/bindings.lua"
  property string bindingsAbsolutePath: ""
  property string hyprConfigDir: ""
  property string bindingsLoadState: "idle"
  property var bindingsInspection: ({ status: "none", ok: true, hasBlock: false, validCount: 0, issues: [], canRepair: false })
  property bool bindingsLastGoodAvailable: false
  property bool bindingsBusy: false

  property string feedbackText: ""
  property bool feedbackError: false

  signal copyPathRequested(string absPath, string label)
  signal openFolderRequested(string folderPath)
  signal reloadConfigRequested()
  signal restoreConfigBackupRequested()
  signal cleanSaveConfigRequested()
  signal resetConfigDefaultsRequested()
  signal recoverConfigSymlinkRequested(string sourceMode)
  signal recoverConfigBackupSymlinkRequested()
  signal reloadPresetsRequested()
  signal restorePresetsBackupRequested()
  signal cleanSavePresetsRequested()
  signal resetPresetsLibraryRequested()
  signal recoverPresetsSymlinkRequested(string sourceMode)
  signal recoverPresetsBackupSymlinkRequested()
  signal reloadBindingsRequested()
  signal repairBindingsRequested(bool useLastGood)

  property bool confirmingConfigReset: false
  property bool confirmingPresetsReset: false

  onConfigLoadFailedChanged: if (!configLoadFailed) confirmingConfigReset = false
  onPresetsLoadFailedChanged: if (!presetsLoadFailed) confirmingPresetsReset = false

  readonly property var bindingsIssues: root.bindingsInspection
    ? PresetStore.toArray(root.bindingsInspection.issues)
    : []
  readonly property bool bindingsHasProblem: root.bindingsLoadState === "error"
    || (root.bindingsLoadState === "loaded" && root.bindingsInspection && !root.bindingsInspection.ok)
  readonly property bool bindingsCanRepair: root.bindingsLoadState === "loaded"
    && root.bindingsInspection
    && !root.bindingsInspection.ok
    && root.bindingsInspection.canRepair === true

  Layout.fillWidth: true
  spacing: Style.space(12)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function jsonErrorDescription(code, limitLabel) {
    if (code === "parse_error") return strings.t("files.err.parseError")
    if (code === "invalid_root") return strings.t("files.err.invalidRoot")
    if (code === "too_large") return strings.t("files.err.tooLarge").arg(limitLabel)
    if (code === "empty") return strings.t("files.err.empty")
    if (code === "read_error") return strings.t("files.err.readError")
    if (code === "broken_symlink") return strings.t("files.err.brokenSymlink")
    return strings.t("files.err.generic")
  }

  function bindingsIssueReasonLabel(reason) {
    if (reason === "broken_marker") return strings.t("files.bindIssue.brokenMarker")
    if (reason === "invalid_combo") return strings.t("files.bindIssue.invalidCombo")
    if (reason === "unknown_command") return strings.t("files.bindIssue.unknownCommand")
    if (reason === "orphan_unbind") return strings.t("files.bindIssue.orphanUnbind")
    if (reason === "missing_unbind") return strings.t("files.bindIssue.missingUnbind")
    if (reason === "duplicate_combo") return strings.t("files.bindIssue.duplicateCombo")
    if (reason === "empty_block") return strings.t("files.bindIssue.emptyBlock")
    return strings.t("files.bindIssue.unrecognizedLine")
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component StatusPill: Rectangle {
    id: statusPill
    property string label: ""
    property string tone: "ok" // "ok" | "warn" | "error" | "muted"

    readonly property color toneColor: tone === "error"
      ? Commons.Color.urgent
      : (tone === "warn" || tone === "ok"
        ? Commons.Color.accent
        : Util.alpha(Commons.Color.popups.text, 0.70))

    implicitWidth: pillLbl.implicitWidth + Style.space(12)
    implicitHeight: pillLbl.implicitHeight + Style.space(4)
    radius: Math.round(implicitHeight / 2)
    color: tone === "muted"
      ? Util.alpha(Commons.Color.popups.text, 0.08)
      : Util.alpha(toneColor, tone === "error" ? 0.16 : 0.14)
    border.width: 1
    border.color: tone === "muted"
      ? Util.alpha(Commons.Color.popups.text, 0.18)
      : Util.alpha(toneColor, tone === "error" ? 0.50 : 0.36)

    PlainText {
      id: pillLbl
      anchors.centerIn: parent
      text: statusPill.label
      font.pixelSize: Math.max(9, Style.font.caption - 1)
      font.bold: true
      color: statusPill.toneColor
    }
  }

  component PathRow: Rectangle {
    id: pathRowCard
    property string displayPath: ""
    property string absolutePath: ""
    property string folderPath: ""
    property string copyLabel: ""

    Layout.fillWidth: true
    implicitHeight: pathRowLayout.implicitHeight + Style.space(12)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
    color: Util.alpha(Commons.Color.popups.text, 0.045)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.12)

    RowLayout {
      id: pathRowLayout
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(6)
      anchors.topMargin: Style.space(6)
      anchors.bottomMargin: Style.space(6)
      spacing: Style.space(6)

      PlainText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: pathRowCard.displayPath
        font.pixelSize: Style.font.caption
        color: Commons.Color.popups.text
        elide: Text.ElideMiddle
      }

      Button {
        text: strings.t("files.copyPath")
        bordered: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.copyPathRequested(pathRowCard.absolutePath, pathRowCard.copyLabel)
      }

      Button {
        visible: pathRowCard.folderPath.length > 0
        text: strings.t("files.openFolder")
        bordered: true
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        onClicked: root.openFolderRequested(pathRowCard.folderPath)
      }
    }
  }

  // --- Section Header ---
  PanelSectionHeader {
    Layout.fillWidth: true
    text: strings.t("section.files")
    foreground: Commons.Color.popups.text
  }

  PlainText {
    Layout.fillWidth: true
    text: strings.t("files.intro")
    font.pixelSize: Style.font.caption
    color: Util.alpha(Commons.Color.popups.text, 0.72)
    wrapMode: Text.WordWrap
  }

  // --- Status Feedback Line ---
  PlainText {
    visible: root.feedbackText.length > 0
    Layout.fillWidth: true
    text: root.feedbackText
    font.pixelSize: Style.font.caption
    font.bold: true
    color: root.feedbackError ? Commons.Color.urgent : Commons.Color.accent
    wrapMode: Text.WordWrap
  }

  // === Card 1: Studio Config JSON ===
  Rectangle {
    readonly property bool hasUrgentIssue: root.configLoadFailed || root.configSymlink || root.configBackupSymlink
    Layout.fillWidth: true
    implicitHeight: cfgCardCol.implicitHeight + Style.space(22)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: hasUrgentIssue
      ? Util.alpha(Commons.Color.urgent, 0.08)
      : Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: hasUrgentIssue
      ? Util.alpha(Commons.Color.urgent, 0.48)
      : Util.alpha(Commons.Color.popups.text, 0.14)

    ColumnLayout {
      id: cfgCardCol
      anchors.fill: parent
      anchors.margins: Style.space(11)
      spacing: Style.space(8)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(8)

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.space(2)

          PlainText {
            text: strings.t("files.configTitle")
            font.bold: true
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }

          PlainText {
            text: strings.t("files.configSubtitle")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.65)
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }
        }

        StatusPill {
          Layout.alignment: Qt.AlignTop
          Layout.minimumWidth: implicitWidth
          tone: (root.configLoadFailed || root.configSymlink || root.configBackupSymlink)
            ? "error"
            : (root.configSanitized ? "warn" : "ok")
          label: (root.configSymlink || root.configBackupSymlink)
            ? strings.t("files.statusSymlink")
            : (root.configLoadFailed
              ? (root.configUsingBackup ? strings.t("files.statusUsingBackup") : strings.t("files.statusError"))
              : (root.configSanitized ? strings.t("files.statusAdjusted") : strings.t("files.statusOk")))
        }
      }

      PathRow {
        displayPath: root.configDisplayPath
        absolutePath: root.configAbsolutePath
        folderPath: root.studioConfigDir
        copyLabel: strings.t("files.configTitle")
      }

      PlainText {
        Layout.fillWidth: true
        text: root.configBackupSymlink
          ? strings.t("files.symlinkBackupWarning").arg(root.configBackupDisplayPath)
          : (root.configBackupAvailable
            ? strings.t("files.backupReady").arg(root.configBackupDisplayPath)
            : strings.t("files.backupPending").arg(root.configBackupDisplayPath))
        font.pixelSize: Style.font.caption
        color: root.configBackupSymlink
          ? Commons.Color.urgent
          : Util.alpha(Commons.Color.popups.text, 0.60)
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: root.configSymlink
        Layout.fillWidth: true
        text: (root.configBrokenLink
          ? strings.t("files.symlinkConfigBroken")
          : strings.t("files.symlinkConfigLive")
        ).arg(root.configDisplayPath)
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: root.configLoadFailed && !root.configSymlink
        Layout.fillWidth: true
        text: (root.configUsingBackup
          ? strings.t("files.configErrorWithBackup")
          : strings.t("files.configErrorDefaults")
        ).arg(root.jsonErrorDescription(root.configLoadErrorCode, "64 KB"))
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: !root.configLoadFailed && !root.configSymlink && root.configSanitized
        Layout.fillWidth: true
        text: strings.t("files.configSanitizedDetail").arg(root.configSanitizedCount)
        font.pixelSize: Style.font.caption
        color: Commons.Color.accent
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
          onClicked: root.reloadConfigRequested()
        }

        Button {
          visible: root.configSymlink && !root.configLoadFailed
          text: strings.t("files.replaceLinkWithLocal")
          tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.recoverConfigSymlinkRequested("current")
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
          onClicked: root.recoverConfigSymlinkRequested("backup")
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
          onClicked: root.recoverConfigSymlinkRequested("defaults")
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
          onClicked: root.recoverConfigBackupSymlinkRequested()
        }

        Button {
          visible: !root.configSymlink && root.configBackupAvailable && (root.configLoadFailed || root.configSanitized)
          text: strings.t("files.restoreBackup")
          bordered: true
          selected: root.configLoadFailed
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.restoreConfigBackupRequested()
        }

        Button {
          visible: !root.configSymlink && !root.configLoadFailed && root.configSanitized
          text: strings.t("files.cleanSave")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.cleanSaveConfigRequested()
        }

        Button {
          visible: !root.configSymlink && root.configLoadFailed && !root.confirmingConfigReset
          text: strings.t("files.resetDefaults")
          bordered: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: root.confirmingConfigReset = true
        }

        Button {
          visible: !root.configSymlink && root.configLoadFailed && root.confirmingConfigReset
          text: strings.t("files.confirmReset")
          bordered: true
          selected: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: {
            root.confirmingConfigReset = false
            root.resetConfigDefaultsRequested()
          }
        }

        Button {
          visible: !root.configSymlink && root.configLoadFailed && root.confirmingConfigReset
          text: strings.t("presets.cancel")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.confirmingConfigReset = false
        }
      }
    }
  }

  // === Card 2: Presets Library JSON ===
  Rectangle {
    readonly property bool hasUrgentIssue: root.presetsLoadFailed || root.presetsSymlink || root.presetsBackupSymlink
    Layout.fillWidth: true
    implicitHeight: presetsCardCol.implicitHeight + Style.space(22)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: hasUrgentIssue
      ? Util.alpha(Commons.Color.urgent, 0.08)
      : Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: hasUrgentIssue
      ? Util.alpha(Commons.Color.urgent, 0.48)
      : Util.alpha(Commons.Color.popups.text, 0.14)

    ColumnLayout {
      id: presetsCardCol
      anchors.fill: parent
      anchors.margins: Style.space(11)
      spacing: Style.space(8)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(8)

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.space(2)

          PlainText {
            text: strings.t("files.presetsTitle")
            font.bold: true
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }

          PlainText {
            text: strings.t("files.presetsSubtitle")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.65)
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }
        }

        StatusPill {
          Layout.alignment: Qt.AlignTop
          Layout.minimumWidth: implicitWidth
          tone: (root.presetsLoadFailed || root.presetsSymlink || root.presetsBackupSymlink)
            ? "error"
            : ((root.presetsSanitized || root.presetsDroppedCount > 0) ? "warn" : "ok")
          label: (root.presetsSymlink || root.presetsBackupSymlink)
            ? strings.t("files.statusSymlink")
            : (root.presetsLoadFailed
              ? (root.presetsUsingBackup ? strings.t("files.statusUsingBackup") : strings.t("files.statusError"))
              : ((root.presetsSanitized || root.presetsDroppedCount > 0)
                ? strings.t("files.statusAdjusted")
                : strings.t("files.statusSavedCount").arg(root.presetsCount)))
        }
      }

      PathRow {
        displayPath: root.presetsDisplayPath
        absolutePath: root.presetsAbsolutePath
        folderPath: root.studioConfigDir
        copyLabel: strings.t("files.presetsTitle")
      }

      PlainText {
        Layout.fillWidth: true
        text: root.presetsBackupSymlink
          ? strings.t("files.symlinkBackupWarning").arg(root.presetsBackupDisplayPath)
          : (root.presetsBackupAvailable
            ? strings.t("files.backupReady").arg(root.presetsBackupDisplayPath)
            : strings.t("files.backupPending").arg(root.presetsBackupDisplayPath))
        font.pixelSize: Style.font.caption
        color: root.presetsBackupSymlink
          ? Commons.Color.urgent
          : Util.alpha(Commons.Color.popups.text, 0.60)
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: root.presetsSymlink
        Layout.fillWidth: true
        text: (root.presetsBrokenLink
          ? strings.t("files.symlinkPresetsBroken")
          : strings.t("files.symlinkPresetsLive")
        ).arg(root.presetsDisplayPath)
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: root.presetsLoadFailed && !root.presetsSymlink
        Layout.fillWidth: true
        text: (root.presetsUsingBackup
          ? strings.t("files.presetsErrorWithBackup")
          : strings.t("files.presetsErrorEmpty")
        ).arg(root.jsonErrorDescription(root.presetsLoadErrorCode, "256 KB"))
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: !root.presetsLoadFailed && !root.presetsSymlink && (root.presetsDroppedCount > 0 || root.presetsSanitized)
        Layout.fillWidth: true
        text: root.presetsDroppedCount > 0
          ? strings.t("files.presetsDroppedDetail").arg(root.presetsDroppedCount)
          : strings.t("files.presetsSanitizedDetail")
        font.pixelSize: Style.font.caption
        color: Commons.Color.accent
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
          visible: root.presetsSymlink && !root.presetsLoadFailed
          text: strings.t("files.replaceLinkWithLocal")
          tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.recoverPresetsSymlinkRequested("current")
        }

        Button {
          visible: root.presetsSymlink && root.presetsLoadFailed && root.presetsBackupAvailable
          text: strings.t("files.replaceLinkWithBackup")
          tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.recoverPresetsSymlinkRequested("backup")
        }

        Button {
          visible: root.presetsSymlink && root.presetsLoadFailed
          text: strings.t("files.replaceLinkWithEmpty")
          tooltipText: strings.t("files.replaceLinkWithLocalTooltip")
          bordered: true
          selected: !root.presetsBackupAvailable
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.recoverPresetsSymlinkRequested("empty")
        }

        Button {
          visible: root.presetsBackupSymlink
          text: strings.t("files.replaceBackupLink")
          tooltipText: strings.t("files.replaceBackupLinkTooltip")
          bordered: true
          selected: !root.presetsSymlink
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.recoverPresetsBackupSymlinkRequested()
        }

        Button {
          visible: !root.presetsSymlink && root.presetsBackupAvailable && (root.presetsLoadFailed || root.presetsSanitized || root.presetsDroppedCount > 0)
          text: strings.t("files.restoreBackup")
          bordered: true
          selected: root.presetsLoadFailed
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.restorePresetsBackupRequested()
        }

        Button {
          visible: !root.presetsSymlink && !root.presetsLoadFailed && (root.presetsSanitized || root.presetsDroppedCount > 0)
          text: strings.t("files.cleanSave")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.cleanSavePresetsRequested()
        }

        Button {
          visible: !root.presetsSymlink && root.presetsLoadFailed && !root.confirmingPresetsReset
          text: strings.t("files.resetPresets")
          bordered: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: root.confirmingPresetsReset = true
        }

        Button {
          visible: !root.presetsSymlink && root.presetsLoadFailed && root.confirmingPresetsReset
          text: strings.t("files.confirmReset")
          bordered: true
          selected: true
          foreground: Commons.Color.urgent
          accent: Commons.Color.urgent
          fontSize: Style.font.caption
          onClicked: {
            root.confirmingPresetsReset = false
            root.resetPresetsLibraryRequested()
          }
        }

        Button {
          visible: !root.presetsSymlink && root.presetsLoadFailed && root.confirmingPresetsReset
          text: strings.t("presets.cancel")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.confirmingPresetsReset = false
        }
      }
    }
  }

  // === Card 3: Managed Hyprland Keybindings (bindings.lua) ===
  Rectangle {
    Layout.fillWidth: true
    implicitHeight: bindCardCol.implicitHeight + Style.space(22)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: root.bindingsHasProblem
      ? Util.alpha(Commons.Color.urgent, 0.08)
      : Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: root.bindingsHasProblem
      ? Util.alpha(Commons.Color.urgent, 0.48)
      : Util.alpha(Commons.Color.popups.text, 0.14)

    ColumnLayout {
      id: bindCardCol
      anchors.fill: parent
      anchors.margins: Style.space(11)
      spacing: Style.space(8)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(8)

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.space(2)

          PlainText {
            text: strings.t("files.bindingsTitle")
            font.bold: true
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }

          PlainText {
            text: strings.t("files.bindingsSubtitle")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.65)
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }
        }

        StatusPill {
          Layout.alignment: Qt.AlignTop
          Layout.minimumWidth: implicitWidth
          tone: root.bindingsHasProblem
            ? "error"
            : (root.bindingsInspection && root.bindingsInspection.hasBlock ? "ok" : "muted")
          label: root.bindingsLoadState === "error"
            ? strings.t("files.statusError")
            : (root.bindingsInspection && root.bindingsInspection.status === "broken_markers"
              ? strings.t("files.statusBrokenMarkers")
              : (root.bindingsInspection && root.bindingsInspection.status === "malformed_lines"
                ? strings.t("files.statusMalformed")
                : (root.bindingsInspection && root.bindingsInspection.hasBlock
                  ? strings.t("files.statusBindingsCount").arg(root.bindingsInspection.validCount || 0)
                  : strings.t("files.statusNotSet"))))
        }
      }

      PathRow {
        displayPath: root.bindingsDisplayPath
        absolutePath: root.bindingsAbsolutePath
        folderPath: root.hyprConfigDir
        copyLabel: strings.t("files.bindingsTitle")
      }

      PlainText {
        Layout.fillWidth: true
        text: strings.t("files.bindingsMarkersNote")
        font.pixelSize: Style.font.caption
        color: Util.alpha(Commons.Color.popups.text, 0.60)
        wrapMode: Text.WordWrap
      }

      PlainText {
        visible: root.bindingsLoadState === "error"
        Layout.fillWidth: true
        text: strings.t("shortcutReadError")
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
      }

      // Detailed issue breakdown when typos or broken markers are detected
      Rectangle {
        visible: root.bindingsIssues.length > 0
        Layout.fillWidth: true
        implicitHeight: issueListCol.implicitHeight + Style.space(14)
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : Style.space(4)
        color: Util.alpha(Commons.Color.urgent, 0.10)
        border.width: 1
        border.color: Util.alpha(Commons.Color.urgent, 0.36)

        ColumnLayout {
          id: issueListCol
          anchors.fill: parent
          anchors.margins: Style.space(7)
          spacing: Style.space(4)

          Repeater {
            model: root.bindingsIssues.slice(0, 6)
            delegate: PlainText {
              required property var modelData
              Layout.fillWidth: true
              text: strings.t("files.bindIssueRow")
                .arg(modelData.lineNumber)
                .arg(root.bindingsIssueReasonLabel(modelData.reason))
                .arg(String(modelData.line || ""))
              font.pixelSize: Math.max(9, Style.font.caption - 1)
              color: Commons.Color.urgent
              wrapMode: Text.WordWrap
            }
          }

          PlainText {
            visible: root.bindingsIssues.length > 6
            Layout.fillWidth: true
            text: strings.t("files.bindIssueMore").arg(root.bindingsIssues.length - 6)
            font.pixelSize: Math.max(9, Style.font.caption - 1)
            color: Commons.Color.urgent
          }

          PlainText {
            visible: !root.bindingsCanRepair
            Layout.fillWidth: true
            text: strings.t("files.bindingsManualFixHint")
            font.pixelSize: Style.font.caption
            color: Util.alpha(Commons.Color.popups.text, 0.85)
            wrapMode: Text.WordWrap
          }
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.space(6)

        Button {
          enabled: !root.bindingsBusy
          text: strings.t("files.reload")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.reloadBindingsRequested()
        }

        Button {
          visible: root.bindingsCanRepair
          enabled: !root.bindingsBusy
          text: strings.t("files.repairBlock")
          tooltipText: strings.t("files.repairBlockTooltip")
          bordered: true
          selected: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.repairBindingsRequested(false)
        }

        Button {
          visible: root.bindingsCanRepair && root.bindingsLastGoodAvailable
          enabled: !root.bindingsBusy
          text: strings.t("files.restoreLastValid")
          tooltipText: strings.t("files.restoreLastValidTooltip")
          bordered: true
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          onClicked: root.repairBindingsRequested(true)
        }
      }
    }
  }

  // === Fallback Protection Overview ===
  Rectangle {
    Layout.fillWidth: true
    implicitHeight: safetyCol.implicitHeight + Style.space(20)
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(6)
    color: Util.alpha(Commons.Color.popups.text, 0.025)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.10)

    ColumnLayout {
      id: safetyCol
      anchors.fill: parent
      anchors.margins: Style.space(10)
      spacing: Style.space(5)

      PlainText {
        text: strings.t("files.safetyTitle")
        font.bold: true
        font.pixelSize: Style.font.caption
      }

      PlainText {
        Layout.fillWidth: true
        text: strings.t("files.safetyBody")
        font.pixelSize: Style.font.caption
        color: Util.alpha(Commons.Color.popups.text, 0.68)
        wrapMode: Text.WordWrap
      }
    }
  }
}

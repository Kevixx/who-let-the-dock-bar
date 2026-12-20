import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/SearchEngine.js" as SearchEngine

// Detects the user's Omarchy default browser (`omarchy-cmd-default-browser`)
// and its own configured default search engine (live from Chromium/Brave/Chrome/
// Edge Preferences, or natively via `--search` for Firefox/Zen).
Item {
  id: root
  visible: false
  width: 0
  height: 0

  readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
  property string desktopId: ""
  property string activeProfile: "Default"
  property var detectedProvider: null

  readonly property var profileMeta: SearchEngine.browserProfileMeta(desktopId)
  readonly property bool isChromium: profileMeta.mode === "chromium" && profileMeta.configRelDir.length > 0
  readonly property string browserConfigDir: isChromium ? (configHome + "/" + profileMeta.configRelDir) : ""

  readonly property var browserSearch: SearchEngine.resolveBrowserSearch(desktopId, detectedProvider)
  readonly property string browserName: String(browserSearch.browserName || "Default Browser")
  readonly property string engineName: String(browserSearch.engineName || "")
  readonly property string summaryLabel: engineName.length > 0
    ? (browserName + " · " + engineName)
    : browserName

  function refresh() {
    if (!browserProbe.running) browserProbe.running = true
    if (root.isChromium) {
      if (localStateFile.path.length > 0) localStateFile.reload()
      if (preferencesFile.path.length > 0) preferencesFile.reload()
    }
  }

  Component.onCompleted: browserProbe.running = true

  Process {
    id: browserProbe
    command: ["omarchy-cmd-default-browser"]
    stdout: SplitParser {
      onRead: function(line) {
        const cleaned = String(line || "").trim()
        if (cleaned.length > 0 && cleaned !== root.desktopId) {
          root.activeProfile = "Default"
          root.detectedProvider = null
          root.desktopId = cleaned
        }
      }
    }
  }

  FileView {
    id: localStateFile
    path: root.isChromium ? (root.browserConfigDir + "/Local State") : ""
    watchChanges: root.isChromium
    printErrors: false
    onLoaded: root.activeProfile = SearchEngine.parseChromiumLastProfile(text())
    onLoadFailed: root.activeProfile = "Default"
    onFileChanged: reload()
  }

  FileView {
    id: preferencesFile
    path: root.isChromium ? (root.browserConfigDir + "/" + root.activeProfile + "/Preferences") : ""
    watchChanges: root.isChromium
    printErrors: false
    onLoaded: root.detectedProvider = SearchEngine.parseChromiumDefaultSearch(text())
    onLoadFailed: root.detectedProvider = null
    onFileChanged: reload()
  }
}

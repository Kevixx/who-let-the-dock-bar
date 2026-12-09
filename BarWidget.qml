import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

// Draggable bar widget for opening Who Let The Dock Bar customization settings.
// Placed in bar.layout (shell.json) inside a ModuleSlot so it can be dragged
// anywhere between navbar icons, moved into the tray drawer, or dragged off.
Ui.BarWidget {
  id: root
  moduleName: "io.github.kevixx.who-let-the-dock-bar"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Ui.BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F062E}"
    tooltipText: strings.t("settingsTooltip")
    onPressed: function(mouseButton) {
      if (!root.bar) return
      if (mouseButton !== Qt.LeftButton && mouseButton !== Qt.RightButton) return
      if (root.bar.shell && typeof root.bar.shell.toggle === "function"
          && root.bar.shell.toggle("io.github.kevixx.who-let-the-dock-bar", "{}")) {
        return
      }
      root.bar.run("omarchy-shell shell toggle io.github.kevixx.who-let-the-dock-bar")
    }
  }
}

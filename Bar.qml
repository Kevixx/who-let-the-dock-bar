import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import QtQml.Models
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "lib/BarModel.js" as BarModel
import "lib/ConfigStore.js" as ConfigStore
import "components"

Item {
  id: root

  // The omarchy-shell host injects omarchyPath from OMARCHY_PATH.
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  // Injected by the host shell so bar slots can resolve enabled widgets.
  property var barWidgetRegistry: fallbackBarWidgetRegistry
  // Read-only registry view for third-party full bars; the built-in bar does
  // not otherwise need it, but declaring it keeps clone construction atomic.
  property var pluginRegistry: null
  // Injected by the host shell every time shell.json is reloaded. Holds the
  // `bar:` subtree: position, background, layout. The host owns file IO;
  // the bar just renders whatever it's handed. The bar font follows the
  // OS-level fontconfig monospace binding — it is not stored in shell.json.
  property var barConfig: ({})
  // Injected by the host shell. Used for shell-wide actions such as opening
  // settings and persisting inline widget state.
  property var shell: null
  // Manifest for the active bar option. Present for custom bars and useful for
  // diagnostics; the built-in bar does not otherwise need it.
  property var manifest: null
  QtObject {
    id: fallbackBarWidgetRegistry
    property var widgets: ({})
    property int revision: 0
    function metadataFor(id) { return null }
  }
  // Mirrors the on-disk `bar-off` flag so the user can hide the bar without
  // killing the entire shell. Hidden panels stay mapped but park off-screen
  // without an exclusion zone; updated by the FileView watcher further down.
  property bool barHidden: false
  readonly property bool sessionLocked: !!(root.shell && root.shell.sessionLocked)
  property string home: Quickshell.env("HOME")
  property string stateHome: home + "/.local/state"
  property string omarchyConfigDir: home + "/.config/omarchy"
  property var fallbackBarConfig: ({
    position: "top",
    background: "none",
    layout: { left: [], centerBegin: [], center: [], centerEnd: [], right: [] }
  })
  property var layoutConfig: fallbackBarConfig.layout
  property bool requestedTransparent: false
  property bool useTransparentForeground: false
  property bool transparent: false
  // A soft edge gradient behind a clear bar when the wallpaper strip cannot
  // hold readable contrast on its own, matching the dock's mist.
  property bool barMist: false
  // The shell has just started. A bar going clear at runtime keeps its
  // background until its text color is known, but at startup there is no bar
  // on screen to keep: holding the background there shows a solid bar for the
  // second the color takes, then drops it. So a starting bar goes clear at
  // once, in the theme's text color until its own arrives.
  property bool starting: true
  // A see-through bar that Hyprland blurs behind (the bar-glassy toggle), so
  // its theme background stays faintly. A transparent bar wins over it.
  property bool glassy: false
  // The look the blur behind the bar was last synced for. A background set by
  // editing shell.json skips the CLI, so the bar syncs Hyprland's blur itself.
  property string glassSyncedLook: ""
  property int barConfigSerial: 0
  property string configuredPosition: "top"
  readonly property string position: anchoredEdgeFor(null).edge
  // Resolves through fontconfig at paint time (Style.font.family defaults
  // to "monospace"), so changing the system font (via `omarchy-font-set`)
  // updates the bar without a reload.
  property string fontFamily: Style.font.family
  // Bound to the central Color singleton so the bar tracks shell.toml's
  // [bar] section. Property names kept for the rest of this file's bindings.
  property color themeForeground: Commons.Color.bar.text
  property color themeContrastForeground: Commons.Color.background
  property color transparentForeground: Commons.Color.bar.text
  property color foreground: themeForeground
  // While the Quake console is down, a clear or glassy bar fills in with the
  // theme background so it reads as the top of the console panel rather than a
  // strip of dimmed wallpaper, and its text goes back to the theme color. Every
  // screen's bar fills: the text color is one for the whole bar, like the
  // wallpaper-contrast color it replaces, so a screen left clear would show
  // theme text over its wallpaper.
  //
  // The monitor the console is open on, from Hyprland's activespecial events,
  // which land the moment it starts to slide. Moving it between screens can
  // report the open before the close, so a close only counts for its monitor.
  property string consoleMonitor: ""
  readonly property bool consoleShown: consoleMonitor !== ""

  function noteSpecial(workspace, monitorName) {
    if (workspace === "special:qconsole") consoleMonitor = monitorName
    else if (monitorName === consoleMonitor) consoleMonitor = ""
  }

  // 0 with the console up, 1 with it down, on the console's own slide timing
  // (qconsole.lua: specialWorkspaceIn speed 3, Out speed 2, easeOutQuint, which
  // Style.easeOut matches). The fill and the text both follow it, with the
  // bar's and every label's own color fades held off meanwhile: stacked, those
  // chase each other and leave text trailing well behind the icons.
  property real consoleBlend: consoleShown ? 1 : 0
  Behavior on consoleBlend {
    NumberAnimation {
      id: consoleBlendAnimation
      duration: Style.duration(root.consoleShown ? 300 : 200)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }
  // A binding, so it is already true when the console flips, before any color
  // moves.
  readonly property bool consoleFading: consoleBlendAnimation.running || consoleBlend !== (consoleShown ? 1 : 0)

  property color background: Commons.Color.bar.background
  readonly property color glassBackground: Qt.rgba(background.r, background.g, background.b, Math.min(background.a, 0.35))
  readonly property string customBackgroundHex: ConfigStore.normalizeHexColor(dockBarConfig.backgroundColor)
  readonly property bool hasCustomBackgroundColor: customBackgroundHex !== ""
  readonly property color effectiveBaseBackground: hasCustomBackgroundColor ? customBackgroundHex : background
  readonly property real configuredBackgroundOpacity: Number(dockBarConfig.backgroundOpacity !== undefined ? dockBarConfig.backgroundOpacity : -1)
  readonly property bool customBackgroundOpacity: configuredBackgroundOpacity >= 0
  readonly property string configuredBackgroundImage: ConfigStore.normalizeImagePath(dockBarConfig.backgroundImage)
  readonly property string resolvedBackgroundImagePath: ConfigStore.resolveImageFilePath(configuredBackgroundImage, home)
  readonly property url backgroundImageUrl: resolvedBackgroundImagePath !== "" ? ConfigStore.toFileUrl(resolvedBackgroundImagePath) : ""
  readonly property bool hasBackgroundImage: resolvedBackgroundImagePath !== ""
  readonly property real backgroundImageOpacity: ConfigStore.resolvePillImageOpacity(dockBarConfig)
  readonly property real pillBackgroundAlpha: ConfigStore.resolvePillBackgroundAlpha(dockBarConfig, transparent, glassy, background.a)
  readonly property color pillBackgroundColor: pillBackgroundAlpha <= 0
    ? "transparent"
    : Qt.rgba(effectiveBaseBackground.r, effectiveBaseBackground.g, effectiveBaseBackground.b, pillBackgroundAlpha)
  readonly property string borderStyle: String(dockBarConfig.borderStyle || "none")
  readonly property string customBorderHex: ConfigStore.normalizeHexColor(dockBarConfig.borderColor)
  readonly property color effectiveBorderColor: customBorderHex !== "" ? customBorderHex : Commons.Color.popups.border
  readonly property real borderOpacity: ConfigStore.resolveBorderOpacity(dockBarConfig)

  readonly property string customIconHex: ConfigStore.normalizeHexColor(dockBarConfig.iconColor)
  readonly property bool hasCustomIconColor: customIconHex !== ""

  // Keep bar text/icons readable when a user selects a solid custom color that
  // clashes with the active theme's bar text color (e.g. light bar on dark theme).
  readonly property color customColorForeground: {
    if (!hasCustomBackgroundColor || pillBackgroundAlpha < 0.5 || (hasBackgroundImage && backgroundImageOpacity >= 0.35)) {
      return themeForeground
    }
    var bgLum = ConfigStore.hexRelativeLuminance(customBackgroundHex)
    var fgLum = ConfigStore.rgbRelativeLuminance(themeForeground.r, themeForeground.g, themeForeground.b)
    if (ConfigStore.contrastRatio(bgLum, fgLum) >= 3.0) return themeForeground
    var altLum = ConfigStore.rgbRelativeLuminance(themeContrastForeground.r, themeContrastForeground.g, themeContrastForeground.b)
    if (ConfigStore.contrastRatio(bgLum, altLum) >= 3.0) return themeContrastForeground
    return ConfigStore.isLightHexColor(customBackgroundHex) ? "#11111B" : "#F8FAFC"
  }

  // Alpha is mixed too, so translucent theme text stays translucent.
  // An explicit custom iconColor always takes precedence over wallpaper-sampled
  // and auto-contrast foregrounds; otherwise, if a custom opaque/semi-opaque
  // color or image dominates a clear bar, switch away from wallpaper-sampled text.
  readonly property bool effectiveTransparentForeground: !hasCustomIconColor
    && useTransparentForeground
    && pillBackgroundAlpha < 0.35
    && (!hasBackgroundImage || backgroundImageOpacity < 0.35)
  readonly property color resolvedBarForeground: hasCustomIconColor
    ? customIconHex
    : customColorForeground
  property color barForeground: effectiveTransparentForeground
    ? Util.mix(transparentForeground, themeForeground, consoleBlend)
    : Util.mix(resolvedBarForeground, themeForeground, consoleBlend)
  property bool foregroundAnimationWanted: true
  readonly property bool foregroundAnimationEnabled: foregroundAnimationWanted && !consoleFading
  property color urgent: Commons.Color.bar.active

  // A theme change cross-fades the bar's colors. Cycling the background
  // between opaque, glassy and clear jumps, text color included.
  //
  // Everything on the bar that changes color with the theme or the wallpaper
  // moves on this one fade: text, icons, fill and mist. Widgets take
  // barForeground as it comes and add no fade of their own to it, which
  // would chase this one and trail behind.
  readonly property int colorFadeDuration: Style.duration(250)
  readonly property int colorFadeEasing: Easing.OutCubic
  Behavior on barForeground { enabled: root.foregroundAnimationEnabled; ColorAnimation { duration: root.colorFadeDuration; easing.type: root.colorFadeEasing } }
  Behavior on background { ColorAnimation { duration: root.colorFadeDuration; easing.type: root.colorFadeEasing } }
  Behavior on urgent { ColorAnimation { duration: root.colorFadeDuration; easing.type: root.colorFadeEasing } }
  property var tooltipTarget: null
  property var pendingTooltipTarget: null
  property string tooltipText: ""
  property string pendingTooltipText: ""
  property bool tooltipShown: false
  property int tooltipRequest: 0
  property var activePopout: null
  // Where the open panel's card stands, and in which section of the bar, so
  // a panel taking over in the same section can start its card from there.
  property var popoutCard: null

  // The section a panel's widget sits in, the center's pieces counted as one,
  // as keyboard switching between panels counts them.
  function popoutSectionOf(owner) {
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) return BarModel.navigationRegions(slot.region).join(" ")
    }
    return ""
  }

  // Reported by the open panel. Only a screen name and four numbers are kept,
  // whoever reports them; the section comes from the bar's own layout.
  function notePopoutCard(card) {
    popoutCard = card ? { screen: String(card.screen || ""), section: popoutSectionOf(activePopout),
                          x: Number(card.x) || 0, y: Number(card.y) || 0,
                          width: Number(card.width) || 0, height: Number(card.height) || 0 } : null
  }

  // The last card, copied, for a panel taking over in the same section: one
  // switching across the bar opens fresh instead of flying the card over it.
  function popoutCardFor(owner) {
    var card = popoutCard
    if (!card || !card.section || card.section !== popoutSectionOf(owner)) return null
    return { screen: card.screen, x: card.x, y: card.y, width: card.width, height: card.height }
  }
  // A widget is being dragged that could go into the tray section, so the
  // tray's drawer opens to show where.
  readonly property bool traySectionDragActive: !!barDragSource && !barDragSource.hostsTraySection
  // An open panel from a widget in the tray section keeps the tray's drawer
  // open, so the panel's widget stays on screen under it.
  readonly property bool traySectionPopoutOpen: {
    var owner = activePopout
    if (!owner) return false
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) return slot.region === "tray"
    }
    return false
  }
  property var barDragSource: null
  // Where the dragged widget would land: { slot, after } beside a widget, or
  // { region, after } at an end of a section (see BarModel.centerDropTarget
  // and BarModel.traySectionDropTarget).
  property var barDragTarget: null
  readonly property string barDragRegion: barDragTarget ? (barDragTarget.slot ? barDragTarget.slot.region : barDragTarget.region) : ""
  // Where room is open for the dragged widget (BarModel.dropRoom), and that
  // room's length along the bar.
  property var barDragRoom: null
  property real barDragExtent: 0
  // The room as the dragged widget's ghost draws it: its length along the
  // bar, and across it the widget's own size, as its spacers have.
  readonly property real barDragGhostWidth: vertical ? (barDragSource ? barDragSource.widgetWidth : 0) : barDragExtent
  readonly property real barDragGhostHeight: vertical ? barDragExtent : (barDragSource ? barDragSource.widgetHeight : 0)
  // How much of the room each place holds, keyed "region:index"
  // (BarModel.fadeShares), and so its length there in whole pixels
  // (BarModel.roomLengths). The places holding some of it, as one string,
  // change only as a place opens or closes, so a section's rows aren't worked
  // out again on every frame of a move. The dragged widget's own place is
  // `barDragHome`, where it keeps its room in its slot.
  property var barDragShares: ({})
  readonly property var barDragLengths: BarModel.roomLengths(barDragExtent, barDragShares)
  readonly property string barDragPlaces: Object.keys(barDragShares).filter(function(place) { return barDragShares[place] > 0 }).sort().join(",")
  property string barDragHome: ""
  // The keys each section showed as the drag started (layoutWidgets). They
  // hold while no widget moves about.
  property string barDragKeys: ""
  // The spacers a drag has put in the sections, where a released widget can
  // land (DragSpacer).
  property var dragSpacers: []
  // A released widget's ghost gliding from the pointer to where it lands
  // (settleBarDrag), and how far along it is.
  property var barSettle: null
  property real barSettleProgress: 0
  property var barDragWindow: null
  property var barDragScreen: null
  property url barDragImageUrl: ""
  property real barDragSceneX: 0
  property real barDragSceneY: 0
  property real barDragScreenX: 0
  property real barDragScreenY: 0
  property real barDragOffsetX: 0
  property real barDragOffsetY: 0
  // True once the drag has pulled far enough off the bar that letting go
  // removes the widget instead of moving it. Its room closes meanwhile, as
  // though it were gone already (fadeDragRoom).
  property bool barDragRemoveArmed: false
  // Pulling a widget this far past the bar arms its removal. Generous enough
  // that overshooting a drop keeps reading as a move.
  readonly property real barDragRemoveDistance: Style.spaceReal(48)
  // A widget let go of past that, until its entry is written out of the
  // layout once its poof has played: { key, region, id }.
  property var barRemoval: null
  // The poof a removed widget vanishes in, while it plays: { screen, x, y,
  // width, height, image, seed }, the ghost as it was let go (its center,
  // size and picture) and a seed that lays each poof out a little
  // differently.
  property var barPoof: null
  property bool barMoveActive: false
  property string barMoveCandidate: ""
  property var barMoveWindow: null
  property var barMoveScreen: null
  property bool barMoveStartVertical: false
  property real barMoveGrabOffsetX: 0
  property real barMoveGrabOffsetY: 0
  property real barMoveHorizWidth: 0
  property real barMoveHorizHeight: 0
  property real barMoveVertWidth: 0
  property real barMoveVertHeight: 0
  property var barMoveFlaresHoriz: ({ active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 })
  property var barMoveFlaresVert: ({ active: false, left: 0, right: 0, top: 0, bottom: 0, radius: 0 })
  property var barMovePlacement: null

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }
  property var clickTargets: []
  // Every widget's place on every bar surface (ModuleSlot), and every widget
  // itself (WidgetHost), which its slot borrows from its surface's pool.
  property var moduleSlots: []
  property var widgetHosts: []
  property var centerBoxes: []
  property var pluginBarApis: ({})
  // target -> { target, pluginId, clickTarget, popout }. Keyed by object so a
  // registration edits one entry in place instead of copying and rescanning an
  // array in QML; Qt's Map still finds a key by a native linear scan.
  readonly property var pluginObjectOwners: new Map()
  property bool pluginBarApiSyncQueued: false

  Component {
    id: pluginBarApiComponent
    PluginBarApi { }
  }

  function publicLayoutConfig() {
    return JSON.parse(JSON.stringify(root.layoutConfig || {}))
  }

  function bindPluginBarApi(api) {
    if (!api) return
    api.foreground = Qt.binding(function() { return root.foreground })
    api.barForeground = Qt.binding(function() { return root.barForeground })
    api.background = Qt.binding(function() { return root.background })
    api.urgent = Qt.binding(function() { return root.urgent })
    api.fontFamily = Qt.binding(function() { return root.fontFamily })
    api.position = Qt.binding(function() { return root.position })
    api.vertical = Qt.binding(function() { return root.vertical })
    api.barHidden = Qt.binding(function() { return root.barHidden })
    api.sessionLocked = Qt.binding(function() { return root.sessionLocked })
    var compactVerticalWorkspace = root.canonicalWidgetId(api.moduleName) === "omarchy.workspaces"
    api.barSize = Qt.binding(function() {
      return compactVerticalWorkspace && root.vertical
        ? Math.min(root.barSize, Style.bar.iconSlot)
        : root.barSize
    })
    api.transparent = Qt.binding(function() { return root.transparent })
    api.foregroundAnimationEnabled = Qt.binding(function() { return root.foregroundAnimationEnabled })
    api.traySectionDragActive = Qt.binding(function() { return root.traySectionDragActive })
    api.traySectionPopoutOpen = Qt.binding(function() { return root.traySectionPopoutOpen })
    root.syncPluginBarApiObjects(api)
  }

  // Each api keeps its own detached copy of the layout. A flush serialises
  // the layout once and passes the string in so it is not re-serialised for
  // every plugin.
  function syncPluginBarApiObjects(api, layoutSnapshot) {
    if (!api) return
    api.activePopout = root.pluginOwnsBarObject(api.pluginId, root.activePopout)
      ? root.activePopout : (root.activePopout ? api.foreignPopoutMarker : null)
    api.clickTargets = root.pluginClickTargets(api.pluginId)
    api.layoutConfig = layoutSnapshot !== undefined
      ? JSON.parse(layoutSnapshot) : root.publicLayoutConfig()
  }

  function pluginObjectRecord(target) {
    return target ? (pluginObjectOwners.get(target) || null) : null
  }

  function markPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    if (!key || !target) return false
    var record = root.pluginObjectRecord(target)
    if (record && record.pluginId !== key) return false
    if (!record) {
      record = { target: target, pluginId: key, clickTarget: false, popout: false }
      pluginObjectOwners.set(target, record)
    }
    record[role] = true
    return true
  }

  function unmarkPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    var record = root.pluginObjectRecord(target)
    if (!record || record.pluginId !== key) return
    record[role] = false
    if (!record.clickTarget && !record.popout) pluginObjectOwners.delete(target)
  }

  function pluginOwnsBarObject(pluginId, target) {
    var record = target ? root.pluginObjectRecord(target) : null
    return !!record && record.pluginId === String(pluginId || "")
  }

  function pluginClickTargets(pluginId) {
    var out = []
    for (var i = 0; i < root.clickTargets.length; i++) {
      var target = root.clickTargets[i]
      if (root.pluginOwnsBarObject(pluginId, target)) out.push(target)
    }
    return out
  }

  // Every click target registration, popout change and layout change used to
  // resync every plugin api synchronously. Startup alone is hundreds of
  // registrations, each walking every api and every target, so coalesce them
  // into one resync per event-loop turn (as onWidgetHostsChanged already does
  // for prunePluginBarApis). bindPluginBarApi still syncs a brand-new api
  // directly so a widget never sees an empty api on its first read.
  function schedulePluginBarApiSync() {
    if (pluginBarApiSyncQueued) return
    pluginBarApiSyncQueued = true
    Qt.callLater(root.syncAllPluginBarApiObjects)
  }

  function syncAllPluginBarApiObjects() {
    pluginBarApiSyncQueued = false
    var layoutSnapshot = JSON.stringify(root.layoutConfig || {})
    for (var id in pluginBarApis) {
      var api = pluginBarApis[id]
      if (api) root.syncPluginBarApiObjects(api, layoutSnapshot)
    }
  }

  function registerPluginClickTarget(pluginId, target) {
    if (!root.markPluginObject(pluginId, target, "clickTarget")) return
    root.registerClickTarget(target)
  }

  function unregisterPluginClickTarget(pluginId, target) {
    if (!root.pluginOwnsBarObject(pluginId, target)) return
    root.unregisterClickTarget(target)
    root.unmarkPluginObject(pluginId, target, "clickTarget")
  }

  // A plugin may read api.activePopout right after asking for its popout, so
  // its own api is brought up to date inline; everyone else waits for the
  // coalesced resync.
  function requestPluginPopout(pluginId, owner) {
    if (!root.markPluginObject(pluginId, owner, "popout")) return
    root.requestPopout(owner)
    root.syncPluginBarApiObjects(pluginBarApis[String(pluginId || "")])
  }

  function releasePluginPopout(pluginId, owner) {
    if (!root.pluginOwnsBarObject(pluginId, owner)) return
    root.releasePopout(owner)
    root.unmarkPluginObject(pluginId, owner, "popout")
    root.syncPluginBarApiObjects(pluginBarApis[String(pluginId || "")])
  }

  function pluginBarApiFor(pluginId, moduleName, registered) {
    var key = String(pluginId || "")
    if (!key) return null

    var pluginShell = null
    if (root.canonicalWidgetId(moduleName) === ConfigStore.PLUGIN_ID && root.shell) {
      // Our bundled BarWidget.qml uses this plugin's already-scoped shell facade
      // because PluginRegistry.findEntryLocation returns "bar-option" rather than
      // "bar" while this plugin is active as the bar.
      pluginShell = root.shell
    } else if (registered && root.shell && typeof root.shell.pluginShellForId === "function") {
      // Only the trusted built-in bar receives ShellRoot and can request a
      // service-capable facade for the widget it is instantiating.
      pluginShell = root.shell.pluginShellForId(moduleName)
    } else if (root.shell && typeof root.shell.pluginShellForBarEntry === "function") {
      // Replacement bars receive a service-less entry facade. Giving an
      // untrusted bar a generic facade factory would let it retrieve another
      // third-party plugin's live service object.
      pluginShell = root.shell.pluginShellForBarEntry(key, moduleName)
    }

    if (pluginBarApis[key]) {
      pluginBarApis[key].shell = pluginShell
      return pluginBarApis[key]
    }

    var api = pluginBarApiComponent.createObject(null, {
      pluginId: key,
      moduleName: String(moduleName || ""),
      shell: pluginShell,
      _showTooltip: function(target, text) { root.showTooltip(target, text) },
      _hideTooltip: function(target) { root.hideTooltip(target) },
      _registerClickTarget: function(target) { root.registerPluginClickTarget(key, target) },
      _unregisterClickTarget: function(target) { root.unregisterPluginClickTarget(key, target) },
      _requestPopout: function(owner) { root.requestPluginPopout(key, owner) },
      _releasePopout: function(owner) { root.releasePluginPopout(key, owner) },
      _switchPanelFrom: function(owner, direction) { return root.switchPanelFrom(owner, direction) },
      _notePopoutCard: function(card) { root.notePopoutCard(card) },
      _popoutCardFor: function(owner) { return root.popoutCardFor(owner) },
      _targetBelongsToWindow: function(target, window) { return root.targetBelongsToWindow(target, window) },
      _moduleWidgets: function(requestedId) {
        return String(requestedId || "") === String(moduleName || "")
          ? root.moduleWidgets(moduleName) : []
      },
      _run: function(command) { root.run(command) }
    })
    if (!api) return null
    root.bindPluginBarApi(api)

    var next = ({})
    for (var id in pluginBarApis) next[id] = pluginBarApis[id]
    next[key] = api
    pluginBarApis = next
    return api
  }

  function pluginBarApiUsed(pluginId) {
    for (var i = 0; i < widgetHosts.length; i++) {
      var host = widgetHosts[i]
      if (host && host.pluginApiId === pluginId) return true
    }
    return false
  }

  function releasePluginObjects(pluginId) {
    var owned = Array.from(pluginObjectOwners.values())
    for (var i = 0; i < owned.length; i++) {
      var record = owned[i]
      if (!record || record.pluginId !== pluginId) continue
      if (record.clickTarget) root.unregisterClickTarget(record.target)
      if (record.popout && root.activePopout === record.target) root.releasePopout(record.target)
      pluginObjectOwners.delete(record.target)
    }
  }

  function prunePluginBarApis() {
    var next = ({})
    for (var id in pluginBarApis) {
      var api = pluginBarApis[id]
      if (root.pluginBarApiUsed(id)) {
        next[id] = api
        continue
      }
      root.releasePluginObjects(id)
      if (api && typeof api.destroy === "function") api.destroy()
    }
    pluginBarApis = next
  }

  onActivePopoutChanged: {
    schedulePluginBarApiSync()
    syncTimedHideTimer()
  }
  onClickTargetsChanged: schedulePluginBarApiSync()
  onLayoutConfigChanged: schedulePluginBarApiSync()
  // A layout written from elsewhere that moves widgets about mid-drag leaves
  // the drag's room in the wrong places, so the drag lets go and the layout
  // stands as written. A widget whose settings change keeps its key
  // (BarModel.layoutWidgets), so that alone leaves the drag be. Later, since
  // the change is still reaching the sections' models.
  onLayoutWidgetsChanged: if (barDragSource && JSON.stringify(layoutWidgets.sections) !== barDragKeys) Qt.callLater(clearBarDrag)
  onWidgetHostsChanged: Qt.callLater(prunePluginBarApis)

  Component.onDestruction: {
    var restoreVis = root.barWasActive && root.dockEnabled
      ? ConfigStore.standaloneDockRestoreTarget(root.dockBarConfig)
      : ""
    if (restoreVis) {
      // Wait briefly for omarchy-shell to finish writing shell.json, then
      // restore Omarchy's standalone dock only if another bar replaced us and
      // the dock is still off (leaving dock visibility untouched on shell
      // restart/logout, and clearing standaloneDockManaged once switched away).
      Util.execArgv([
        "sh", "-c",
        "sleep 0.4; cfg=\"$HOME/.config/omarchy/shell.json\"; " +
        "pcfg=\"$HOME/.config/omarchy/" + ConfigStore.CONFIG_FILENAME + "\"; " +
        "[ -f \"$cfg\" ] || exit 0; " +
        "active=$(jq -r '.bar.id // \"omarchy.bar\"' \"$cfg\" 2>/dev/null); " +
        "if [ \"$active\" != \"$1\" ]; then " +
        "  cur=$(jq -r '.dock.visibility // \"\"' \"$cfg\" 2>/dev/null); " +
        "  if [ \"$cur\" = \"off\" ]; then omarchy-dock visibility \"$2\"; fi; " +
        "  if [ -f \"$pcfg\" ]; then " +
        "    tmp=\"${pcfg}.tmp.$$\"; " +
        "    if jq '.standaloneDockManaged = false' \"$pcfg\" > \"$tmp\" 2>/dev/null; then mv -f \"$tmp\" \"$pcfg\"; else rm -f \"$tmp\"; fi; " +
        "  fi; " +
        "fi",
        "sh", ConfigStore.PLUGIN_ID, restoreVis
      ])
    }
    for (var id in pluginBarApis) {
      root.releasePluginObjects(id)
      if (pluginBarApis[id] && typeof pluginBarApis[id].destroy === "function")
        pluginBarApis[id].destroy()
    }
    pluginBarApis = ({})
  }

  function registerClickTarget(target) {
    if (!target || clickTargets.indexOf(target) !== -1) return
    var next = clickTargets.slice()
    next.push(target)
    clickTargets = next
  }

  function unregisterClickTarget(target) {
    var next = clickTargets.filter(function(item) { return item !== target })
    clickTargets = next
  }

  function registerModuleSlot(slot) {
    if (!slot || moduleSlots.indexOf(slot) !== -1) return
    var next = moduleSlots.slice()
    next.push(slot)
    moduleSlots = next
  }

  function unregisterModuleSlot(slot) {
    var next = moduleSlots.filter(function(item) { return item !== slot })
    moduleSlots = next
  }

  function registerWidgetHost(host) {
    if (!host || widgetHosts.indexOf(host) !== -1) return
    widgetHosts = widgetHosts.concat([host])
  }

  function unregisterWidgetHost(host) {
    widgetHosts = widgetHosts.filter(function(item) { return item !== host })
  }

  function registerCenterBox(box) {
    if (!box || centerBoxes.indexOf(box) !== -1) return
    centerBoxes = centerBoxes.concat([box])
  }

  function unregisterCenterBox(box) {
    centerBoxes = centerBoxes.filter(function(item) { return item !== box })
  }

  // The center box drawn on a bar surface. Each surface declares one in the
  // middle of the bar and one beside the right section, and draws one of them.
  function centerBoxFor(window) {
    for (var i = 0; i < centerBoxes.length; i++) {
      var box = centerBoxes[i]
      if (box && box.active && root.sameWindow(box.window, window)) return box
    }
    return null
  }

  // Where a drop lands in the box, in scene coordinates. During a drag it
  // takes in any room the box has opened for the dragged widget, so a drop
  // that lands in the box keeps landing there until the pointer leaves that
  // room, and it reaches the bar's thickness at least, so an empty box,
  // which takes no room, can still be hit.
  function centerBoxDropRect(box) {
    if (!box) return null
    try {
      var point = box.mapToItem(null, 0, 0)
      return BarModel.centerDropZone({ x: point.x, y: point.y, width: box.width, height: box.height }, box.crossSize, root.vertical)
    } catch (e) {
      return null
    }
  }

  function debugBarGeometry() {
    var out = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      var point = { x: slot.x, y: slot.y }
      try {
        point = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }
      out.push({
        id: slot.moduleName,
        section: slot.region,
        x: Math.round(point.x),
        y: Math.round(point.y),
        width: Math.round(slot.width),
        height: Math.round(slot.height),
        visible: slot.visible === true && slot.width > 0 && slot.height > 0,
        itemVisible: slot.activeItem.visible === true,
        itemWidth: Math.round(slot.activeItem.implicitWidth || 0),
        itemHeight: Math.round(slot.activeItem.implicitHeight || 0)
      })
    }
    return out
  }

  function targetWindow(target) {
    return target && target.QsWindow ? target.QsWindow.window : null
  }

  function targetBelongsToWindow(target, window) {
    return !!target && !!window && targetWindow(target) === window
  }

  function slotWindow(slot) {
    if (!slot) return null
    return targetWindow(slot.activeItem) || targetWindow(slot)
  }

  function sameScreen(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    return !!left.name && !!right.name && left.name === right.name
  }

  function sameWindow(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    return sameScreen(left.screen, right.screen)
  }

  function targetTooltipHovered(target) {
    return !!target && target.visible !== false && target.opacity !== 0 && target.tooltipHovered === true
  }

  function clearTooltip() {
    tooltipTimer.stop()
    if (tooltipShown) tooltipWarmTimer.restart()
    pendingTooltipTarget = null
    pendingTooltipText = ""
    tooltipTarget = null
    tooltipText = ""
    tooltipShown = false
  }

  function clearBarDrag() {
    barDragSource = null
    barDragWindow = null
    barDragScreen = null
    barDragImageUrl = ""
    barDragTarget = null
    barDragRoom = null
    barDragExtent = 0
    barDragKeys = ""
    barDragRemoveArmed = false
    barDragRegrab.stop()
    barSettle = null
    barSettleAnimation.stop()
    // The room closes at once: a drop now fills it, and anything else is
    // already back in place.
    barDragShares = {}
    barDragHome = ""
    roomFader.stop()
    barDragSceneX = 0
    barDragSceneY = 0
    barDragScreenX = 0
    barDragScreenY = 0
    barDragOffsetX = 0
    barDragOffsetY = 0
  }

  function windowScreenPoint(scenePoint, window) {
    var x = scenePoint ? scenePoint.x : 0
    var y = scenePoint ? scenePoint.y : 0
    if (!window || !window.screen) return { x: x, y: y }

    if (root.position === "bottom")
      y += Math.max(0, window.screen.height - window.height)
    else if (root.position === "right")
      x += Math.max(0, window.screen.width - window.width)

    return { x: x, y: y }
  }

  function barDragScreenPoint(scenePoint) {
    return windowScreenPoint(scenePoint, barDragWindow)
  }

  // Split the screen along its diagonals (in normalized space, so widescreens
  // don't bias toward left/right): whichever triangle holds the cursor names
  // the candidate edge.
  function nearestScreenEdge(point, screen) {
    var nx = screen.width > 0 ? Util.clamp(point.x / screen.width, 0, 1) : 0.5
    var ny = screen.height > 0 ? Util.clamp(point.y / screen.height, 0, 1) : 0.5

    var edge = "top"
    var best = ny
    if (1 - ny < best) { edge = "bottom"; best = 1 - ny }
    if (nx < best) { edge = "left"; best = nx }
    if (1 - nx < best) { edge = "right"; best = 1 - nx }
    return edge
  }

  function beginBarMove(window, grabScreenPoint) {
    barMoveWindow = window
    barMoveScreen = window ? window.screen : null
    var scr = barMoveScreen
    var sw = root.screenWidthOf(scr)
    var sh = root.screenHeightOf(scr)
    var panel = scr ? root.panelForScreen(scr) : null
    var strip = panel ? panel.stripItem : null
    var thickness = panel ? panel.thickness : root.barSize
    var stripW = strip && strip.width > 0 ? strip.width : (root.vertical ? thickness : Math.round(sw * 0.5))
    var stripH = strip && strip.height > 0 ? strip.height : (root.vertical ? Math.round(sh * 0.5) : thickness)
    var stripOrigin = strip && window ? root.windowScreenPoint({ x: strip.x, y: strip.y }, window) : { x: 0, y: 0 }

    barMoveStartVertical = root.vertical
    barMoveGrabOffsetX = grabScreenPoint ? Util.clamp(grabScreenPoint.x - stripOrigin.x, 0, stripW) : stripW / 2
    barMoveGrabOffsetY = grabScreenPoint ? Util.clamp(grabScreenPoint.y - stripOrigin.y, 0, stripH) : stripH / 2
    if (!root.vertical) {
      barMoveHorizWidth = stripW
      barMoveHorizHeight = stripH
      barMoveVertWidth = thickness
      barMoveVertHeight = Math.min(Math.round(sh * 0.85), Math.max(thickness * 3, Math.round(stripW)))
    } else {
      barMoveVertWidth = stripW
      barMoveVertHeight = stripH
      barMoveHorizWidth = Math.min(Math.round(sw * 0.85), Math.max(thickness * 3, Math.round(stripH)))
      barMoveHorizHeight = thickness
    }
    var radii = ConfigStore.resolveCornerRadii(root.dockBarConfig, thickness)
    barMoveFlaresHoriz = ConfigStore.resolveOuterFlareMargins(root.dockBarConfig, radii, false, barMoveHorizWidth, barMoveHorizHeight)
    barMoveFlaresVert = ConfigStore.resolveOuterFlareMargins(root.dockBarConfig, radii, true, barMoveVertWidth, barMoveVertHeight)
    barMoveCandidate = position
    barMovePlacement = null
    barMoveActive = true
  }

  function updateBarMove(screenPoint) {
    if (!barMoveActive || !barMoveScreen || !screenPoint) return
    var next = ConfigStore.resolveDragPlacement({
      pointerX: screenPoint.x,
      pointerY: screenPoint.y,
      screenWidth: root.screenWidthOf(barMoveScreen),
      screenHeight: root.screenHeightOf(barMoveScreen),
      startVertical: barMoveStartVertical,
      currentVertical: barMovePlacement ? barMovePlacement.vertical : barMoveStartVertical,
      grabOffsetX: barMoveGrabOffsetX,
      grabOffsetY: barMoveGrabOffsetY,
      horizWidth: barMoveHorizWidth,
      horizHeight: barMoveHorizHeight,
      vertWidth: barMoveVertWidth,
      vertHeight: barMoveVertHeight,
      outerFlaresHoriz: barMoveFlaresHoriz,
      outerFlaresVert: barMoveFlaresVert,
      snapThresholdPx: Style.space(12)
    })
    barMovePlacement = next
    barMoveCandidate = next.position
  }

  function clearBarMove() {
    barMoveActive = false
    barMoveCandidate = ""
    barMovePlacement = null
    barMoveWindow = null
    barMoveScreen = null
  }

  function finishBarMove() {
    var placement = barMovePlacement
    var wasActive = barMoveActive
    clearBarMove()
    if (!wasActive || !placement) return

    var cur = root.dockBarConfig
    var posChanged = placement.position !== root.configuredPosition
    var cfgChanged = placement.barAlignment !== cur.barAlignment
      || Math.abs(placement.offsetTopPercent - cur.offsetTopPercent) >= 0.005
      || Math.abs(placement.offsetRightPercent - cur.offsetRightPercent) >= 0.005
      || Math.abs(placement.offsetBottomPercent - cur.offsetBottomPercent) >= 0.005
      || Math.abs(placement.offsetLeftPercent - cur.offsetLeftPercent) >= 0.005

    if (!posChanged && !cfgChanged) return

    if (cfgChanged) {
      var nextCfg = ConfigStore.withPatch(cur, {
        barAlignment: placement.barAlignment,
        offsetTopPercent: placement.offsetTopPercent,
        offsetRightPercent: placement.offsetRightPercent,
        offsetBottomPercent: placement.offsetBottomPercent,
        offsetLeftPercent: placement.offsetLeftPercent
      })
      root.dockBarConfig = nextCfg
      dockBarConfigFile.setText(ConfigStore.serialize(nextCfg))
    }
    if (posChanged) {
      setBarPosition(placement.position)
    }
  }

  function setBarPosition(value) {
    var next = normalizePosition(value)
    if (root.shell && typeof root.shell.mutateShellConfig === "function") {
      root.shell.mutateShellConfig(function(config) {
        if (!Util.isPlainObject(config.bar)) config.bar = {}
        config.bar.position = next
      })
    } else {
      root.configuredPosition = next
    }
  }

  // A copy of the widget for its ghost and its room to show. A widget that
  // changes size mid-drag is copied again, keeping the last copy until then.
  function captureBarDragGhost(slot) {
    var item = slot && slot.activeItem ? slot.activeItem : null
    if (!item || typeof item.grabToImage !== "function") return

    var grabWidth = Math.max(1, Math.ceil(slot.widgetWidth))
    var grabHeight = Math.max(1, Math.ceil(slot.widgetHeight))
    item.grabToImage(function(result) {
      if (root.barDragSource !== slot || !result || !result.url) return
      root.barDragImageUrl = result.url
    }, Qt.size(grabWidth, grabHeight))
  }

  function requestPopout(owner) {
    if (activePopout === owner) return
    if (activePopout) {
      if ("closeForPopoutSwitch" in activePopout) activePopout.closeForPopoutSwitch()
      else if ("close" in activePopout) activePopout.close()
    }
    activePopout = owner
  }

  function releasePopout(owner) {
    if (activePopout === owner) activePopout = null
  }

  readonly property bool vertical: configuredPosition === "left" || configuredPosition === "right"

  // Live customization store (~/.config/omarchy/who-let-the-dock-bar.json).
  property var dockBarConfig: ConfigStore.defaults()
  property bool dockBarConfigLoaded: false
  property bool dockOwnershipMigrationNeeded: false
  property bool barWasActive: false
  property bool dockActivationSynced: false
  property bool widgetRegistryRepairRequested: false
  property bool widgetRepairTimedOut: false
  property bool legacyHideSettingsButton: false
  property bool settingsWidgetSeedAttempted: false
  readonly property string dockBarConfigPath: omarchyConfigDir + "/" + ConfigStore.CONFIG_FILENAME

  FileView {
    id: shellConfigSnapshotFile
    path: ""
    blockLoading: false
    watchChanges: false
    printErrors: false
    onLoaded: root.syncMergedDockFromShellJson(text())
  }

  Timer {
    id: mergedDockSyncTimer
    interval: 300
    repeat: false
    onTriggered: {
      if (!root.barWasActive || !root.dockBarConfigLoaded || !root.dockEnabled) return
      var targetPath = root.omarchyConfigDir + "/shell.json"
      if (shellConfigSnapshotFile.path !== targetPath) {
        shellConfigSnapshotFile.path = targetPath
      } else {
        shellConfigSnapshotFile.reload()
      }
    }
  }

  function scheduleMergedDockSync() {
    if (root.dockActivationSynced || !root.dockBarConfigLoaded || !root.barWasActive) return
    if (!root.dockEnabled) {
      root.dockActivationSynced = true
      return
    }
    mergedDockSyncTimer.restart()
  }

  function syncMergedDockFromShellJson(raw) {
    if (root.dockActivationSynced || !root.barWasActive || !root.dockEnabled) return
    try {
      var parsed = JSON.parse(String(raw || ""))
      var activeId = parsed && parsed.bar && typeof parsed.bar === "object"
        ? String(parsed.bar.id || "")
        : ""
      if (activeId !== ConfigStore.PLUGIN_ID) return
      root.dockActivationSynced = true
      var dock = parsed && parsed.dock && typeof parsed.dock === "object" ? parsed.dock : null
      var curVis = ConfigStore.normalizeStandaloneDockVisibility(
        dock ? (dock.visibility || (dock.autohide === true ? "hidden" : "first-app")) : "first-app"
      )
      if (curVis === "off") {
        // Standalone dock is already off: leave shell.json untouched and never
        // overwrite an existing saved standaloneDockVisibility. Persist the
        // migrated standaloneDockManaged flag once when upgrading a legacy file.
        if (root.dockOwnershipMigrationNeeded) {
          root.dockOwnershipMigrationNeeded = false
          dockBarConfigFile.setText(ConfigStore.serialize(root.dockBarConfig))
        }
        return
      }
      root.dockOwnershipMigrationNeeded = false
      var nextCfg = ConfigStore.withPatch(root.dockBarConfig, {
        standaloneDockVisibility: curVis,
        standaloneDockManaged: true
      })
      root.dockBarConfig = nextCfg
      dockBarConfigFile.setText(ConfigStore.serialize(nextCfg))
      Util.execArgv(["omarchy-dock", "visibility", "off"])
    } catch (e) {}
  }

  Timer {
    id: widgetRepairWatchdog
    interval: 1500
    repeat: false
    onTriggered: root.widgetRepairTimedOut = true
  }

  function maybeRepairWidgetRegistry() {
    if (root.widgetRegistryRepairRequested || !root.brokenWidgetSnapshot) return
    root.widgetRegistryRepairRequested = true
    root.widgetRepairTimedOut = false
    widgetRepairWatchdog.restart()
    Util.execArgv(["omarchy-shell", "shell", "rescanPlugins"])
  }

  function maybeSeedSettingsWidget() {
    if (root.settingsWidgetSeedAttempted || !root.dockBarConfigLoaded) return
    if (root.dockBarConfig && root.dockBarConfig.settingsWidgetSeeded) {
      root.settingsWidgetSeedAttempted = true
      return
    }
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    if (!root.barConfig || !Util.isPlainObject(root.barConfig.layout)) return

    root.settingsWidgetSeedAttempted = true
    const shouldInsert = !root.legacyHideSettingsButton
    if (shouldInsert) {
      root.shell.mutateShellConfig(function(config) {
        if (!config || typeof config !== "object") return
        if (!Util.isPlainObject(config.bar)) config.bar = {}
        if (!Util.isPlainObject(config.bar.layout)) config.bar.layout = {}
        const sections = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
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
      })
    }
    const nextCfg = ConfigStore.withPatch(root.dockBarConfig, { settingsWidgetSeeded: true })
    root.dockBarConfig = nextCfg
    dockBarConfigFile.setText(ConfigStore.serialize(nextCfg))
  }

  onShellChanged: Qt.callLater(root.maybeSeedSettingsWidget)

  FileView {
    id: dockBarConfigFile
    path: root.dockBarConfigPath
    blockLoading: true
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const rawText = String(text() || "")
      try {
        const parsed = JSON.parse(rawText)
        if (parsed && typeof parsed === "object") {
          if (parsed.showSettingsButton === false) {
            root.legacyHideSettingsButton = true
          }
          root.dockOwnershipMigrationNeeded = (parsed.standaloneDockManaged === undefined)
        }
      } catch (e) {}
      root.dockBarConfig = ConfigStore.parseJson(rawText)
      root.dockBarConfigLoaded = true
      Qt.callLater(root.maybeSeedSettingsWidget)
      Qt.callLater(root.scheduleMergedDockSync)
    }
    onLoadFailed: {
      root.dockBarConfig = ConfigStore.defaults()
      root.dockBarConfigLoaded = true
      Qt.callLater(root.maybeSeedSettingsWidget)
      Qt.callLater(root.scheduleMergedDockSync)
    }
    onFileChanged: reload()
  }

  // Watch parent directory too so first-time creation of the config file
  // hot-reloads immediately on fresh installations.
  FileView {
    path: root.omarchyConfigDir
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: dockBarConfigFile.reload()
  }

  function openSettings() {
    if (root.shell && typeof root.shell.toggle === "function") {
      root.shell.toggle(ConfigStore.PLUGIN_ID, "{}")
    } else {
      Util.execArgv(["omarchy-shell", "shell", "toggle", ConfigStore.PLUGIN_ID])
    }
  }

  readonly property real referenceScreenWidth: Quickshell.screens.length > 0 && Quickshell.screens[0].width > 0 ? Quickshell.screens[0].width : 1920
  readonly property real referenceScreenHeight: Quickshell.screens.length > 0 && Quickshell.screens[0].height > 0 ? Quickshell.screens[0].height : 1080
  function screenWidthOf(scr) { return scr && scr.width > 0 ? scr.width : root.referenceScreenWidth }
  function screenHeightOf(scr) { return scr && scr.height > 0 ? scr.height : root.referenceScreenHeight }
  function baseThicknessFor(scr) {
    return ConfigStore.resolveThicknessPx(dockBarConfig, screenWidthOf(scr), screenHeightOf(scr), Style.space(18))
  }
  function anchoredEdgeFor(scr) {
    return ConfigStore.resolveAnchoredEdge(
      dockBarConfig, configuredPosition, screenWidthOf(scr), screenHeightOf(scr), baseThicknessFor(scr)
    )
  }
  function offsetsFor(scr) { return ConfigStore.resolveOffsetsPx(dockBarConfig, screenWidthOf(scr), screenHeightOf(scr)) }
  function floatEdgeMarginFor(scr) {
    return anchoredEdgeFor(scr).margin
  }
  function reserveInnerMarginFor(scr) {
    var o = offsetsFor(scr)
    var eff = anchoredEdgeFor(scr).edge
    return eff === "top" ? o.bottom
      : (eff === "bottom" ? o.top
        : (eff === "left" ? o.right : o.left))
  }

  readonly property int barSize: ConfigStore.resolveThicknessPx(dockBarConfig, referenceScreenWidth, referenceScreenHeight, Style.space(18))
  readonly property int floatEdgeMargin: floatEdgeMarginFor(null)
  readonly property bool reserveSpace: dockBarConfig.reserveSpace === true
  readonly property bool slideAnimationEnabled: dockBarConfig.slideAnimation !== false
  readonly property string slideDirection: ConfigStore.resolveSlideDirection(dockBarConfig, position)
  readonly property int slideAnimationDuration: Math.max(0, Math.round(Number(dockBarConfig.slideDuration !== undefined ? dockBarConfig.slideDuration : 200)))
  readonly property bool fadeOnHide: dockBarConfig.fadeOnHide !== false
  readonly property string visibilityMode: String(dockBarConfig.visibilityMode || "manual")
  readonly property real autoHideDelaySec: Number(dockBarConfig.autoHideDelay !== undefined ? dockBarConfig.autoHideDelay : 2.0)
  readonly property int autoHideDelayMs: Math.max(0, Math.round(autoHideDelaySec * 1000))
  readonly property bool hoverRevealMode: visibilityMode === "hover"
  readonly property bool timedToggleMode: visibilityMode === "timed"
  readonly property bool dockEnabled: dockBarConfig.dockEnabled === true
  readonly property string dockSection: String(dockBarConfig.dockSection || "left")
  readonly property real dockIconScale: Number(dockBarConfig.dockIconScale !== undefined ? dockBarConfig.dockIconScale : 0.62)
  readonly property real dockIconGapPercent: Number(dockBarConfig.dockIconGapPercent !== undefined ? dockBarConfig.dockIconGapPercent : 35)
  readonly property bool dockShowRunning: dockBarConfig.dockShowRunning !== false
  readonly property bool dockShowAppsButton: dockBarConfig.dockShowAppsButton !== false
  readonly property bool centeredFixedMode: String(dockBarConfig.lengthMode || "auto") !== "auto"
  readonly property string barAlignment: String(dockBarConfig.barAlignment || "center")
  readonly property string cornerTopLeft: ConfigStore.normalizeCornerMode(dockBarConfig.cornerTopLeft, dockBarConfig.unroundedCornerStyle, "in")
  readonly property string cornerTopRight: ConfigStore.normalizeCornerMode(dockBarConfig.cornerTopRight, dockBarConfig.unroundedCornerStyle, "in")
  readonly property string cornerBottomLeft: ConfigStore.normalizeCornerMode(dockBarConfig.cornerBottomLeft, dockBarConfig.unroundedCornerStyle, "in")
  readonly property string cornerBottomRight: ConfigStore.normalizeCornerMode(dockBarConfig.cornerBottomRight, dockBarConfig.unroundedCornerStyle, "in")

  // Extra length along the bar currently hidden inside hover-reveal widgets
  // (system tray drawer, inactive indicators) so the pill length, dock size,
  // and sibling positions stay completely rock-steady on hover with zero resize
  // or wiggle.
  function hiddenExtentOfItem(item) {
    if (!item || !item.visible) return 0
    if ("drawerExtent" in item && "revealExtent" in item) {
      var drawer = Number(item.drawerExtent) || 0
      var revealed = Number(item.revealExtent) || 0
      return Math.max(0, drawer - revealed)
    }
    if ("revealInactiveIndicators" in item) {
      var revealedInd = item.revealInactiveIndicators === true
      var kids = item.children
      var reach = 0
      for (var i = 0; i < kids.length; i++) {
        if (kids[i] && kids[i].objectName === "hiddenBlockZone") {
          reach = Number(kids[i].reach) || 0
          break
        }
      }
      return revealedInd ? 0 : Math.max(0, reach)
    }
    return 0
  }

  // Full synchronous extent of a section along the bar: each slot's length
  // (which already includes any pre-reserved hover-reveal room) plus active
  // drag spacers.
  function regionTotalExtent(window, region) {
    var total = 0
    var slots = root.moduleSlots
    for (var i = 0; i < slots.length; i++) {
      var slot = slots[i]
      if (!slot || slot.region !== region || !root.sameWindow(slot.window, window)) continue
      total += Number(slot.alongLength) || 0
    }
    var spacers = root.sectionSpacers(region, window)
    for (var j = 0; j < spacers.length; j++) {
      total += Number(root.barDragLengths[region + ":" + spacers[j]]) || 0
    }
    return total
  }

  // Display cutouts (a camera notch) the platform's own package describes in
  // the fixed platform root, which no environment variable moves. Most machines
  // have none. It is read as the shell starts (blockLoading), so a bar surface
  // knows before it maps whether its screen may have one. See
  // BarModel.parseCutouts.
  // Read synchronously at startup (the FileView blocks loading, so the bar
  // knows before it maps whether its screen may have a cutout), then kept
  // current by its load handlers below. Binding this to the missing flag
  // the handlers write — as it was — loops on every shell start.
  property var displayCutouts: BarModel.parseCutouts(displayCutoutsFile.text())
  FileView {
    id: displayCutoutsFile

    // A file that went away describes nothing, whatever text() still holds.
    property bool missing: false

    path: "/usr/share/omarchy-platform/display-cutouts.json"
    blockLoading: true
    watchChanges: true
    printErrors: false
    onLoaded: {
      missing = false
      root.displayCutouts = BarModel.parseCutouts(text())
    }
    onLoadFailed: {
      missing = true
      root.displayCutouts = []
    }
    onFileChanged: reload()
  }

  // The physical mode Hyprland reports for a screen, as hyprctl monitors does.
  // Qt's whole-number devicePixelRatio can't rebuild it at a fractional scale.
  function panelModeFor(screen) {
    var monitor = screen ? Hyprland.monitorFor(screen) : null
    return monitor ? ({
      width: monitor.width,
      height: monitor.height,
      transform: monitor.lastIpcObject ? monitor.lastIpcObject.transform : 0
    }) : null
  }

  // How thick the bar is on a screen. A top bar shorter than a panel's camera
  // cutout leaves a sliver of every window peeking out beside the camera, so
  // the cutout is this panel's minimum sensible top-bar height. An
  // intentionally taller bar still wins.
  function thicknessFor(screen) {
    var base = baseThicknessFor(screen)
    if (root.vertical || !screen) return base
    var edge = anchoredEdgeFor(screen).edge
    return Math.max(base, BarModel.notchFloor(root.displayCutouts, edge, screen.name, screen.width, screen.height, screen.devicePixelRatio, root.panelModeFor(screen), Style.bar.notchHeight))
  }

  // Each screen's outer bar span (pill thickness + floating edge gap), by screen
  // name. Panels, centered popups, and notifications clear the floating pill by it,
  // while barSize stays the configured widget size.
  readonly property var screenBarSizes: {
    var sizes = ({})
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) sizes[screens[i].name] = root.thicknessFor(screens[i]) + root.floatEdgeMarginFor(screens[i])
    return sizes
  }

  function barSizeFor(screenName) {
    return BarModel.barSizeFor(root.screenBarSizes, screenName, root.barSize + root.floatEdgeMargin)
  }

  function normalizePosition(value) {
    return BarModel.normalizePosition(value)
  }

  // The shared layout normalization, so the bar host and scriptable config
  // helpers can't drift on entry shape.
  function normalizeLayout(layout) {
    return Util.normalizeLayout(Util.isPlainObject(layout) ? layout : fallbackBarConfig.layout)
  }

  function applyBarConfig() {
    var config = Util.isPlainObject(barConfig) ? barConfig : fallbackBarConfig

    configuredPosition = normalizePosition(config.position)
    // opaque, glassy or none; a config from before background says
    // transparent instead.
    var look = config.background || (config.transparent === false ? "opaque" : "none")
    setRequestedTransparency(look === "none")
    // A bar going clear waits for its text color before dropping its
    // background, so a glassy one stays glassy until then rather than
    // flashing opaque. Once clear, transparent wins over a stale glassy.
    if (look !== "none") glassy = look === "glassy"
    if (look !== glassSyncedLook) {
      glassSyncedLook = look
      Util.execDetached("omarchy-bar sync-glass")
    }

    // Each widget keeps its key while it stays in the layout, wherever it
    // moves and whatever its settings, so a config write builds just the
    // widgets it adds (layoutWidgets).
    layoutConfig = normalizeLayout(config.layout)
    barConfigSerial++
  }

  // Every widget on the bar, each under a key it keeps wherever it moves
  // (BarModel.layoutWidgets): the keys each section shows, in order, and each
  // key's entry. Every bar surface keeps one widget per key in its pool and
  // hands it to the slot of whichever section shows it (WidgetPool).
  property var widgetMemo: ({})
  readonly property var layoutWidgets: BarModel.layoutWidgets(layoutConfig, widgetMemo)
  readonly property bool brokenWidgetSnapshot: root.barWidgetRegistry !== fallbackBarWidgetRegistry
    && BarModel.hasNullWidgetComponents(
      root.layoutWidgets,
      root.barWidgetRegistry ? root.barWidgetRegistry.widgets : null,
      root.customModuleType,
      root.canonicalWidgetId
    )

  onBrokenWidgetSnapshotChanged: {
    if (brokenWidgetSnapshot) {
      Qt.callLater(root.maybeRepairWidgetRegistry)
    } else {
      widgetRepairWatchdog.stop()
      root.widgetRepairTimedOut = false
    }
  }

  onBarWidgetRegistryChanged: Qt.callLater(root.maybeRepairWidgetRegistry)

  onBarConfigChanged: {
    if (barConfig && String(barConfig.id || "") === ConfigStore.PLUGIN_ID) {
      root.barWasActive = true
    }
    applyBarConfig()
    Qt.callLater(root.maybeSeedSettingsWidget)
    Qt.callLater(root.scheduleMergedDockSync)
    Qt.callLater(root.maybeRepairWidgetRegistry)
  }

  function layoutEntries(region) {
    var serial = barConfigSerial
    var entries = layoutConfig ? layoutConfig[region] : null
    return Array.isArray(entries) ? entries : []
  }

  // Tab order for the panels in one bar region, with the three center
  // sections taken as one. Scoped to a single bar surface so tabbing walks the
  // bar the open panel belongs to instead of hopping the panel to another
  // monitor's copy of the same widget.
  function panelNavigationSlots(region, window) {
    var regions = BarModel.navigationRegions(region)
    var slots = []
    for (var r = 0; r < regions.length; r++) {
      var entries = layoutEntries(regions[r])
      for (var i = 0; i < entries.length; i++) {
        var id = entryId(entries[i])
        for (var j = 0; j < moduleSlots.length; j++) {
          var slot = moduleSlots[j]
          if (!slot || slot.region !== regions[r] || slot.moduleName !== id) continue
          if (window && !sameWindow(slotWindow(slot), window)) continue
          var item = slot.activeItem
          if (!item || item.visible !== true || slot.visible !== true || slot.width <= 0 || slot.height <= 0) continue
          if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
          slots.push(slot)
          break
        }
      }
    }
    return slots
  }

  // The Nth panel in a bar region, counted the way the bar reads: layout order,
  // and only the panels actually on screen. A widget with no panel (the tray)
  // and one that is hiding itself are passed over, so the number lands on the
  // Nth panel icon the user can see rather than the Nth layout entry.
  // One-based, because it exists for hotkeys; anything else lands on no slot.
  //
  // Counting any bar surface is enough: every monitor lays its bar out from the
  // one layout, and summoning the id routes through pickPanelSlot, which opens
  // the focused monitor's copy whichever surface was counted.
  function panelWidgetIdAt(region, index) {
    var slots = panelNavigationSlots(String(region || ""), null)
    var slot = slots[Math.round(Number(index)) - 1]
    return slot ? String(slot.moduleName || "") : ""
  }

  function switchPanelFrom(owner, direction) {
    if (!owner) return false

    var currentSlot = null
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) {
        currentSlot = slot
        break
      }
    }
    if (!currentSlot) return false

    var slots = panelNavigationSlots(currentSlot.region, slotWindow(currentSlot))
    if (slots.length < 2) return false

    var currentIndex = -1
    for (var j = 0; j < slots.length; j++) {
      if (slots[j] === currentSlot) {
        currentIndex = j
        break
      }
    }
    if (currentIndex < 0) return false

    var step = direction < 0 ? -1 : 1
    var nextSlot = slots[(currentIndex + step + slots.length) % slots.length]
    if (!nextSlot || !nextSlot.activeItem || nextSlot.activeItem === owner) return false

    nextSlot.activeItem.open()
    return true
  }

  // Every live instance of a widget id. A bar surface is built per monitor, so
  // a widget that appears once in the layout is still live once per screen.
  function moduleWidgets(pluginId) {
    var id = String(pluginId || "")
    var items = []
    if (!id) return items
    for (var i = 0; i < widgetHosts.length; i++) {
      var host = widgetHosts[i]
      if (!host || !host.activeItem || host.moduleName !== id) continue
      items.push(host.activeItem)
    }
    return items
  }

  function slotScreenName(slot) {
    var window = slotWindow(slot)
    return window && window.screen ? String(window.screen.name || "") : ""
  }

  // The output Hyprland has focused, which is where a keyboard-summoned panel
  // belongs. Empty until Hyprland reports one, which leaves panel routing on
  // its per-monitor fallback rather than guessing at an output.
  function focusedScreenName() {
    var monitor = Hyprland.focusedMonitor
    return monitor ? String(monitor.name || "") : ""
  }

  // Resolve the live bar-widget instance for a plugin id (e.g. "omarchy.bluetooth").
  // Only widgets that expose popup open/close methods count; plain indicators
  // (clock, workspaces, tray) return null. Used by shell.summon/toggle so
  // panel hotkeys route through the bar instead of a per-target IPC handler
  // that only reaches whichever per-monitor instance claimed the target.
  function findPanelWidget(pluginId) {
    var id = String(pluginId || "")
    if (!id) return null
    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      if (slot.moduleName !== id) continue
      var item = slot.activeItem
      if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
      candidates.push({ slot: slot, screenName: slotScreenName(slot), opened: item.opened === true })
    }
    // One copy per monitor, some of which may not be drawn. See
    // BarModel.pickPanelSlot for which one a hotkey acts on.
    var chosen = BarModel.pickPanelSlot(candidates, focusedScreenName())
    return chosen ? chosen.activeItem : null
  }

  function summonBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.open !== "function") return false
    item.open()
    return true
  }

  function hideBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.close !== "function") return false
    item.close()
    return true
  }

  function isBarWidgetOpen(pluginId) {
    var item = findPanelWidget(pluginId)
    return !!item && item.opened === true
  }

  function entrySettings(entry) {
    return BarModel.entrySettings(entry)
  }

  function entryId(entry) {
    return BarModel.entryId(entry)
  }

  function moduleString(entry, key, fallback) {
    return BarModel.moduleString(entry, key, fallback)
  }

  function canonicalWidgetId(name) {
    return Util.canonicalWidgetId(name)
  }

  function expandPath(path) {
    return BarModel.expandPath(path, home)
  }

  function customModuleSafeName(name) {
    return BarModel.customModuleSafeName(name)
  }

  function customModuleType(entry) {
    return BarModel.customModuleType(entry)
  }

  function customModuleSource(entry) {
    var source = BarModel.customModulePath(entry, home, omarchyConfigDir)
    return source ? Util.fileUrl(source) : ""
  }

  Component.onCompleted: {
    applyBarConfig()
    syncTimedHideTimer()
  }

  function run(command) {
    if (!command) return

    Util.execDetached(command)
  }

  // Steps the bar background from clear to glassy to opaque and around. Through
  // omarchy-bar, which keeps Hyprland's blur behind a glassy bar in step.
  function cycleBackground() {
    Util.execDetached("omarchy-bar background cycle")
  }

  function moduleDropAtScene(scenePoint, sourceSlot) {
    var sourceWindow = root.slotWindow(sourceSlot) || root.barDragWindow
    // A drop lands only over the bar strip.
    if (moduleRemoveDistance(windowScreenPoint(scenePoint, sourceWindow)) > 0) return null

    // The tray cannot go into its own drawer.
    var intoTraySection = !sourceSlot || !sourceSlot.hostsTraySection
    var traySlot = null
    // Each widget's own room; spacers are not widgets. The dragged widget
    // counts too: over its own room it would land back there, and folded
    // away, it still answers at the point it left, which the section's layout
    // keeps placing.
    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.visible || slot.widgetWidth <= 0 || slot.widgetHeight <= 0) continue
      if (sourceWindow && !root.sameWindow(root.slotWindow(slot), sourceWindow)) continue
      if (slot.region === "tray" && !intoTraySection) continue
      if (intoTraySection && slot.hostsTraySection) traySlot = slot

      var slotPoint = { x: slot.x, y: slot.y }
      try {
        slotPoint = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }

      candidates.push({
        slot: slot,
        region: slot.region,
        x: slotPoint.x,
        y: slotPoint.y,
        width: slot.width,
        height: slot.height
      })
    }

    // The tray's drawer section works as the center box does: over it, a
    // drop lands among the widgets in it, or in it, and off it they are out
    // of reach.
    var drawer = BarModel.traySectionDropTarget(candidates, root.traySectionDropRect(traySlot, sourceWindow), scenePoint, root.vertical, sourceSlot)
    if (drawer) return drawer
    var onBar = candidates.filter(function(row) { return row.region !== "tray" })
    var box = sourceWindow ? root.centerBoxFor(sourceWindow) : null
    return BarModel.centerDropTarget(onBar, root.centerBoxDropRect(box), scenePoint, root.vertical, sourceSlot)
  }

  // Where a drop lands in the tray's drawer section on a bar surface, in
  // scene coordinates: the section, any room a drag has opened there
  // included, reaching past it by half the bar's thickness either way, short
  // of the tray's own ends (BarModel.sectionDropZone).
  function traySectionDropRect(slot, window) {
    var shown = slot ? slot.traySectionNow() : null
    if (!shown || !window || !window.contentItem) return null
    try {
      var area = slot.widgetRoom
      var origin = area.mapToItem(null, shown.x, shown.y)
      var section = { x: origin.x, y: origin.y, width: shown.width, height: shown.height }
      var corner = area.mapToItem(null, 0, 0)
      var tray = { x: corner.x, y: corner.y, width: area.width, height: area.height }
      var reach = thicknessFor(window.screen)
      return BarModel.sectionDropZone(section, reach, vertical, tray)
    } catch (e) {
      return null
    }
  }

  // Lifts a widget off the bar by the point it was pressed at. Its room is the
  // length the section's layout gives it, which is whole pixels. Its panel
  // closes: placed when it opened, it wouldn't follow the widget anywhere.
  function beginBarDrag(sourceSlot, pressX, pressY) {
    // A widget still poofing away is written out first, so the drag starts
    // from the layout as it will be.
    commitBarRemoval()
    var item = sourceSlot.activeItem
    if (item && item.opened === true && typeof item.close === "function") item.close()
    barDragWindow = targetWindow(sourceSlot.activeItem) || targetWindow(sourceSlot)
    barDragScreen = barDragWindow ? barDragWindow.screen : null
    barDragOffsetX = pressX
    barDragOffsetY = pressY
    captureBarDragGhost(sourceSlot)
    barDragExtent = Math.ceil(vertical ? sourceSlot.widgetHeight : sourceSlot.widgetWidth)
    startDragRoom(sourceSlot)
    barDragSource = sourceSlot
  }

  // A dragged widget that changes size, as a clock ticking over or the
  // indicators revealing do, takes its room and its ghost with it. The ghost's
  // copy of it is taken again once the size settles, rather than on every
  // frame of a widget animating its size.
  function resizeBarDrag() {
    var slot = barDragSource
    if (!slot) return
    var extent = Math.ceil(vertical ? slot.widgetHeight : slot.widgetWidth)
    if (extent === barDragExtent) return
    barDragExtent = extent
    barDragRegrab.restart()
  }

  Timer {
    id: barDragRegrab
    interval: 120
    onTriggered: root.captureBarDragGhost(root.barDragSource)
  }

  Connections {
    target: root.barDragSource
    function onWidgetWidthChanged() { root.resizeBarDrag() }
    function onWidgetHeightChanged() { root.resizeBarDrag() }
  }

  // The room opens where the dragged widget is, which keeps all of it until
  // the room moves away.
  function startDragRoom(sourceSlot) {
    barDragKeys = JSON.stringify(layoutWidgets.sections)
    barDragRoom = BarModel.dropRoom(null, { key: sourceSlot.widgetKey, region: sourceSlot.region }, layoutWidgets.sections, drawnKeys(barDragWindow))
    barDragHome = dragShareKey(barDragRoom)
    var shares = {}
    shares[barDragHome] = 1
    barDragShares = shares
  }

  // Moves the room for the dragged widget to where a drop would land. The
  // place it leaves hands its room over to the new one (fadeDragRoom).
  function moveDragRoom(drop) {
    var source = barDragSource
    if (!source) return
    var next = BarModel.dropRoom(drop, { key: source.widgetKey, region: source.region }, layoutWidgets.sections, drawnKeys(barDragWindow))
    var last = barDragRoom
    barDragRoom = next
    // A widget showing itself just before the dragged one moves where home is.
    if (next.home) barDragHome = dragShareKey(next)
    if (!next || (last && dragShareKey(last) === dragShareKey(next))) return
    fadeDragRoom(0)
    roomFader.start()
  }

  // The keys of the widgets a bar surface draws, as they are now.
  function drawnKeys(window) {
    var drawn = {}
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.visible && slot.widgetWidth > 0 && slot.widgetHeight > 0 && sameWindow(slotWindow(slot), window)) drawn[slot.widgetKey] = true
    }
    return drawn
  }

  function dragShareKey(room) {
    return room ? room.region + ":" + room.index : ""
  }

  // A frame of the room moving, at an even pace: a place hands over the
  // whole room in 120ms.
  // Armed for removal, there is no target: every place gives its room up.
  function fadeDragRoom(seconds) {
    var duration = Style.duration(120)
    var step = duration > 0 ? seconds * 1000 / duration : 1
    var target = barDragRemoveArmed ? "" : dragShareKey(barDragRoom)
    barDragShares = BarModel.fadeShares(barDragShares, target, step)
    if (target ? barDragShares[target] >= 1 : Object.keys(barDragShares).length === 0) roomFader.stop()
  }

  FrameAnimation {
    id: roomFader
    onTriggered: root.fadeDragRoom(frameTime)
  }

  // Where a section's list on a bar surface opens room for the dragged
  // widget, while it is dragged on that surface: each place holding some of
  // the room but the dragged widget's own, which keeps its room in its slot.
  function sectionSpacers(region, window) {
    if (!barDragSource || !barDragPlaces || !window || !sameWindow(barDragWindow, window)) return []
    var places = []
    var held = barDragPlaces.split(",")
    for (var i = 0; i < held.length; i++) {
      var split = held[i].lastIndexOf(":")
      if (held[i] !== barDragHome && held[i].slice(0, split) === region) places.push(Number(held[i].slice(split + 1)))
    }
    return places
  }

  function registerDragSpacer(spacer) {
    dragSpacers = dragSpacers.concat([spacer])
  }

  function unregisterDragSpacer(spacer) {
    dragSpacers = dragSpacers.filter(function(item) { return item !== spacer })
  }

  // Where a released widget lands: the room its drop opened, or its own room
  // when it goes back where it was.
  function dropLandingItem(sourceSlot, room) {
    if (!sourceSlot) return null
    if (!room || room.home) return sourceSlot.widgetRoom
    var sourceWindow = slotWindow(sourceSlot) || barDragWindow
    for (var i = 0; i < dragSpacers.length; i++) {
      var spacer = dragSpacers[i]
      if (spacer && spacer.region === room.region && spacer.place === room.index && sameWindow(spacer.window, sourceWindow)) return spacer
    }
    return null
  }

  // Where letting go of the dragged widget now would move its entry
  // (BarModel.moveEntry): to before the widget the room is before, or the end
  // of the section. Null when it would go back where it was.
  function dragMove() {
    var room = barDragRoom
    var source = barDragSource
    if (!room || room.home || !source) return null
    var sections = layoutWidgets.sections
    var count = (sections[room.region] || []).length
    return {
      key: source.widgetKey,
      from: { region: source.region, index: (sections[source.region] || []).indexOf(source.widgetKey), id: entryId(source.entry) },
      to: { region: room.region, index: room.index < count ? room.index : -1 },
      keys: barDragKeys
    }
  }

  // Lets go of a dragged widget: its ghost glides from the pointer into where
  // it lands, and the move is written once it gets there, so the widget takes
  // its place from where it was let go rather than sliding in from the side.
  function settleBarDrag(sourceSlot) {
    var move = dragMove()
    if (Style.duration(180) === 0) {
      landBarDrag(move)
      return
    }
    barSettle = { source: sourceSlot, move: move, room: move ? barDragRoom : null, fromX: barDragScreenX, fromY: barDragScreenY }
    barSettleProgress = 0
    barSettleAnimation.restart()
  }

  // The ghost follows the landing as it moves, so it arrives where the room
  // ends up even while the room is still moving there. Until the room
  // reaches the landing place, which has no spacer yet, it holds still.
  onBarSettleProgressChanged: {
    var settle = barSettle
    if (!settle) return
    var landing = dropLandingItem(settle.source, settle.room)
    if (!landing) return
    var center = null
    try {
      center = barDragScreenPoint(landing.mapToItem(null, landing.width / 2, landing.height / 2))
    } catch (e) {
      return
    }
    var toX = center.x - barDragGhostWidth / 2 + barDragOffsetX
    var toY = center.y - barDragGhostHeight / 2 + barDragOffsetY
    barDragScreenX = settle.fromX + (toX - settle.fromX) * barSettleProgress
    barDragScreenY = settle.fromY + (toY - settle.fromY) * barSettleProgress
  }

  NumberAnimation {
    id: barSettleAnimation
    target: root
    property: "barSettleProgress"
    from: 0
    to: 1
    duration: Style.duration(180)
    easing.type: Easing.OutCubic
    onFinished: root.finishBarSettle()
  }

  // Lands a settling widget now: when its ghost arrives, or when a new press
  // can't wait for it.
  function finishBarSettle() {
    var settle = barSettle
    if (!settle) return
    barSettle = null
    barSettleAnimation.stop()
    landBarDrag(settle.move)
  }

  // Writes where a dragged widget landed, unless widgets have moved about
  // since the drag started: a write from elsewhere that the drag hasn't let
  // go for yet (onLayoutWidgetsChanged) would put it in the wrong place. Every
  // widget keeps its own instance through the move, the dragged one too,
  // whatever else shares its id (BarModel.layoutWidgets).
  function landBarDrag(move) {
    clearBarDrag()
    if (!move || JSON.stringify(layoutWidgets.sections) !== move.keys) return
    var expected = JSON.parse(move.keys)
    var into = expected[move.to.region]
    var before = move.to.index >= 0 ? into[move.to.index] : null
    expected[move.from.region].splice(move.from.index, 1)
    into.splice(before ? into.indexOf(before) : into.length, 0, move.key)
    writeLayout(expected, function(config) {
      BarModel.moveEntry(config, move, function(entry) { return Util.normalizeLayoutEntry(entry) })
    })
  }

  // Writes a layout edit to shell.json. Widgets keep their instances through
  // the write as long as the sections come out as `expected`.
  function writeLayout(expected, edit) {
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    widgetMemo.expected = expected
    try {
      root.shell.mutateShellConfig(edit)
    } finally {
      widgetMemo.expected = null
    }
  }

  // How far past the bar the drag point sits, in screen coordinates: past
  // the strip its screen's bar surface draws, thickness deep along its edge.
  function moduleRemoveDistance(screenPoint) {
    var screen = barDragScreen
    if (!screen) return 0
    var thickness = thicknessFor(screen)
    var x = screenPoint.x
    var y = screenPoint.y
    if (vertical) {
      if (position === "right") x -= Math.max(0, screen.width - thickness)
      return BarModel.dragDistanceOutside({ x: x, y: y }, thickness, screen.height)
    }
    if (position === "bottom") y -= Math.max(0, screen.height - thickness)
    return BarModel.dragDistanceOutside({ x: x, y: y }, screen.width, thickness)
  }

  // Arming closes the dragged widget's room, and disarming opens it again
  // where a drop would land, as a move of the room does (moveDragRoom).
  function setBarDragRemoveArmed(armed) {
    if (barDragRemoveArmed === armed) return
    barDragRemoveArmed = armed
    fadeDragRoom(0)
    roomFader.start()
  }

  // Lets go of a widget pulled off the bar. It vanishes in a poof where it
  // was let go, its slot closing at once (ModuleSlot.removalPending), and
  // its entry leaves the layout once the poof has played.
  function removeBarDrag(sourceSlot) {
    barRemoval = { key: sourceSlot.widgetKey, region: sourceSlot.region, id: entryId(sourceSlot.entry) }
    // Up before the drag clears, so the ghost's surface never unmaps
    // between the ghost and the poof.
    playPoof()
    clearBarDrag()
    if (!barPoof) commitBarRemoval()
  }

  // Writes a removed widget out of the layout. Every other widget keeps its
  // instance through the write (BarModel.layoutWidgets), as with a move.
  function commitBarRemoval() {
    var removal = barRemoval
    barRemoval = null
    if (!removal) return
    var expected = JSON.parse(JSON.stringify(layoutWidgets.sections))
    var list = expected[removal.region] || []
    var index = list.indexOf(removal.key)
    if (index < 0) return
    list.splice(index, 1)
    writeLayout(expected, function(config) {
      BarModel.removeEntry(config, { region: removal.region, index: index, id: removal.id }, function(entry) { return Util.normalizeLayoutEntry(entry) })
    })
  }

  // Bursts out of the ghost where it was let go, so it runs before
  // clearBarDrag wipes the drag. With motion reduced there is nothing to play.
  function playPoof() {
    if (Style.duration(620) === 0) return
    barPoof = {
      screen: barDragScreen,
      x: barDragScreenX - barDragOffsetX + barDragGhostWidth / 2,
      y: barDragScreenY - barDragOffsetY + barDragGhostHeight / 2,
      width: barDragGhostWidth,
      height: barDragGhostHeight,
      image: barDragImageUrl,
      seed: Math.random()
    }
    poofTimer.restart()
  }

  // Outlives the poof's animation a little so its last frames aren't cut
  // off by the ghost's surface unmapping, and only then writes the removal:
  // persisting shell.json stalls the render loop for long enough to swallow
  // a poof still playing.
  Timer {
    id: poofTimer
    interval: Style.duration(620)
    onTriggered: {
      root.barPoof = null
      root.commitBarRemoval()
    }
  }

  function isPendingRemoval(key) {
    return !!barRemoval && barRemoval.key === key
  }

  function moduleTargetClickable(target) {
    return target
      && target.visible !== false
      && target.opacity !== 0
      && target.interactive !== false
      && target.pressable !== false
      && target.concealed !== true
      && typeof target.triggerPress === "function"
  }

  function moduleClickTargetAt(slot, localX, localY) {
    for (var i = clickTargets.length - 1; i >= 0; i--) {
      var target = clickTargets[i]
      if (!moduleTargetClickable(target)) continue

      if (Util.itemContainsPoint(target, slot, localX, localY)) {
        return target
      }
    }

    if (moduleTargetClickable(slot.activeItem)) return slot.activeItem
    return null
  }

  function pressModuleClickTarget(slot, button, localX, localY) {
    var target = moduleClickTargetAt(slot, localX, localY)
    if (!target) return false

    target.triggerPress(button)
    return true
  }

  function colorHex(colorValue) {
    var c = colorValue
    if (typeof c === "string") c = Qt.color(c)
    function hexChannel(value) {
      var s = Math.round(Util.clamp(value, 0, 1) * 255).toString(16)
      return s.length < 2 ? "0" + s : s
    }
    return "#" + hexChannel(c.r) + hexChannel(c.g) + hexChannel(c.b)
  }

  function setRequestedTransparency(value) {
    var nextTransparent = value === true
    requestedTransparent = nextTransparent
    if (!nextTransparent) {
      foregroundAnimationWanted = false
      useTransparentForeground = false
      barMist = false
      transparent = false
      transparentForeground = themeForeground
      restoreForegroundAnimation()
      return
    }
    if (starting) transparent = true
    scheduleTransparentForegroundRefresh()
  }

  function restoreForegroundAnimation() {
    Qt.callLater(function() {
      Qt.callLater(function() { root.foregroundAnimationWanted = true })
    })
  }

  function scheduleTransparentForegroundRefresh() {
    if (!requestedTransparent) {
      transparentForeground = themeForeground
      return
    }
    transparentForegroundTimer.restart()
  }

  property bool transparentForegroundRefreshPending: false

  // A theme or background switch holds a still of the outgoing wallpaper over
  // the desktop while the new one loads underneath, then reveals it, on its
  // first intro frame where it has an intro. The bar's text color and mist
  // belong to what is on screen, so they keep to the old wallpaper until the
  // reveal and move to the new one's with it, in one motion. Two wallpapers
  // that both want the mist never see it leave.
  readonly property bool backgroundCovered: !!shell && !!shell.bootIntro && shell.bootIntro.themeToken !== ""
  onBackgroundCoveredChanged: settleTransparentForeground()

  // What an answer is for: the theme's colors, the bar's edge, and the
  // wallpaper, counted by its changes. An answer is used only while all of
  // it still stands (settleTransparentForeground). Widgets that shift while
  // it is worked out do not void it: it is used, and refined by asking again
  // (widgetSpansTimer), so a widget that never rests cannot hold the bar up.
  property int wallpaperSerial: 0
  function sampleKey() {
    return [colorHex(themeForeground), colorHex(themeContrastForeground), position, wallpaperSerial].join(" ")
  }
  // The key and widget stretches last asked with, and the answer once in.
  property string sampledKey: ""
  property string sampledSpans: ""
  property string sampledAnswer: ""

  // Uses the answer in hand once the wallpaper it is for is on screen, or
  // asks again where it has been overtaken. A background change keeps the
  // theme, so the answer worked out under the cover is ready the moment the
  // reveal starts. A theme change brings new colors at the reveal, and asks
  // then.
  function settleTransparentForeground() {
    if (backgroundCovered || !requestedTransparent) return
    if (sampledKey !== sampleKey()) refreshTransparentForeground()
    else if (sampledAnswer) applyTransparentForeground(sampledAnswer)
  }

  // The stretches of the bar that hold widgets, as "start-end" fractions of
  // its length, neighbours joined. omarchy-bar-text-color checks the wallpaper
  // behind each on its own, so a busy patch under the clock gets the mist
  // though the strip as a whole reads fine.
  function widgetSpans() {
    var spans = []
    // The wallpaper is sampled as one screen shows it, so the widgets are
    // read from one screen's bar: another's may be laid out differently.
    var screen = null
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.visible || slot.widgetWidth <= 0 || slot.widgetHeight <= 0) continue
      // Widgets in the tray's drawer are covered by the tray's own slot
      // while it is open, and clipped away while it is shut.
      if (slot.region === "tray") continue
      var win = slotWindow(slot)
      // A bar turning between horizontal and vertical keeps its old surface
      // for a moment, and its length then is not the bar's.
      if (!win || win.surfaceVertical !== vertical) continue
      if (!screen) screen = win.screen
      else if (!sameScreen(win.screen, screen)) continue
      var length = vertical ? win.height : win.width
      if (length <= 0) continue
      var point = slot.mapToItem(null, 0, 0)
      var start = (vertical ? point.y : point.x) / length
      var end = start + (vertical ? slot.height : slot.width) / length
      if (end <= start || end <= 0 || start >= 1) continue
      spans.push([Math.max(0, start), Math.min(1, end)])
    }
    spans.sort(function(a, b) { return a[0] - b[0] })
    var joined = []
    for (var j = 0; j < spans.length; j++) {
      var last = joined[joined.length - 1]
      if (last && spans[j][0] - last[1] <= 0.02) last[1] = Math.max(last[1], spans[j][1])
      else joined.push(spans[j])
    }
    // To a hundredth of the bar: its windows are a tenth of it wide, and a
    // widget a few pixels wider is not worth asking again for. Rounded
    // outward, so a small widget on a wide bar keeps a stretch of its own.
    return joined.map(span => (Math.floor(span[0] * 100) / 100).toFixed(2) + "-" + (Math.ceil(span[1] * 100) / 100).toFixed(2)).join(",")
  }

  // Widgets load and settle after the color is first asked for, and come,
  // go and change size afterwards. Each such change (noteWidgetsMoved) waits
  // for the layout to come to rest, then asks anew if the stretches moved.
  function noteWidgetsMoved() {
    if (requestedTransparent) widgetSpansTimer.restart()
  }
  // A tray drawer slid open widens its section only until the pointer leaves,
  // and a mist that came and went with it would be a flicker. Shutting moves
  // the widgets again, back to where they were asked about.
  function trayDrawerOut() {
    return moduleSlots.some(slot => slot && slot.activeItem && slot.activeItem.revealExtent > 0)
  }
  onModuleSlotsChanged: noteWidgetsMoved()
  Timer {
    id: widgetSpansTimer
    interval: 300
    onTriggered: {
      if (root.requestedTransparent && !root.trayDrawerOut() && root.widgetSpans() !== root.sampledSpans) root.scheduleTransparentForegroundRefresh()
    }
  }

  function refreshTransparentForeground() {
    if (!requestedTransparent) return
    if (transparentForegroundProc.running) {
      transparentForegroundRefreshPending = true
      return
    }
    transparentForegroundRefreshPending = false
    transparentForegroundTimer.stop()

    sampledKey = sampleKey()
    sampledSpans = widgetSpans()
    sampledAnswer = ""
    transparentForegroundProc.command = [
      "omarchy-bar-text-color",
      root.position,
      String(root.barSize),
      colorHex(root.themeForeground),
      colorHex(root.themeContrastForeground),
      "--spans",
      sampledSpans
    ]
    transparentForegroundProc.running = true
  }

  onRequestedTransparentChanged: scheduleTransparentForegroundRefresh()
  onPositionChanged: scheduleTransparentForegroundRefresh()
  onThemeForegroundChanged: scheduleTransparentForegroundRefresh()
  onThemeContrastForegroundChanged: scheduleTransparentForegroundRefresh()

  // The saved config lands a moment after the built-in one, and the text
  // color a second later; past that, the bar is one the user has seen.
  Timer {
    interval: 3000
    running: true
    onTriggered: root.starting = false
  }

  Timer {
    id: transparentForegroundTimer
    interval: 50
    repeat: false
    onTriggered: root.refreshTransparentForeground()
  }

  Process {
    id: transparentForegroundProc
    stdout: SplitParser {
      onRead: function(line) {
        var value = String(line || "").trim()
        var useMist = value === "mist"
        if (!useMist && !/^#[0-9A-Fa-f]{6}$/.test(value)) return

        root.sampledAnswer = value
        root.settleTransparentForeground()
      }
    }
    onExited: {
      if (root.transparentForegroundRefreshPending) {
        root.transparentForegroundRefreshPending = false
        root.scheduleTransparentForegroundRefresh()
      }
    }
  }

  function applyTransparentForeground(value) {
    var useMist = value === "mist"
    // Jump when entering clear mode from opaque/glassy or at startup, but
    // cross-fade when switching wallpapers on an already-clear bar so the
    // text color glides with the mist fade.
    var animateForeground = root.transparent && !root.starting
    root.starting = false
    if (!animateForeground) root.foregroundAnimationWanted = false
    root.transparentForeground = useMist ? root.themeForeground : value
    if (root.requestedTransparent) {
      root.glassy = false
      root.barMist = useMist
      root.useTransparentForeground = !useMist
      root.transparent = true
    }
    if (!animateForeground) root.restoreForegroundAnimation()
  }

  // FileView also fires for any change in its path's parent directory, so watch
  // a path inside current/: every plugin writes to ~/.local/state/omarchy.
  FileView {
    path: root.stateHome + "/omarchy/current/theme"
    watchChanges: true
    printErrors: false
    onFileChanged: {
      root.wallpaperSerial += 1
      root.scheduleTransparentForegroundRefresh()
    }
  }

  function runProcess(process) {
    if (!process.running)
      process.running = true
  }

  function showTooltip(target, text) {
    // The delay only guards the first tooltip against a passing pointer. Once
    // one is up, or was a moment ago, the next icon's shows at once, so
    // sliding along the bar reads each label without waiting on every one.
    var warm = tooltipShown || tooltipWarmTimer.running
    clearTooltip()

    if (!targetTooltipHovered(target) || !text) {
      tooltipRequest += 1
      return
    }

    var request = tooltipRequest + 1
    tooltipRequest = request
    pendingTooltipTarget = target
    pendingTooltipText = text

    Qt.callLater(function() {
      if (request !== tooltipRequest) return
      if (!targetTooltipHovered(pendingTooltipTarget)) {
        clearTooltip()
        return
      }
      tooltipTarget = pendingTooltipTarget
      tooltipText = pendingTooltipText
      pendingTooltipTarget = null
      pendingTooltipText = ""
      if (warm) tooltipShown = true
      else tooltipTimer.restart()
    })
  }

  function hideTooltip(target) {
    if (tooltipTarget !== target && pendingTooltipTarget !== target) return

    tooltipRequest += 1
    clearTooltip()
  }

  Timer {
    id: tooltipTimer
    interval: 400
    onTriggered: {
      if (root.targetTooltipHovered(root.tooltipTarget)) root.tooltipShown = true
      else root.clearTooltip()
    }
  }

  // How long after a tooltip hides the next one still skips the delay. Long
  // enough to cross the gap between two icons, short enough that coming back
  // to the bar later waits again.
  Timer {
    id: tooltipWarmTimer
    interval: 400
  }

  Timer {
    interval: 100
    running: root.tooltipShown
    repeat: true
    onTriggered: if (!root.targetTooltipHovered(root.tooltipTarget)) root.hideTooltip(root.tooltipTarget)
  }

  // Presence of the `bar-off` flag = bar hidden. Watching the parent toggles
  // directory because FileView can't observe a file that doesn't exist yet,
  // and the flag is created/removed by `omarchy-toggle-bar`.
  Process {
    id: barHiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/toggles/bar-off ]] && echo yes || echo no"]
    stdout: SplitParser { onRead: function(line) { root.barHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: root.home + "/.local/state/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: barHiddenProbe.running = true
  }

  // The directory watch can permanently stop delivering events after flag
  // changes land in quick succession, stranding the bar off screen until the
  // shell restarts. `omarchy-toggle-bar` nudges this after flipping the flag
  // so the probe re-reads it even when the watch has gone quiet.
  ShellIpc {
    target: "omarchy.bar"

    // Start rather than restart: a probe already in flight was launched by the
    // directory watch after the flag flipped, so its answer is current, and
    // killing it here can swallow the result entirely.
    function syncHidden(): void {
      barHiddenProbe.running = true
    }
  }

  // Refresh the snapshots that decide whether fullscreen covers each bar,
  // including focus-only scrolling changes and special-workspace toggles.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen" || name === "activewindowv2" || name === "moveworkspacev2") {
        Hyprland.refreshToplevels()
        Hyprland.refreshWorkspaces()
      } else if (name === "activespecial") {
        var data = String(event.data || "")
        var comma = data.lastIndexOf(",")
        root.noteSpecial(data.slice(0, comma), data.slice(comma + 1))
        Hyprland.refreshMonitors()
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      BarMistPanel {
        required property var modelData

        screen: modelData
      }
    }
  }

  // Whether every screen's bar is on screen with widgets in it, where its
  // layout has any. A bar maps empty and fills as its widgets load, so a
  // restart's cover asks before it fades.
  function drawn() {
    return panels.instances.every(panel => panel.presented) &&
      (layoutWidgets.keys.length === 0 ||
        moduleSlots.some(slot => slot && slot.visible && slot.widgetWidth > 0 && slot.widgetHeight > 0))
  }

  function toggleAppGrid() {
    barAppGrid.toggle()
  }

  ShellIpc {
    target: ConfigStore.PLUGIN_ID

    function apps(): void {
      barAppGrid.toggle()
    }
  }

  function primaryDock() {
    var list = panels.instances
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].activeDockStrip) return list[i].activeDockStrip
    }
    return null
  }

  function panelForScreen(screen) {
    var list = panels.instances
    for (var i = 0; i < list.length; i++) {
      if (list[i] && root.sameScreen(list[i].screen, screen)) return list[i]
    }
    if (list.length === 1 && list[0]) return list[0]
    return null
  }

  function moveExternalDrag(screen, x, y, screenWidth, screenHeight) {
    var target = root.panelForScreen(screen)
    var list = panels.instances
    for (var i = 0; i < list.length; i++) {
      if (!list[i]) continue
      if (list[i] === target) list[i].moveExternalDrag(x, y, screenWidth, screenHeight)
      else list[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key, screenWidth, screenHeight) {
    var target = root.panelForScreen(screen)
    if (target) target.dropExternalDrag(x, y, key, screenWidth, screenHeight)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var list = panels.instances
    for (var i = 0; i < list.length; i++) {
      if (list[i]) list[i].endExternalDrag()
    }
  }

  onDockEnabledChanged: if (!dockEnabled) root.endExternalDrag()
  onAutoHideDelayMsChanged: if (root.timedHideShouldRun) globalTimedHideTimer.restart()

  // Global auto-hide coordinator for "Shortcut + Timer" mode. Because
  // `omarchy toggle bar on` hides every monitor's bar together, the timer
  // pauses whenever ANY monitor's bar is hovered or active, and starts a
  // fresh countdown the moment the pointer leaves.
  readonly property bool timedHideShouldRun: {
    if (!root.timedToggleMode || root.barHidden || barAppGrid.opened || root.activePopout !== null) return false
    var list = panels.instances
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].interactionBusy) return false
    }
    return true
  }

  onTimedHideShouldRunChanged: syncTimedHideTimer()

  function syncTimedHideTimer() {
    if (!root.timedHideShouldRun) {
      globalTimedHideTimer.stop()
    } else if (!globalTimedHideTimer.running) {
      globalTimedHideTimer.restart()
    }
  }

  Timer {
    id: globalTimedHideTimer
    interval: root.autoHideDelayMs
    repeat: false
    onTriggered: {
      if (root.timedHideShouldRun) {
        // Persist bar-off so the next shortcut press reveals on the first press.
        Util.execArgv(["omarchy", "toggle", "bar", "on"])
      }
    }
  }

  BarAppGrid {
    id: barAppGrid
    bar: root
  }

  Variants {
    id: panels
    model: Quickshell.screens

    delegate: Component {
      BarPanel {
        required property var modelData

        screen: modelData
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DragGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      BarMoveGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  // Soft background-tinted mist behind a clear bar when the wallpaper strip
  // cannot hold readable contrast on its own. Lives on the bottom layer so it
  // softens only the wallpaper and never clouds tiled or floating windows.
  // Stays mapped (empty) while in clear mode so fading in never loses its
  // opening frames to a ~150ms Wayland layer-surface remap.
  // How much of the mist is up, 0 to 1, moving with the text it sits behind
  // on the bar's one color fade. It is tinted with the bar's fill color. A
  // background switch's cover sits above the mist windows and draws the mist
  // itself from these (BackgroundIntro).
  property real mistLevel: barMist && !barHidden ? 1 : 0
  Behavior on mistLevel { NumberAnimation { duration: root.colorFadeDuration; easing.type: root.colorFadeEasing } }
  function mistDepthFor(screen) {
    return Math.round(thicknessFor(screen) * 1.5)
  }

  component BarMistPanel: PanelWindow {
    id: mistWindow

    readonly property int depth: root.mistDepthFor(screen)

    // Floating pill overlay skips the full-width edge mist strip.
    visible: false
    color: "transparent"
    surfaceFormat.opaque: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-mist"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    anchors {
      top: root.position === "top" || root.vertical
      bottom: root.position === "bottom" || root.vertical
      left: root.position === "left" || !root.vertical
      right: root.position === "right" || !root.vertical
    }

    implicitWidth: root.vertical ? depth : 0
    implicitHeight: root.vertical ? 0 : depth

    EdgeMist {
      visible: root.mistLevel > 0
      anchors.fill: parent
      opacity: root.mistLevel
      tint: root.background
      edge: root.position
    }
  }

  component BarPanel: PanelWindow {
    id: barWindow

    onWidthChanged: root.noteWidgetsMoved()
    onHeightChanged: root.noteWidgetsMoved()

    // Hiding parks the bar just past its screen edge instead of unmapping it.
    // Unmapping frees the layer surface and the whole scene graph, so every
    // reveal has to rebuild them — new surface, re-shaped glyphs, re-uploaded
    // textures — which measures ~150ms against ~20ms to tear down. Parking
    // keeps the surface alive, so showing is only a margin change.
    //
    // A top bar that can't tell its notch floor yet waits for Hyprland's mode
    // before it maps (see BarModel.cutoutPending), so it maps at its floor
    // instead of growing once the windows are laid out. The wait ends once, for
    // good: when the mode settles it, or after two seconds without one.
    visible: cutoutWaitOver || !cutoutPending
    // Overlay mode by default so windows extend behind the floating pill;
    // optionally reserves exclusive space when `reserveSpace` is enabled in manual mode.
    readonly property bool barSurfaceHidden: root.hoverRevealMode
      ? (root.barHidden || !barWindow.hoverRevealed)
      : root.barHidden
    exclusionMode: root.reserveSpace && !root.hoverRevealMode && !root.timedToggleMode && !barSurfaceHidden ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: root.reserveSpace && !root.hoverRevealMode && !root.timedToggleMode && !barSurfaceHidden
      ? Math.min(surfaceSpan + barWindow.reserveInnerMargin, Math.max(barWindow.thickness, Math.round((root.vertical ? root.screenWidthOf(screen) : root.screenHeightOf(screen)) * 0.5)))
      : 0

    readonly property Item stripItem: barStrip
    readonly property var activeDockStrip: barContentLoader.item ? barContentLoader.item.dockStrip : null
    readonly property bool dockDragging: !!(activeDockStrip && activeDockStrip.busy)
    property bool externalDragHover: false

    // sameWindow, not identity: the drag records the QsWindow interface of
    // the slot's window, which is not this PanelWindow object itself.
    readonly property bool dragActive: (root.barDragSource !== null && root.sameWindow(root.barDragWindow, barWindow)) ||
      (root.barMoveActive && root.sameWindow(root.barMoveWindow, barWindow)) ||
      dockDragging
    readonly property bool interactionBusy: dragActive || externalDragHover || barAppGrid.opened || root.activePopout !== null || barStripHover.hovered || (hoverSensorArmed && edgeHotzoneHover.hovered)

    // Hover-reveal state (used when visibilityMode === "hover").
    property bool hoverRevealed: false

    Connections {
      target: barAppGrid
      function onOpenedChanged() {
        if (barAppGrid.opened && root.hoverRevealMode && !root.barHidden) {
          barWindow.hoverRevealed = true
        }
        barWindow.syncAutoHideTimers()
      }
    }

    function moveExternalDrag(screenX, screenY, screenWidth, screenHeight) {
      var dock = barWindow.activeDockStrip
      if (!dock || !root.dockEnabled || !barWindow.visible || barWindow.underFullscreen) {
        barWindow.endExternalDrag()
        return
      }
      var fullW = Number(screenWidth) > 0 ? Number(screenWidth) : (screen ? screen.width : barWindow.width)
      var fullH = Number(screenHeight) > 0 ? Number(screenHeight) : (screen ? screen.height : barWindow.height)
      var winX = root.position === "right" ? Math.max(0, fullW - barWindow.width) : 0
      var winY = root.position === "bottom" ? Math.max(0, fullH - barWindow.height) : 0

      var dockPos = dock.mapToItem(null, 0, 0)
      var localX = screenX - winX - (dockPos.x - barStrip.slideX)
      var localY = screenY - winY - (dockPos.y - barStrip.slideY)

      var stripPos = barStrip.mapToItem(null, 0, 0)
      var stripLocalX = screenX - winX - (stripPos.x - barStrip.slideX)
      var stripLocalY = screenY - winY - (stripPos.y - barStrip.slideY)

      var reach = Math.max(barWindow.thickness * 2.0, Style.space(64))
      var along = root.vertical ? localY : localX
      var across = root.vertical ? localX : localY
      var length = root.vertical ? dock.height : dock.width
      var depth = root.vertical ? dock.width : dock.height
      var pad = Math.max(dock.slotAlong * 1.5, Style.space(48))
      var overDock = along >= -pad && along <= length + pad && across >= -reach && across <= depth + reach

      var stripAlong = root.vertical ? stripLocalY : stripLocalX
      var stripAcross = root.vertical ? stripLocalX : stripLocalY
      var stripLength = root.vertical ? barStrip.height : barStrip.width
      var stripDepth = root.vertical ? barStrip.width : barStrip.height
      var stripPad = Style.space(24)
      var overBar = stripAlong >= -stripPad && stripAlong <= stripLength + stripPad && stripAcross >= -reach && stripAcross <= stripDepth + reach

      var near = overDock || overBar
      barWindow.externalDragHover = near
      if (near) {
        if (root.hoverRevealMode && !root.barHidden) barWindow.hoverRevealed = true
        dock.setExternalInsertAt(localX, localY)
      } else {
        dock.clearExternalDrag()
      }
    }

    function dropExternalDrag(screenX, screenY, key, screenWidth, screenHeight) {
      barWindow.moveExternalDrag(screenX, screenY, screenWidth, screenHeight)
      var dock = barWindow.activeDockStrip
      if (dock && dock.insertIndex >= 0 && key) {
        dock.settleShifts()
        dock.pinAt(key, dock.insertIndex)
      }
      barWindow.endExternalDrag()
    }

    function endExternalDrag() {
      barWindow.externalDragHover = false
      var dock = barWindow.activeDockStrip
      if (dock) dock.clearExternalDrag()
    }

    function syncAutoHideTimers() {
      if (root.hoverRevealMode) {
        if (root.barHidden || !barWindow.hoverRevealed || barWindow.interactionBusy) {
          hoverHideTimer.stop()
        } else {
          hoverHideTimer.restart()
        }
      } else {
        hoverHideTimer.stop()
      }
      root.syncTimedHideTimer()
    }

    Timer {
      id: hoverHideTimer
      interval: root.autoHideDelayMs
      repeat: false
      onTriggered: {
        if (root.hoverRevealMode && !barWindow.interactionBusy) {
          barWindow.hoverRevealed = false
        }
      }
    }

    onInteractionBusyChanged: syncAutoHideTimers()
    onHoverRevealedChanged: syncAutoHideTimers()
    Component.onDestruction: root.syncTimedHideTimer()

    // Smooth show/hide progress: 0 = visible on screen, 1 = slid off edge.
    property real hideProgress: barWindow.barSurfaceHidden ? 1 : 0
    Behavior on hideProgress {
      enabled: barWindow.presented && root.slideAnimationEnabled
      NumberAnimation {
        duration: Style.duration(root.slideAnimationDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    // Keep the surface at margin 0 while hover-reveal mode is armed so the thin
    // edge sensor can receive pointer enter events; otherwise park off-screen once hidden.
    readonly property bool hoverSensorArmed: root.hoverRevealMode && !root.barHidden && !barWindow.underFullscreen && !barWindow.hoverRevealed
    readonly property bool fullyParked: barWindow.barSurfaceHidden && !barWindow.hoverSensorArmed && hideProgress >= 0.999

    // Park the layer surface off-screen only after the slide-out completes so
    // the slide animation stays visible until it leaves the edge.
    // qmllint disable unresolved-type
    margins {
      top: barWindow.fullyParked && barWindow.surfaceEdge === "top" ? -barWindow.surfaceSpan : 0
      bottom: barWindow.fullyParked && barWindow.surfaceEdge === "bottom" ? -barWindow.surfaceSpan : 0
      left: barWindow.fullyParked && barWindow.surfaceEdge === "left" ? -barWindow.surfaceSpan : 0
      right: barWindow.fullyParked && barWindow.surfaceEdge === "right" ? -barWindow.surfaceSpan : 0
    }
    // qmllint enable unresolved-type

    anchors {
      top: barWindow.surfaceEdge === "top" || barWindow.surfaceVertical
      bottom: barWindow.surfaceEdge === "bottom" || barWindow.surfaceVertical
      left: barWindow.surfaceEdge === "left" || !barWindow.surfaceVertical
      right: barWindow.surfaceEdge === "right" || !barWindow.surfaceVertical
    }

    readonly property var panelMode: root.panelModeFor(screen)

    readonly property bool centerBesideRight: BarModel.centerBesideRight(root.displayCutouts, root.position, screen.name, screen.width, screen.height, screen.devicePixelRatio, panelMode)

    readonly property bool cutoutPending: BarModel.cutoutPending(root.displayCutouts, root.position, screen.name, screen.width, screen.height, screen.devicePixelRatio, panelMode)
    property bool cutoutWaitOver: false
    onCutoutPendingChanged: if (!cutoutPending) cutoutWaitOver = true

    Timer {
      interval: 2000
      running: barWindow.cutoutPending && !barWindow.cutoutWaitOver
      onTriggered: barWindow.cutoutWaitOver = true
    }

    // The same thickness and relative spacing the bar publishes for this screen.
    readonly property int thickness: root.thicknessFor(screen)
    readonly property var screenOffsets: root.offsetsFor(screen)
    readonly property int edgeOffsetTop: screenOffsets.top
    readonly property int edgeOffsetRight: screenOffsets.right
    readonly property int edgeOffsetBottom: screenOffsets.bottom
    readonly property int edgeOffsetLeft: screenOffsets.left
    readonly property int floatEdgeMargin: root.floatEdgeMarginFor(screen)
    readonly property int reserveInnerMargin: root.reserveInnerMarginFor(screen)
    readonly property int alongStartMargin: root.vertical ? edgeOffsetTop : edgeOffsetLeft
    readonly property int alongEndMargin: root.vertical ? edgeOffsetBottom : edgeOffsetRight
    readonly property int pillSectionGap: ConfigStore.resolveSectionGapPx(root.dockBarConfig, thickness)
    readonly property int pillEndPadding: ConfigStore.resolveEndPaddingPx(root.dockBarConfig, thickness)
    readonly property int pillBorderWidth: ConfigStore.resolveBorderWidthPx(root.dockBarConfig, thickness)

    // The surface is the strip and nothing more: a drag that strays off it
    // keeps the pointer because the compositor holds a pressed surface's
    // pointer focus until release. Omarchy's Hyprland carries that for an
    // empty workspace (held-pointer-without-keyboard-focus.patch); stock
    // Hyprland drops it there unless something holds keyboard focus.
    //
    // A resize, moving to a side edge or changing thickness, commits the new
    // size with the last buffer still attached, and Hyprland draws that
    // buffer across the new size until a frame at it lands: the strip laid
    // out for its new size, stretched or squeezed into the box. So a resize
    // settles: the strip turns clear, the surface resizes behind a clear
    // buffer, and the strip comes back once a frame at the new size is up.
    // Until its first frame is up the surface follows the bar directly, so a
    // bar that waits for its notch floor maps at it.
    property string surfaceEdge: root.position
    property int surfaceThickness: thickness
    property int surfaceEdgeMargin: barWindow.floatEdgeMargin
    readonly property int surfaceSpan: surfaceThickness + surfaceEdgeMargin
    readonly property bool surfaceVertical: surfaceEdge === "left" || surfaceEdge === "right"
    implicitWidth: surfaceVertical ? surfaceSpan : 0
    implicitHeight: surfaceVertical ? 0 : surfaceSpan

    property bool presented: false
    // clearing: waiting on a clear frame before resizing. revealing: waiting
    // on a frame at the new size before showing the strip again.
    property string settle: ""
    property int settleFrames: 0
    // A binding, so the strip is clear in the next frame whatever order the
    // position and thickness handlers run in.
    readonly property bool resizeDue: presented && (root.vertical !== surfaceVertical || root.position !== surfaceEdge || thickness !== surfaceThickness || barWindow.floatEdgeMargin !== surfaceEdgeMargin)

    function holdSurface() {
      surfaceEdge = root.position
      surfaceThickness = thickness
      surfaceEdgeMargin = barWindow.floatEdgeMargin
    }

    function finishSettle() {
      settleWatchdog.stop()
      holdSurface()
      settle = ""
    }

    function requestFrame() {
      var window = barStrip.Window.window
      if (window) window.update()
    }

    // Runs once every binding on the position and thickness has caught up.
    // Mid-settle, the resize takes whatever is current when it lands. Moving
    // between opposite edges keeps the size, and with nothing on screen to
    // stretch, a resize needs no settle either.
    function follow() {
      if (!presented || settle !== "") return
      if (resizeDue && visible && !root.barHidden && !underFullscreen && surfaceThickness > 0 && thickness > 0) {
        settle = "clearing"
        settleFrames = 0
        settleWatchdog.restart()
        requestFrame()
      } else {
        holdSurface()
      }
    }

    Component.onCompleted: if (!cutoutPending) cutoutWaitOver = true
    onThicknessChanged: followLater.restart()
    onFloatEdgeMarginChanged: followLater.restart()
    Connections {
      target: root
      function onPositionChanged() { followLater.restart() }
      function onVisibilityModeChanged() {
        if (root.hoverRevealMode) {
          barWindow.hoverRevealed = true
        } else {
          barWindow.hoverRevealed = false
        }
        barWindow.syncAutoHideTimers()
      }
      function onAutoHideDelayMsChanged() { barWindow.syncAutoHideTimers() }
      function onBarHiddenChanged() {
        if (root.barHidden && barWindow.settle !== "") barWindow.finishSettle()
        if (!root.barHidden && root.hoverRevealMode) barWindow.hoverRevealed = true
        barWindow.syncAutoHideTimers()
      }
    }

    Timer {
      id: followLater
      interval: 0
      onTriggered: barWindow.follow()
    }

    // Frames stop for a surface Hyprland isn't showing, such as one on an
    // output that went to sleep mid-settle.
    Timer {
      id: settleWatchdog
      interval: 500
      onTriggered: if (barWindow.settle !== "") barWindow.finishSettle()
    }

    Connections {
      target: !barWindow.presented && barWindow.visible ? barStrip.Window.window : null
      function onFrameSwapped() {
        barWindow.holdSurface()
        barWindow.presented = true
      }
    }

    // Counts this window's own presented frames, asking for the next each
    // time. Two after the strip turns clear, the clear one is up even with
    // an opaque frame already in flight.
    Connections {
      target: barWindow.settle !== "" ? barStrip.Window.window : null
      function onFrameSwapped() {
        barWindow.settleFrames++
        if (barWindow.settle === "clearing") {
          if (barWindow.settleFrames >= 2) {
            barWindow.holdSurface()
            barWindow.settle = "revealing"
            barWindow.settleFrames = 0
          }
        } else if (barWindow.resizeDue) {
          barWindow.settle = "clearing"
          barWindow.settleFrames = 0
          settleWatchdog.restart()
        } else {
          var span = barWindow.surfaceVertical ? barWindow.width : barWindow.height
          if (span === barWindow.surfaceSpan && barWindow.settleFrames >= 1) {
            barWindow.finishSettle()
            return
          }
        }
        barWindow.requestFrame()
      }
    }

    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "omarchy-bar"
    WlrLayershell.layer: WlrLayer.Top

    // Only drop input while fullscreen covers the screen. A special workspace
    // exposes the bar above the normal workspace beneath it.
    readonly property bool underFullscreen: {
      var monitor = Hyprland.monitorFor(screen)
      var workspace = monitor ? monitor.activeWorkspace : null
      var ipc = monitor ? monitor.lastIpcObject : null
      var special = ipc ? ipc.specialWorkspace : null
      return !!workspace && !!ipc && BarModel.fullscreenOn(Hyprland.toplevels.values,
        workspace.id, workspace.hasFullscreen, special ? special.name : null,
        { x: ipc.x, y: ipc.y, width: screen.width, height: screen.height })
    }

    Connections {
      target: barWindow.screen
      function onGeometryChanged() {
        Hyprland.refreshMonitors()
        Hyprland.refreshToplevels()
      }
    }

    // Input mask:
    // - Fullscreen (without drag): drop all input
    // - Hover-reveal armed while hidden: only the thin screen-edge sensor takes input
    // - Hidden otherwise: drop all input
    // - Visible: only the floating pill takes input
    mask: (underFullscreen && !dragActive)
      ? noInputRegion
      : (barWindow.hoverSensorArmed
        ? edgeHotzoneRegion
        : (barWindow.barSurfaceHidden ? noInputRegion : pillInputRegion))

    Region {
      id: noInputRegion
    }

    Region {
      id: edgeHotzoneRegion
      item: edgeHotzone
    }

    Region {
      id: pillInputRegion
      item: barStrip
    }

    // Ultra-thin invisible screen-edge trigger for "Hover + Timer" mode.
    Item {
      id: edgeHotzone
      visible: barWindow.hoverSensorArmed
      readonly property int triggerThickness: Math.max(3, Style.space(4))
      readonly property real triggerLength: Math.min(
        root.vertical ? parent.height : parent.width,
        Math.max(barWindow.targetPillLength + Style.space(40), Style.space(320))
      )
      width: root.vertical ? triggerThickness : triggerLength
      height: root.vertical ? triggerLength : triggerThickness
      x: root.vertical
        ? (root.position === "right" ? parent.width - width : 0)
        : (root.barAlignment === "start" ? Math.max(0, Math.min(parent.width - width, barWindow.edgeOffsetLeft))
          : (root.barAlignment === "end" ? Math.max(0, parent.width - width - barWindow.edgeOffsetRight)
            : Math.max(0, Math.min(parent.width - width, Math.round(barWindow.edgeOffsetLeft + (parent.width - barWindow.edgeOffsetLeft - barWindow.edgeOffsetRight - width) / 2)))))
      y: root.vertical
        ? (root.barAlignment === "start" ? Math.max(0, Math.min(parent.height - height, barWindow.edgeOffsetTop))
          : (root.barAlignment === "end" ? Math.max(0, parent.height - height - barWindow.edgeOffsetBottom)
            : Math.max(0, Math.min(parent.height - height, Math.round(barWindow.edgeOffsetTop + (parent.height - barWindow.edgeOffsetTop - barWindow.edgeOffsetBottom - height) / 2)))))
        : (root.position === "bottom" ? parent.height - height : 0)

      HoverHandler {
        id: edgeHotzoneHover
        onHoveredChanged: {
          if (hovered && root.hoverRevealMode && !root.barHidden) {
            barWindow.hoverRevealed = true
            barWindow.syncAutoHideTimers()
          }
        }
      }
    }

    readonly property var baseCornerRadii: ConfigStore.resolveCornerRadii(root.dockBarConfig, barWindow.thickness)
    readonly property var outerFlares: ConfigStore.resolveOuterFlareMargins(root.dockBarConfig, baseCornerRadii, root.vertical)
    readonly property real outerAlongStart: root.vertical ? outerFlares.top : outerFlares.left
    readonly property real outerAlongEnd: root.vertical ? outerFlares.bottom : outerFlares.right
    readonly property real maxPillLength: Math.max(
      barWindow.thickness,
      (root.vertical ? barWindow.height : barWindow.width)
        - barWindow.alongStartMargin - barWindow.alongEndMargin
        - barWindow.outerAlongStart - barWindow.outerAlongEnd
    )
    readonly property real rawPillLength: barContentLoader.item ? Number(barContentLoader.item.contentExtent || 0) : 0
    readonly property real targetPillLength: ConfigStore.resolvePillLength(root.dockBarConfig, rawPillLength, maxPillLength, barWindow.thickness)

    // Floating customizable pill centered along its screen edge with smooth slide animation.
    Item {
      id: barStrip
      HoverHandler {
        id: barStripHover
        onHoveredChanged: barWindow.syncAutoHideTimers()
      }
      readonly property real visibleAlpha: root.fadeOnHide ? Math.max(0, 1 - barWindow.hideProgress) : 1

      opacity: (barWindow.settle === "" && !barWindow.resizeDue && (!root.brokenWidgetSnapshot || root.widgetRepairTimedOut))
        ? (visibleAlpha * (root.barMoveActive && root.sameScreen(root.barMoveScreen, barWindow.screen) ? 0.3 : 1))
        : 0
      readonly property var cornerRadii: ConfigStore.resolveCornerRadii(root.dockBarConfig, Math.min(width, height))
      readonly property real topLeftRadius: root.cornerTopLeft === "in" ? cornerRadii.topLeft : 0
      readonly property real topRightRadius: root.cornerTopRight === "in" ? cornerRadii.topRight : 0
      readonly property real bottomLeftRadius: root.cornerBottomLeft === "in" ? cornerRadii.bottomLeft : 0
      readonly property real bottomRightRadius: root.cornerBottomRight === "in" ? cornerRadii.bottomRight : 0
      readonly property var outerFlares: ConfigStore.resolveOuterFlareMargins(root.dockBarConfig, cornerRadii, root.vertical, width, height)
      readonly property bool hasOuterCurve: outerFlares.active
      readonly property real flareBoxWidth: width + outerFlares.left + outerFlares.right
      readonly property real flareBoxHeight: height + outerFlares.top + outerFlares.bottom
      readonly property string silhouettePath: hasOuterCurve
        ? ConfigStore.pillSilhouettePath(
            width, height, cornerRadii, root.vertical,
            root.cornerTopLeft, root.cornerTopRight,
            root.cornerBottomRight, root.cornerBottomLeft,
            0
          )
        : ""

      width: root.vertical ? barWindow.thickness : barWindow.targetPillLength
      height: root.vertical ? barWindow.targetPillLength : barWindow.thickness
      readonly property real minRestX: !root.vertical && flareBoxWidth <= parent.width ? outerFlares.left : 0
      readonly property real maxRestX: Math.max(minRestX, parent.width - width - (!root.vertical && flareBoxWidth <= parent.width ? outerFlares.right : 0))
      readonly property real minRestY: root.vertical && flareBoxHeight <= parent.height ? outerFlares.top : 0
      readonly property real maxRestY: Math.max(minRestY, parent.height - height - (root.vertical && flareBoxHeight <= parent.height ? outerFlares.bottom : 0))
      readonly property real rawRestX: root.vertical
        ? (root.position === "right" ? parent.width - width - barWindow.floatEdgeMargin : barWindow.floatEdgeMargin)
        : (root.barAlignment === "start" ? barWindow.edgeOffsetLeft + outerFlares.left
          : (root.barAlignment === "end" ? parent.width - width - barWindow.edgeOffsetRight - outerFlares.right
            : barWindow.edgeOffsetLeft + outerFlares.left + (parent.width - barWindow.edgeOffsetLeft - barWindow.edgeOffsetRight - outerFlares.left - outerFlares.right - width) / 2))
      readonly property real rawRestY: root.vertical
        ? (root.barAlignment === "start" ? barWindow.edgeOffsetTop + outerFlares.top
          : (root.barAlignment === "end" ? parent.height - height - barWindow.edgeOffsetBottom - outerFlares.bottom
            : barWindow.edgeOffsetTop + outerFlares.top + (parent.height - barWindow.edgeOffsetTop - barWindow.edgeOffsetBottom - outerFlares.top - outerFlares.bottom - height) / 2))
        : (root.position === "bottom" ? parent.height - height - barWindow.floatEdgeMargin : barWindow.floatEdgeMargin)
      readonly property real restX: Math.max(minRestX, Math.min(maxRestX, rawRestX))
      readonly property real restY: Math.max(minRestY, Math.min(maxRestY, rawRestY))
      readonly property real slideExtraMargin: Math.max(outerFlares.left, outerFlares.right, outerFlares.top, outerFlares.bottom)
      readonly property var slideOffset: ConfigStore.resolveSlideOffset(
        root.slideDirection, barWindow.hideProgress,
        restX, restY, width, height, parent.width, parent.height, Style.space(6) + slideExtraMargin
      )
      x: Math.round(restX + slideOffset.x)
      y: Math.round(restY + slideOffset.y)

      onXChanged: root.noteWidgetsMoved()
      onYChanged: root.noteWidgetsMoved()
      onWidthChanged: root.noteWidgetsMoved()
      onHeightChanged: root.noteWidgetsMoved()

      Behavior on width {
        enabled: barWindow.presented && !root.vertical && barWindow.settle === "" && !root.brokenWidgetSnapshot
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
      }
      Behavior on height {
        enabled: barWindow.presented && root.vertical && barWindow.settle === "" && !root.brokenWidgetSnapshot
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
      }

      Rectangle {
        anchors.fill: parent
        visible: !barStrip.hasOuterCurve
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        color: root.pillBackgroundColor
      }

      // Lazy-loaded concave outer-curve background silhouette so default
      // straight corners allocate zero Shape/CurveRenderer resources.
      Loader {
        id: barOuterBgLoader
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        active: barStrip.hasOuterCurve
        sourceComponent: Shape {
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer

          ShapePath {
            fillColor: root.pillBackgroundColor
            strokeWidth: 0
            strokeColor: "transparent"

            PathSvg {
              path: barStrip.silhouettePath
            }
          }
        }
      }

      // Lazy-loaded rounded background image layer so bars without an image
      // incur zero GPU texture/mask overhead. Opacity applies strictly to the
      // background image and never dims bar icons, text, or dock apps.
      // Keep the straight Rectangle mask and lazy outer-curve Shape mask as
      // separate layered items (never toggling child visibility/Loaders inside
      // a single visible:false layer, which leaves Qt 6.12's FBO mask empty
      // when transitioning from outer curves back to all-rounded corners).
      Loader {
        id: barBgImageLoader
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        active: root.hasBackgroundImage
        sourceComponent: Item {
          anchors.fill: parent

          Rectangle {
            id: barBgImageRectMask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            layer.smooth: true
            topLeftRadius: barStrip.topLeftRadius
            topRightRadius: barStrip.topRightRadius
            bottomLeftRadius: barStrip.bottomLeftRadius
            bottomRightRadius: barStrip.bottomRightRadius
            color: "black"
          }

          Loader {
            id: barBgImageOuterMaskLoader
            anchors.fill: parent
            active: barStrip.hasOuterCurve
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
                    path: barStrip.silhouettePath
                  }
                }
              }
            }
          }

          Image {
            id: barBgImage
            anchors.fill: parent
            visible: false
            clip: true
            source: root.backgroundImageUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
          }

          MultiEffect {
            anchors.fill: parent
            visible: barBgImage.status === Image.Ready && root.backgroundImageOpacity > 0
            source: barBgImage
            maskEnabled: true
            maskSource: barStrip.hasOuterCurve && barBgImageOuterMaskLoader.item
              ? barBgImageOuterMaskLoader.item
              : barBgImageRectMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            opacity: root.backgroundImageOpacity
          }
        }
      }

      // Optional pill border framing both color and image layers while keeping
      // bar icons and text above the border completely unoccluded.
      BarBorderOverlay {
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        borderStyle: root.borderStyle
        borderColor: root.effectiveBorderColor
        borderOpacity: root.borderOpacity * Math.max(0, 1 - root.consoleBlend)
        borderWidth: barWindow.pillBorderWidth
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        vertical: root.vertical
        bodyWidth: barStrip.width
        bodyHeight: barStrip.height
        cornerTopLeftRadius: barStrip.cornerRadii.topLeft
        cornerTopRightRadius: barStrip.cornerRadii.topRight
        cornerBottomLeftRadius: barStrip.cornerRadii.bottomLeft
        cornerBottomRightRadius: barStrip.cornerRadii.bottomRight
        cornerTopLeft: root.cornerTopLeft
        cornerTopRight: root.cornerTopRight
        cornerBottomLeft: root.cornerBottomLeft
        cornerBottomRight: root.cornerBottomRight
      }

      // Fills a clear or translucent bar with the theme background while the
      // Quake console is down, along the same blend as the text (consoleBlend),
      // so the bar settles as the panel lands and clears as it retracts.
      Rectangle {
        anchors.fill: parent
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        color: root.background
        visible: !barStrip.hasOuterCurve && opacity > 0 && (root.pillBackgroundAlpha < root.background.a || root.hasCustomBackgroundColor || root.hasBackgroundImage || root.borderStyle !== "none")
        opacity: root.consoleBlend
      }

      Loader {
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        active: barStrip.hasOuterCurve && root.consoleBlend > 0
          && (root.pillBackgroundAlpha < root.background.a || root.hasCustomBackgroundColor || root.hasBackgroundImage || root.borderStyle !== "none")
        sourceComponent: Shape {
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer
          opacity: root.consoleBlend

          ShapePath {
            fillColor: root.background
            strokeWidth: 0
            strokeColor: "transparent"

            PathSvg {
              path: barStrip.silhouettePath
            }
          }
        }
      }

      Loader {
        id: barContentLoader
        anchors.fill: parent
        sourceComponent: root.vertical ? verticalBar : horizontalBar
      }
    }

    PopupWindow {
      id: tooltipWindow

      visible: root.tooltipShown && root.tooltipTarget !== null && root.tooltipText !== "" && root.targetBelongsToWindow(root.tooltipTarget, barWindow)
      color: "transparent"
      // Purely visual: never intercept pointer hover or clicks (prevents a
      // tooltip near a screen edge from stealing hover and collapsing the tray).
      mask: Region {}
      implicitWidth: Math.ceil(tooltipBubble.implicitWidth)
      implicitHeight: Math.ceil(tooltipBubble.implicitHeight)

      // Each show maps a fresh surface at a whole-number scale before Qt receives
      // the output's fractional one. Keep the bubble transparent until it matches the bar.
      readonly property bool scaleReady: visible && Math.round(devicePixelRatio * 120) === Math.round(barWindow.devicePixelRatio * 120)
      property bool revealed: false

      // Only hiding resets it: at a whole-number scale the ratio dips to 1 after the first frame.
      onVisibleChanged: if (!visible) revealed = false
      onScaleReadyChanged: if (scaleReady) Qt.callLater(function() {
        if (tooltipWindow.scaleReady) tooltipWindow.revealed = true
      })

      anchor {
        window: barWindow
        adjustment: PopupAdjustment.Slide
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        rect.width: 1
        rect.height: 1

        onAnchoring: {
          var target = root.tooltipTarget
          if (!root.targetBelongsToWindow(target, barWindow)) return

          var popupWidth = tooltipWindow.implicitWidth
          var popupHeight = tooltipWindow.implicitHeight
          var scrW = barWindow.screen ? barWindow.screen.width : root.referenceScreenWidth
          var scrH = barWindow.screen ? barWindow.screen.height : root.referenceScreenHeight
          var winTop = root.position === "bottom" ? Math.max(0, scrH - barWindow.height) : 0
          var winLeft = root.position === "right" ? Math.max(0, scrW - barWindow.width) : 0
          var targetCenter = barWindow.contentItem.mapFromItem(target, target.width / 2, target.height / 2)
          var useStrip = barStrip.width > 0 && barStrip.height > 0
          var anchorItem = useStrip ? barStrip : target
          var anchorOrigin = barWindow.contentItem.mapFromItem(anchorItem, 0, 0)
          var pos = ConfigStore.resolveTooltipAnchor({
            position: root.position,
            targetCenterX: targetCenter.x,
            targetCenterY: targetCenter.y,
            stripX: anchorOrigin.x,
            stripY: anchorOrigin.y,
            stripWidth: anchorItem.width,
            stripHeight: anchorItem.height,
            popupWidth: popupWidth,
            popupHeight: popupHeight,
            windowLeft: winLeft,
            windowTop: winTop,
            screenWidth: scrW,
            screenHeight: scrH,
            gap: 6,
            flipMargin: 10
          })
          // qmllint disable unresolved-type
          tooltipWindow.anchor.rect.x = pos.x
          tooltipWindow.anchor.rect.y = pos.y
          // qmllint enable unresolved-type
        }
      }

      BorderSurface {
        id: tooltipBubble
        opacity: tooltipWindow.revealed ? 1 : 0
        implicitWidth: tooltipLabel.implicitWidth + 20
        implicitHeight: tooltipLabel.implicitHeight + 14
        color: Commons.Color.tooltip.background
        borderSpec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, 1)
        radius: Style.cornerRadius

        Text {
          id: tooltipLabel
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: root.tooltipText
          color: Commons.Color.tooltip.text
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
      }
    }

    Component {
      id: horizontalBar

      Item {
        id: hBar
        anchors.fill: parent
        clip: true

        readonly property alias dockStrip: hDock
        readonly property real dockExtent: hDock.hasApps ? hDock.alongExtent : 0
        readonly property bool dockInLeft: root.dockSection === "left"
        readonly property bool dockInCenterBegin: root.dockSection === "centerBegin"
        readonly property bool dockInCenterEnd: root.dockSection === "centerEnd"
        readonly property bool dockInRight: root.dockSection === "right"

        readonly property real leftWidgetsTotal: root.regionTotalExtent(barWindow, "left")
        readonly property real centerBeginWidgetsTotal: root.regionTotalExtent(barWindow, "centerBegin")
        readonly property real centerTotal: root.regionTotalExtent(barWindow, "center")
        readonly property real centerEndWidgetsTotal: root.regionTotalExtent(barWindow, "centerEnd")
        readonly property real rightWidgetsTotal: root.regionTotalExtent(barWindow, "right")

        readonly property real dockAdjacentGap: hDock.hasApps && (
          (dockInLeft && leftWidgetsTotal > 0)
          || (dockInCenterBegin && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0))
          || (dockInCenterEnd && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0))
          || (dockInRight && rightWidgetsTotal > 0)
        ) ? Math.round(barWindow.pillSectionGap * 0.6) : 0

        readonly property real leftTotal: leftWidgetsTotal + (dockInLeft ? dockExtent + dockAdjacentGap : 0)
        readonly property real centerBeginTotal: centerBeginWidgetsTotal + (dockInCenterBegin ? dockExtent + dockAdjacentGap : 0)
        readonly property real centerEndTotal: centerEndWidgetsTotal + (dockInCenterEnd ? dockExtent + dockAdjacentGap : 0)
        readonly property real rightTotal: rightWidgetsTotal + (dockInRight ? dockExtent + dockAdjacentGap : 0)

        // Cap the dock's visible extent to the remaining bar budget so overflowing
        // apps scroll inside the dock instead of squeezing other bar widgets out.
        readonly property real dockBudgetLength: String(root.dockBarConfig.lengthMode || "auto") === "fixed"
          ? Math.round(barWindow.maxPillLength * Math.max(0, Math.min(100, Number(root.dockBarConfig.lengthPercent !== undefined ? root.dockBarConfig.lengthPercent : 85))) / 100)
          : barWindow.maxPillLength
        readonly property bool budgetHasLeft: leftWidgetsTotal > 0 || (dockInLeft && hDock.hasApps)
        readonly property bool budgetHasCenter: centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || ((dockInCenterBegin || dockInCenterEnd) && hDock.hasApps)
        readonly property bool budgetHasRight: rightWidgetsTotal > 0 || (dockInRight && hDock.hasApps)
        readonly property real budgetGap1: budgetHasLeft && (budgetHasCenter || budgetHasRight) ? barWindow.pillSectionGap : 0
        readonly property real budgetGap2: budgetHasCenter && budgetHasRight ? barWindow.pillSectionGap : 0
        readonly property real nonDockReserved: barWindow.pillEndPadding * 2
          + leftWidgetsTotal + centerBeginWidgetsTotal + centerTotal + centerEndWidgetsTotal
          + rightWidgetsTotal + budgetGap1 + budgetGap2 + dockAdjacentGap
        readonly property real maxDockExtent: Math.max(hDock.minVisibleExtent, Math.floor(dockBudgetLength - nonDockReserved))

        readonly property bool hasLeft: leftTotal > 0
        readonly property bool hasCenter: centerBeginTotal > 0 || centerTotal > 0 || centerEndTotal > 0
        readonly property bool hasRight: rightTotal > 0
        readonly property real gap1: hasLeft && (hasCenter || hasRight) ? barWindow.pillSectionGap : 0
        readonly property real gap2: hasCenter && hasRight ? barWindow.pillSectionGap : 0

        readonly property real compactCenterBoxX: barWindow.pillEndPadding + leftTotal + gap1 + centerBeginTotal
        readonly property real contentExtent: compactCenterBoxX + centerTotal + centerEndTotal + gap2 + rightTotal + barWindow.pillEndPadding

        // In fixed/full length modes, keep the center box true-centered while
        // clamping safely between left and right sections.
        readonly property real minCenterBoxX: barWindow.pillEndPadding + leftTotal + gap1 + centerBeginTotal
        readonly property real maxCenterBoxX: Math.max(minCenterBoxX, parent.width - barWindow.pillEndPadding - rightTotal - gap2 - centerEndTotal - centerTotal)
        readonly property real trueCenterBoxX: Math.round((parent.width - centerTotal) / 2)
        readonly property real centerBoxTargetX: root.centeredFixedMode
          ? Math.max(minCenterBoxX, Math.min(maxCenterBoxX, trueCenterBoxX))
          : compactCenterBoxX

        WidgetPool { id: horizontalPool }

        CenterGestureArea { anchors.fill: parent }

        LeftModules {
          id: leftModules
          window: barWindow
          pool: horizontalPool
          x: barWindow.pillEndPadding
          y: Math.round((parent.height - height) / 2)
        }

        CenterSections {
          id: centerSections
          window: barWindow
          pool: horizontalPool
          active: true
          compact: true
          x: Math.round(hBar.centerBoxTargetX - beginExtent)
          y: 0
          width: implicitWidth
          height: barWindow.thickness
        }

        RightModules {
          id: rightModules
          window: barWindow
          pool: horizontalPool
          x: Math.round(parent.width - barWindow.pillEndPadding - width)
          y: Math.round((parent.height - height) / 2)
        }

        DockStrip {
          id: hDock
          bar: root
          vertical: false
          barSize: barWindow.thickness
          dockEnabled: root.dockEnabled
          iconScale: root.dockIconScale
          iconGapPercent: root.dockIconGapPercent
          showRunning: root.dockShowRunning
          showAppsButton: root.dockShowAppsButton
          maxAlongExtent: hBar.maxDockExtent
          // Compute synchronously from region totals (never delayed GridLayout width)
          // so rightWidgetsTotal cancels out algebraically with maxDockExtent while
          // hover-reveal drawers (tray/indicators) animate — zero ±1px wiggle.
          x: Math.round(
            hBar.dockInLeft ? (barWindow.pillEndPadding + hBar.leftWidgetsTotal + hBar.dockAdjacentGap)
            : hBar.dockInCenterBegin ? (hBar.centerBoxTargetX - hBar.centerBeginWidgetsTotal - hBar.dockAdjacentGap - hDock.alongExtent)
            : hBar.dockInCenterEnd ? (hBar.centerBoxTargetX + hBar.centerTotal + hBar.centerEndWidgetsTotal + hBar.dockAdjacentGap)
            : (parent.width - barWindow.pillEndPadding - hBar.rightWidgetsTotal - hBar.dockAdjacentGap - hDock.alongExtent)
          )
          y: Math.round((parent.height - height) / 2)
        }
      }
    }

    Component {
      id: verticalBar

      Item {
        id: vBar
        anchors.fill: parent
        clip: true

        readonly property alias dockStrip: vDock
        readonly property real dockExtent: vDock.hasApps ? vDock.alongExtent : 0
        readonly property bool dockInLeft: root.dockSection === "left"
        readonly property bool dockInCenterBegin: root.dockSection === "centerBegin"
        readonly property bool dockInCenterEnd: root.dockSection === "centerEnd"
        readonly property bool dockInRight: root.dockSection === "right"

        readonly property real leftWidgetsTotal: root.regionTotalExtent(barWindow, "left")
        readonly property real centerBeginWidgetsTotal: root.regionTotalExtent(barWindow, "centerBegin")
        readonly property real centerTotal: root.regionTotalExtent(barWindow, "center")
        readonly property real centerEndWidgetsTotal: root.regionTotalExtent(barWindow, "centerEnd")
        readonly property real rightWidgetsTotal: root.regionTotalExtent(barWindow, "right")

        readonly property real dockAdjacentGap: vDock.hasApps && (
          (dockInLeft && leftWidgetsTotal > 0)
          || (dockInCenterBegin && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0))
          || (dockInCenterEnd && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0))
          || (dockInRight && rightWidgetsTotal > 0)
        ) ? Math.round(barWindow.pillSectionGap * 0.6) : 0

        readonly property real leftTotal: leftWidgetsTotal + (dockInLeft ? dockExtent + dockAdjacentGap : 0)
        readonly property real centerBeginTotal: centerBeginWidgetsTotal + (dockInCenterBegin ? dockExtent + dockAdjacentGap : 0)
        readonly property real centerEndTotal: centerEndWidgetsTotal + (dockInCenterEnd ? dockExtent + dockAdjacentGap : 0)
        readonly property real rightTotal: rightWidgetsTotal + (dockInRight ? dockExtent + dockAdjacentGap : 0)

        readonly property bool budgetHasLeft: leftWidgetsTotal > 0 || (dockInLeft && vDock.hasApps)
        readonly property bool budgetHasCenter: centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || ((dockInCenterBegin || dockInCenterEnd) && vDock.hasApps)
        readonly property bool budgetHasRight: rightWidgetsTotal > 0 || (dockInRight && vDock.hasApps)
        readonly property real budgetGap1: budgetHasLeft && (budgetHasCenter || budgetHasRight) ? barWindow.pillSectionGap : 0
        readonly property real budgetGap2: budgetHasCenter && budgetHasRight ? barWindow.pillSectionGap : 0
        readonly property real nonDockReserved: barWindow.pillEndPadding * 2
          + leftWidgetsTotal + centerBeginWidgetsTotal + centerTotal + centerEndWidgetsTotal
          + rightWidgetsTotal + budgetGap1 + budgetGap2 + dockAdjacentGap

        // A horizontal lengthPercent (e.g. 64%) is much shorter when applied to
        // vertical screen height, so allow vertical fixed-length pills to expand up
        // to screen height when needed to fit a usable dock instead of crushing it
        // down to a single clipped icon.
        readonly property real fixedBudgetLength: Math.round(
          barWindow.maxPillLength * Math.max(0, Math.min(100, Number(root.dockBarConfig.lengthPercent !== undefined ? root.dockBarConfig.lengthPercent : 85))) / 100
        )
        readonly property real minComfortableDock: vDock.hasApps
          ? Math.min(vDock.appsButtonExtent + vDock.appsContentExtent, vDock.appsButtonExtent + vDock.slotAlong * 6)
          : 0
        readonly property real dockBudgetLength: String(root.dockBarConfig.lengthMode || "auto") === "fixed"
          ? Math.min(barWindow.maxPillLength, Math.max(fixedBudgetLength, nonDockReserved + minComfortableDock))
          : barWindow.maxPillLength
        readonly property real availableDockBudget: Math.max(0, Math.floor(dockBudgetLength - nonDockReserved))
        readonly property real maxDockExtent: availableDockBudget > 0 ? availableDockBudget : vDock.minVisibleExtent

        readonly property bool hasLeft: leftTotal > 0
        readonly property bool hasCenter: centerBeginTotal > 0 || centerTotal > 0 || centerEndTotal > 0
        readonly property bool hasRight: rightTotal > 0
        readonly property real gap1: hasLeft && (hasCenter || hasRight) ? barWindow.pillSectionGap : 0
        readonly property real gap2: hasCenter && hasRight ? barWindow.pillSectionGap : 0

        readonly property real compactCenterBoxY: barWindow.pillEndPadding + leftTotal + gap1 + centerBeginTotal
        readonly property real contentExtent: compactCenterBoxY + centerTotal + centerEndTotal + gap2 + rightTotal + barWindow.pillEndPadding

        readonly property real minCenterBoxY: barWindow.pillEndPadding + leftTotal + gap1 + centerBeginTotal
        readonly property real maxCenterBoxY: Math.max(minCenterBoxY, parent.height - barWindow.pillEndPadding - rightTotal - gap2 - centerEndTotal - centerTotal)
        readonly property real trueCenterBoxY: Math.round((parent.height - centerTotal) / 2)
        readonly property real centerBoxTargetY: root.centeredFixedMode
          ? Math.max(minCenterBoxY, Math.min(maxCenterBoxY, trueCenterBoxY))
          : compactCenterBoxY

        WidgetPool { id: verticalPool }

        CenterGestureArea { anchors.fill: parent }

        LeftModules {
          id: leftModulesV
          window: barWindow
          pool: verticalPool
          x: Math.round((parent.width - width) / 2)
          y: barWindow.pillEndPadding
        }

        CenterSections {
          id: centerSectionsV
          window: barWindow
          pool: verticalPool
          active: true
          compact: true
          x: 0
          y: Math.round(vBar.centerBoxTargetY - beginExtent)
          width: barWindow.thickness
          height: implicitHeight
        }

        RightModules {
          id: rightModulesV
          window: barWindow
          pool: verticalPool
          x: Math.round((parent.width - width) / 2)
          y: Math.round(parent.height - barWindow.pillEndPadding - height)
        }

        DockStrip {
          id: vDock
          bar: root
          vertical: true
          barSize: barWindow.thickness
          dockEnabled: root.dockEnabled
          iconScale: root.dockIconScale
          iconGapPercent: root.dockIconGapPercent
          showRunning: root.dockShowRunning
          showAppsButton: root.dockShowAppsButton
          maxAlongExtent: vBar.maxDockExtent
          x: Math.round((parent.width - width) / 2)
          // Compute synchronously from region totals so tray/indicator drawer
          // animations never cause a 1-frame layout lag or ±1px wiggle.
          y: Math.round(
            vBar.dockInLeft ? (barWindow.pillEndPadding + vBar.leftWidgetsTotal + vBar.dockAdjacentGap)
            : vBar.dockInCenterBegin ? (vBar.centerBoxTargetY - vBar.centerBeginWidgetsTotal - vBar.dockAdjacentGap - vDock.alongExtent)
            : vBar.dockInCenterEnd ? (vBar.centerBoxTargetY + vBar.centerTotal + vBar.centerEndWidgetsTotal + vBar.dockAdjacentGap)
            : (parent.height - barWindow.pillEndPadding - vBar.rightWidgetsTotal - vBar.dockAdjacentGap - vDock.alongExtent)
          )
        }
      }
    }
  }

  Component { id: emptyModuleComponent; Item { implicitWidth: 0; implicitHeight: 0; visible: false } }

  component DragGhostPanel: PanelWindow {
    id: ghostWindow

    required property var ghostScreen
    readonly property bool active: !!root.barDragSource && root.sameScreen(root.barDragScreen, ghostScreen)
    readonly property var sourceItem: root.barDragSource ? root.barDragSource.activeItem : null
    readonly property bool poofShown: !!root.barPoof && root.sameScreen(root.barPoof.screen, ghostScreen)

    visible: (active && sourceItem !== null) || poofShown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-drag-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only drag feedback. Keep the input region empty so the ghost can
    // sit under the cursor without stealing the MouseArea's active pointer grab.
    mask: Region {}

    // The widget at its size in the bar, outlined like the room it leaves
    // and the room it would land in (DragSpacer).
    Item {
      visible: ghostWindow.active && ghostWindow.sourceItem !== null
      x: Math.round(root.barDragScreenX - root.barDragOffsetX)
      y: Math.round(root.barDragScreenY - root.barDragOffsetY)
      width: root.barDragGhostWidth
      height: root.barDragGhostHeight
      // Pulled past the removal threshold, the ghost shrinks and dims: let
      // go now and the widget poofs away instead of moving.
      scale: root.barDragRemoveArmed ? 0.82 : 1
      opacity: root.barDragRemoveArmed ? 0.55 : 1

      Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

      RoomOutline { opacity: root.transparent ? 0.45 : 0.94 }

      Image {
        anchors.fill: parent
        source: root.barDragImageUrl
        fillMode: Image.Stretch
        smooth: true
        opacity: 0.84
      }
    }

    // The puff of smoke a widget pulled off the bar vanishes in. Its ghost
    // pops, swelling as it fades, while a cloud billows out of the space it
    // filled and thins away, throwing off a few specks. The cloud takes the
    // widget's own footprint, so a wide widget leaves a wide cloud, and is
    // laid out afresh for each poof so no two look alike.
    Item {
      id: poof

      // 0 to 1 through the poof. Each part runs on its own stretch of it.
      property real progress: 1
      // The poof playing here, kept through its last frames.
      property var spec: ({ x: 0, y: 0, width: 0, height: 0, image: "", seed: 0 })

      readonly property real spanX: Math.max(Style.spaceReal(16), poof.spec.width / 2)
      readonly property real spanY: Math.max(Style.spaceReal(16), poof.spec.height / 2)
      readonly property real puffSize: Util.clamp(Math.min(poof.spec.width, poof.spec.height) * 1.1, Style.spaceReal(16), Style.spaceReal(34))
      // Room around the puffs at their furthest, so the blur isn't clipped.
      readonly property real margin: puffSize * 1.4 + Style.spaceReal(16)

      // A steady pseudo-random 0 to 1 for part n of this poof.
      function noise(n) {
        var v = Math.sin(n * 12.9898 + poof.spec.seed * 78.233) * 43758.5453
        return v - Math.floor(v)
      }
      // How far along a part starting `from` and ending `to` is.
      function phase(from, to) {
        return Util.clamp((progress - from) / (to - from), 0, 1)
      }
      function outCubic(t) { return 1 - Math.pow(1 - t, 3) }
      function outBack(t) { return 1 + 2.4 * Math.pow(t - 1, 3) + 1.4 * Math.pow(t - 1, 2) }

      visible: ghostWindow.poofShown
      x: Math.round(poof.spec.x)
      y: Math.round(poof.spec.y)

      Connections {
        target: root
        function onBarPoofChanged() {
          if (!root.barPoof || !root.sameScreen(root.barPoof.screen, ghostWindow.ghostScreen)) return
          poof.spec = root.barPoof
          poofAnimation.restart()
        }
      }

      NumberAnimation {
        id: poofAnimation
        target: poof
        property: "progress"
        from: 0
        to: 1
        duration: Style.duration(560)
      }

      // The ghost, picking up as the drag left it.
      Image {
        readonly property real t: poof.outCubic(poof.phase(0, 0.3))

        width: poof.spec.width
        height: poof.spec.height
        x: -width / 2
        y: -height / 2
        source: poof.spec.image
        fillMode: Image.Stretch
        smooth: true
        scale: 0.82 + 0.45 * t
        opacity: 0.84 * 0.55 * (1 - t)
      }

      // Overlapping puffs blurred into one soft cloud, ringed faintly in the
      // bar's background so it reads over light windows and dark alike.
      Item {
        id: cloud

        width: (poof.spanX + poof.margin) * 2
        height: (poof.spanY + poof.margin) * 2
        x: -width / 2
        y: -height / 2
        // Built with the ghost's surface rather than at the release, which
        // would cost the poof its first frames while the effect sets up.
        // Until the poof plays the cloud holds nothing to draw.
        layer.enabled: ghostWindow.visible
        layer.effect: MultiEffect {
          blurEnabled: true
          blur: 0.6
          blurMax: 20
          shadowEnabled: true
          shadowColor: root.background
          shadowBlur: 0.9
          shadowOpacity: 0.7
          shadowHorizontalOffset: 0
          shadowVerticalOffset: 0
        }

        Repeater {
          model: 14

          Rectangle {
            required property int index
            // The first sits in the middle; the rest ring it unevenly.
            readonly property real angle: Math.PI * 2 * (index + poof.noise(index) * 0.7) / 13
            readonly property real reach: index === 0 ? 0 : 0.3 + 0.7 * poof.noise(index + 20)
            readonly property real begin: index === 0 ? 0 : 0.1 * poof.noise(index + 40)
            readonly property real end: 0.82 + 0.18 * poof.noise(index + 60)
            readonly property real t: poof.phase(begin, end)
            // Billows out fast, overshooting a touch, then drifts, rises and
            // swells as it thins, the way smoke spreads.
            readonly property real grow: poof.outBack(Math.min(1, t / 0.4))
            readonly property real size: poof.puffSize * (index === 0 ? 1.25 : 0.6 + 0.55 * poof.noise(index + 80)) * (0.3 + 0.8 * grow + 0.4 * t)
            readonly property real drift: 0.55 + 0.55 * poof.outCubic(t)

            width: size
            height: size
            radius: size / 2
            x: cloud.width / 2 + Math.cos(angle) * poof.spanX * reach * drift - size / 2
            y: cloud.height / 2 + Math.sin(angle) * poof.spanY * reach * drift - Style.spaceReal(10) * poof.outCubic(t) - size / 2
            color: root.barForeground
            // In at once, holding while it billows, thinning away after.
            opacity: Math.min(1, t / 0.08) * (1 - Math.pow(Math.max(0, t - 0.3) / 0.7, 1.4)) * 0.9
          }
        }
      }

      Repeater {
        model: 7

        Rectangle {
          required property int index
          readonly property real angle: Math.PI * 2 * (index + 0.5 + poof.noise(index + 100) * 0.6) / 7
          readonly property real reach: 1.15 + 0.6 * poof.noise(index + 120)
          readonly property real t: poof.phase(0.04, 0.7 + 0.2 * poof.noise(index + 140))
          readonly property real fly: poof.outCubic(t)
          readonly property real size: Style.spaceReal(2) + Style.spaceReal(1.5) * poof.noise(index + 160)

          width: size
          height: size
          radius: size / 2
          x: Math.cos(angle) * (poof.spanX + poof.puffSize * 0.6) * reach * fly - size / 2
          y: Math.sin(angle) * (poof.spanY + poof.puffSize * 0.6) * reach * fly - size / 2
          color: root.barForeground
          opacity: (t > 0 ? 1 : 0) * (1 - t) * 0.9
        }
      }
    }
  }

  component BarMoveGhostPanel: PanelWindow {
    id: moveGhostWindow

    required property var ghostScreen
    readonly property var pl: root.barMovePlacement
    readonly property bool hasGhost: !!pl && pl.width > 0 && pl.height > 0
    readonly property var fl: hasGhost ? (pl.vertical ? root.barMoveFlaresVert : root.barMoveFlaresHoriz) : null
    readonly property bool hasOuter: !!(fl && fl.active)
    readonly property var ghostRadii: hasGhost
      ? ConfigStore.resolveCornerRadii(root.dockBarConfig, Math.min(pl.width, pl.height))
      : ({ topLeft: 0, topRight: 0, bottomLeft: 0, bottomRight: 0 })
    readonly property bool snappedAny: hasGhost && (pl.snapX !== "" || pl.snapY !== "")
    readonly property color ghostStrokeColor: snappedAny ? Commons.Color.accent : root.barForeground
    readonly property color ghostFillColor: root.transparent
      ? Util.alpha(snappedAny ? Commons.Color.accent : root.barForeground, 0.22)
      : Util.alpha(root.effectiveBaseBackground, 0.72)
    readonly property string ghostPath: hasGhost && hasOuter
      ? ConfigStore.pillSilhouettePath(
          pl.width, pl.height, ghostRadii, pl.vertical,
          root.cornerTopLeft, root.cornerTopRight,
          root.cornerBottomRight, root.cornerBottomLeft,
          0
        )
      : ""
    readonly property string ghostStrokePath: hasGhost && hasOuter
      ? ConfigStore.pillSilhouettePath(
          pl.width, pl.height, ghostRadii, pl.vertical,
          root.cornerTopLeft, root.cornerTopRight,
          root.cornerBottomRight, root.cornerBottomLeft,
          1
        )
      : ""

    visible: root.barMoveActive && root.sameScreen(root.barMoveScreen, ghostScreen)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-move-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only live preview of the dragged pill and magnetic snap guides.
    // Keep the input region empty so the overlay never steals the active grab.
    mask: Region {}

    // Vertical magnetic snap guide (Left edge / Center / Right edge).
    Rectangle {
      visible: moveGhostWindow.hasGhost && moveGhostWindow.pl.guideX >= 0
      x: moveGhostWindow.hasGhost ? moveGhostWindow.pl.guideX : 0
      y: 0
      width: Math.max(1, Style.space(1))
      height: parent.height
      color: Util.alpha(Commons.Color.accent, 0.65)
    }

    // Horizontal magnetic snap guide (Top edge / Center / Bottom edge).
    Rectangle {
      visible: moveGhostWindow.hasGhost && moveGhostWindow.pl.guideY >= 0
      x: 0
      y: moveGhostWindow.hasGhost ? moveGhostWindow.pl.guideY : 0
      width: parent.width
      height: Math.max(1, Style.space(1))
      color: Util.alpha(Commons.Color.accent, 0.65)
    }

    // Live floating pill ghost matching the bar's actual size, orientation, and corners.
    Item {
      id: ghostPill
      visible: moveGhostWindow.hasGhost
      x: moveGhostWindow.hasGhost ? moveGhostWindow.pl.x : 0
      y: moveGhostWindow.hasGhost ? moveGhostWindow.pl.y : 0
      width: moveGhostWindow.hasGhost ? moveGhostWindow.pl.width : 0
      height: moveGhostWindow.hasGhost ? moveGhostWindow.pl.height : 0

      Rectangle {
        anchors.fill: parent
        visible: !moveGhostWindow.hasOuter
        topLeftRadius: root.cornerTopLeft === "in" ? moveGhostWindow.ghostRadii.topLeft : 0
        topRightRadius: root.cornerTopRight === "in" ? moveGhostWindow.ghostRadii.topRight : 0
        bottomLeftRadius: root.cornerBottomLeft === "in" ? moveGhostWindow.ghostRadii.bottomLeft : 0
        bottomRightRadius: root.cornerBottomRight === "in" ? moveGhostWindow.ghostRadii.bottomRight : 0
        color: moveGhostWindow.ghostFillColor
        border.width: Math.max(1, Style.space(2))
        border.color: moveGhostWindow.ghostStrokeColor
      }

      Loader {
        x: moveGhostWindow.fl ? -moveGhostWindow.fl.left : 0
        y: moveGhostWindow.fl ? -moveGhostWindow.fl.top : 0
        width: ghostPill.width + (moveGhostWindow.fl ? (moveGhostWindow.fl.left + moveGhostWindow.fl.right) : 0)
        height: ghostPill.height + (moveGhostWindow.fl ? (moveGhostWindow.fl.top + moveGhostWindow.fl.bottom) : 0)
        active: moveGhostWindow.hasGhost && moveGhostWindow.hasOuter
        sourceComponent: Shape {
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer

          ShapePath {
            fillColor: moveGhostWindow.ghostFillColor
            strokeWidth: 0
            strokeColor: "transparent"

            PathSvg {
              path: moveGhostWindow.ghostPath
            }
          }

          ShapePath {
            fillColor: "transparent"
            strokeColor: moveGhostWindow.ghostStrokeColor
            strokeWidth: Math.max(1, Style.space(2))
            joinStyle: ShapePath.RoundJoin

            PathSvg {
              path: moveGhostWindow.ghostStrokePath
            }
          }
        }
      }
    }

    // Compact live position & snap readout beside the dragged pill.
    Rectangle {
      id: moveBadge
      visible: moveGhostWindow.hasGhost
      readonly property string edgeLabel: moveGhostWindow.hasGhost
        ? strings.t("offset." + moveGhostWindow.pl.position)
        : ""
      readonly property real crossPct: !moveGhostWindow.hasGhost ? 0
        : (moveGhostWindow.pl.position === "top" ? moveGhostWindow.pl.offsetTopPercent
          : (moveGhostWindow.pl.position === "bottom" ? moveGhostWindow.pl.offsetBottomPercent
            : (moveGhostWindow.pl.position === "left" ? moveGhostWindow.pl.offsetLeftPercent
              : moveGhostWindow.pl.offsetRightPercent)))
      readonly property string alignText: {
        if (!moveGhostWindow.hasGhost) return ""
        var p = moveGhostWindow.pl
        if (p.barAlignment === "center") return strings.t("barAlignment.center")
        if (!p.vertical) {
          return p.barAlignment === "start"
            ? strings.t("barAlignment.left") + " " + Commons.I18n.formatNumber(p.offsetLeftPercent, 1) + "%"
            : strings.t("barAlignment.right") + " " + Commons.I18n.formatNumber(p.offsetRightPercent, 1) + "%"
        }
        return p.barAlignment === "start"
          ? strings.t("barAlignment.top") + " " + Commons.I18n.formatNumber(p.offsetTopPercent, 1) + "%"
          : strings.t("barAlignment.bottom") + " " + Commons.I18n.formatNumber(p.offsetBottomPercent, 1) + "%"
      }
      readonly property string readout: moveGhostWindow.hasGhost
        ? edgeLabel + " " + Commons.I18n.formatNumber(crossPct, 1) + "% · " + alignText
        : ""

      width: badgeText.implicitWidth + Style.space(18)
      height: badgeText.implicitHeight + Style.space(10)
      radius: Math.round(height / 2)
      color: Util.alpha(Commons.Color.popups.background, 0.92)
      border.width: 1
      border.color: moveGhostWindow.snappedAny
        ? Commons.Color.accent
        : Util.alpha(Commons.Color.popups.border, 0.8)

      readonly property real gap: Style.space(10)
      x: {
        if (!moveGhostWindow.hasGhost) return 0
        var p = moveGhostWindow.pl
        if (!p.vertical) {
          return Util.clamp(Math.round(p.x + (p.width - width) / 2), Style.space(8), Math.max(Style.space(8), parent.width - width - Style.space(8)))
        }
        var rightX = p.x + p.width + gap
        var leftX = p.x - width - gap
        return rightX + width <= parent.width - Style.space(8) ? rightX : Math.max(Style.space(8), leftX)
      }
      y: {
        if (!moveGhostWindow.hasGhost) return 0
        var p = moveGhostWindow.pl
        if (p.vertical) {
          return Util.clamp(Math.round(p.y + (p.height - height) / 2), Style.space(8), Math.max(Style.space(8), parent.height - height - Style.space(8)))
        }
        var belowY = p.y + p.height + gap
        var aboveY = p.y - height - gap
        return belowY + height <= parent.height - Style.space(8) ? belowY : Math.max(Style.space(8), aboveY)
      }

      Text {
        id: badgeText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: moveBadge.readout
        color: Commons.Color.popups.text
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  component LeftModules: ModuleList {
    keys: root.layoutWidgets.sections.left
    region: "left"
    fixedEdge: "start"
  }

  component RightModules: ModuleList {
    keys: root.layoutWidgets.sections.right
    region: "right"
    fixedEdge: "end"
  }

  // The gesture area under the whole bar, with the center sections drawn over
  // it in the middle of it.
  component CenterModules: Item {
    id: centerRoot

    property var window: null
    property var pool: null
    // False where a display notch has moved the center sections beside the
    // right one.
    property bool drawn: true

    CenterGestureArea { anchors.fill: parent }

    CenterSections {
      anchors.fill: parent
      window: centerRoot.window
      pool: centerRoot.pool
      active: centerRoot.drawn
    }
  }

  // The center box and the two sections hanging off its edges. In the middle
  // of the bar the box is centered, and centerBegin and centerEnd grow away
  // from it. Beside the right section the three run on as one, growing toward
  // the start of the bar. Placed by hand rather than by a Row or Column, which
  // cannot center one child and hang the others off it.
  component CenterSections: Item {
    id: sections

    property var window: null
    property var pool: null
    // Only one set of center sections per bar surface is active; the other
    // shows nothing.
    property bool active: true
    property bool besideRight: false
    property bool compact: false
    readonly property real beginExtent: root.vertical ? beginList.height : beginList.width

    implicitWidth: root.vertical ? root.barSize : beginList.width + centerBox.width + endList.width
    implicitHeight: root.vertical ? beginList.height + centerBox.height + endList.height : root.barSize

    ModuleList {
      id: beginList
      keys: sections.active ? root.layoutWidgets.sections.centerBegin : []
      window: sections.active ? sections.window : null
      pool: sections.pool
      region: "centerBegin"
      fixedEdge: "end"
      x: root.vertical ? Math.round((sections.width - width) / 2) : centerBox.x - width
      y: root.vertical ? centerBox.y - height : Math.round((sections.height - height) / 2)
    }

    ModuleList {
      id: endList
      keys: sections.active ? root.layoutWidgets.sections.centerEnd : []
      window: sections.active ? sections.window : null
      pool: sections.pool
      region: "centerEnd"
      fixedEdge: sections.besideRight ? "end" : "start"
      x: root.vertical ? Math.round((sections.width - width) / 2) : centerBox.x + centerBox.width
      y: root.vertical ? centerBox.y + centerBox.height : Math.round((sections.height - height) / 2)
    }

    CenterBox {
      id: centerBox
      window: sections.window
      pool: sections.pool
      active: sections.active
      fixedEdge: sections.besideRight ? "end" : "center"
      crossSize: root.vertical ? sections.width : sections.height
      x: root.vertical ? 0 : (sections.besideRight || sections.compact ? beginList.width : Math.round((sections.width - width) / 2))
      y: root.vertical ? (sections.compact ? beginList.height : Math.round((sections.height - height) / 2)) : 0
    }
  }

  // The middle of the bar: the center section's widgets, centered as one
  // group. Empty, it takes no room and the sections beside it meet in the
  // middle of the bar. During a drag on its bar it is outlined like the
  // widgets, around what it holds, a spacer for the dragged widget included,
  // and empty it shows as a line across the bar. A drop lands in it anywhere
  // within the bar's thickness of its middle (BarModel.centerDropZone).
  component CenterBox: Item {
    id: box

    property var window: null
    property var pool: null
    property bool active: true
    property string fixedEdge: "center"
    // The bar's thickness: the least length along the bar a drop into the
    // box reaches.
    property real crossSize: 0
    readonly property bool dragHere: active && !!root.barDragSource && root.sameWindow(root.barDragWindow, window)
    readonly property bool dropInto: dragHere && root.barDragRegion === "center"
    readonly property real extent: root.vertical ? boxList.height : boxList.width

    width: root.vertical ? crossSize : extent
    height: root.vertical ? extent : crossSize

    Component.onCompleted: root.registerCenterBox(box)
    Component.onDestruction: root.unregisterCenterBox(box)

    ModuleList {
      id: boxList
      keys: box.active ? root.layoutWidgets.sections.center : []
      window: box.active ? box.window : null
      pool: box.pool
      region: "center"
      fixedEdge: box.fixedEdge
      firstEdge: box.fixedEdge === "center" ? "end" : ""
      lastEdge: box.fixedEdge === "center" ? "start" : ""
      x: Math.round((box.width - width) / 2)
      y: Math.round((box.height - height) / 2)
    }

    DropOutline {
      visible: box.dragHere
      length: box.extent
      dropInto: box.dropInto
      x: root.vertical ? Math.round((box.width - across) / 2) : 0
      y: root.vertical ? 0 : Math.round((box.height - across) / 2)
    }
  }

  // The outline of a dragged widget's room, inset from its edges: on the
  // ghost, on the room it leaves, and on the room it would land in.
  component RoomOutline: BorderSurface {
    anchors.fill: parent
    anchors.margins: Style.space(1)
    color: root.transparent ? "transparent" : root.background
    borderSpec: Border.flat(root.barForeground, 1)
    radius: Math.min(Style.cornerRadius, Math.min(width, height) / 2)
    opacity: root.transparent ? 0.22 : 0.32
  }

  // The outline of a section a drop can go into, the center box or the tray
  // section, during a drag: as wide across the bar as the dragged widget's
  // outline, and `length` along it, or a line where that is nothing.
  component DropOutline: BorderSurface {
    property real length: 0
    property bool dropInto: false
    readonly property real across: Math.max(1, (root.vertical ? root.barDragGhostWidth : root.barDragGhostHeight) - Style.space(1) * 2)

    width: root.vertical ? across : Math.max(1, length)
    height: root.vertical ? Math.max(1, length) : across
    color: "transparent"
    borderSpec: Border.flat(dropInto ? Commons.Color.accent : root.barForeground, 1)
    radius: Math.min(Style.cornerRadius, Math.min(width, height) / 2)
    opacity: dropInto ? 1 : 0.5
  }

  // A section's share of the room a drag has opened at one place, with a
  // faint copy of the dragged widget in it. It lives in the section's model
  // only while the room covers its place, and its length follows the room.
  component DragSpacer: Item {
    id: spacer

    required property var modelData
    property string region: ""
    property var window: null
    readonly property int place: modelData.place
    readonly property var dragged: root.barDragSource
    // How much of the room is open here, along the bar.
    readonly property real length: dragged ? (root.barDragLengths[region + ":" + place] || 0) : 0

    clip: true
    implicitWidth: root.vertical ? (dragged ? dragged.widgetWidth : 0) : length
    implicitHeight: root.vertical ? length : (dragged ? dragged.widgetHeight : 0)
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.alignment: Qt.AlignLeft | Qt.AlignTop

    Component.onCompleted: root.registerDragSpacer(spacer)
    Component.onDestruction: root.unregisterDragSpacer(spacer)

    RoomOutline {}

    Image {
      anchors.centerIn: parent
      width: spacer.dragged ? spacer.dragged.widgetWidth : 0
      height: spacer.dragged ? spacer.dragged.widgetHeight : 0
      source: root.barDragImageUrl
      fillMode: Image.Stretch
      smooth: true
      opacity: 0.22
    }
  }

  component CenterGestureArea: MouseArea {
    id: gestureArea

    property bool dragging: false
    property bool suppressClick: false
    property real pressedX: 0
    property real pressedY: 0
    readonly property real dragThreshold: Style.space(6)

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
    pressAndHoldInterval: 200

    function startDrag(x, y) {
      if (dragging) return
      dragging = true
      var win = root.targetWindow(gestureArea)
      var pressScene = gestureArea.mapToItem(null, pressedX, pressedY)
      var pressScreen = root.windowScreenPoint(pressScene, win)
      root.beginBarMove(win, pressScreen)
      var scenePoint = gestureArea.mapToItem(null, x, y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onPressed: function(mouse) {
      dragging = false
      suppressClick = false
      pressedX = mouse.x
      pressedY = mouse.y
    }

    onPressAndHold: function(mouse) {
      // A widget above us propagates its composed press-and-hold down here without
      // ever handing over the grab, so we'd get no release or cancel to end the move.
      if (!gestureArea.pressed) return
      startDrag(mouse.x, mouse.y)
    }

    onPositionChanged: function(mouse) {
      if (!(mouse.buttons & Qt.LeftButton)) return

      if (!dragging) {
        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance < dragThreshold) return
        startDrag(mouse.x, mouse.y)
        return
      }

      var scenePoint = gestureArea.mapToItem(null, mouse.x, mouse.y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onReleased: function(mouse) {
      if (!dragging) return
      dragging = false
      suppressClick = true
      root.finishBarMove()
      mouse.accepted = true
    }

    onCanceled: {
      dragging = false
      suppressClick = false
      root.clearBarMove()
    }

    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.openSettings()
        mouse.accepted = true
        return
      }
      if (suppressClick) {
        suppressClick = false
        mouse.accepted = true
      }
    }

    onDoubleClicked: function(mouse) {
      if (suppressClick) {
        suppressClick = false
        return
      }
      if (mouse.button === Qt.LeftButton) {
        root.cycleBackground()
        mouse.accepted = true
      }
    }
  }

  // A layout rather than a Row or Column: sizes drive it, so spacers and a
  // folding dragged widget move their neighbours as they grow and shrink,
  // and it keeps placing a widget folded to nothing where it left.
  component ModuleList: GridLayout {
    id: moduleListRoot

    // The widgets the list shows, by their keys (root.layoutWidgets).
    property var keys: []
    property string region: ""
    // The edge of each module that stays put when the module grows: the side
    // this list is anchored by. The centered box grows both ways.
    property string fixedEdge: "center"
    // The edges the first and last of several modules grow from instead, if
    // not the list's own: the centered box's outer modules grow away from the
    // middle of the bar, as centerBegin's and centerEnd's do
    // (BarModel.slotEdge).
    property string firstEdge: ""
    property string lastEdge: ""
    // The bar surface the list is drawn on, where a drag opens room in it.
    // Null for a list that isn't drawn.
    property var window: null
    // The bar surface's widgets, which the list's slots show (WidgetPool).
    property var pool: null
    // Kept between updates, so a row stays the same object for as long as it
    // is shown (BarModel.sectionRows).
    property var rowMemo: ({})
    readonly property var listRows: BarModel.sectionRows(keys, root.sectionSpacers(region, window), rowMemo)

    visible: listRows.length > 0
    flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
    rowSpacing: 0
    columnSpacing: 0

    Repeater {
      // Keyed rows, so a config change or a drag only adds, moves and removes
      // the slots and spacers that changed. A list makes no slots while it is
      // hidden, where they would hold their widgets out of sight, or before it
      // has the pool its slots take their widgets from, as the tray's drawer
      // section until its slot hands it one.
      model: ScriptModel {
        objectProp: "key"
        values: moduleListRoot.visible && moduleListRoot.pool ? moduleListRoot.listRows : []
      }

      delegate: DelegateChooser {
        role: "kind"

        DelegateChoice {
          roleValue: "spacer"

          DragSpacer {
            region: moduleListRoot.region
            window: moduleListRoot.window
          }
        }

        DelegateChoice {
          ModuleSlot {
            required property var modelData
            widgetKey: modelData.key
            region: moduleListRoot.region
            fixedEdge: BarModel.slotEdge(moduleListRoot.keys.length, moduleListRoot.keys.indexOf(modelData.key), moduleListRoot.fixedEdge, moduleListRoot.firstEdge, moduleListRoot.lastEdge)
            pool: moduleListRoot.pool
            window: moduleListRoot.window
          }
        }
      }
    }
  }

  // The tray section's list, which the tray's slot draws inside the tray's
  // drawer and hands its bar surface's pool and window.
  Component {
    id: traySectionComponent

    ModuleList {
      keys: root.layoutWidgets.sections.tray
      region: "tray"
    }
  }

  // A bar surface's widgets: one for each entry in the layout, under the key
  // it keeps wherever it moves (root.layoutWidgets), and lent to the slot
  // that shows it in whichever section that is. A widget moved to another
  // section goes from the slot it leaves to the one made for it there,
  // rather than being built again. Between the two, as one section's list
  // lets go of it and the other's takes it up, it waits here, out of sight
  // and out of the pointer's way. It goes when its entry leaves the layout,
  // and with its bar surface.
  component WidgetPool: Item {
    id: widgetPool

    // Key -> its WidgetHost, and the ModuleSlot showing it.
    property var hosts: ({})
    property var slots: ({})

    width: 0
    height: 0
    clip: true

    // A slot for a key takes its widget, from the pool or from the slot that
    // had it, whichever of the two lists changes first.
    function claim(slot) {
      var key = slot.widgetKey
      var last = slots[key]
      if (last && last !== slot) last.host = null
      slots[key] = slot
      var host = hosts[key] || null
      slot.host = host
      if (host) host.owner = slot
    }

    function release(slot) {
      var key = slot.widgetKey
      if (slots[key] !== slot) return
      delete slots[key]
      slot.host = null
      if (hosts[key]) hosts[key].owner = null
    }

    function addHost(host) {
      hosts[host.key] = host
      var slot = slots[host.key] || null
      host.owner = slot
      if (slot) slot.host = host
    }

    function removeHost(host) {
      if (hosts[host.key] !== host) return
      delete hosts[host.key]
      var slot = slots[host.key]
      if (slot) slot.host = null
    }

    // Keys alone, in a fixed order: a widget's row never moves or changes,
    // and is added and removed with its entry.
    Instantiator {
      model: ScriptModel { values: root.layoutWidgets.keys }
      delegate: WidgetHost { pool: widgetPool }
    }
  }

  // One widget on a bar surface, loaded from its entry, and drawn in the slot
  // that holds it (WidgetPool). It hands the widget its settings, the bar,
  // and the edge its slot's section grows from.
  component WidgetHost: Item {
    id: host

    required property string modelData
    property var pool: null
    readonly property string key: modelData
    readonly property var entry: root.layoutWidgets.entries[key] || null
    // The slot showing it, set by the pool; null while it waits there.
    property var owner: null
    // Whether a slot has held it yet. The widget is loaded only then, so it
    // knows the edge its section grows from before it has a bar.
    property bool placed: false
    readonly property bool dragSource: !!owner && owner.dragSource
    // The edge it grows from, as the slot that last held it says.
    property string fixedEdge: "center"
    // Whether that slot is in the tray's drawer.
    property bool inTraySection: false
    // Whether a fullscreen window covers this widget's bar surface.
    readonly property bool underFullscreen: !!owner && !!owner.window && !!owner.window.underFullscreen
    readonly property string moduleName: root.entryId(entry)
    readonly property var moduleSettings: root.entrySettings(entry)
    readonly property string customType: root.customModuleType(entry)
    readonly property var registryMetadata: root.barWidgetRegistry.metadataFor(root.canonicalWidgetId(moduleName))
    readonly property bool firstParty: registryMetadata && registryMetadata.firstParty === true
    readonly property string pluginApiId: registered ? root.canonicalWidgetId(moduleName) : "bar-entry:" + moduleName
    // Re-evaluate when the registry mutates (Component reference changes,
    // plugin enabled/disabled, etc.). Reading the `widgets` property creates
    // the binding dependency — the wrapped function call alone wouldn't.
    readonly property bool ownSettingsWidget: !customType && root.canonicalWidgetId(moduleName) === ConfigStore.PLUGIN_ID
    readonly property bool compactVerticalWorkspaces: root.vertical && root.canonicalWidgetId(moduleName) === "omarchy.workspaces"
    readonly property var registryComponent: {
      var w = root.barWidgetRegistry.widgets
      if (customType) return null
      var registryName = root.canonicalWidgetId(moduleName)
      return w[registryName] ? w[registryName].component : null
    }
    readonly property bool qmlCustom: customType === "qml" || (ownSettingsWidget && !registered)
    readonly property bool commandCustom: customType === "command"
    readonly property bool registered: registryComponent !== null
    readonly property var activeItem: {
      if (registered) return registryLoader.item
      if (qmlCustom) return qmlLoader.item
      return componentLoader.item
    }
    readonly property real widgetWidth: activeItem && activeItem.visible ? (root.vertical ? root.barSize : activeItem.implicitWidth) : 0
    readonly property real widgetHeight: activeItem && activeItem.visible ? activeItem.implicitHeight : 0

    parent: owner ? owner.widgetHolder : pool
    width: widgetWidth
    height: widgetHeight
    onWidgetWidthChanged: root.noteWidgetsMoved()
    onWidgetHeightChanged: root.noteWidgetsMoved()

    readonly property bool isTrayWidget: !!activeItem && "sectionHost" in activeItem && "allItems" in activeItem
    property var syncedTrayItems: []

    Component.onCompleted: {
      if (pool) pool.addHost(host)
      root.registerWidgetHost(host)
    }
    Component.onDestruction: {
      syncedTrayItems = []
      if (pool) pool.removeHost(host)
      root.unregisterWidgetHost(host)
    }

    // Waiting in the pool, it keeps the edge it had, so a widget handed from
    // one section to another hears only of the edge it lands with.
    onOwnerChanged: {
      root.noteWidgetsMoved()
      if (!owner) {
        unplaced.restart()
        return
      }
      fixedEdge = owner.fixedEdge
      inTraySection = owner.region === "tray"
      placed = true
    }
    // One no slot takes up again by the time the update is over, as one in
    // the tray's drawer while the tray is off the bar, is unloaded rather
    // than left running where nothing shows it, and loaded again when a slot
    // holds it.
    Timer {
      id: unplaced
      interval: 0
      onTriggered: if (!host.owner) host.placed = false
    }
    Connections {
      target: host.owner
      function onFixedEdgeChanged() { host.fixedEdge = host.owner.fixedEdge }
    }

    Loader {
      id: componentLoader
      active: host.placed && !host.qmlCustom && !host.registered
      sourceComponent: host.commandCustom ? customCommandModuleComponent : emptyModuleComponent
      width: host.widgetWidth
      height: host.widgetHeight
      opacity: host.dragSource ? 0.22 : 1.0
      onLoaded: {
        host.injectProps()
        Qt.callLater(host.injectProps)
      }
    }

    Loader {
      id: registryLoader
      active: host.placed && host.registered
      sourceComponent: host.registered ? host.registryComponent : null
      x: host.compactVerticalWorkspaces && item ? Math.round((host.widgetWidth - item.implicitWidth) / 2) : 0
      width: host.compactVerticalWorkspaces && item ? Math.min(host.widgetWidth, item.implicitWidth) : host.widgetWidth
      height: host.widgetHeight
      opacity: host.dragSource ? 0.22 : 1.0
      onLoaded: {
        host.injectProps()
        Qt.callLater(host.injectProps)
      }
    }

    Loader {
      id: qmlLoader
      active: host.placed && host.qmlCustom
      source: host.ownSettingsWidget && !host.registered
        ? Qt.resolvedUrl("BarWidget.qml")
        : (host.qmlCustom ? root.customModuleSource(host.entry) : "")
      width: host.widgetWidth
      height: host.widgetHeight
      opacity: host.dragSource ? 0.22 : 1.0
      onLoaded: {
        host.injectProps()
        Qt.callLater(host.injectProps)
      }
    }

    onActiveItemChanged: {
      syncedTrayItems = []
      Qt.callLater(injectProps)
    }
    onModuleSettingsChanged: injectProps()
    onFixedEdgeChanged: injectProps()
    onInTraySectionChanged: injectProps()
    onUnderFullscreenChanged: injectProps()

    // Omarchy's Tray.qml hardcodes TrayItem's cross-axis to Style.bar.iconSlot
    // (27px) instead of barSize, which is invisible on the stock 26-28px bar
    // but leaves tray icons centered with inset top/bottom margins on a taller
    // custom bar. Binding each TrayItem's cross-axis to root.barSize matches
    // BarIconButton so tooltips and unmodified PopupCard menus align naturally.
    Connections {
      target: host.isTrayWidget ? host.activeItem : null
      function onAllItemsChanged() { Qt.callLater(host.syncTrayItemCrossAxis) }
      function onDrawerItemsChanged() { Qt.callLater(host.syncTrayItemCrossAxis) }
      function onPinnedItemsChanged() { Qt.callLater(host.syncTrayItemCrossAxis) }
    }

    function bindTrayItemCrossAxis(item) {
      if (!item || syncedTrayItems.indexOf(item) !== -1) return
      syncedTrayItems.push(item)
      item.width = Qt.binding(function() {
        if (!item.visible) return 0
        return root.vertical ? root.barSize : item.implicitWidth
      })
      item.height = Qt.binding(function() {
        if (!item.visible) return 0
        return root.vertical ? item.implicitHeight : root.barSize
      })
      if (item.parent && typeof item.parent.forceLayout === "function") item.parent.forceLayout()
    }

    function syncTrayItemCrossAxis() {
      if (typeof root === "undefined" || !root || !host.isTrayWidget || !activeItem) return
      var alive = []
      for (var k = 0; k < syncedTrayItems.length; k++) {
        if (syncedTrayItems[k]) alive.push(syncedTrayItems[k])
      }
      syncedTrayItems = alive
      var trayRoot = activeItem
      var skipHost = trayRoot.sectionHost || null
      var stack = [trayRoot]
      while (stack.length > 0) {
        var node = stack.pop()
        if (!node || node === skipHost) continue
        if (node !== trayRoot && typeof node.displayMenu === "function" && "tooltipHovered" in node) {
          bindTrayItemCrossAxis(node)
          continue
        }
        var kids = node.children
        if (kids && kids.length > 0) {
          for (var i = 0; i < kids.length; i++) stack.push(kids[i])
        }
      }
    }

    function injectProps() {
      var target = activeItem
      if (!target || typeof root === "undefined" || !root) return
      // Ahead of bar: a widget can start laying itself out the moment it has
      // a bar, as the indicators do by reporting which are already active.
      if ("fixedEdge" in target) target.fixedEdge = fixedEdge
      if ("inTraySection" in target) target.inTraySection = inTraySection
      var useCompactVerticalProxy = root.canonicalWidgetId(moduleName) === "omarchy.workspaces"
      if ("bar" in target) target.bar = (firstParty && !useCompactVerticalProxy)
        ? root : root.pluginBarApiFor(pluginApiId, moduleName, registered)
      if ("moduleName" in target) target.moduleName = moduleName
      if ("settings" in target) target.settings = moduleSettings
      if ("underFullscreen" in target && ((registered && firstParty) || target.acceptsUnderFullscreen === true))
        target.underFullscreen = underFullscreen
      if (host.isTrayWidget) {
        syncTrayItemCrossAxis()
        Qt.callLater(syncTrayItemCrossAxis)
      }
    }

    Component {
      id: customCommandModuleComponent
      CustomCommandModule { entry: host.entry }
    }
  }

  // A widget's place in its section. It shows the widget its bar surface
  // keeps under its key, lent by the pool (WidgetPool), is sized by it, and
  // takes the pointer: clicks, the open-panel mark, and drags.
  component ModuleSlot: Item {
    id: slot

    property string widgetKey: ""
    property string region: ""
    property string fixedEdge: "center"
    property var pool: null
    // The bar surface its section is drawn on.
    property var window: null
    // The widget, while the slot holds it (WidgetPool.claim).
    property var host: null
    readonly property var entry: host ? host.entry : null
    readonly property string moduleName: host ? host.moduleName : ""
    readonly property var activeItem: host ? host.activeItem : null
    readonly property bool hovered: moduleHover.hovered
    readonly property bool dragSource: root.barDragSource === slot
    // A widget let go of past the removal threshold leaves the bar the
    // moment its poof starts, though its entry stays in the layout until
    // the poof has played.
    readonly property bool removalPending: root.isPendingRemoval(widgetKey)
    readonly property bool panelOpen: root.activePopout === slot.activeItem
    // Modules bigger than the mark they want (a text label in a padded slot,
    // a multi-line stack on a vertical bar) can say how long the open-panel
    // dot should be along the bar, so it tracks what the module paints
    // instead of a fraction of whatever slot it happens to fill.
    readonly property real panelIndicatorExtent: {
      var mark = panelIndicatorItem
      if (mark) return Math.max(Style.space(10), Math.round((root.vertical ? mark.height : mark.width) * 0.55))
      var key = root.vertical ? "openPanelIndicatorHeight" : "openPanelIndicatorWidth"
      var hint = activeItem && key in activeItem ? activeItem[key] : undefined
      if (hint !== undefined && hint !== null && hint > 0) return Math.round(hint)
      return Math.max(Style.space(10), Math.round((root.vertical ? slot.widgetHeight : slot.widgetWidth) * 0.55))
    }
    // A module holding several things a panel can open from (the tray's
    // icons) names the one whose panel is open, and the mark sits under it
    // rather than under the middle of the module.
    readonly property Item panelIndicatorItem: activeItem && "openPanelIndicatorItem" in activeItem ? activeItem.openPanelIndicatorItem : null
    readonly property real panelIndicatorCenter: {
      var mark = panelIndicatorItem
      if (!mark) return (root.vertical ? widgetArea.height : widgetArea.width) / 2
      // A menu opened while the drawer is still sliding open moves with it;
      // mapToItem alone would not re-run as the item moves.
      var reveal = "revealProgress" in activeItem ? activeItem.revealProgress : 0
      var point = mark.mapToItem(widgetArea, mark.width / 2, mark.height / 2)
      return root.vertical ? point.y : point.x
    }
    // The tray, or a clone of it, hosts the tray section in its drawer; one
    // inside the drawer does not, so the section never holds itself.
    readonly property bool hostsTraySection: region !== "tray" && !!activeItem && "sectionHost" in activeItem
    // Its drawer section is outlined while a widget that could go in it is
    // dragged on this bar, as the center box is.
    readonly property bool traySectionShown: hostsTraySection && root.traySectionDragActive && root.sameWindow(root.barDragWindow, window)
    // A drop now would land in its drawer section, so the whole tray lights up.
    readonly property bool trayDropInto: traySectionShown && root.barDragRegion === "tray"
    // The part of the section the drawer shows, in the slot's widget area,
    // or null while the drawer hides all of it (the tray's sectionShown).
    readonly property var traySectionGeometry: {
      var shown = hostsTraySection ? activeItem.sectionShown : null
      if (!shown) return null
      return { x: holder.x + shown.x, y: holder.y + shown.y, width: shown.width, height: shown.height }
    }
    // Where the section is now, for a drop: as traySectionGeometry, or for a
    // tray cloned before trays said how much of it shows, the whole section.
    function traySectionNow() {
      if (!hostsTraySection) return null
      if ("sectionShown" in activeItem) return traySectionGeometry
      var area = activeItem.sectionHost
      if (!area) return null
      var point = area.mapToItem(widgetArea, 0, 0)
      return { x: point.x, y: point.y, width: area.width, height: area.height }
    }

    function traySectionContains(x, y) {
      var area = hostsTraySection ? activeItem.sectionHost : null
      if (!area || !area.visible || area.width <= 0 || area.height <= 0) return false
      var point = slot.mapToItem(area, x, y)
      return point.x >= 0 && point.y >= 0 && point.x <= area.width && point.y <= area.height
    }
    readonly property real widgetWidth: host ? host.widgetWidth : 0
    readonly property real widgetHeight: host ? host.widgetHeight : 0
    readonly property real liveAlong: root.vertical ? widgetHeight : widgetWidth
    readonly property real hiddenAlong: (removalPending || dragSource || region === "tray")
      ? 0
      : root.hiddenExtentOfItem(slot.activeItem)
    // Its length along the bar. The dragged widget keeps its place's share
    // of the room: all of it until the room moves away. Non-dragged slots
    // pre-reserve hidden hover-reveal room (tray drawer, inactive indicators)
    // inside the slot itself so hovering never shifts siblings, the center
    // section, or the bar pill.
    readonly property real alongLength: removalPending ? 0 : dragSource
      ? (root.barDragLengths[root.barDragHome] || 0)
      : liveAlong + hiddenAlong
    readonly property real widgetAreaAlong: (dragSource || removalPending) ? alongLength : liveAlong
    // Keep the live widget anchored to its fixed edge inside the pre-reserved
    // slot (matching how Tray.qml and Indicators.qml align when fixedEdge !== "start").
    readonly property real widgetAlongOffset: fixedEdge === "start" ? 0 : hiddenAlong

    // Where the dragged widget lands when it goes back where it was.
    readonly property Item widgetRoom: widgetArea
    // Where the pool puts the widget.
    readonly property Item widgetHolder: holder
    // The section's layout sizes the slot by these, and lines slots up at
    // their start across the bar rather than centering them.
    // Handed to it as preferred sizes, since a layout left to read a size
    // that drops from a fraction of a pixel to nothing keeps the old size,
    // leaving a hole where a widget hid itself.
    implicitWidth: root.vertical ? widgetWidth : alongLength
    implicitHeight: root.vertical ? alongLength : widgetHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.alignment: Qt.AlignLeft | Qt.AlignTop
    z: modulePointer.dragging ? 100 : 0

    Component.onCompleted: {
      if (pool) pool.claim(slot)
      root.registerModuleSlot(slot)
    }
    Component.onDestruction: {
      // Later, since a slot goes while its section's model is being changed,
      // which the drag's room feeds.
      slot.trayHoverHold = false
      if (root.barDragSource === slot) Qt.callLater(root.clearBarDrag)
      if (pool) pool.release(slot)
      root.unregisterModuleSlot(slot)
    }

    // Per-monitor tray hover latch: once the user opens the tray drawer (e.g.
    // hovers the chevron), keep it reliably open while the pointer traverses
    // anywhere inside the full pre-reserved tray slot (multiple app icons or
    // tray-section widgets, even faster than the reveal animation), releasing
    // cleanly after a brief grace period once the pointer leaves the slot.
    property bool trayHoverHold: false
    readonly property bool trayDrawerOpenNow: hostsTraySection && !!activeItem
      && (activeItem.drawerOpen === true || activeItem.expanded === true || Number(activeItem.revealProgress || 0) > 0.01)

    Timer {
      id: trayHoverReleaseTimer
      interval: 140
      repeat: false
      onTriggered: {
        if (!moduleHover.hovered) {
          slot.trayHoverHold = false
          if (slot.hostsTraySection && slot.activeItem && "expanded" in slot.activeItem && slot.activeItem.expanded === true) {
            slot.activeItem.expanded = false
          }
        }
      }
    }

    function syncTrayHoverHold() {
      if (!slot.hostsTraySection || slot.dragSource || slot.removalPending) {
        trayHoverReleaseTimer.stop()
        slot.trayHoverHold = false
        return
      }
      if (moduleHover.hovered) {
        trayHoverReleaseTimer.stop()
        if (slot.trayDrawerOpenNow) slot.trayHoverHold = true
      } else if (slot.trayHoverHold) {
        trayHoverReleaseTimer.restart()
      }
    }

    onTrayDrawerOpenNowChanged: syncTrayHoverHold()
    onHostsTraySectionChanged: syncTrayHoverHold()
    onDragSourceChanged: syncTrayHoverHold()

    Connections {
      target: slot.hostsTraySection ? slot.activeItem : null
      function onExpandedChanged() {
        if (slot.activeItem && slot.activeItem.expanded === false && slot.trayHoverHold && moduleHover.hovered) {
          slot.activeItem.expanded = true
          return
        }
        slot.syncTrayHoverHold()
      }
    }

    HoverHandler {
      id: moduleHover
      onHoveredChanged: slot.syncTrayHoverHold()
    }

    // The widget at its own size. Lifted out by a drag, it folds away with
    // its room.
    Item {
      id: widgetArea

      x: root.vertical ? 0 : slot.widgetAlongOffset
      y: root.vertical ? slot.widgetAlongOffset : 0
      width: root.vertical ? slot.widgetWidth : slot.widgetAreaAlong
      height: root.vertical ? slot.widgetAreaAlong : slot.widgetHeight
      clip: slot.dragSource || slot.removalPending

      RoomOutline { visible: slot.dragSource }

      // The whole tray, lit while a drop would land in its drawer section and
      // dark again the moment the pointer takes the widget out, so in and out
      // of the tray read at a glance. Under the icons, so they stay crisp.
      DropOutline {
        visible: slot.trayDropInto
        length: root.vertical ? parent.height : parent.width
        dropInto: true
        color: Util.alpha(Commons.Color.accent, 0.15)
        x: root.vertical ? Math.round((parent.width - across) / 2) : 0
        y: root.vertical ? 0 : Math.round((parent.height - across) / 2)
      }

      // Folding away under a drag, the slot keeps the widget centred, like
      // the copy in the room it opens (DragSpacer).
      Item {
        id: holder
        anchors.centerIn: parent
        width: slot.widgetWidth
        height: slot.widgetHeight
      }

      // The tray section's outline, as the center box's: around what it
      // holds, the room for the dragged widget included, or a line where it
      // holds nothing. Drawn over the tray rather than in its drawer, whose
      // clip would hide an empty section's line. Faint until a drop would
      // land in it; then the whole tray's highlight takes over.
      DropOutline {
        readonly property var section: slot.traySectionGeometry || { x: 0, y: 0, width: 0, height: 0 }

        visible: slot.traySectionShown && !slot.trayDropInto && !!slot.traySectionGeometry
        length: root.vertical ? section.height : section.width
        x: root.vertical ? Math.round((parent.width - across) / 2) : section.x
        y: root.vertical ? section.y : Math.round((parent.height - across) / 2)
        z: 40
      }

      Rectangle {
        id: openPanelIndicator

        readonly property int inset: Style.space(2)

        visible: opacity > 0
        opacity: slot.panelOpen && !slot.dragSource ? 0.9 : 0
        color: Commons.Color.accent
        radius: Math.min(width, height) / 2
        width: root.vertical ? Style.space(2) : slot.panelIndicatorExtent
        height: root.vertical ? slot.panelIndicatorExtent : Style.space(2)
        // The mark sits on the module's inner edge — the one facing the
        // desktop — so it underlines a top bar, overlines a bottom one, and
        // points inward from a left or right one. It reads as pointing at the
        // panel that opens on that side.
        // Snap toward the start of the slot, matching native glyph rendering.
        x: root.vertical
          ? (root.position === "left" ? parent.width - width - inset : inset)
          : Math.floor(slot.panelIndicatorCenter - width / 2)
        y: root.vertical
          ? Math.floor(slot.panelIndicatorCenter - height / 2)
          : (root.position === "top" ? parent.height - height - inset : inset)
        z: 50

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
        }
      }
    }

    // The tray section's widgets, drawn inside the tray's drawer. They are
    // ordinary module slots of their own region, so they open panels, drag
    // and keep settings the way widgets on the bar do.
    // Built through a Component outside ModuleSlot: a module list holds
    // module slots, so one declared in here would make the types a cycle.
    Loader {
      id: traySectionLoader
      readonly property Item host: slot.hostsTraySection ? slot.activeItem.sectionHost : null
      parent: host || slot
      active: !!host
      sourceComponent: traySectionComponent
    }
    Binding { target: traySectionLoader.item; property: "window"; value: slot.window }
    Binding { target: traySectionLoader.item; property: "pool"; value: slot.pool }
    // Its widgets grow from the edge the tray anchors the section by.
    Binding { target: traySectionLoader.item; property: "fixedEdge"; value: slot.hostsTraySection && slot.activeItem.sectionEdge || "center" }

    MouseArea {
      id: modulePointer

      property bool dragging: false
      property bool suppressClick: false
      // This area sits over the slot's widget and takes its press, so the
      // widget never sees itself held; it's told, for its press feedback.
      property var heldTarget: null
      property real pressedX: 0
      property real pressedY: 0
      readonly property bool canReorder: root.shell && typeof root.shell.mutateShellConfig === "function"
      readonly property real dragThreshold: Style.space(4)

      anchors.fill: widgetArea
      acceptedButtons: Qt.LeftButton
      // Sized by the widget, not the slot, which a drag can shrink to nothing
      // under the pointer that holds it.
      enabled: slot.visible && slot.widgetWidth > 0 && slot.widgetHeight > 0
      propagateComposedEvents: true
      // Only the hovered slot needs the hit test; without the guard every
      // slot on every monitor re-ran it on each click target change.
      cursorShape: moduleHover.hovered && root.moduleClickTargetAt(slot, moduleHover.point.position.x, moduleHover.point.position.y) ? Qt.PointingHandCursor : Qt.ArrowCursor
      // Do not assign drag.target here: the section's layout places
      // ModuleSlot, and moving slot.x/slot.y by hand fights it. The ghost
      // follows the pointer instead.

      onPressed: function(mouse) {
        var sx = mouse.x + widgetArea.x
        var sy = mouse.y + widgetArea.y
        // A press on a widget in the tray's drawer belongs to that widget's
        // own slot, underneath this one, so it drags that widget, not the tray.
        if (slot.traySectionContains(sx, sy)) {
          mouse.accepted = false
          return
        }
        dragging = false
        suppressClick = false
        pressedX = mouse.x
        pressedY = mouse.y
        hold(root.moduleClickTargetAt(slot, sx, sy), mouse.button)
        root.finishBarSettle()
        root.clearBarDrag()
      }

      function hold(target, button) {
        if (heldTarget && heldTarget !== target && "heldButtons" in heldTarget) heldTarget.heldButtons = Qt.NoButton
        heldTarget = target && "heldButtons" in target ? target : null
        if (heldTarget) heldTarget.heldButtons = button
      }

      onPositionChanged: function(mouse) {
        if (!canReorder || !(mouse.buttons & Qt.LeftButton)) return

        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance >= dragThreshold) {
          if (!dragging) root.beginBarDrag(slot, pressedX, pressedY)
          dragging = true
          hold(null)
          root.hideTooltip(slot.activeItem)
        }

        // A drag let go of from elsewhere (onLayoutWidgetsChanged) stays let
        // go of until the button comes up.
        if (dragging && root.barDragSource === slot) {
          var scenePoint = modulePointer.mapToItem(null, mouse.x, mouse.y)
          var screenPoint = root.barDragScreenPoint(scenePoint)
          root.barDragSceneX = scenePoint.x
          root.barDragSceneY = scenePoint.y
          root.barDragScreenX = screenPoint.x
          root.barDragScreenY = screenPoint.y

          var drop = root.moduleDropAtScene(scenePoint, slot)
          root.barDragTarget = drop
          root.moveDragRoom(drop)
          root.setBarDragRemoveArmed(!drop && root.moduleRemoveDistance(screenPoint) >= root.barDragRemoveDistance)
        }
      }

      onReleased: function(mouse) {
        var wasDragging = dragging
        hold(null)

        dragging = false

        if (wasDragging) {
          suppressClick = true
          if (root.barDragSource === slot && root.barDragRemoveArmed) root.removeBarDrag(slot)
          else if (root.barDragSource === slot) root.settleBarDrag(slot)
          mouse.accepted = true
        } else {
          root.clearBarDrag()
          mouse.accepted = false
        }
      }

      onCanceled: {
        dragging = false
        suppressClick = false
        hold(null)
        root.clearBarDrag()
      }

      onClicked: function(mouse) {
        if (suppressClick) {
          suppressClick = false
          mouse.accepted = true
          return
        }

        if (!root.pressModuleClickTarget(slot, mouse.button, mouse.x + widgetArea.x, mouse.y + widgetArea.y)) mouse.accepted = false
      }
    }
  }

  component CustomCommandModule: WidgetButton {
    id: customRoot

    required property var entry
    // Writable, as on any widget: its host hands it the same values.
    property string moduleName: root.entryId(entry)
    property var settings: root.entrySettings(entry)
    property string outputText: ""
    property string outputTooltip: ""
    property bool outputActive: false

    function setting(name, fallback) {
      var value = settings ? settings[name] : undefined
      return value === undefined || value === null ? fallback : value
    }

    function update(raw) {
      var data = Util.parseModuleJson(raw)
      var klass = data.class || data.alt || ""

      outputText = data.text || String(raw || "").trim()
      outputTooltip = data.tooltip || String(setting("tooltip", ""))
      outputActive = klass === "active" || (Array.isArray(klass) && klass.indexOf("active") !== -1)
    }

    bar: root
    text: outputText || String(setting("text", ""))
    tooltipText: outputTooltip || String(setting("tooltip", ""))
    active: outputActive
    keepSpace: setting("keepSpace", false) === true
    horizontalMargin: Number(setting("horizontalMargin", 7.5))
    verticalPadding: Number(setting("verticalPadding", 6))
    fontSize: Number(setting("fontSize", 12))

    onPressed: function(button) {
      var command = ""
      if (button === Qt.RightButton)
        command = String(setting("onRightClick", ""))
      else if (button === Qt.MiddleButton)
        command = String(setting("onMiddleClick", ""))
      else
        command = String(setting("onClick", ""))

      if (command) root.run(command)
    }

    Process {
      id: customProc
      command: ["bash", "-lc", String(customRoot.setting("exec", ""))]
      stdout: StdioCollector {
        waitForEnd: true
        onStreamFinished: customRoot.update(text)
      }
    }

    Timer {
      interval: Math.max(1, Number(customRoot.setting("interval", 5))) * 1000
      running: String(customRoot.setting("exec", "")) !== ""
      repeat: true
      triggeredOnStart: true
      onTriggered: root.runProcess(customProc)
    }
  }
}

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
import "lib/PresetStore.js" as PresetStore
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

  readonly property var mainIslandCfg: ConfigStore.resolveIslandConfig(dockBarConfig, "main", configuredPosition)
  readonly property var extraIslands: Array.isArray(dockBarConfig.islands) ? dockBarConfig.islands : []
  readonly property var extraIslandIds: {
    var out = []
    for (var i = 0; i < extraIslands.length; i++) {
      if (extraIslands[i] && extraIslands[i].id) out.push(extraIslands[i].id)
    }
    return out
  }
  readonly property string dockIslandId: String(dockBarConfig.dockIslandId || "main")

  property color background: Commons.Color.bar.background
  readonly property color glassBackground: Qt.rgba(background.r, background.g, background.b, Math.min(background.a, 0.35))
  readonly property string customBackgroundHex: ConfigStore.normalizeHexColor(mainIslandCfg.backgroundColor)
  readonly property bool hasCustomBackgroundColor: customBackgroundHex !== ""
  readonly property color effectiveBaseBackground: hasCustomBackgroundColor ? customBackgroundHex : background
  readonly property real configuredBackgroundOpacity: Number(mainIslandCfg.backgroundOpacity !== undefined ? mainIslandCfg.backgroundOpacity : -1)
  readonly property bool customBackgroundOpacity: configuredBackgroundOpacity >= 0
  readonly property string configuredBackgroundImage: ConfigStore.normalizeImagePath(mainIslandCfg.backgroundImage)
  readonly property string resolvedBackgroundImagePath: ConfigStore.resolveImageFilePath(configuredBackgroundImage, home)
  readonly property url backgroundImageUrl: resolvedBackgroundImagePath !== "" ? ConfigStore.toFileUrl(resolvedBackgroundImagePath) : ""
  readonly property bool hasBackgroundImage: resolvedBackgroundImagePath !== ""
  readonly property real backgroundImageOpacity: ConfigStore.resolvePillImageOpacity(mainIslandCfg)
  readonly property real pillBackgroundAlpha: ConfigStore.resolvePillBackgroundAlpha(mainIslandCfg, transparent, glassy, background.a)
  readonly property color pillBackgroundColor: pillBackgroundAlpha <= 0
    ? "transparent"
    : Qt.rgba(effectiveBaseBackground.r, effectiveBaseBackground.g, effectiveBaseBackground.b, pillBackgroundAlpha)
  readonly property string borderStyle: String(mainIslandCfg.borderStyle || "none")
  readonly property string customBorderHex: ConfigStore.normalizeHexColor(mainIslandCfg.borderColor)
  readonly property color effectiveBorderColor: customBorderHex !== "" ? customBorderHex : Commons.Color.popups.border
  readonly property real borderOpacity: ConfigStore.resolveBorderOpacity(mainIslandCfg)

  readonly property string customIconHex: ConfigStore.normalizeHexColor(mainIslandCfg.iconColor)
  readonly property bool hasCustomIconColor: customIconHex !== ""

  function islandContrastForeground(cfg, bgAlpha, hasImg, imgAlpha) {
    var bgHex = ConfigStore.normalizeHexColor(cfg ? cfg.backgroundColor : "")
    if (!bgHex || bgAlpha < 0.5 || (hasImg && imgAlpha >= 0.35)) {
      return themeForeground
    }
    var bgLum = ConfigStore.hexRelativeLuminance(bgHex)
    var fgLum = ConfigStore.rgbRelativeLuminance(themeForeground.r, themeForeground.g, themeForeground.b)
    if (ConfigStore.contrastRatio(bgLum, fgLum) >= 3.0) return themeForeground
    var altLum = ConfigStore.rgbRelativeLuminance(themeContrastForeground.r, themeContrastForeground.g, themeContrastForeground.b)
    if (ConfigStore.contrastRatio(bgLum, altLum) >= 3.0) return themeContrastForeground
    return ConfigStore.isLightHexColor(bgHex) ? "#11111B" : "#F8FAFC"
  }

  function islandResolvedForeground(cfg) {
    var iconHex = ConfigStore.normalizeHexColor(cfg ? cfg.iconColor : "")
    if (iconHex !== "") return iconHex
    var bgAlpha = ConfigStore.resolvePillBackgroundAlpha(cfg, transparent, glassy, background.a)
    var hasImg = ConfigStore.resolveImageFilePath(cfg ? cfg.backgroundImage : "", home) !== ""
    var imgAlpha = ConfigStore.resolvePillImageOpacity(cfg)
    var useTrans = useTransparentForeground && bgAlpha < 0.35 && (!hasImg || imgAlpha < 0.35)
    var baseFg = islandContrastForeground(cfg, bgAlpha, hasImg, imgAlpha)
    return useTrans
      ? Util.mix(transparentForeground, themeForeground, consoleBlend)
      : Util.mix(baseFg, themeForeground, consoleBlend)
  }

  function islandPillBgColor(cfg) {
    var alpha = ConfigStore.resolvePillBackgroundAlpha(cfg, transparent, glassy, background.a)
    if (alpha <= 0) return "transparent"
    var bgHex = ConfigStore.normalizeHexColor(cfg ? cfg.backgroundColor : "")
    var baseCol = bgHex !== "" ? Qt.color(bgHex) : background
    return Qt.rgba(baseCol.r, baseCol.g, baseCol.b, alpha)
  }

  // Keep bar text/icons readable when a user selects a solid custom color that
  // clashes with the active theme's bar text color (e.g. light bar on dark theme).
  readonly property color customColorForeground: islandContrastForeground(mainIslandCfg, pillBackgroundAlpha, hasBackgroundImage, backgroundImageOpacity)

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
  readonly property bool barDragSourceVertical: barDragSource && barDragSource.window ? barDragSource.window.islandVertical : vertical
  // The room as the dragged widget's ghost draws it: its length along the
  // bar, and across it the widget's own size, as its spacers have.
  readonly property real barDragGhostWidth: barDragSourceVertical ? (barDragSource ? barDragSource.widgetWidth : 0) : barDragExtent
  readonly property real barDragGhostHeight: barDragSourceVertical ? barDragExtent : (barDragSource ? barDragSource.widgetHeight : 0)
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
  property var barDragTargetPanel: null
  property string barDragTargetIslandId: ""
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
  property string barMoveIslandId: "main"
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
  readonly property var barMoveCfg: ConfigStore.resolveIslandConfig(dockBarConfig, barMoveIslandId, configuredPosition)
  // Screen-name -> bool for synced hover-reveal islands.
  property var syncedHoverScreens: ({})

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

  function bindPluginBarApi(api, ctx) {
    if (!api) return
    var source = ctx || root
    api.foreground = Qt.binding(function() { return source.foreground })
    api.barForeground = Qt.binding(function() { return source.barForeground })
    api.background = Qt.binding(function() { return source.background })
    api.urgent = Qt.binding(function() { return source.urgent })
    api.fontFamily = Qt.binding(function() { return source.fontFamily })
    api.position = Qt.binding(function() { return source.position })
    api.vertical = Qt.binding(function() { return source.vertical })
    api.barHidden = Qt.binding(function() { return source.barHidden })
    api.sessionLocked = Qt.binding(function() { return source.sessionLocked })
    var compactVerticalWorkspace = root.canonicalWidgetId(api.moduleName) === "omarchy.workspaces"
    api.barSize = Qt.binding(function() {
      return compactVerticalWorkspace && source.vertical
        ? Math.min(source.barSize, Style.bar.iconSlot)
        : source.barSize
    })
    api.transparent = Qt.binding(function() { return source.transparent })
    api.foregroundAnimationEnabled = Qt.binding(function() { return source.foregroundAnimationEnabled })
    api.traySectionDragActive = Qt.binding(function() { return source.traySectionDragActive })
    api.traySectionPopoutOpen = Qt.binding(function() { return source.traySectionPopoutOpen })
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

  function syncPluginBarApisForPlugin(pluginId) {
    var key = String(pluginId || "")
    if (!key) return
    var layoutSnapshot = JSON.stringify(root.layoutConfig || {})
    for (var cacheKey in pluginBarApis) {
      var api = pluginBarApis[cacheKey]
      if (api && api.pluginId === key) {
        root.syncPluginBarApiObjects(api, layoutSnapshot)
      }
    }
  }

  // A plugin may read api.activePopout right after asking for its popout, so
  // its own apis are brought up to date inline; everyone else waits for the
  // coalesced resync.
  function requestPluginPopout(pluginId, owner) {
    if (!root.markPluginObject(pluginId, owner, "popout")) return
    root.requestPopout(owner)
    root.syncPluginBarApisForPlugin(pluginId)
  }

  function releasePluginPopout(pluginId, owner) {
    if (!root.pluginOwnsBarObject(pluginId, owner)) return
    root.releasePopout(owner)
    root.unmarkPluginObject(pluginId, owner, "popout")
    root.syncPluginBarApisForPlugin(pluginId)
  }

  function pluginBarApiFor(pluginId, moduleName, registered, barCtx, islandId, screenName) {
    var key = String(pluginId || "")
    if (!key) return null
    var cacheKey = BarModel.pluginBarApiCacheKey(screenName, islandId, key)
    if (!cacheKey) return null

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

    if (pluginBarApis[cacheKey]) {
      pluginBarApis[cacheKey].shell = pluginShell
      if (barCtx) root.bindPluginBarApi(pluginBarApis[cacheKey], barCtx)
      return pluginBarApis[cacheKey]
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
    root.bindPluginBarApi(api, barCtx || root)

    var next = ({})
    for (var id in pluginBarApis) next[id] = pluginBarApis[id]
    next[cacheKey] = api
    pluginBarApis = next
    return api
  }

  function pluginBarApiUsed(cacheKey) {
    for (var i = 0; i < widgetHosts.length; i++) {
      var host = widgetHosts[i]
      if (host && host.pluginApiCacheKey === cacheKey) return true
    }
    return false
  }

  function pluginIdStillHosted(pluginId) {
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
    for (var cacheKey in pluginBarApis) {
      var api = pluginBarApis[cacheKey]
      if (root.pluginBarApiUsed(cacheKey)) {
        next[cacheKey] = api
        continue
      }
      var rawId = api && api.pluginId ? api.pluginId : cacheKey
      if (!root.pluginIdStillHosted(rawId)) root.releasePluginObjects(rawId)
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
  onLayoutWidgetsChanged: if (barDragSource && JSON.stringify(root.allDragSections) !== barDragKeys) Qt.callLater(clearBarDrag)
  onWidgetHostsChanged: Qt.callLater(prunePluginBarApis)

  Component.onDestruction: {
    var restoreVis = root.barWasActive && root.dockEnabled && !root.dockBarConfigLoadFailed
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
        "pcfg=\"$HOME/.config/omarchy/" + ConfigStore.STUDIO_DIRNAME + "/" + ConfigStore.CONFIG_FILENAME + "\"; " +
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
    for (var cacheKey in pluginBarApis) {
      var apiObj = pluginBarApis[cacheKey]
      root.releasePluginObjects(apiObj && apiObj.pluginId ? apiObj.pluginId : cacheKey)
      if (apiObj && typeof apiObj.destroy === "function")
        apiObj.destroy()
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
      var isVert = box.window ? box.window.islandVertical : root.vertical
      return BarModel.centerDropZone({ x: point.x, y: point.y, width: box.width, height: box.height }, box.crossSize, isVert)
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
        island: slot.window ? slot.window.islandId : "main",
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

  function panelForWindow(win) {
    if (!win) return null
    if ("islandId" in win) return win
    var list = root.allPanels()
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      if (p === win || p.backingWindow === win) return p
      if (p.contentItem && win.contentItem && p.contentItem === win.contentItem) return p
    }
    return null
  }

  function targetBelongsToWindow(target, window) {
    if (!target || !window) return false
    var tw = targetWindow(target)
    if (!tw) return false
    if (tw === window) return true
    var tp = panelForWindow(tw)
    var wp = panelForWindow(window)
    return !!tp && !!wp && tp === wp
  }

  function slotWindow(slot) {
    if (!slot) return null
    return slot.window || panelForWindow(targetWindow(slot.activeItem) || targetWindow(slot)) || targetWindow(slot.activeItem) || targetWindow(slot)
  }

  function sameScreen(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    return !!left.name && !!right.name && left.name === right.name
  }

  function sameWindow(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    var pl = panelForWindow(left)
    var pr = panelForWindow(right)
    if (pl && pr) return pl === pr
    if (pl || pr) return false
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
    barDragTargetPanel = null
    barDragTargetIslandId = ""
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
    var panel = panelForWindow(window)
    var scr = (panel && panel.screen) || (window && window.screen) || null
    if (!scr) return { x: x, y: y }
    var edge = panel ? panel.surfaceEdge : root.position
    var winW = panel ? panel.width : (window ? window.width : 0)
    var winH = panel ? panel.height : (window ? window.height : 0)

    if (edge === "bottom")
      y += Math.max(0, scr.height - winH)
    else if (edge === "right")
      x += Math.max(0, scr.width - winW)

    return { x: x, y: y }
  }

  function screenToPanelPoint(screenPoint, panel) {
    var x = screenPoint ? screenPoint.x : 0
    var y = screenPoint ? screenPoint.y : 0
    if (!panel || !panel.screen) return { x: x, y: y }
    if (panel.surfaceEdge === "bottom")
      y -= Math.max(0, panel.screen.height - panel.height)
    else if (panel.surfaceEdge === "right")
      x -= Math.max(0, panel.screen.width - panel.width)
    return { x: x, y: y }
  }

  function panelStripScreenRect(panel) {
    if (!panel || !panel.stripItem) return null
    var strip = panel.stripItem
    var origin = windowScreenPoint({ x: strip.x, y: strip.y }, panel)
    return {
      x: origin.x,
      y: origin.y,
      width: Math.max(1, strip.width),
      height: Math.max(1, strip.height)
    }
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
    var panel = panelForWindow(window) || (window && window.screen ? root.panelForScreen(window.screen) : null)
    barMoveWindow = panel || window
    barMoveScreen = barMoveWindow ? barMoveWindow.screen : null
    barMoveIslandId = panel ? panel.islandId : "main"
    var scr = barMoveScreen
    var sw = root.screenWidthOf(scr)
    var sh = root.screenHeightOf(scr)
    var cfg = ConfigStore.resolveIslandConfig(root.dockBarConfig, barMoveIslandId, root.configuredPosition)
    var isVert = panel ? panel.islandVertical : root.vertical
    var strip = panel ? panel.stripItem : null
    var thickness = panel ? panel.thickness : root.barSize
    var stripW = strip && strip.width > 0 ? strip.width : (isVert ? thickness : Math.round(sw * 0.5))
    var stripH = strip && strip.height > 0 ? strip.height : (isVert ? Math.round(sh * 0.5) : thickness)
    var stripOrigin = strip && barMoveWindow ? root.windowScreenPoint({ x: strip.x, y: strip.y }, barMoveWindow) : { x: 0, y: 0 }

    barMoveStartVertical = isVert
    barMoveGrabOffsetX = grabScreenPoint ? Util.clamp(grabScreenPoint.x - stripOrigin.x, 0, stripW) : stripW / 2
    barMoveGrabOffsetY = grabScreenPoint ? Util.clamp(grabScreenPoint.y - stripOrigin.y, 0, stripH) : stripH / 2
    if (!isVert) {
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
    var radii = ConfigStore.resolveCornerRadii(cfg, thickness)
    barMoveFlaresHoriz = ConfigStore.resolveOuterFlareMargins(cfg, radii, false, barMoveHorizWidth, barMoveHorizHeight)
    barMoveFlaresVert = ConfigStore.resolveOuterFlareMargins(cfg, radii, true, barMoveVertWidth, barMoveVertHeight)
    barMoveCandidate = panel ? panel.islandPosition : root.position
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
    barMoveIslandId = "main"
    barMoveCandidate = ""
    barMovePlacement = null
    barMoveWindow = null
    barMoveScreen = null
  }

  function finishBarMove() {
    var placement = barMovePlacement
    var wasActive = barMoveActive
    var moveIslandId = barMoveIslandId || "main"
    clearBarMove()
    if (!wasActive || !placement) return

    var cur = root.dockBarConfig
    if (moveIslandId !== "main") {
      var isl = ConfigStore.findIsland(cur, moveIslandId)
      if (!isl) return
      var islChanged = placement.position !== isl.position
        || placement.barAlignment !== isl.barAlignment
        || placement.crossAlignment !== isl.crossAlignment
        || Math.abs(placement.offsetTopPercent - isl.offsetTopPercent) >= 0.005
        || Math.abs(placement.offsetRightPercent - isl.offsetRightPercent) >= 0.005
        || Math.abs(placement.offsetBottomPercent - isl.offsetBottomPercent) >= 0.005
        || Math.abs(placement.offsetLeftPercent - isl.offsetLeftPercent) >= 0.005
      if (!islChanged) return
      var nextIslCfg = ConfigStore.updateIsland(cur, moveIslandId, {
        position: placement.position,
        barAlignment: placement.barAlignment,
        crossAlignment: placement.crossAlignment,
        offsetTopPercent: placement.offsetTopPercent,
        offsetRightPercent: placement.offsetRightPercent,
        offsetBottomPercent: placement.offsetBottomPercent,
        offsetLeftPercent: placement.offsetLeftPercent
      })
      root.persistDockBarConfig(nextIslCfg)
      return
    }

    var posChanged = placement.position !== root.configuredPosition
    var cfgChanged = placement.barAlignment !== cur.barAlignment
      || placement.crossAlignment !== cur.crossAlignment
      || Math.abs(placement.offsetTopPercent - cur.offsetTopPercent) >= 0.005
      || Math.abs(placement.offsetRightPercent - cur.offsetRightPercent) >= 0.005
      || Math.abs(placement.offsetBottomPercent - cur.offsetBottomPercent) >= 0.005
      || Math.abs(placement.offsetLeftPercent - cur.offsetLeftPercent) >= 0.005

    if (!posChanged && !cfgChanged) return

    if (cfgChanged) {
      var nextCfg = ConfigStore.withPatch(cur, {
        barAlignment: placement.barAlignment,
        crossAlignment: placement.crossAlignment,
        offsetTopPercent: placement.offsetTopPercent,
        offsetRightPercent: placement.offsetRightPercent,
        offsetBottomPercent: placement.offsetBottomPercent,
        offsetLeftPercent: placement.offsetLeftPercent
      })
      if (!root.persistDockBarConfig(nextCfg)) return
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

    var grabWidth = Math.max(1, Math.ceil(item.width > 0 ? item.width : slot.widgetWidth))
    var grabHeight = Math.max(1, Math.ceil(item.height > 0 ? item.height : slot.widgetHeight))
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

  // Live customization store (~/.config/omarchy/omarchy-studio/config.json)
  // plus automatic last-known-good sibling backup (config.json.bak) used as a
  // read-only fallback when the main JSON is corrupted or unreadable.
  property var dockBarConfig: ConfigStore.defaults()
  property bool studioStorageReady: false
  property bool dockBarConfigSymlink: false
  property bool dockBarConfigBrokenLink: false
  property bool dockBarBackupSymlink: false
  property bool dockBarBackupBrokenLink: false
  property bool dockBarConfigLoaded: false
  property bool dockBarConfigLoadFailed: false
  property bool dockBarConfigSanitized: false
  property bool dockBarUsingBackup: false
  property var dockBarBackupCfg: null
  property string lastSyncedBackupText: ""
  property bool dockOwnershipMigrationNeeded: false
  property bool barWasActive: false
  property bool dockActivationSynced: false
  property bool widgetRegistryRepairRequested: false
  property bool widgetRepairTimedOut: false
  property bool legacyHideSettingsButton: false
  property bool settingsWidgetSeedAttempted: false
  readonly property string studioConfigDir: omarchyConfigDir + "/" + ConfigStore.STUDIO_DIRNAME
  readonly property string dockBarConfigPath: studioConfigDir + "/" + ConfigStore.CONFIG_FILENAME
  readonly property string dockBarBackupPath: studioConfigDir + "/" + ConfigStore.BACKUP_FILENAME

  // Ensures ~/.config/omarchy/omarchy-studio exists and safely migrates any
  // legacy ~/.config/omarchy/who-let-the-dock-bar*.json(.bak) files once.
  // Plain regular files move atomically; legacy symlinks are never moved into
  // the new folder (valid regular-file links materialize as standalone regular
  // files while leaving the legacy symlink untouched), and dangling destination
  // symlinks are flagged so automatic startup writes never follow them.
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
      root.dockBarConfigSymlink = diag.configSymlink
      root.dockBarConfigBrokenLink = diag.configBroken
      root.dockBarBackupSymlink = diag.configBackupSymlink
      root.dockBarBackupBrokenLink = diag.configBackupBroken
      root.studioStorageReady = true
      if (studioDirWatcher.path !== root.studioConfigDir) {
        studioDirWatcher.path = root.studioConfigDir
      }
      if (diag.configBroken) {
        if (!diag.configBackupBroken) dockBarBackupFile.reload()
        root.dockBarConfigLoadFailed = true
        if (!root.dockBarConfigLoaded) {
          if (root.dockBarBackupCfg !== null) {
            root.dockBarConfig = root.dockBarBackupCfg
            root.dockBarUsingBackup = true
          } else {
            root.dockBarConfig = ConfigStore.defaults()
            root.dockBarUsingBackup = false
          }
          root.dockBarConfigLoaded = true
        } else {
          root.dockBarUsingBackup = true
        }
        return
      }
      if (!root.dockBarConfigLoaded || root.dockBarConfigLoadFailed) {
        if (!diag.configBackupBroken) dockBarBackupFile.reload()
        dockBarConfigFile.reload()
      } else {
        if (!root.dockBarConfigSanitized && !diag.configSymlink) {
          root.maybeSyncDockBarBackup(root.dockBarConfig)
        }
        if (!diag.configSymlink) {
          Qt.callLater(root.maybeSeedSettingsWidget)
          Qt.callLater(root.scheduleMergedDockSync)
        }
      }
    }
  }

  SafeFileWriter {
    id: dockBarConfigWriter
    targetPath: root.dockBarConfigPath
    onSymlinkRejected: {
      root.dockBarConfigSymlink = true
    }
  }

  SafeFileWriter {
    id: dockBarBackupWriter
    targetPath: root.dockBarBackupPath
    onSymlinkRejected: {
      root.dockBarBackupSymlink = true
      root.lastSyncedBackupText = ""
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
      if (!root.barWasActive || !root.dockBarConfigLoaded || root.dockBarConfigLoadFailed || !root.dockEnabled) return
      var targetPath = root.omarchyConfigDir + "/shell.json"
      if (shellConfigSnapshotFile.path !== targetPath) {
        shellConfigSnapshotFile.path = targetPath
      } else {
        shellConfigSnapshotFile.reload()
      }
    }
  }

  function scheduleMergedDockSync() {
    if (root.dockActivationSynced || !root.dockBarConfigLoaded || root.dockBarConfigLoadFailed || !root.barWasActive) return
    if (!root.dockEnabled) {
      root.dockActivationSynced = true
      return
    }
    mergedDockSyncTimer.restart()
  }

  function syncMergedDockFromShellJson(raw) {
    if (root.dockActivationSynced || !root.dockBarConfigLoaded || root.dockBarConfigLoadFailed || !root.barWasActive || !root.dockEnabled) return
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
          root.persistDockBarConfig(root.dockBarConfig)
        }
        return
      }
      root.dockOwnershipMigrationNeeded = false
      var nextCfg = ConfigStore.withPatch(root.dockBarConfig, {
        standaloneDockVisibility: curVis,
        standaloneDockManaged: true
      })
      if (root.persistDockBarConfig(nextCfg)) {
        Util.execArgv(["omarchy-dock", "visibility", "off"])
      }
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

  function maybeSyncDockBarBackup(cfg) {
    if (!root.studioStorageReady || root.dockBarBackupSymlink || root.dockBarBackupBrokenLink) return
    const ser = ConfigStore.serializeResult(cfg)
    if (!ser.ok) return
    root.dockBarBackupCfg = ser.config
    if (ser.text === root.lastSyncedBackupText) return
    root.lastSyncedBackupText = ser.text
    dockBarBackupWriter.writeText(ser.text, false)
  }

  function persistDockBarConfig(nextCfg) {
    // Never overwrite an existing config file on disk while initial loading
    // or storage directory migration has not completed, after a read/parse
    // error, or when the target path is any symlink (live or broken); reject
    // oversized writes rather than dropping settings.
    if (!root.studioStorageReady || !root.dockBarConfigLoaded || root.dockBarConfigLoadFailed || root.dockBarConfigSymlink || root.dockBarConfigBrokenLink) return false
    const res = ConfigStore.serializeResult(nextCfg)
    if (!res.ok) return false
    root.dockBarConfig = res.config
    root.dockBarConfigSanitized = false
    dockBarConfigWriter.writeText(res.text, false)
    root.maybeSyncDockBarBackup(res.config)
    return true
  }

  function maybeSeedSettingsWidget() {
    if (root.settingsWidgetSeedAttempted || !root.studioStorageReady || !root.dockBarConfigLoaded || root.dockBarConfigLoadFailed || root.dockBarConfigSymlink || root.dockBarConfigBrokenLink) return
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
    root.persistDockBarConfig(nextCfg)
  }

  onShellChanged: Qt.callLater(root.maybeSeedSettingsWidget)

  FileView {
    id: dockBarBackupFile
    path: root.dockBarBackupPath
    blockLoading: true
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const rawText = String(text() || "")
      const res = ConfigStore.parseJsonResult(rawText)
      if (!res.ok) {
        root.dockBarBackupCfg = null
        return
      }
      root.dockBarBackupCfg = res.config
      root.lastSyncedBackupText = rawText
      if (root.dockBarConfigLoadFailed && !root.dockBarUsingBackup) {
        root.dockBarConfig = res.config
        root.dockBarUsingBackup = true
      }
    }
    onLoadFailed: {
      root.dockBarBackupCfg = null
    }
  }

  FileView {
    id: dockBarConfigFile
    path: root.dockBarConfigPath
    blockLoading: true
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      const rawText = String(text() || "")
      const res = ConfigStore.parseJsonResult(rawText)
      if (!res.ok) {
        // Preserve the existing file on disk when parsing fails (malformed,
        // empty/truncated, or oversized JSON): keep running in-memory from
        // the last-known-good config or .bak backup without overwriting the
        // broken main file.
        root.dockBarConfigLoadFailed = true
        if (!root.dockBarConfigLoaded) {
          if (root.dockBarBackupCfg !== null) {
            root.dockBarConfig = root.dockBarBackupCfg
            root.dockBarUsingBackup = true
          } else {
            root.dockBarConfig = ConfigStore.defaults()
            root.dockBarUsingBackup = false
          }
          root.dockBarConfigLoaded = true
        } else {
          root.dockBarUsingBackup = true
        }
        return
      }
      root.dockBarConfigBrokenLink = false
      root.dockBarConfigLoadFailed = false
      root.dockBarUsingBackup = false
      root.dockBarConfigSanitized = res.sanitized
      const parsed = res.raw
      if (parsed.showSettingsButton === false) {
        root.legacyHideSettingsButton = true
      }
      root.dockOwnershipMigrationNeeded = (parsed.standaloneDockManaged === undefined)
      root.dockBarConfig = res.config
      root.dockBarConfigLoaded = true
      // Keep the previous clean .bak untouched if manual edits required
      // sanitization or if config.json is a symlink.
      if (!res.sanitized && !root.dockBarConfigSymlink) {
        root.maybeSyncDockBarBackup(res.config)
      }
      if (!root.dockBarConfigSymlink) {
        Qt.callLater(root.maybeSeedSettingsWidget)
        Qt.callLater(root.scheduleMergedDockSync)
      }
    }
    onLoadFailed: function(error) {
      const isMissing = (error === FileViewError.FileNotFound) && !root.dockBarConfigBrokenLink
      if (!isMissing) {
        // Existing file could not be read (permission/IO error): preserve it
        // on disk and run from last-known-good backup/memory until fixed.
        root.dockBarConfigLoadFailed = true
        if (!root.dockBarConfigLoaded) {
          if (root.dockBarBackupCfg !== null) {
            root.dockBarConfig = root.dockBarBackupCfg
            root.dockBarUsingBackup = true
          } else {
            root.dockBarConfig = ConfigStore.defaults()
            root.dockBarUsingBackup = false
          }
          root.dockBarConfigLoaded = true
        } else {
          root.dockBarUsingBackup = true
        }
        return
      }
      // Wait for one-time directory creation & legacy migration before
      // treating a missing new path as a fresh installation.
      if (!root.studioStorageReady) return
      root.dockBarConfigBrokenLink = false
      root.dockBarConfigLoadFailed = false
      root.dockBarUsingBackup = false
      root.dockBarConfigSanitized = false
      root.dockBarConfig = ConfigStore.defaults()
      root.dockBarConfigLoaded = true
      Qt.callLater(root.maybeSeedSettingsWidget)
      Qt.callLater(root.scheduleMergedDockSync)
    }
    onFileChanged: reload()
  }

  // Watch the Studio config folder so first-time creation or external
  // replacements of config.json hot-reload immediately.
  FileView {
    id: studioDirWatcher
    path: ""
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: {
      if (root.dockBarConfigSymlink || root.dockBarConfigBrokenLink || root.dockBarBackupSymlink || root.dockBarBackupBrokenLink) {
        root.runStudioStorageInit()
      } else {
        dockBarConfigFile.reload()
      }
    }
  }

  function openSettings(islandId) {
    var payload = islandId ? JSON.stringify({ island: String(islandId) }) : "{}"
    if (root.shell && typeof root.shell.toggle === "function") {
      root.shell.toggle(ConfigStore.PLUGIN_ID, payload)
    } else {
      Util.execArgv(["omarchy-shell", "shell", "toggle", ConfigStore.PLUGIN_ID])
    }
  }

  function saveDesktopAppsOrder(orderIds) {
    var nextCfg = ConfigStore.withPatch(root.dockBarConfig, {
      desktopAppsOrder: Array.isArray(orderIds) ? orderIds : []
    })
    root.persistDockBarConfig(nextCfg)
  }

  function setSyncedHover(screenName, revealed) {
    var key = String(screenName || "")
    if (!key) return
    var cur = !!syncedHoverScreens[key]
    if (cur === !!revealed) return
    var next = ({})
    for (var k in syncedHoverScreens) next[k] = syncedHoverScreens[k]
    next[key] = !!revealed
    syncedHoverScreens = next
  }

  function isSyncedHovered(screenName) {
    return !!syncedHoverScreens[String(screenName || "")]
  }

  readonly property real referenceScreenWidth: Quickshell.screens.length > 0 && Quickshell.screens[0].width > 0 ? Quickshell.screens[0].width : 1920
  readonly property real referenceScreenHeight: Quickshell.screens.length > 0 && Quickshell.screens[0].height > 0 ? Quickshell.screens[0].height : 1080
  function screenWidthOf(scr) { return scr && scr.width > 0 ? scr.width : root.referenceScreenWidth }
  function screenHeightOf(scr) { return scr && scr.height > 0 ? scr.height : root.referenceScreenHeight }
  function baseThicknessForCfg(cfg, scr) {
    return ConfigStore.resolveThicknessPx(cfg, screenWidthOf(scr), screenHeightOf(scr), Style.space(18))
  }
  function anchoredEdgeForCfg(cfg, pos, scr) {
    return ConfigStore.resolveAnchoredEdge(
      cfg, pos, screenWidthOf(scr), screenHeightOf(scr), baseThicknessForCfg(cfg, scr)
    )
  }
  function offsetsForCfg(cfg, scr) { return ConfigStore.resolveOffsetsPx(cfg, screenWidthOf(scr), screenHeightOf(scr)) }
  function thicknessForCfg(cfg, pos, scr) {
    var base = baseThicknessForCfg(cfg, scr)
    var isVert = pos === "left" || pos === "right"
    if (isVert || !scr) return base
    var edge = anchoredEdgeForCfg(cfg, pos, scr).edge
    return Math.max(base, BarModel.notchFloor(root.displayCutouts, edge, scr.name, scr.width, scr.height, scr.devicePixelRatio, root.panelModeFor(scr), Style.bar.notchHeight))
  }
  function baseThicknessFor(scr) { return baseThicknessForCfg(mainIslandCfg, scr) }
  function anchoredEdgeFor(scr) { return anchoredEdgeForCfg(mainIslandCfg, configuredPosition, scr) }
  function offsetsFor(scr) { return offsetsForCfg(mainIslandCfg, scr) }
  function floatEdgeMarginFor(scr) {
    return anchoredEdgeFor(scr).margin
  }
  function reserveInnerMarginForCfg(cfg, pos, scr) {
    var o = offsetsForCfg(cfg, scr)
    var eff = anchoredEdgeForCfg(cfg, pos, scr).edge
    return eff === "top" ? o.bottom
      : (eff === "bottom" ? o.top
        : (eff === "left" ? o.right : o.left))
  }
  function reserveInnerMarginFor(scr) { return reserveInnerMarginForCfg(mainIslandCfg, configuredPosition, scr) }

  readonly property int barSize: ConfigStore.resolveThicknessPx(mainIslandCfg, referenceScreenWidth, referenceScreenHeight, Style.space(18))
  readonly property int floatEdgeMargin: floatEdgeMarginFor(null)
  readonly property bool reserveSpace: mainIslandCfg.reserveSpace === true
  readonly property bool slideAnimationEnabled: mainIslandCfg.slideAnimation !== false
  readonly property string slideDirection: ConfigStore.resolveSlideDirection(mainIslandCfg, position)
  readonly property int slideAnimationDuration: Math.max(0, Math.round(Number(mainIslandCfg.slideDuration !== undefined ? mainIslandCfg.slideDuration : 200)))
  readonly property bool fadeOnHide: mainIslandCfg.fadeOnHide !== false
  readonly property string visibilityMode: String(dockBarConfig.visibilityMode || "manual")
  readonly property real autoHideDelaySec: Number(dockBarConfig.autoHideDelay !== undefined ? dockBarConfig.autoHideDelay : 2.0)
  readonly property int autoHideDelayMs: Math.max(0, Math.round(autoHideDelaySec * 1000))
  readonly property bool hoverRevealMode: visibilityMode === "hover"
  readonly property bool timedToggleMode: visibilityMode === "timed"
  readonly property bool dockEnabled: dockBarConfig.dockEnabled === true
  readonly property string dockSection: String(dockBarConfig.dockSection || "left")
  readonly property real dockIconScale: Number(mainIslandCfg.dockIconScale !== undefined ? mainIslandCfg.dockIconScale : 0.62)
  readonly property real dockIconGapPercent: Number(mainIslandCfg.dockIconGapPercent !== undefined ? mainIslandCfg.dockIconGapPercent : 35)
  readonly property bool dockShowRunning: dockBarConfig.dockShowRunning !== false
  readonly property bool dockShowAppsButton: dockBarConfig.dockShowAppsButton !== false
  readonly property bool searchEnabled: dockBarConfig.searchEnabled === true
  readonly property string searchSection: String(dockBarConfig.searchSection || "centerEnd")
  readonly property string searchIslandId: String(dockBarConfig.searchIslandId || "main")
  readonly property bool searchFilesEnabled: dockBarConfig.searchFilesEnabled !== false
  readonly property bool searchFilesShowHidden: dockBarConfig.searchFilesShowHidden === true
  readonly property bool centeredFixedMode: String(mainIslandCfg.lengthMode || "auto") !== "auto"
  readonly property string barAlignment: String(mainIslandCfg.barAlignment || "center")
  readonly property string cornerTopLeft: ConfigStore.normalizeCornerMode(mainIslandCfg.cornerTopLeft, mainIslandCfg.unroundedCornerStyle, "in")
  readonly property string cornerTopRight: ConfigStore.normalizeCornerMode(mainIslandCfg.cornerTopRight, mainIslandCfg.unroundedCornerStyle, "in")
  readonly property string cornerBottomLeft: ConfigStore.normalizeCornerMode(mainIslandCfg.cornerBottomLeft, mainIslandCfg.unroundedCornerStyle, "in")
  readonly property string cornerBottomRight: ConfigStore.normalizeCornerMode(mainIslandCfg.cornerBottomRight, mainIslandCfg.unroundedCornerStyle, "in")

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
  readonly property var connectedScreenList: {
    var out = []
    var list = Quickshell.screens
    for (var i = 0; i < list.length; i++) {
      var s = list[i]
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

  readonly property var screenBarSizes: {
    var sizes = ({})
    var screens = Quickshell.screens
    var meta = root.connectedScreenList
    var mainDisplays = root.dockBarConfig ? root.dockBarConfig.mainDisplays : []
    for (var i = 0; i < screens.length; i++) {
      var scr = screens[i]
      if (!scr || !scr.name) continue
      sizes[scr.name] = ConfigStore.islandVisibleOnScreen(mainDisplays, scr.name, meta)
        ? (root.thicknessFor(scr) + root.floatEdgeMarginFor(scr))
        : 0
    }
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
  readonly property var stableWidgetMap: ConfigStore.buildStableWidgetMap(layoutWidgets.sections, layoutWidgets.entries, entryId)
  readonly property var mainLayoutSections: ConfigStore.filterSectionsForMain(layoutWidgets.sections, dockBarConfig, stableWidgetMap)
  readonly property var allDragSections: {
    var out = {
      left: mainLayoutSections.left,
      centerBegin: mainLayoutSections.centerBegin,
      center: mainLayoutSections.center,
      centerEnd: mainLayoutSections.centerEnd,
      right: mainLayoutSections.right,
      tray: mainLayoutSections.tray
    }
    var list = extraIslands
    for (var i = 0; i < list.length; i++) {
      var isl = list[i]
      if (isl && isl.id) {
        out["island:" + isl.id] = ConfigStore.islandWidgetKeys(dockBarConfig, isl.id, layoutWidgets.entries, stableWidgetMap)
      }
    }
    return out
  }

  function stableWidgetIdForKey(widgetKey) {
    var k = String(widgetKey || "")
    if (!k) return ""
    if (stableWidgetMap && stableWidgetMap.byKey && stableWidgetMap.byKey[k]) return stableWidgetMap.byKey[k]
    var entry = layoutWidgets && layoutWidgets.entries ? layoutWidgets.entries[k] : null
    return entryId(entry) || k.replace(/#\d+$/, "")
  }

  function extraIslandKeys(islandId) {
    return ConfigStore.islandWidgetKeys(dockBarConfig, islandId, layoutWidgets.entries, stableWidgetMap)
  }

  function findShellLocation(widgetKey) {
    var sections = layoutWidgets.sections || {}
    var names = BarModel.sections
    for (var i = 0; i < names.length; i++) {
      var arr = sections[names[i]] || []
      var idx = arr.indexOf(widgetKey)
      if (idx !== -1) return { region: names[i], index: idx }
    }
    return null
  }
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
    root.runStudioStorageInit()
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
    var screenPoint = windowScreenPoint(scenePoint, sourceWindow)
    var bestPanel = null
    var bestDist = Infinity
    var screenPanels = root.allPanels()
    for (var p = 0; p < screenPanels.length; p++) {
      var candidatePanel = screenPanels[p]
      if (!candidatePanel || !candidatePanel.visible || candidatePanel.barSurfaceHidden || candidatePanel.underFullscreen) continue
      if (barDragScreen && !root.sameScreen(candidatePanel.screen, barDragScreen)) continue
      var rect = panelStripScreenRect(candidatePanel)
      if (!rect) continue
      var dist = BarModel.dragDistanceOutside({ x: screenPoint.x - rect.x, y: screenPoint.y - rect.y }, rect.width, rect.height)
      if (dist < bestDist) {
        bestDist = dist
        bestPanel = candidatePanel
      }
    }

    var catchRadius = Style.space(20)
    if (!bestPanel || bestDist > catchRadius) {
      barDragTargetPanel = null
      barDragTargetIslandId = ""
      return null
    }

    barDragTargetPanel = bestPanel
    barDragTargetIslandId = bestPanel.islandId
    var targetPt = screenToPanelPoint(screenPoint, bestPanel)
    var targetVert = bestPanel.islandVertical

    // The tray cannot go into its own drawer.
    var intoTraySection = !sourceSlot || !sourceSlot.hostsTraySection
    var traySlot = null
    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.visible || slot.widgetWidth <= 0 || slot.widgetHeight <= 0) continue
      if (!root.sameWindow(root.slotWindow(slot), bestPanel)) continue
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

    var drawer = BarModel.traySectionDropTarget(candidates, root.traySectionDropRect(traySlot, bestPanel), targetPt, targetVert, sourceSlot)
    if (drawer) return drawer
    var onBar = candidates.filter(function(row) { return row.region !== "tray" })
    if (!bestPanel.isMainIsland) {
      var islandRegion = "island:" + bestPanel.islandId
      if (onBar.length === 0) return { region: islandRegion, after: true }
      return BarModel.nearestDropTarget(onBar, targetPt, targetVert) || { region: islandRegion, after: true }
    }
    var box = root.centerBoxFor(bestPanel)
    return BarModel.centerDropTarget(onBar, root.centerBoxDropRect(box), targetPt, targetVert, sourceSlot)
  }

  // Where a drop lands in the tray's drawer section on a bar surface, in
  // scene coordinates: the section, any room a drag has opened there
  // included, reaching past it by half the bar's thickness either way, short
  // of the tray's own ends (BarModel.sectionDropZone).
  function traySectionDropRect(slot, window) {
    var shown = slot ? slot.traySectionNow() : null
    var panel = panelForWindow(window)
    if (!shown || !window || !window.contentItem) return null
    try {
      var area = slot.widgetRoom
      var origin = area.mapToItem(null, shown.x, shown.y)
      var section = { x: origin.x, y: origin.y, width: shown.width, height: shown.height }
      var corner = area.mapToItem(null, 0, 0)
      var tray = { x: corner.x, y: corner.y, width: area.width, height: area.height }
      var reach = panel ? panel.thickness : thicknessFor(window.screen)
      var isVert = panel ? panel.islandVertical : root.vertical
      return BarModel.sectionDropZone(section, reach, isVert, tray)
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
    barDragWindow = root.slotWindow(sourceSlot) || targetWindow(sourceSlot.activeItem) || targetWindow(sourceSlot)
    barDragScreen = barDragWindow ? barDragWindow.screen : null
    var sourcePanel = panelForWindow(barDragWindow)
    barDragTargetPanel = sourcePanel
    barDragTargetIslandId = sourcePanel ? sourcePanel.islandId : "main"
    barDragOffsetX = pressX
    barDragOffsetY = pressY
    captureBarDragGhost(sourceSlot)
    var sourceVert = sourcePanel ? sourcePanel.islandVertical : root.vertical
    barDragExtent = Math.ceil(sourceVert ? sourceSlot.widgetHeight : sourceSlot.widgetWidth)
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
    var sourcePanel = panelForWindow(barDragWindow)
    var sourceVert = sourcePanel ? sourcePanel.islandVertical : root.vertical
    var extent = Math.ceil(sourceVert ? slot.widgetHeight : slot.widgetWidth)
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
    var sections = root.allDragSections
    barDragKeys = JSON.stringify(sections)
    barDragRoom = BarModel.dropRoom(null, { key: sourceSlot.widgetKey, region: sourceSlot.region }, sections, drawnKeysOnScreen(barDragScreen))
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
    var sections = root.allDragSections
    var next = BarModel.dropRoom(drop, { key: source.widgetKey, region: source.region }, sections, drawnKeysOnScreen(barDragScreen))
    var last = barDragRoom
    barDragRoom = next
    // A widget showing itself just before the dragged one moves where home is.
    if (next.home) barDragHome = dragShareKey(next)
    if (!next || (last && dragShareKey(last) === dragShareKey(next))) return
    fadeDragRoom(0)
    roomFader.start()
  }

  // The keys of the widgets drawn across all bar islands on a screen.
  function drawnKeysOnScreen(screen) {
    var drawn = {}
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.visible || slot.widgetWidth <= 0 || slot.widgetHeight <= 0) continue
      var win = slotWindow(slot)
      if (!screen || (win && sameScreen(win.screen, screen))) drawn[slot.widgetKey] = true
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
  // widget, while it is dragged on the same monitor: each place holding some
  // of the room except the dragged widget's own home slot.
  function sectionSpacers(region, window) {
    if (!barDragSource || !barDragPlaces || !window || !sameScreen(barDragScreen, window.screen)) return []
    var panel = panelForWindow(window)
    if (panel) {
      if (region.indexOf("island:") === 0) {
        if (panel.islandId !== region.slice(7)) return []
      } else if (region !== "tray" && !panel.isMainIsland) {
        return []
      }
    }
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

  // Where a released widget lands: the room its drop opened (potentially on
  // another island on the same screen), an empty target island's strip, or
  // its own room when it goes back where it was.
  function dropLandingItem(sourceSlot, room) {
    if (!sourceSlot) return null
    if (!room || room.home) return sourceSlot.widgetRoom
    for (var i = 0; i < dragSpacers.length; i++) {
      var spacer = dragSpacers[i]
      if (spacer && spacer.region === room.region && spacer.place === room.index
          && spacer.window && sameScreen(spacer.window.screen, barDragScreen)) return spacer
    }
    if (room.region && room.region.indexOf("island:") === 0) {
      var targetPanel = panelForScreenAndIsland(barDragScreen, room.region.slice(7))
      if (targetPanel && targetPanel.stripItem) return targetPanel.stripItem
    }
    return null
  }

  // Where letting go of the dragged widget now would move its entry.
  // Null when it would go back where it was.
  function dragMove() {
    var room = barDragRoom
    var source = barDragSource
    if (!room || room.home || !source) return null
    var sections = root.allDragSections
    var toList = sections[room.region] || []
    var fromList = sections[source.region] || []
    var beforeKey = room.index >= 0 && room.index < toList.length ? toList[room.index] : ""
    return {
      key: source.widgetKey,
      from: { region: source.region, index: fromList.indexOf(source.widgetKey), id: entryId(source.entry) },
      to: { region: room.region, index: room.index < toList.length ? room.index : -1, beforeKey: beforeKey },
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
  // ends up even while the room is still moving there.
  onBarSettleProgressChanged: {
    var settle = barSettle
    if (!settle) return
    var landing = dropLandingItem(settle.source, settle.room)
    if (!landing) return
    var center = null
    try {
      var landingWin = targetWindow(landing) || barDragWindow
      center = windowScreenPoint(landing.mapToItem(null, landing.width / 2, landing.height / 2), landingWin)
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

  // Writes where a dragged widget landed, handling both same-bar section
  // moves (shell.json) and cross-island assignments (omarchy-studio/config.json).
  function landBarDrag(move) {
    clearBarDrag()
    if (!move || JSON.stringify(root.allDragSections) !== move.keys) return
    var fromIsIsland = move.from.region.indexOf("island:") === 0
    var toIsIsland = move.to.region.indexOf("island:") === 0
    var stableKey = root.stableWidgetIdForKey(move.key)

    if (toIsIsland) {
      var targetIslandId = move.to.region.slice(7)
      var targetIdx = move.to.index
      if (move.from.region === move.to.region && targetIdx >= 0 && move.from.index >= 0 && move.from.index < targetIdx) {
        targetIdx = targetIdx - 1
      }
      var nextAssigned = ConfigStore.assignWidgetToIsland(root.dockBarConfig, stableKey, targetIslandId, targetIdx)
      if (!ConfigStore.serializeResult(nextAssigned).ok) return
      // Pulling a widget directly out of the tray drawer onto an extra island
      // must also move it out of shell.json's `tray` section.
      if (move.from.region === "tray") {
        var trayLoc = findShellLocation(move.key)
        if (trayLoc) {
          var shellExp = JSON.parse(JSON.stringify(layoutWidgets.sections))
          shellExp[trayLoc.region].splice(trayLoc.index, 1)
          shellExp.right.push(move.key)
          writeLayout(shellExp, function(config) {
            BarModel.moveEntry(config, {
              from: { region: trayLoc.region, index: trayLoc.index, id: move.from.id },
              to: { region: "right", index: -1 }
            }, function(entry) { return Util.normalizeLayoutEntry(entry) })
          })
        }
      }
      root.persistDockBarConfig(nextAssigned)
      return
    }

    if (fromIsIsland) {
      // Returning a widget from an extra island back to Main (or into tray).
      var nextUnassigned = ConfigStore.assignWidgetToIsland(root.dockBarConfig, stableKey, "main")
      root.persistDockBarConfig(nextUnassigned)
    }

    var shellFrom = findShellLocation(move.key)
    if (!shellFrom) return
    var shellSections = JSON.parse(JSON.stringify(layoutWidgets.sections))
    var into = shellSections[move.to.region] || []
    var shellToIndex = move.to.beforeKey ? into.indexOf(move.to.beforeKey) : -1
    if (shellFrom.region === move.to.region && shellToIndex === shellFrom.index) return
    var moved = shellSections[shellFrom.region].splice(shellFrom.index, 1)[0]
    var insertAt = move.to.beforeKey ? shellSections[move.to.region].indexOf(move.to.beforeKey) : -1
    shellSections[move.to.region].splice(insertAt >= 0 ? insertAt : shellSections[move.to.region].length, 0, moved)
    writeLayout(shellSections, function(config) {
      BarModel.moveEntry(config, {
        from: { region: shellFrom.region, index: shellFrom.index, id: move.from.id },
        to: { region: move.to.region, index: shellToIndex }
      }, function(entry) { return Util.normalizeLayoutEntry(entry) })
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

  // Shortest distance from the drag point to ANY visible island strip on the
  // active monitor, so dragging across empty desktop between islands only
  // commits removal if released far from every island.
  function moduleRemoveDistance(screenPoint) {
    var screen = barDragScreen
    if (!screen) return 0
    var list = root.allPanels()
    var best = Infinity
    for (var i = 0; i < list.length; i++) {
      var panel = list[i]
      if (!panel || !panel.visible || panel.barSurfaceHidden || panel.underFullscreen) continue
      if (!root.sameScreen(panel.screen, screen)) continue
      var rect = panelStripScreenRect(panel)
      if (!rect) continue
      var d = BarModel.dragDistanceOutside({ x: screenPoint.x - rect.x, y: screenPoint.y - rect.y }, rect.width, rect.height)
      if (d < best) best = d
    }
    if (isFinite(best)) return best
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

  // Writes a removed widget out of the layout (and any extra island that held
  // it). Every other widget keeps its instance through the write.
  function commitBarRemoval() {
    var removal = barRemoval
    barRemoval = null
    if (!removal) return
    if (ConfigStore.ownerIslandOfWidget(root.dockBarConfig, removal.key, root.stableWidgetMap) !== "main") {
      var stableKey = root.stableWidgetIdForKey(removal.key)
      var cleaned = ConfigStore.assignWidgetToIsland(root.dockBarConfig, stableKey, "main")
      cleaned = ConfigStore.assignWidgetToIsland(cleaned, removal.key, "main")
      root.persistDockBarConfig(cleaned)
    }
    var loc = findShellLocation(removal.key)
    if (!loc) return
    var expected = JSON.parse(JSON.stringify(layoutWidgets.sections))
    var list = expected[loc.region] || []
    list.splice(loc.index, 1)
    writeLayout(expected, function(config) {
      BarModel.removeEntry(config, { region: loc.region, index: loc.index, id: removal.id }, function(entry) { return Util.normalizeLayoutEntry(entry) })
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
    var list = allPanels()
    if (list.length === 0) return true
    return list.every(panel => panel.presented) &&
      (layoutWidgets.keys.length === 0 ||
        moduleSlots.some(slot => slot && slot.visible && slot.widgetWidth > 0 && slot.widgetHeight > 0))
  }

  function toggleAppGrid() {
    if (barSearchOverlay.opened) barSearchOverlay.close()
    barAppGrid.toggle()
  }

  readonly property bool searchOverlayOpened: barSearchOverlay.opened
  readonly property bool appGridOpened: barAppGrid.opened
  readonly property string searchOverlayAnchorScreen: barSearchOverlay.activeAnchorScreenName
  readonly property string searchOverlayQuery: barSearchOverlay.opened ? barSearchOverlay.queryText : ""
  readonly property string searchOverlaySelectedAppId: barSearchOverlay.selectedAppId

  function toggleSearchOverlay(targetScreen) {
    if (barAppGrid.opened) barAppGrid.close()
    if (barSearchOverlay.opened) {
      desktopAppScreen.clearAllPersistedFilters()
      barSearchOverlay.close()
      return
    }
    var gridCtx = desktopAppScreen.activeGridSearchContext(targetScreen || null)
    if (gridCtx && gridCtx.anchor) {
      barSearchOverlay.open(gridCtx.anchor, gridCtx.initialQuery || "")
    } else {
      barSearchOverlay.open(null, "")
    }
  }

  function openSearchOverlayAt(anchor, initialQuery) {
    if (barAppGrid.opened) barAppGrid.close()
    barSearchOverlay.open(anchor, initialQuery)
  }

  function appendSearchOverlayInput(chunk) {
    barSearchOverlay.appendPendingInput(chunk)
  }

  function backspaceSearchOverlayInput() {
    barSearchOverlay.backspacePendingInput()
  }

  function handleSearchBackdropClick(screen, x, y, button, query) {
    return desktopAppScreen.handleBackdropClick(screen, x, y, button, query)
  }

  function clearGridSearchQuery() {
    desktopAppScreen.clearAllPersistedFilters()
  }

  function toggleDesktopApps() {
    if (!root.dockBarConfig) return
    if (root.dockBarConfig.desktopAppsShortcutMode === "timed") {
      if (!root.dockBarConfig.desktopAppsEnabled) {
        var enableCfg = ConfigStore.withPatch(root.dockBarConfig, {
          desktopAppsEnabled: true
        })
        if (!root.persistDockBarConfig(enableCfg)) return
        root.desktopAppsTimedVisible = true
        root.syncDesktopAppsTimedHideTimer()
        return
      }
      var nextShown = !root.desktopAppsTimedVisible
      root.desktopAppsTimedVisible = nextShown
      if (!nextShown) {
        desktopAppsTimedHideTimer.stop()
        desktopAppScreen.clearAllPersistedFilters()
        if (barSearchOverlay.opened && barSearchOverlay.anchoredToGrid) {
          barSearchOverlay.close()
        }
      } else {
        root.syncDesktopAppsTimedHideTimer()
      }
      return
    }
    var nextEnabled = !root.dockBarConfig.desktopAppsEnabled
    var nextCfg = ConfigStore.withPatch(root.dockBarConfig, {
      desktopAppsEnabled: nextEnabled
    })
    if (!root.persistDockBarConfig(nextCfg)) return
    if (!nextEnabled) {
      desktopAppScreen.clearAllPersistedFilters()
      if (barSearchOverlay.opened && barSearchOverlay.anchoredToGrid) {
        barSearchOverlay.close()
      }
    }
  }

  function previewIsland(islandId) {
    var targetSpec = String(islandId || "").trim()
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      if (!targetSpec || ConfigStore.matchesIslandTarget(targetSpec, p.islandId)) {
        p.triggerPreviewHide()
      }
    }
  }

  function toggleIsland(islandId) {
    var targetId = String(islandId || "")
    if (!targetId || targetId === "all") {
      Util.execArgv(["omarchy", "toggle", "bar"])
      return
    }
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (p && p.islandId === targetId) p.toggleManualVisibility()
    }
  }

  function maybePersistBarOffAfterTimedHide() {
    if (root.barHidden) return
    var list = allPanels()
    var hasTimed = false
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      if (p.islandVisibilityMode === "manual") return
      if (p.islandTimedToggleMode) {
        hasTimed = true
        if (!p.barSurfaceHidden) return
      }
    }
    if (hasTimed) {
      Util.execArgv(["omarchy", "toggle", "bar", "on"])
    }
  }

  property string highlightedIslandId: ""

  function highlightIsland(islandId) {
    root.highlightedIslandId = String(islandId || "").trim()
  }

  ShellIpc {
    target: ConfigStore.PLUGIN_ID

    function apps(): void {
      root.toggleAppGrid()
    }

    function search(): void {
      root.toggleSearchOverlay()
    }

    function toggleDesktopApps(): void {
      root.toggleDesktopApps()
    }

    function previewIsland(islandId: string): void {
      root.previewIsland(islandId)
    }

    function toggleIsland(islandId: string): void {
      root.toggleIsland(islandId)
    }

    function highlightIsland(islandId: string): void {
      root.highlightIsland(islandId)
    }
  }

  function screenByName(name) {
    var target = String(name || "")
    var list = Quickshell.screens
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].name === target) return list[i]
    }
    return list.length > 0 ? list[0] : null
  }

  // Strict monitor lookup with no fallback to Quickshell.screens[0], ensuring
  // display-targeted surfaces (like DesktopAppScreen) never spill onto another
  // monitor during hot-unplug transitions.
  function exactScreenByName(name) {
    var target = String(name || "")
    if (!target) return null
    var list = Quickshell.screens
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].name === target) return list[i]
    }
    return null
  }

  function allPanels() {
    var out = []
    var mainList = panels ? panels.instances : []
    for (var i = 0; i < mainList.length; i++) {
      if (mainList[i]) out.push(mainList[i])
    }
    var extraList = extraPanels ? extraPanels.instances : []
    for (var j = 0; j < extraList.length; j++) {
      if (extraList[j]) out.push(extraList[j])
    }
    return out
  }

  function panelForScreenAndIsland(screen, islandId) {
    var targetId = String(islandId || "main")
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].islandId === targetId && root.sameScreen(list[i].screen, screen)) return list[i]
    }
    return null
  }

  function primaryDock() {
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].islandId === root.dockIslandId && list[i].activeDockStrip) return list[i].activeDockStrip
    }
    for (var j = 0; j < list.length; j++) {
      if (list[j] && list[j].activeDockStrip) return list[j].activeDockStrip
    }
    return null
  }

  function panelForScreen(screen) {
    return panelForScreenAndIsland(screen, "main") || (panels.instances.length > 0 ? panels.instances[0] : null)
  }

  function moveExternalDrag(screen, x, y, screenWidth, screenHeight) {
    var target = root.panelForScreenAndIsland(screen, root.dockIslandId)
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      if (!list[i]) continue
      if (list[i] === target) list[i].moveExternalDrag(x, y, screenWidth, screenHeight)
      else list[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key, screenWidth, screenHeight) {
    var target = root.panelForScreenAndIsland(screen, root.dockIslandId)
    if (target) target.dropExternalDrag(x, y, key, screenWidth, screenHeight)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var list = allPanels()
    for (var i = 0; i < list.length; i++) {
      if (list[i]) list[i].endExternalDrag()
    }
  }

  onDockEnabledChanged: if (!dockEnabled) root.endExternalDrag()
  onAutoHideDelayMsChanged: if (root.timedHideShouldRun) globalTimedHideTimer.restart()

  // Global auto-hide coordinator for synced "Shortcut + Timer" panels. Pauses
  // whenever any synced timed panel is hovered or active, and starts a fresh
  // countdown the moment the pointer leaves. Islands with independent timed
  // modes or custom delays run their own per-island timers instead.
  readonly property bool timedHideShouldRun: {
    if (root.barHidden || barAppGrid.opened || barSearchOverlay.opened || root.activePopout !== null) return false
    var list = allPanels()
    var hasSyncedTimed = false
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p || !p.islandTimedToggleMode || p.islandIndependentTimed) continue
      hasSyncedTimed = true
      if (p.interactionBusy) return false
    }
    return hasSyncedTimed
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

  BarSearchOverlay {
    id: barSearchOverlay
    bar: root
    onAppLaunched: desktopAppScreen.noteExternalLaunch()
  }

  property bool desktopAppsTimedVisible: false
  readonly property string desktopAppsShortcutMode: dockBarConfig ? String(dockBarConfig.desktopAppsShortcutMode || "toggle") : "toggle"
  readonly property bool desktopAppsTimedMode: !!(dockBarConfig && dockBarConfig.desktopAppsEnabled && desktopAppsShortcutMode === "timed")
  readonly property int desktopAppsAutoHideDelayMs: Math.max(0, Math.round(Number(dockBarConfig && dockBarConfig.desktopAppsAutoHideDelay !== undefined ? dockBarConfig.desktopAppsAutoHideDelay : 5.0) * 1000))
  readonly property bool settingsPanelOpened: !!(root.shell && typeof root.shell.isOpen === "function" && root.shell.isOpen(ConfigStore.PLUGIN_ID))
  readonly property bool desktopAppsShown: !!(dockBarConfig && dockBarConfig.desktopAppsEnabled)
    && (!desktopAppsTimedMode || desktopAppsTimedVisible || settingsPanelOpened)
  readonly property bool desktopAppsHoldOpen: desktopAppScreen.interactiveHold
    || (barSearchOverlay.opened && barSearchOverlay.anchoredToGrid)
    || settingsPanelOpened
  readonly property bool desktopAppsTimedHideShouldRun: desktopAppsTimedMode
    && desktopAppsTimedVisible
    && !desktopAppsHoldOpen

  onDesktopAppsTimedModeChanged: {
    if (!desktopAppsTimedMode) {
      root.desktopAppsTimedVisible = false
      desktopAppsTimedHideTimer.stop()
    }
  }

  onDesktopAppsTimedHideShouldRunChanged: syncDesktopAppsTimedHideTimer()
  onDesktopAppsAutoHideDelayMsChanged: {
    if (root.desktopAppsTimedHideShouldRun) desktopAppsTimedHideTimer.restart()
  }

  function syncDesktopAppsTimedHideTimer() {
    if (!root.desktopAppsTimedHideShouldRun) {
      desktopAppsTimedHideTimer.stop()
    } else {
      desktopAppsTimedHideTimer.restart()
    }
  }

  function bumpDesktopAppsTimer() {
    if (root.desktopAppsTimedHideShouldRun) {
      desktopAppsTimedHideTimer.restart()
    }
  }

  Timer {
    id: desktopAppsTimedHideTimer
    interval: root.desktopAppsAutoHideDelayMs
    repeat: false
    onTriggered: {
      if (root.desktopAppsTimedHideShouldRun) {
        root.desktopAppsTimedVisible = false
        desktopAppScreen.clearAllPersistedFilters()
        if (barSearchOverlay.opened && barSearchOverlay.anchoredToGrid) {
          barSearchOverlay.close()
        }
      }
    }
  }

  DesktopAppScreen {
    id: desktopAppScreen
    bar: root
    onUserActivity: root.bumpDesktopAppsTimer()
  }

  readonly property string mainIslandPanelSignature: {
    var parts = []
    var screens = root.connectedScreenList
    var displays = root.dockBarConfig ? root.dockBarConfig.mainDisplays : []
    for (var i = 0; i < screens.length; i++) {
      if (ConfigStore.islandVisibleOnScreen(displays, screens[i].name, screens)) {
        parts.push(screens[i].name)
      }
    }
    return parts.join("\u0001")
  }
  readonly property var mainIslandPanelKeys: mainIslandPanelSignature.length > 0 ? mainIslandPanelSignature.split("\u0001") : []

  Variants {
    id: panels
    model: root.mainIslandPanelKeys

    delegate: Component {
      BarPanel {
        required property var modelData
        readonly property string targetScreenName: String(modelData || "")

        screen: root.screenByName(targetScreenName)
        islandId: "main"
      }
    }
  }

  readonly property string extraIslandPanelSignature: {
    var parts = []
    var screens = root.connectedScreenList
    var list = root.extraIslands
    for (var i = 0; i < screens.length; i++) {
      var scrName = screens[i].name
      for (var j = 0; j < list.length; j++) {
        var isl = list[j]
        if (!isl || !isl.id) continue
        if (ConfigStore.islandVisibleOnScreen(isl.displays, scrName, screens)) {
          parts.push(scrName + "\u0000" + isl.id)
        }
      }
    }
    return parts.join("\u0001")
  }
  readonly property var extraIslandPanelKeys: extraIslandPanelSignature.length > 0 ? extraIslandPanelSignature.split("\u0001") : []

  Variants {
    id: extraPanels
    model: root.extraIslandPanelKeys

    delegate: Component {
      BarPanel {
        required property var modelData
        readonly property string keyStr: String(modelData || "")
        readonly property int sepIdx: keyStr.indexOf("\u0000")
        readonly property string targetScreenName: sepIdx >= 0 ? keyStr.slice(0, sepIdx) : ""
        readonly property string targetIslandId: sepIdx >= 0 ? keyStr.slice(sepIdx + 1) : ""

        screen: root.screenByName(targetScreenName)
        islandId: targetIslandId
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

  Variants {
    model: Quickshell.screens

    delegate: Component {
      IslandHighlightPanel {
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

    property string islandId: "main"
    readonly property string panelScreenName: screen && screen.name ? String(screen.name) : ""
    readonly property bool isMainIsland: islandId === "main"
    readonly property var islandCfg: ConfigStore.resolveIslandConfig(root.dockBarConfig, islandId, root.configuredPosition)
    readonly property string islandConfiguredPosition: String(islandCfg.position || root.configuredPosition)
    readonly property var islandAnchoredEdge: root.anchoredEdgeForCfg(islandCfg, islandConfiguredPosition, screen)
    readonly property string islandPosition: islandAnchoredEdge.edge
    readonly property bool islandVertical: islandPosition === "left" || islandPosition === "right"
    readonly property string islandVisibilityMode: String(islandCfg.effectiveVisibilityMode || root.visibilityMode)
    readonly property int islandAutoHideDelayMs: Math.max(0, Math.round(Number(islandCfg.autoHideDelay !== undefined ? islandCfg.autoHideDelay : root.autoHideDelay) * 1000))
    readonly property bool islandAlwaysVisible: islandVisibilityMode === "always"
    readonly property bool islandHoverRevealMode: islandVisibilityMode === "hover"
    readonly property bool islandSyncedHover: islandHoverRevealMode && String(islandCfg.visibilityOverride || "inherit") === "inherit"
    readonly property bool islandIndependentHover: islandHoverRevealMode && String(islandCfg.visibilityOverride || "inherit") !== "inherit"
    readonly property bool islandTimedToggleMode: islandVisibilityMode === "timed"
    readonly property bool islandIndependentTimed: islandTimedToggleMode && (
      String(islandCfg.visibilityOverride || "inherit") !== "inherit"
      || !!(islandCfg.overriddenKeys && islandCfg.overriddenKeys.autoHideDelay)
    )
    // 3-state per-island shortcut override: "" (follow mode), "shown", or "hidden".
    property string islandManualOverride: ""
    property bool islandPreviewHidden: false
    property bool islandPreviewShown: false
    property bool islandTimedHidden: false
    readonly property bool islandSpotlightActive: ConfigStore.matchesIslandTarget(root.highlightedIslandId, islandId)
    readonly property real stripScreenX: (surfaceEdge === "right" && screen ? Math.max(0, screen.width - width) : 0) + barStrip.x
    readonly property real stripScreenY: (surfaceEdge === "bottom" && screen ? Math.max(0, screen.height - height) : 0) + barStrip.y
    readonly property real stripScreenW: Math.max(1, barStrip.width)
    readonly property real stripScreenH: Math.max(1, barStrip.height)
    readonly property bool islandReserveSpace: islandCfg.reserveSpace === true
    readonly property bool islandSlideAnimationEnabled: islandCfg.slideAnimation !== false
    readonly property string islandSlideDirection: ConfigStore.resolveSlideDirection(islandCfg, islandPosition)
    readonly property int islandSlideDuration: Math.max(0, Math.round(Number(islandCfg.slideDuration !== undefined ? islandCfg.slideDuration : 200)))
    readonly property bool islandFadeOnHide: islandCfg.fadeOnHide !== false
    readonly property string islandBarAlignment: String(islandCfg.barAlignment || "center")
    readonly property bool islandCenteredFixedMode: String(islandCfg.lengthMode || "auto") !== "auto"
    readonly property string islandCornerTopLeft: ConfigStore.normalizeCornerMode(islandCfg.cornerTopLeft, islandCfg.unroundedCornerStyle, "in")
    readonly property string islandCornerTopRight: ConfigStore.normalizeCornerMode(islandCfg.cornerTopRight, islandCfg.unroundedCornerStyle, "in")
    readonly property string islandCornerBottomLeft: ConfigStore.normalizeCornerMode(islandCfg.cornerBottomLeft, islandCfg.unroundedCornerStyle, "in")
    readonly property string islandCornerBottomRight: ConfigStore.normalizeCornerMode(islandCfg.cornerBottomRight, islandCfg.unroundedCornerStyle, "in")
    readonly property string islandBgHex: ConfigStore.normalizeHexColor(islandCfg.backgroundColor)
    readonly property bool islandHasCustomBgColor: islandBgHex !== ""
    readonly property real islandPillBgAlpha: ConfigStore.resolvePillBackgroundAlpha(islandCfg, root.transparent, root.glassy, root.background.a)
    readonly property color islandPillBgColor: root.islandPillBgColor(islandCfg)
    readonly property string islandBgImagePath: ConfigStore.resolveImageFilePath(islandCfg.backgroundImage, root.home)
    readonly property url islandBgImageUrl: islandBgImagePath !== "" ? ConfigStore.toFileUrl(islandBgImagePath) : ""
    readonly property bool islandHasBgImage: islandBgImagePath !== ""
    readonly property real islandBgImageOpacity: ConfigStore.resolvePillImageOpacity(islandCfg)
    readonly property string islandBgImageFit: String(islandCfg.backgroundImageFit || "cover")
    readonly property string islandBorderStyle: String(islandCfg.borderStyle || "none")
    readonly property string islandCustomBorderHex: ConfigStore.normalizeHexColor(islandCfg.borderColor)
    readonly property color islandEffectiveBorderColor: islandCustomBorderHex !== "" ? islandCustomBorderHex : Commons.Color.popups.border
    readonly property real islandBorderOpacity: ConfigStore.resolveBorderOpacity(islandCfg)
    readonly property color islandForegroundColor: root.islandResolvedForeground(islandCfg)
    readonly property int islandTextWeight: ConfigStore.normalizeTextWeight(islandCfg.textWeight, 600)
    readonly property real islandTextShadowAlpha: Math.max(0, Math.min(1, Number(islandCfg.textShadow || 0) / 100))
    readonly property color islandTextShadowColor: {
      if (islandTextShadowAlpha <= 0) return "transparent"
      var fg = islandForegroundColor
      var isLight = ConfigStore.rgbRelativeLuminance(fg.r, fg.g, fg.b) > 0.35
      return isLight
        ? Qt.rgba(0, 0, 0, islandTextShadowAlpha)
        : Qt.rgba(1, 1, 1, islandTextShadowAlpha)
    }
    readonly property bool islandHasDock: root.dockEnabled && root.dockIslandId === islandId
    readonly property bool islandHasSearch: root.searchEnabled && root.searchIslandId === islandId
    readonly property real islandDockIconScale: Number(islandCfg.dockIconScale !== undefined ? islandCfg.dockIconScale : 0.62)
    readonly property real islandDockIconGapPercent: Number(islandCfg.dockIconGapPercent !== undefined ? islandCfg.dockIconGapPercent : 35)
    readonly property var islandWidgetKeys: isMainIsland ? [] : root.extraIslandKeys(islandId)
    readonly property bool isEmptyExtraIsland: !isMainIsland && islandWidgetKeys.length === 0 && !islandHasDock && !islandHasSearch
    readonly property bool dropTargetActive: !!root.barDragSource && root.barDragTargetPanel === barWindow && !root.barDragRemoveArmed
    readonly property var backingWindow: barStrip.Window.window

    // Per-island bar host context so every widget (including first-party
    // Workspaces, Tray, Audio, Network, KeyboardPanel, PopupCard) sees THIS
    // island's edge, orientation, thickness, and icon color while sharing
    // popout coordination, tooltips, and shell commands with root.
    readonly property QtObject barContext: QtObject {
      readonly property var shell: root.shell
      readonly property string position: barWindow.islandPosition
      readonly property bool vertical: barWindow.islandVertical
      readonly property int barSize: barWindow.thickness
      readonly property bool barHidden: barWindow.barSurfaceHidden
      readonly property bool sessionLocked: root.sessionLocked
      readonly property bool transparent: root.transparent && barWindow.islandPillBgAlpha <= 0 && !barWindow.islandHasBgImage
      readonly property color foreground: barWindow.islandForegroundColor
      readonly property color barForeground: barWindow.islandForegroundColor
      readonly property color background: root.background
      readonly property color urgent: root.urgent
      readonly property string fontFamily: root.fontFamily
      readonly property bool foregroundAnimationEnabled: root.foregroundAnimationEnabled
      readonly property bool traySectionDragActive: root.traySectionDragActive
      readonly property bool traySectionPopoutOpen: root.traySectionPopoutOpen
      readonly property var activePopout: root.activePopout
      readonly property var clickTargets: root.clickTargets
      readonly property var layoutConfig: root.layoutConfig

      function barSizeFor(screenName) {
        var scr = screenName ? root.screenByName(screenName) : barWindow.screen
        if (scr) return root.thicknessForCfg(barWindow.islandCfg, barWindow.islandConfiguredPosition, scr)
          + root.anchoredEdgeForCfg(barWindow.islandCfg, barWindow.islandConfiguredPosition, scr).margin
        return barWindow.thickness + barWindow.floatEdgeMargin
      }
      function showTooltip(target, text) { root.showTooltip(target, text) }
      function hideTooltip(target) { root.hideTooltip(target) }
      function clearTooltip() { root.clearTooltip() }
      function toggleAppGrid() { root.toggleAppGrid() }
      function toggleSearchOverlay() { root.toggleSearchOverlay(barWindow.screen) }
      function openSettings(islandId) { root.openSettings(islandId !== undefined ? islandId : barWindow.islandId) }
      function registerClickTarget(target) { root.registerClickTarget(target) }
      function unregisterClickTarget(target) { root.unregisterClickTarget(target) }
      function requestPopout(owner) { root.requestPopout(owner) }
      function releasePopout(owner) { root.releasePopout(owner) }
      function notePopoutCard(card) { root.notePopoutCard(card) }
      function popoutCardFor(owner) { return root.popoutCardFor(owner) }
      function switchPanelFrom(owner, direction) { return root.switchPanelFrom(owner, direction) }
      function targetBelongsToWindow(target, win) { return root.targetBelongsToWindow(target, win) }
      function moduleWidgets(id) { return root.moduleWidgets(id) }
      function run(command) { root.run(command) }
    }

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
    // Hover-reveal state: synced hover islands coordinate per-monitor via
    // root.syncedHoverScreens; independent hover islands use local hoverRevealed.
    property bool hoverRevealed: false
    readonly property bool effectiveHoverRevealed: islandSyncedHover
      ? (hoverRevealed || root.isSyncedHovered(screen ? screen.name : ""))
      : hoverRevealed

    // Overlay mode by default so windows extend behind the floating pill;
    // optionally reserves exclusive space when `reserveSpace` is enabled in manual/always mode.
    readonly property bool barSurfaceHidden: (islandPreviewShown || islandSpotlightActive)
      ? false
      : (islandPreviewHidden
        ? true
        : (islandManualOverride === "hidden"
          ? true
          : (islandManualOverride === "shown"
            ? (islandTimedToggleMode && barWindow.islandTimedHidden)
            : (islandAlwaysVisible
              ? false
              : (islandHoverRevealMode
                ? ((islandIndependentHover ? false : root.barHidden) || !barWindow.effectiveHoverRevealed)
                : (islandTimedToggleMode
                  ? (root.barHidden || (islandIndependentTimed && barWindow.islandTimedHidden))
                  : root.barHidden))))))
    readonly property bool islandReservingNow: islandReserveSpace && !barSurfaceHidden
    readonly property int reservedZoneDepth: Math.max(
      1,
      Math.min(
        surfaceSpan + barWindow.reserveInnerMargin,
        Math.max(barWindow.thickness, Math.round((barWindow.islandVertical ? root.screenWidthOf(screen) : root.screenHeightOf(screen)) * 0.5))
      )
    )
    // Set exclusionMode and exclusiveZone in strict order because Quickshell's
    // setExclusiveZone(N >= 0) implicitly switches exclusionMode back to Normal.
    // Keeping this imperative prevents thickness/startup updates from re-enabling
    // reserved space when reserveSpace is off (e.g. after omarchy-restart-shell).
    exclusionMode: ExclusionMode.Ignore
    function syncExclusiveZone() {
      if (barWindow.islandReservingNow) {
        barWindow.exclusionMode = ExclusionMode.Normal
        barWindow.exclusiveZone = barWindow.reservedZoneDepth
      } else {
        barWindow.exclusiveZone = 0
        barWindow.exclusionMode = ExclusionMode.Ignore
      }
      barWindow.requestFrame()
    }
    onIslandReservingNowChanged: syncExclusiveZone()
    onReservedZoneDepthChanged: if (barWindow.islandReservingNow) syncExclusiveZone()
    onPresentedChanged: if (presented) syncExclusiveZone()

    readonly property Item stripItem: barStrip
    readonly property var activeDockStrip: barContentLoader.item ? barContentLoader.item.dockStrip : null
    readonly property bool dockDragging: !!(activeDockStrip && activeDockStrip.busy)
    property bool externalDragHover: false

    // sameWindow, not identity: the drag records the QsWindow interface of
    // the slot's window, which is not this PanelWindow object itself.
    readonly property bool dragActive: (root.barDragSource !== null && root.sameWindow(root.barDragWindow, barWindow)) ||
      (root.barMoveActive && root.sameWindow(root.barMoveWindow, barWindow)) ||
      dockDragging
    readonly property bool interactionBusy: dragActive || externalDragHover || barAppGrid.opened || barSearchOverlay.opened || root.activePopout !== null || barStripHover.hovered || (hoverSensorArmed && edgeHotzoneHover.hovered)

    Connections {
      target: barAppGrid
      function onOpenedChanged() {
        if (barAppGrid.opened && barWindow.islandHoverRevealMode && !root.barHidden) {
          barWindow.setHoverState(true)
        }
        barWindow.syncAutoHideTimers()
      }
    }

    Connections {
      target: barSearchOverlay
      function onOpenedChanged() {
        if (barSearchOverlay.opened && barWindow.islandHoverRevealMode && !root.barHidden) {
          barWindow.setHoverState(true)
        }
        barWindow.syncAutoHideTimers()
      }
    }

    function setHoverState(revealed) {
      barWindow.hoverRevealed = revealed
      if (barWindow.islandSyncedHover && barWindow.screen) {
        root.setSyncedHover(barWindow.screen.name, revealed)
      }
    }

    function moveExternalDrag(screenX, screenY, screenWidth, screenHeight) {
      var dock = barWindow.activeDockStrip
      if (!dock || !barWindow.islandHasDock || !barWindow.visible || barWindow.underFullscreen) {
        barWindow.endExternalDrag()
        return
      }
      var fullW = Number(screenWidth) > 0 ? Number(screenWidth) : (screen ? screen.width : barWindow.width)
      var fullH = Number(screenHeight) > 0 ? Number(screenHeight) : (screen ? screen.height : barWindow.height)
      var winX = barWindow.surfaceEdge === "right" ? Math.max(0, fullW - barWindow.width) : 0
      var winY = barWindow.surfaceEdge === "bottom" ? Math.max(0, fullH - barWindow.height) : 0
      var sOffX = barStrip.slideOffset ? barStrip.slideOffset.x : 0
      var sOffY = barStrip.slideOffset ? barStrip.slideOffset.y : 0

      var dockPos = dock.mapToItem(null, 0, 0)
      var localX = screenX - winX - (dockPos.x - sOffX)
      var localY = screenY - winY - (dockPos.y - sOffY)

      var stripPos = barStrip.mapToItem(null, 0, 0)
      var stripLocalX = screenX - winX - (stripPos.x - sOffX)
      var stripLocalY = screenY - winY - (stripPos.y - sOffY)

      var isVert = barWindow.islandVertical
      var reach = Math.max(barWindow.thickness * 2.0, Style.space(64))
      var along = isVert ? localY : localX
      var across = isVert ? localX : localY
      var length = isVert ? dock.height : dock.width
      var depth = isVert ? dock.width : dock.height
      var pad = Math.max(dock.slotAlong * 1.5, Style.space(48))
      var overDock = along >= -pad && along <= length + pad && across >= -reach && across <= depth + reach

      var stripAlong = isVert ? stripLocalY : stripLocalX
      var stripAcross = isVert ? stripLocalX : stripLocalY
      var stripLength = isVert ? barStrip.height : barStrip.width
      var stripDepth = isVert ? barStrip.width : barStrip.height
      var stripPad = Style.space(24)
      var overBar = stripAlong >= -stripPad && stripAlong <= stripLength + stripPad && stripAcross >= -reach && stripAcross <= stripDepth + reach

      var near = overDock || overBar
      barWindow.externalDragHover = near
      if (near) {
        if (barWindow.islandHoverRevealMode && !root.barHidden) barWindow.setHoverState(true)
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

    function anySyncedIslandBusyOnScreen() {
      if (!barWindow.screen) return barWindow.interactionBusy
      var list = root.allPanels()
      for (var i = 0; i < list.length; i++) {
        var p = list[i]
        if (p && p.islandSyncedHover && root.sameScreen(p.screen, barWindow.screen) && p.interactionBusy) return true
      }
      return false
    }

    function triggerPreviewHide() {
      if (barWindow.islandPreviewHidden || barWindow.islandPreviewShown) return
      if (barWindow.barSurfaceHidden) {
        barWindow.islandPreviewShown = true
      } else {
        barWindow.islandPreviewHidden = true
      }
      previewRestoreTimer.interval = Math.max(450, barWindow.islandSlideDuration + 420)
      previewRestoreTimer.restart()
    }

    function toggleManualVisibility() {
      var currentlyHidden = barWindow.barSurfaceHidden
      if (barWindow.islandTimedToggleMode) {
        if (currentlyHidden) {
          barWindow.islandTimedHidden = false
          barWindow.islandManualOverride = "shown"
        } else {
          barWindow.islandTimedHidden = true
          barWindow.islandManualOverride = "hidden"
        }
        barWindow.syncAutoHideTimers()
        return
      }
      if (barWindow.islandHoverRevealMode) {
        if (currentlyHidden) {
          barWindow.islandManualOverride = ""
          barWindow.setHoverState(true)
        } else {
          barWindow.islandManualOverride = ""
          barWindow.setHoverState(false)
        }
        barWindow.syncAutoHideTimers()
        return
      }
      barWindow.islandManualOverride = currentlyHidden ? "shown" : "hidden"
      barWindow.syncAutoHideTimers()
    }

    function syncAutoHideTimers() {
      if (barWindow.islandHoverRevealMode) {
        var busy = barWindow.islandSyncedHover ? anySyncedIslandBusyOnScreen() : barWindow.interactionBusy
        var hiddenGate = (barWindow.islandIndependentHover || barWindow.islandManualOverride === "shown") ? false : root.barHidden
        if (hiddenGate || barWindow.islandPreviewHidden || barWindow.islandManualOverride === "hidden" || !barWindow.effectiveHoverRevealed || busy) {
          hoverHideTimer.stop()
        } else {
          hoverHideTimer.restart()
        }
      } else {
        hoverHideTimer.stop()
      }
      var runOwnTimed = barWindow.islandTimedToggleMode && (barWindow.islandIndependentTimed || barWindow.islandManualOverride === "shown")
      if (runOwnTimed) {
        var timedVisible = (barWindow.islandManualOverride === "shown" || !root.barHidden)
          && !barWindow.islandTimedHidden && !barWindow.islandPreviewHidden && barWindow.islandManualOverride !== "hidden"
        var timedShouldRun = timedVisible && !barWindow.interactionBusy && !barAppGrid.opened && !barSearchOverlay.opened && root.activePopout === null
        if (!timedShouldRun) {
          islandTimedHideTimer.stop()
        } else if (!islandTimedHideTimer.running) {
          islandTimedHideTimer.restart()
        }
      } else {
        islandTimedHideTimer.stop()
      }
      root.syncTimedHideTimer()
    }

    Timer {
      id: hoverHideTimer
      interval: barWindow.islandAutoHideDelayMs
      repeat: false
      onTriggered: {
        if (!barWindow.islandHoverRevealMode) return
        var busy = barWindow.islandSyncedHover ? barWindow.anySyncedIslandBusyOnScreen() : barWindow.interactionBusy
        if (!busy) barWindow.setHoverState(false)
      }
    }

    Timer {
      id: islandTimedHideTimer
      interval: barWindow.islandAutoHideDelayMs
      repeat: false
      onTriggered: {
        var ownTimed = barWindow.islandTimedToggleMode && (barWindow.islandIndependentTimed || barWindow.islandManualOverride === "shown")
        if (!ownTimed || barWindow.barSurfaceHidden || barWindow.interactionBusy || barAppGrid.opened || barSearchOverlay.opened || root.activePopout !== null) return
        barWindow.islandTimedHidden = true
        barWindow.islandManualOverride = ""
        root.maybePersistBarOffAfterTimedHide()
      }
    }

    Timer {
      id: previewRestoreTimer
      interval: 620
      repeat: false
      onTriggered: {
        barWindow.islandPreviewHidden = false
        barWindow.islandPreviewShown = false
        barWindow.syncAutoHideTimers()
      }
    }

    onInteractionBusyChanged: syncAutoHideTimers()
    onEffectiveHoverRevealedChanged: syncAutoHideTimers()
    onIslandAutoHideDelayMsChanged: syncAutoHideTimers()
    onIslandVisibilityModeChanged: {
      barWindow.islandTimedHidden = false
      barWindow.islandManualOverride = ""
      barWindow.setHoverState(barWindow.islandHoverRevealMode)
      barWindow.syncAutoHideTimers()
    }
    onIslandIndependentTimedChanged: {
      barWindow.islandTimedHidden = false
      barWindow.syncAutoHideTimers()
    }
    Component.onDestruction: root.syncTimedHideTimer()

    // Smooth show/hide progress: 0 = visible on screen, 1 = slid off edge.
    property real hideProgress: barWindow.barSurfaceHidden ? 1 : 0
    Behavior on hideProgress {
      enabled: barWindow.presented && barWindow.islandSlideAnimationEnabled
      NumberAnimation {
        duration: Style.duration(barWindow.islandSlideDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    // Keep the surface at margin 0 while hover-reveal mode is armed so the thin
    // edge sensor can receive pointer enter events; otherwise park off-screen once hidden.
    readonly property bool hoverSensorArmed: barWindow.islandHoverRevealMode
      && (barWindow.islandIndependentHover || !root.barHidden)
      && !barWindow.islandPreviewHidden
      && barWindow.islandManualOverride !== "hidden"
      && !barWindow.underFullscreen
      && !barWindow.effectiveHoverRevealed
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

    readonly property bool centerBesideRight: barWindow.isMainIsland && BarModel.centerBesideRight(root.displayCutouts, barWindow.islandPosition, screen.name, screen.width, screen.height, screen.devicePixelRatio, panelMode)

    readonly property bool cutoutPending: barWindow.isMainIsland && BarModel.cutoutPending(root.displayCutouts, barWindow.islandPosition, screen.name, screen.width, screen.height, screen.devicePixelRatio, panelMode)
    property bool cutoutWaitOver: false
    onCutoutPendingChanged: if (!cutoutPending) cutoutWaitOver = true

    Timer {
      interval: 2000
      running: barWindow.cutoutPending && !barWindow.cutoutWaitOver
      onTriggered: barWindow.cutoutWaitOver = true
    }

    // The same thickness and relative spacing this island publishes for this screen.
    readonly property int thickness: root.thicknessForCfg(islandCfg, islandConfiguredPosition, screen)
    readonly property var screenOffsets: root.offsetsForCfg(islandCfg, screen)
    readonly property int edgeOffsetTop: screenOffsets.top
    readonly property int edgeOffsetRight: screenOffsets.right
    readonly property int edgeOffsetBottom: screenOffsets.bottom
    readonly property int edgeOffsetLeft: screenOffsets.left
    readonly property int floatEdgeMargin: islandAnchoredEdge.margin
    readonly property int reserveInnerMargin: root.reserveInnerMarginForCfg(islandCfg, islandConfiguredPosition, screen)
    readonly property int alongStartMargin: islandVertical ? edgeOffsetTop : edgeOffsetLeft
    readonly property int alongEndMargin: islandVertical ? edgeOffsetBottom : edgeOffsetRight
    readonly property int pillSectionGap: ConfigStore.resolveSectionGapPx(islandCfg, thickness)
    readonly property int pillEndPadding: ConfigStore.resolveEndPaddingPx(islandCfg, thickness)
    readonly property int pillBorderWidth: ConfigStore.resolveBorderWidthPx(islandCfg, thickness)

    property string surfaceEdge: barWindow.islandPosition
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
    readonly property bool resizeDue: presented && (barWindow.islandVertical !== surfaceVertical || barWindow.islandPosition !== surfaceEdge || thickness !== surfaceThickness || barWindow.floatEdgeMargin !== surfaceEdgeMargin)

    function holdSurface() {
      surfaceEdge = barWindow.islandPosition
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
    function follow() {
      if (!presented || settle !== "") return
      if (resizeDue && visible && !barWindow.barSurfaceHidden && !underFullscreen && surfaceThickness > 0 && thickness > 0) {
        settle = "clearing"
        settleFrames = 0
        settleWatchdog.restart()
        requestFrame()
      } else {
        holdSurface()
      }
    }

    Component.onCompleted: {
      if (!cutoutPending) cutoutWaitOver = true
      syncExclusiveZone()
    }
    onThicknessChanged: followLater.restart()
    onFloatEdgeMarginChanged: followLater.restart()
    onIslandPositionChanged: followLater.restart()
    Connections {
      target: root
      function onAutoHideDelayMsChanged() { barWindow.syncAutoHideTimers() }
      function onActivePopoutChanged() { barWindow.syncAutoHideTimers() }
      function onBarHiddenChanged() {
        if (root.barHidden && barWindow.settle !== "") barWindow.finishSettle()
        barWindow.islandManualOverride = ""
        if (!root.barHidden) {
          barWindow.islandTimedHidden = false
          if (barWindow.islandHoverRevealMode) barWindow.setHoverState(true)
        }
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
        barWindow.islandVertical ? parent.height : parent.width,
        Math.max(barWindow.targetPillLength + Style.space(40), Style.space(220))
      )
      width: barWindow.islandVertical ? triggerThickness : triggerLength
      height: barWindow.islandVertical ? triggerLength : triggerThickness
      x: barWindow.islandVertical
        ? (barWindow.islandPosition === "right" ? parent.width - width : 0)
        : (barWindow.islandBarAlignment === "start" ? Math.max(0, Math.min(parent.width - width, barWindow.edgeOffsetLeft))
          : (barWindow.islandBarAlignment === "end" ? Math.max(0, parent.width - width - barWindow.edgeOffsetRight)
            : Math.max(0, Math.min(parent.width - width, Math.round(barWindow.edgeOffsetLeft + (parent.width - barWindow.edgeOffsetLeft - barWindow.edgeOffsetRight - width) / 2)))))
      y: barWindow.islandVertical
        ? (barWindow.islandBarAlignment === "start" ? Math.max(0, Math.min(parent.height - height, barWindow.edgeOffsetTop))
          : (barWindow.islandBarAlignment === "end" ? Math.max(0, parent.height - height - barWindow.edgeOffsetBottom)
            : Math.max(0, Math.min(parent.height - height, Math.round(barWindow.edgeOffsetTop + (parent.height - barWindow.edgeOffsetTop - barWindow.edgeOffsetBottom - height) / 2)))))
        : (barWindow.islandPosition === "bottom" ? parent.height - height : 0)

      HoverHandler {
        id: edgeHotzoneHover
        onHoveredChanged: {
          if (hovered && barWindow.islandHoverRevealMode && (barWindow.islandIndependentHover || !root.barHidden)) {
            barWindow.setHoverState(true)
            barWindow.syncAutoHideTimers()
          }
        }
      }
    }

    readonly property var baseCornerRadii: ConfigStore.resolveCornerRadii(barWindow.islandCfg, barWindow.thickness)
    readonly property var outerFlares: ConfigStore.resolveOuterFlareMargins(barWindow.islandCfg, baseCornerRadii, barWindow.islandVertical)
    readonly property real outerAlongStart: barWindow.islandVertical ? outerFlares.top : outerFlares.left
    readonly property real outerAlongEnd: barWindow.islandVertical ? outerFlares.bottom : outerFlares.right
    readonly property real maxPillLength: ConfigStore.resolveMaxPillLength(
      barWindow.islandCfg,
      barWindow.islandConfiguredPosition,
      barWindow.islandVertical ? barWindow.height : barWindow.width,
      barWindow.outerAlongStart,
      barWindow.outerAlongEnd,
      barWindow.thickness
    )
    readonly property real rawPillLength: barContentLoader.item ? Number(barContentLoader.item.contentExtent || 0) : 0
    readonly property real targetPillLength: ConfigStore.resolvePillLength(barWindow.islandCfg, rawPillLength, maxPillLength, barWindow.thickness)

    // Floating customizable pill positioned along its screen edge with smooth slide animation.
    Item {
      id: barStrip
      HoverHandler {
        id: barStripHover
        onHoveredChanged: barWindow.syncAutoHideTimers()
      }
      readonly property real visibleAlpha: barWindow.islandFadeOnHide ? Math.max(0, 1 - barWindow.hideProgress) : 1

      opacity: (barWindow.settle === "" && !barWindow.resizeDue && (!root.brokenWidgetSnapshot || root.widgetRepairTimedOut))
        ? (visibleAlpha * (root.barMoveActive && root.sameWindow(root.barMoveWindow, barWindow) ? 0.3 : 1))
        : 0
      readonly property var cornerRadii: ConfigStore.resolveCornerRadii(barWindow.islandCfg, Math.min(width, height))
      readonly property real topLeftRadius: barWindow.islandCornerTopLeft === "in" ? cornerRadii.topLeft : 0
      readonly property real topRightRadius: barWindow.islandCornerTopRight === "in" ? cornerRadii.topRight : 0
      readonly property real bottomLeftRadius: barWindow.islandCornerBottomLeft === "in" ? cornerRadii.bottomLeft : 0
      readonly property real bottomRightRadius: barWindow.islandCornerBottomRight === "in" ? cornerRadii.bottomRight : 0
      readonly property var outerFlares: ConfigStore.resolveOuterFlareMargins(barWindow.islandCfg, cornerRadii, barWindow.islandVertical, width, height)
      readonly property bool hasOuterCurve: outerFlares.active
      readonly property real flareBoxWidth: width + outerFlares.left + outerFlares.right
      readonly property real flareBoxHeight: height + outerFlares.top + outerFlares.bottom
      readonly property string silhouettePath: hasOuterCurve
        ? ConfigStore.pillSilhouettePath(
            width, height, cornerRadii, barWindow.islandVertical,
            barWindow.islandCornerTopLeft, barWindow.islandCornerTopRight,
            barWindow.islandCornerBottomRight, barWindow.islandCornerBottomLeft,
            0
          )
        : ""

      width: barWindow.islandVertical ? barWindow.thickness : barWindow.targetPillLength
      height: barWindow.islandVertical ? barWindow.targetPillLength : barWindow.thickness
      readonly property real minRestX: !barWindow.islandVertical && flareBoxWidth <= parent.width ? outerFlares.left : 0
      readonly property real maxRestX: Math.max(minRestX, parent.width - width - (!barWindow.islandVertical && flareBoxWidth <= parent.width ? outerFlares.right : 0))
      readonly property real minRestY: barWindow.islandVertical && flareBoxHeight <= parent.height ? outerFlares.top : 0
      readonly property real maxRestY: Math.max(minRestY, parent.height - height - (barWindow.islandVertical && flareBoxHeight <= parent.height ? outerFlares.bottom : 0))
      readonly property real restX: barWindow.islandVertical
        ? Math.max(minRestX, Math.min(maxRestX, barWindow.islandPosition === "right" ? parent.width - width - barWindow.floatEdgeMargin : barWindow.floatEdgeMargin))
        : ConfigStore.resolveAlongAxisPosition(barWindow.islandCfg, barWindow.islandConfiguredPosition, parent.width, width, outerFlares.left, outerFlares.right)
      readonly property real restY: barWindow.islandVertical
        ? ConfigStore.resolveAlongAxisPosition(barWindow.islandCfg, barWindow.islandConfiguredPosition, parent.height, height, outerFlares.top, outerFlares.bottom)
        : Math.max(minRestY, Math.min(maxRestY, barWindow.islandPosition === "bottom" ? parent.height - height - barWindow.floatEdgeMargin : barWindow.floatEdgeMargin))
      readonly property real slideExtraMargin: Math.max(outerFlares.left, outerFlares.right, outerFlares.top, outerFlares.bottom)
      readonly property var slideOffset: ConfigStore.resolveSlideOffset(
        barWindow.islandSlideDirection, barWindow.hideProgress,
        restX, restY, width, height, parent.width, parent.height, Style.space(6) + slideExtraMargin
      )
      x: Math.round(restX + slideOffset.x)
      y: Math.round(restY + slideOffset.y)

      onXChanged: root.noteWidgetsMoved()
      onYChanged: root.noteWidgetsMoved()
      onWidthChanged: root.noteWidgetsMoved()
      onHeightChanged: root.noteWidgetsMoved()

      Behavior on width {
        enabled: barWindow.presented && !barWindow.islandVertical && barWindow.settle === "" && !root.brokenWidgetSnapshot
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
      }
      Behavior on height {
        enabled: barWindow.presented && barWindow.islandVertical && barWindow.settle === "" && !root.brokenWidgetSnapshot
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
      }

      Rectangle {
        anchors.fill: parent
        visible: !barStrip.hasOuterCurve
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        color: barWindow.isEmptyExtraIsland && barWindow.islandPillBgAlpha < 0.25 && !barWindow.islandHasBgImage
          ? Util.alpha(Commons.Color.popups.background, barWindow.dropTargetActive ? 0.78 : 0.55)
          : barWindow.islandPillBgColor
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
            fillColor: barWindow.isEmptyExtraIsland && barWindow.islandPillBgAlpha < 0.25 && !barWindow.islandHasBgImage
              ? Util.alpha(Commons.Color.popups.background, barWindow.dropTargetActive ? 0.78 : 0.55)
              : barWindow.islandPillBgColor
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
      Loader {
        id: barBgImageLoader
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        active: barWindow.islandHasBgImage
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

          Item {
            id: barBgImageViewport
            anchors.fill: parent
            visible: false
            clip: true
            layer.enabled: true
            layer.smooth: true

            readonly property var imgGeo: ConfigStore.resolveBackgroundImageGeometry({
              fitMode: barWindow.islandBgImageFit,
              boxWidth: width,
              boxHeight: height,
              imageWidth: barBgImage.implicitWidth,
              imageHeight: barBgImage.implicitHeight,
              screenWidth: root.screenWidthOf(barWindow.screen),
              screenHeight: root.screenHeightOf(barWindow.screen),
              screenX: barWindow.stripScreenX - barStrip.outerFlares.left,
              screenY: barWindow.stripScreenY - barStrip.outerFlares.top
            })

            Image {
              id: barBgImage
              x: barBgImageViewport.imgGeo.x
              y: barBgImageViewport.imgGeo.y
              width: barBgImageViewport.imgGeo.width
              height: barBgImageViewport.imgGeo.height
              transformOrigin: Item.TopLeft
              scale: barBgImageViewport.imgGeo.scale
              source: barWindow.islandBgImageUrl
              fillMode: barBgImageViewport.imgGeo.fillMode === "stretch"
                ? Image.Stretch
                : (barBgImageViewport.imgGeo.fillMode === "tile"
                  ? Image.Tile
                  : (barBgImageViewport.imgGeo.fillMode === "preserveAspectFit"
                    ? Image.PreserveAspectFit
                    : Image.PreserveAspectCrop))
              asynchronous: true
              cache: false
              smooth: true
              mipmap: barBgImageViewport.imgGeo.scale < 1
            }
          }

          MultiEffect {
            anchors.fill: parent
            visible: barBgImage.status === Image.Ready && barWindow.islandBgImageOpacity > 0
            source: barBgImageViewport
            maskEnabled: true
            maskSource: barStrip.hasOuterCurve && barBgImageOuterMaskLoader.item
              ? barBgImageOuterMaskLoader.item
              : barBgImageRectMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            opacity: barWindow.islandBgImageOpacity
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
        borderStyle: barWindow.dropTargetActive && !barWindow.isMainIsland
          ? "solid"
          : (barWindow.isEmptyExtraIsland && barWindow.islandBorderStyle === "none" ? "dashed" : barWindow.islandBorderStyle)
        borderColor: barWindow.dropTargetActive && !barWindow.isMainIsland
          ? Commons.Color.accent
          : (barWindow.isEmptyExtraIsland && barWindow.islandBorderStyle === "none" ? Commons.Color.popups.border : barWindow.islandEffectiveBorderColor)
        borderOpacity: barWindow.dropTargetActive && !barWindow.isMainIsland
          ? 0.95
          : (barWindow.isEmptyExtraIsland && barWindow.islandBorderStyle === "none" ? 0.65 : barWindow.islandBorderOpacity * Math.max(0, 1 - root.consoleBlend))
        borderWidth: (barWindow.dropTargetActive && !barWindow.isMainIsland) || (barWindow.isEmptyExtraIsland && barWindow.islandBorderStyle === "none")
          ? Math.max(1, Style.space(2))
          : barWindow.pillBorderWidth
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        vertical: barWindow.islandVertical
        bodyWidth: barStrip.width
        bodyHeight: barStrip.height
        cornerTopLeftRadius: barStrip.cornerRadii.topLeft
        cornerTopRightRadius: barStrip.cornerRadii.topRight
        cornerBottomLeftRadius: barStrip.cornerRadii.bottomLeft
        cornerBottomRightRadius: barStrip.cornerRadii.bottomRight
        cornerTopLeft: barWindow.islandCornerTopLeft
        cornerTopRight: barWindow.islandCornerTopRight
        cornerBottomLeft: barWindow.islandCornerBottomLeft
        cornerBottomRight: barWindow.islandCornerBottomRight
      }

      // Fills a clear or translucent bar with the theme background while the
      // Quake console is down, along the same blend as the text (consoleBlend).
      Rectangle {
        anchors.fill: parent
        topLeftRadius: barStrip.topLeftRadius
        topRightRadius: barStrip.topRightRadius
        bottomLeftRadius: barStrip.bottomLeftRadius
        bottomRightRadius: barStrip.bottomRightRadius
        color: root.background
        visible: !barStrip.hasOuterCurve && opacity > 0 && (barWindow.islandPillBgAlpha < root.background.a || barWindow.islandHasCustomBgColor || barWindow.islandHasBgImage || barWindow.islandBorderStyle !== "none")
        opacity: root.consoleBlend
      }

      Loader {
        x: -barStrip.outerFlares.left
        y: -barStrip.outerFlares.top
        width: barStrip.flareBoxWidth
        height: barStrip.flareBoxHeight
        active: barStrip.hasOuterCurve && root.consoleBlend > 0
          && (barWindow.islandPillBgAlpha < root.background.a || barWindow.islandHasCustomBgColor || barWindow.islandHasBgImage || barWindow.islandBorderStyle !== "none")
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
        sourceComponent: barWindow.isMainIsland
          ? (barWindow.islandVertical ? verticalBar : horizontalBar)
          : islandBar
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
          var winTop = barWindow.surfaceEdge === "bottom" ? Math.max(0, scrH - barWindow.height) : 0
          var winLeft = barWindow.surfaceEdge === "right" ? Math.max(0, scrW - barWindow.width) : 0
          var targetCenter = barWindow.contentItem.mapFromItem(target, target.width / 2, target.height / 2)
          var useStrip = barStrip.width > 0 && barStrip.height > 0
          var anchorItem = useStrip ? barStrip : target
          var anchorOrigin = barWindow.contentItem.mapFromItem(anchorItem, 0, 0)
          var pos = ConfigStore.resolveTooltipAnchor({
            position: barWindow.islandPosition,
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

        readonly property bool searchActive: barWindow.islandHasSearch
        readonly property real searchExtent: searchActive ? hSearch.alongExtent : 0
        readonly property bool searchInLeft: searchActive && root.searchSection === "left"
        readonly property bool searchInCenterBegin: searchActive && root.searchSection === "centerBegin"
        readonly property bool searchInCenterEnd: searchActive && root.searchSection === "centerEnd"
        readonly property bool searchInRight: searchActive && root.searchSection === "right"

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

        readonly property real searchAdjacentGap: searchActive && (
          (searchInLeft && (leftWidgetsTotal > 0 || (dockInLeft && hDock.hasApps)))
          || (searchInCenterBegin && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || (dockInCenterBegin && hDock.hasApps)))
          || (searchInCenterEnd && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || (dockInCenterEnd && hDock.hasApps)))
          || (searchInRight && (rightWidgetsTotal > 0 || (dockInRight && hDock.hasApps)))
        ) ? Math.round(barWindow.pillSectionGap * 0.6) : 0

        readonly property real leftTotal: leftWidgetsTotal + (dockInLeft ? dockExtent + dockAdjacentGap : 0) + (searchInLeft ? searchExtent + searchAdjacentGap : 0)
        readonly property real centerBeginTotal: centerBeginWidgetsTotal + (dockInCenterBegin ? dockExtent + dockAdjacentGap : 0) + (searchInCenterBegin ? searchExtent + searchAdjacentGap : 0)
        readonly property real centerEndTotal: centerEndWidgetsTotal + (dockInCenterEnd ? dockExtent + dockAdjacentGap : 0) + (searchInCenterEnd ? searchExtent + searchAdjacentGap : 0)
        readonly property real rightTotal: rightWidgetsTotal + (dockInRight ? dockExtent + dockAdjacentGap : 0) + (searchInRight ? searchExtent + searchAdjacentGap : 0)

        // Cap the dock's visible extent to the remaining bar budget so overflowing
        // apps scroll inside the dock instead of squeezing other bar widgets out.
        readonly property real dockBudgetLength: String(barWindow.islandCfg.lengthMode || "auto") === "fixed"
          ? Math.round(barWindow.maxPillLength * Math.max(0, Math.min(100, Number(barWindow.islandCfg.lengthPercent !== undefined ? barWindow.islandCfg.lengthPercent : 85))) / 100)
          : barWindow.maxPillLength
        readonly property bool budgetHasLeft: leftWidgetsTotal > 0 || (dockInLeft && hDock.hasApps) || searchInLeft
        readonly property bool budgetHasCenter: centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || ((dockInCenterBegin || dockInCenterEnd) && hDock.hasApps) || searchInCenterBegin || searchInCenterEnd
        readonly property bool budgetHasRight: rightWidgetsTotal > 0 || (dockInRight && hDock.hasApps) || searchInRight
        readonly property real budgetGap1: budgetHasLeft && (budgetHasCenter || budgetHasRight) ? barWindow.pillSectionGap : 0
        readonly property real budgetGap2: budgetHasCenter && budgetHasRight ? barWindow.pillSectionGap : 0
        readonly property real nonDockReserved: barWindow.pillEndPadding * 2
          + leftWidgetsTotal + centerBeginWidgetsTotal + centerTotal + centerEndWidgetsTotal
          + rightWidgetsTotal + budgetGap1 + budgetGap2 + dockAdjacentGap + searchExtent + searchAdjacentGap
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
        readonly property real centerBoxTargetX: barWindow.islandCenteredFixedMode
          ? Math.max(minCenterBoxX, Math.min(maxCenterBoxX, trueCenterBoxX))
          : compactCenterBoxX

        WidgetPool { id: horizontalPool; window: barWindow }

        CenterGestureArea { anchors.fill: parent; panel: barWindow }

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
          bar: barWindow.barContext
          vertical: false
          barSize: barWindow.thickness
          dockEnabled: barWindow.islandHasDock
          iconScale: barWindow.islandDockIconScale
          iconGapPercent: barWindow.islandDockIconGapPercent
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

        BarSearchPill {
          id: hSearch
          bar: barWindow.barContext
          vertical: false
          barSize: barWindow.thickness
          searchEnabled: hBar.searchActive
          overlayOpen: barSearchOverlay.opened
          x: Math.round(
            hBar.searchInLeft ? (barWindow.pillEndPadding + hBar.leftWidgetsTotal + (hBar.dockInLeft ? hBar.dockExtent + hBar.dockAdjacentGap : 0) + hBar.searchAdjacentGap)
            : hBar.searchInCenterBegin ? (hBar.centerBoxTargetX - hBar.centerBeginWidgetsTotal - (hBar.dockInCenterBegin ? hBar.dockExtent + hBar.dockAdjacentGap : 0) - hBar.searchAdjacentGap - hSearch.alongExtent)
            : hBar.searchInCenterEnd ? (hBar.centerBoxTargetX + hBar.centerTotal + hBar.centerEndWidgetsTotal + (hBar.dockInCenterEnd ? hBar.dockExtent + hBar.dockAdjacentGap : 0) + hBar.searchAdjacentGap)
            : (parent.width - barWindow.pillEndPadding - hBar.rightWidgetsTotal - (hBar.dockInRight ? hBar.dockExtent + hBar.dockAdjacentGap : 0) - hBar.searchAdjacentGap - hSearch.alongExtent)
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

        readonly property bool searchActive: barWindow.islandHasSearch
        readonly property real searchExtent: searchActive ? vSearch.alongExtent : 0
        readonly property bool searchInLeft: searchActive && root.searchSection === "left"
        readonly property bool searchInCenterBegin: searchActive && root.searchSection === "centerBegin"
        readonly property bool searchInCenterEnd: searchActive && root.searchSection === "centerEnd"
        readonly property bool searchInRight: searchActive && root.searchSection === "right"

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

        readonly property real searchAdjacentGap: searchActive && (
          (searchInLeft && (leftWidgetsTotal > 0 || (dockInLeft && vDock.hasApps)))
          || (searchInCenterBegin && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || (dockInCenterBegin && vDock.hasApps)))
          || (searchInCenterEnd && (centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || (dockInCenterEnd && vDock.hasApps)))
          || (searchInRight && (rightWidgetsTotal > 0 || (dockInRight && vDock.hasApps)))
        ) ? Math.round(barWindow.pillSectionGap * 0.6) : 0

        readonly property real leftTotal: leftWidgetsTotal + (dockInLeft ? dockExtent + dockAdjacentGap : 0) + (searchInLeft ? searchExtent + searchAdjacentGap : 0)
        readonly property real centerBeginTotal: centerBeginWidgetsTotal + (dockInCenterBegin ? dockExtent + dockAdjacentGap : 0) + (searchInCenterBegin ? searchExtent + searchAdjacentGap : 0)
        readonly property real centerEndTotal: centerEndWidgetsTotal + (dockInCenterEnd ? dockExtent + dockAdjacentGap : 0) + (searchInCenterEnd ? searchExtent + searchAdjacentGap : 0)
        readonly property real rightTotal: rightWidgetsTotal + (dockInRight ? dockExtent + dockAdjacentGap : 0) + (searchInRight ? searchExtent + searchAdjacentGap : 0)

        readonly property bool budgetHasLeft: leftWidgetsTotal > 0 || (dockInLeft && vDock.hasApps) || searchInLeft
        readonly property bool budgetHasCenter: centerBeginWidgetsTotal > 0 || centerTotal > 0 || centerEndWidgetsTotal > 0 || ((dockInCenterBegin || dockInCenterEnd) && vDock.hasApps) || searchInCenterBegin || searchInCenterEnd
        readonly property bool budgetHasRight: rightWidgetsTotal > 0 || (dockInRight && vDock.hasApps) || searchInRight
        readonly property real budgetGap1: budgetHasLeft && (budgetHasCenter || budgetHasRight) ? barWindow.pillSectionGap : 0
        readonly property real budgetGap2: budgetHasCenter && budgetHasRight ? barWindow.pillSectionGap : 0
        readonly property real nonDockReserved: barWindow.pillEndPadding * 2
          + leftWidgetsTotal + centerBeginWidgetsTotal + centerTotal + centerEndWidgetsTotal
          + rightWidgetsTotal + budgetGap1 + budgetGap2 + dockAdjacentGap + searchExtent + searchAdjacentGap

        readonly property real fixedBudgetLength: Math.round(
          barWindow.maxPillLength * Math.max(0, Math.min(100, Number(barWindow.islandCfg.lengthPercent !== undefined ? barWindow.islandCfg.lengthPercent : 85))) / 100
        )
        readonly property real minComfortableDock: vDock.hasApps
          ? Math.min(vDock.appsButtonExtent + vDock.appsContentExtent, vDock.appsButtonExtent + vDock.slotAlong * 6)
          : 0
        readonly property real dockBudgetLength: String(barWindow.islandCfg.lengthMode || "auto") === "fixed"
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
        readonly property real centerBoxTargetY: barWindow.islandCenteredFixedMode
          ? Math.max(minCenterBoxY, Math.min(maxCenterBoxY, trueCenterBoxY))
          : compactCenterBoxY

        WidgetPool { id: verticalPool; window: barWindow }

        CenterGestureArea { anchors.fill: parent; panel: barWindow }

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
          bar: barWindow.barContext
          vertical: true
          barSize: barWindow.thickness
          dockEnabled: barWindow.islandHasDock
          iconScale: barWindow.islandDockIconScale
          iconGapPercent: barWindow.islandDockIconGapPercent
          showRunning: root.dockShowRunning
          showAppsButton: root.dockShowAppsButton
          maxAlongExtent: vBar.maxDockExtent
          x: Math.round((parent.width - width) / 2)
          y: Math.round(
            vBar.dockInLeft ? (barWindow.pillEndPadding + vBar.leftWidgetsTotal + vBar.dockAdjacentGap)
            : vBar.dockInCenterBegin ? (vBar.centerBoxTargetY - vBar.centerBeginWidgetsTotal - vBar.dockAdjacentGap - vDock.alongExtent)
            : vBar.dockInCenterEnd ? (vBar.centerBoxTargetY + vBar.centerTotal + vBar.centerEndWidgetsTotal + vBar.dockAdjacentGap)
            : (parent.height - barWindow.pillEndPadding - vBar.rightWidgetsTotal - vBar.dockAdjacentGap - vDock.alongExtent)
          )
        }

        BarSearchPill {
          id: vSearch
          bar: barWindow.barContext
          vertical: true
          barSize: barWindow.thickness
          searchEnabled: vBar.searchActive
          overlayOpen: barSearchOverlay.opened
          x: Math.round((parent.width - width) / 2)
          y: Math.round(
            vBar.searchInLeft ? (barWindow.pillEndPadding + vBar.leftWidgetsTotal + (vBar.dockInLeft ? vBar.dockExtent + vBar.dockAdjacentGap : 0) + vBar.searchAdjacentGap)
            : vBar.searchInCenterBegin ? (vBar.centerBoxTargetY - vBar.centerBeginWidgetsTotal - (vBar.dockInCenterBegin ? vBar.dockExtent + vBar.dockAdjacentGap : 0) - vBar.searchAdjacentGap - vSearch.alongExtent)
            : vBar.searchInCenterEnd ? (vBar.centerBoxTargetY + vBar.centerTotal + vBar.centerEndWidgetsTotal + (vBar.dockInCenterEnd ? vBar.dockExtent + vBar.dockAdjacentGap : 0) + vBar.searchAdjacentGap)
            : (parent.height - barWindow.pillEndPadding - vBar.rightWidgetsTotal - (vBar.dockInRight ? vBar.dockExtent + vBar.dockAdjacentGap : 0) - vBar.searchAdjacentGap - vSearch.alongExtent)
          )
        }
      }
    }

    // Unified horizontal/vertical layout for user-created extra islands.
    Component {
      id: islandBar

      Item {
        id: iBar
        anchors.fill: parent
        clip: true

        readonly property alias dockStrip: iDock
        readonly property string islandRegion: "island:" + barWindow.islandId
        readonly property bool isVert: barWindow.islandVertical
        readonly property real widgetsTotal: root.regionTotalExtent(barWindow, islandRegion)
        readonly property real dockExtent: iDock.hasApps ? iDock.alongExtent : 0
        readonly property real dockGap: iDock.hasApps && widgetsTotal > 0 ? Math.round(barWindow.pillSectionGap * 0.6) : 0
        readonly property bool searchActive: barWindow.islandHasSearch
        readonly property real searchExtent: searchActive ? iSearch.alongExtent : 0
        readonly property real searchGap: searchActive && (widgetsTotal > 0 || dockExtent > 0) ? Math.round(barWindow.pillSectionGap * 0.6) : 0
        readonly property real dockBudgetLength: String(barWindow.islandCfg.lengthMode || "auto") === "fixed"
          ? Math.round(barWindow.maxPillLength * Math.max(0, Math.min(100, Number(barWindow.islandCfg.lengthPercent !== undefined ? barWindow.islandCfg.lengthPercent : 40))) / 100)
          : barWindow.maxPillLength
        readonly property real maxDockExtent: Math.max(
          iDock.minVisibleExtent,
          Math.floor(dockBudgetLength - barWindow.pillEndPadding * 2 - widgetsTotal - dockGap - searchExtent - searchGap)
        )
        readonly property real placeholderExtent: isVert
          ? Math.max(barWindow.thickness * 3.5, Style.space(130))
          : Math.max(barWindow.thickness * 3.5, placeholderText.implicitWidth + Style.space(28))
        readonly property real combinedContent: widgetsTotal + dockGap + dockExtent + searchGap + searchExtent
        readonly property real contentExtent: combinedContent <= 0
          ? placeholderExtent
          : (barWindow.pillEndPadding * 2 + combinedContent)

        WidgetPool { id: islandPool; window: barWindow }

        CenterGestureArea { anchors.fill: parent; panel: barWindow }

        ModuleList {
          id: islandModules
          keys: barWindow.islandWidgetKeys
          region: iBar.islandRegion
          fixedEdge: "center"
          window: barWindow
          pool: islandPool
          x: iBar.isVert
            ? Math.round((parent.width - width) / 2)
            : (barWindow.islandCenteredFixedMode
              ? Math.round((parent.width - iBar.combinedContent) / 2)
              : barWindow.pillEndPadding)
          y: iBar.isVert
            ? (barWindow.islandCenteredFixedMode
              ? Math.round((parent.height - iBar.combinedContent) / 2)
              : barWindow.pillEndPadding)
            : Math.round((parent.height - height) / 2)
        }

        DockStrip {
          id: iDock
          bar: barWindow.barContext
          vertical: iBar.isVert
          barSize: barWindow.thickness
          dockEnabled: barWindow.islandHasDock
          iconScale: barWindow.islandDockIconScale
          iconGapPercent: barWindow.islandDockIconGapPercent
          showRunning: root.dockShowRunning
          showAppsButton: root.dockShowAppsButton
          maxAlongExtent: iBar.maxDockExtent
          x: iBar.isVert
            ? Math.round((parent.width - width) / 2)
            : Math.round(islandModules.x + iBar.widgetsTotal + iBar.dockGap)
          y: iBar.isVert
            ? Math.round(islandModules.y + iBar.widgetsTotal + iBar.dockGap)
            : Math.round((parent.height - height) / 2)
        }

        BarSearchPill {
          id: iSearch
          bar: barWindow.barContext
          vertical: iBar.isVert
          barSize: barWindow.thickness
          searchEnabled: iBar.searchActive
          overlayOpen: barSearchOverlay.opened
          x: iBar.isVert
            ? Math.round((parent.width - width) / 2)
            : Math.round(islandModules.x + iBar.widgetsTotal + iBar.dockGap + iBar.dockExtent + iBar.searchGap)
          y: iBar.isVert
            ? Math.round(islandModules.y + iBar.widgetsTotal + iBar.dockGap + iBar.dockExtent + iBar.searchGap)
            : Math.round((parent.height - height) / 2)
        }

        // Visible drop-target prompt while a newly created island is empty.
        Text {
          id: placeholderText
          visible: barWindow.isEmptyExtraIsland
          anchors.centerIn: parent
          rotation: iBar.isVert ? -90 : 0
          textFormat: Text.PlainText
          text: barWindow.dropTargetActive
            ? strings.t("islandDropHere")
            : (barWindow.islandCfg.islandName + " · " + strings.t("islandEmptyHint"))
          color: barWindow.dropTargetActive ? Commons.Color.accent : barWindow.islandForegroundColor
          opacity: barWindow.dropTargetActive ? 1.0 : 0.72
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: barWindow.dropTargetActive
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
        fillMode: Image.PreserveAspectFit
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
        fillMode: Image.PreserveAspectFit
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
    readonly property var moveCfg: root.barMoveCfg
    readonly property var pl: root.barMovePlacement
    readonly property bool hasGhost: !!pl && pl.width > 0 && pl.height > 0
    readonly property var fl: hasGhost ? (pl.vertical ? root.barMoveFlaresVert : root.barMoveFlaresHoriz) : null
    readonly property bool hasOuter: !!(fl && fl.active)
    readonly property var ghostRadii: hasGhost
      ? ConfigStore.resolveCornerRadii(moveCfg, Math.min(pl.width, pl.height))
      : ({ topLeft: 0, topRight: 0, bottomLeft: 0, bottomRight: 0 })
    readonly property bool snappedAny: hasGhost && (pl.snapX !== "" || pl.snapY !== "")
    readonly property color ghostFgColor: root.islandResolvedForeground(moveCfg)
    readonly property color ghostStrokeColor: snappedAny ? Commons.Color.accent : ghostFgColor
    readonly property color ghostFillColor: root.transparent && !String(moveCfg.backgroundColor || "")
      ? Util.alpha(snappedAny ? Commons.Color.accent : ghostFgColor, 0.22)
      : Util.alpha(root.islandPillBgColor(moveCfg), 0.72)
    readonly property string ghostPath: hasGhost && hasOuter
      ? ConfigStore.pillSilhouettePath(
          pl.width, pl.height, ghostRadii, pl.vertical,
          moveCfg.cornerTopLeft, moveCfg.cornerTopRight,
          moveCfg.cornerBottomRight, moveCfg.cornerBottomLeft,
          0
        )
      : ""
    readonly property string ghostStrokePath: hasGhost && hasOuter
      ? ConfigStore.pillSilhouettePath(
          pl.width, pl.height, ghostRadii, pl.vertical,
          moveCfg.cornerTopLeft, moveCfg.cornerTopRight,
          moveCfg.cornerBottomRight, moveCfg.cornerBottomLeft,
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
        topLeftRadius: moveGhostWindow.moveCfg.cornerTopLeft === "in" ? moveGhostWindow.ghostRadii.topLeft : 0
        topRightRadius: moveGhostWindow.moveCfg.cornerTopRight === "in" ? moveGhostWindow.ghostRadii.topRight : 0
        bottomLeftRadius: moveGhostWindow.moveCfg.cornerBottomLeft === "in" ? moveGhostWindow.ghostRadii.bottomLeft : 0
        bottomRightRadius: moveGhostWindow.moveCfg.cornerBottomRight === "in" ? moveGhostWindow.ghostRadii.bottomRight : 0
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
      readonly property string namePrefix: (root.extraIslands.length > 0 && moveGhostWindow.moveCfg && moveGhostWindow.moveCfg.islandName)
        ? (moveGhostWindow.moveCfg.islandName + " · ")
        : ""
      readonly property string readout: moveGhostWindow.hasGhost
        ? namePrefix + edgeLabel + " " + Commons.I18n.formatNumber(crossPct, 1) + "% · " + alignText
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

  // Non-interactive screen overlay that highlights and points to whichever
  // island pill the user hovers over in SettingsPanel ("All Islands", "Main",
  // "Island 2", etc.). Automatically tracks live pill geometry and corner
  // silhouettes without intercepting pointer input.
  component IslandHighlightPanel: PanelWindow {
    id: highlightWindow

    required property var ghostScreen
    readonly property var highlightedPanels: {
      var targetId = root.highlightedIslandId
      if (!targetId) return []
      var out = []
      var mainList = panels ? panels.instances : []
      for (var i = 0; i < mainList.length; i++) {
        var mp = mainList[i]
        if (mp && root.sameScreen(mp.screen, ghostScreen) && mp.islandSpotlightActive) out.push(mp)
      }
      var extraList = extraPanels ? extraPanels.instances : []
      for (var j = 0; j < extraList.length; j++) {
        var ep = extraList[j]
        if (ep && root.sameScreen(ep.screen, ghostScreen) && ep.islandSpotlightActive) out.push(ep)
      }
      return out
    }

    visible: root.highlightedIslandId.length > 0 && highlightedPanels.length > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-island-highlight"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    mask: Region {}

    Repeater {
      model: highlightWindow.highlightedPanels

      Item {
        id: spotItem
        required property var modelData
        readonly property var panel: modelData
        readonly property real px: panel ? panel.stripScreenX : 0
        readonly property real py: panel ? panel.stripScreenY : 0
        readonly property real pw: panel ? panel.stripScreenW : 0
        readonly property real ph: panel ? panel.stripScreenH : 0
        readonly property bool isVert: panel ? panel.islandVertical : false
        readonly property var cfg: panel ? panel.islandCfg : root.mainIslandCfg
        readonly property var radii: ConfigStore.resolveCornerRadii(cfg, Math.min(pw, ph))
        readonly property var flares: ConfigStore.resolveOuterFlareMargins(cfg, radii, isVert, pw, ph)
        readonly property real tlR: panel && panel.islandCornerTopLeft === "in" ? radii.topLeft : 0
        readonly property real trR: panel && panel.islandCornerTopRight === "in" ? radii.topRight : 0
        readonly property real blR: panel && panel.islandCornerBottomLeft === "in" ? radii.bottomLeft : 0
        readonly property real brR: panel && panel.islandCornerBottomRight === "in" ? radii.bottomRight : 0
        readonly property string labelName: cfg && cfg.islandName ? String(cfg.islandName) : "Main"

        // Pick the open desktop side facing away from the pill's screen edge
        // (flipping automatically if the pill is floated near the opposite edge).
        readonly property real gap: Style.space(10)
        readonly property string badgeSide: {
          if (!isVert) {
            var roomBelow = highlightWindow.height - (py + ph)
            var roomAbove = py
            if (panel && panel.islandPosition === "bottom") {
              return roomAbove >= pointerBadge.height + gap + Style.space(6) ? "above" : "below"
            }
            return roomBelow >= pointerBadge.height + gap + Style.space(6) ? "below" : "above"
          }
          var roomRight = highlightWindow.width - (px + pw)
          var roomLeft = px
          if (panel && panel.islandPosition === "right") {
            return roomLeft >= pointerBadge.width + gap + Style.space(6) ? "left" : "right"
          }
          return roomRight >= pointerBadge.width + gap + Style.space(6) ? "right" : "left"
        }
        readonly property string arrowGlyph: badgeSide === "below" ? "▲"
          : (badgeSide === "above" ? "▼"
            : (badgeSide === "right" ? "◄" : "►"))

        property real pulsePhase: 0
        SequentialAnimation on pulsePhase {
          running: highlightWindow.visible && Style.duration(400) > 0
          loops: Animation.Infinite
          NumberAnimation { to: 1; duration: Style.duration(550); easing.type: Easing.InOutSine }
          NumberAnimation { to: 0; duration: Style.duration(550); easing.type: Easing.InOutSine }
        }

        // Exact-silhouette glowing spotlight around the hovered island.
        Item {
          x: Math.round(spotItem.px - spotItem.flares.left)
          y: Math.round(spotItem.py - spotItem.flares.top)
          width: Math.round(spotItem.pw + spotItem.flares.left + spotItem.flares.right)
          height: Math.round(spotItem.ph + spotItem.flares.top + spotItem.flares.bottom)

          Rectangle {
            visible: !spotItem.flares.active
            anchors.fill: parent
            topLeftRadius: spotItem.tlR
            topRightRadius: spotItem.trR
            bottomLeftRadius: spotItem.blR
            bottomRightRadius: spotItem.brR
            color: Util.alpha(Commons.Color.accent, 0.10 + spotItem.pulsePhase * 0.12)
          }

          BarBorderOverlay {
            anchors.fill: parent
            borderStyle: "glow"
            borderColor: Commons.Color.accent
            borderOpacity: 0.78 + spotItem.pulsePhase * 0.22
            borderWidth: Math.max(2, Style.space(3))
            topLeftRadius: spotItem.tlR
            topRightRadius: spotItem.trR
            bottomLeftRadius: spotItem.blR
            bottomRightRadius: spotItem.brR
            vertical: spotItem.isVert
            bodyWidth: spotItem.pw
            bodyHeight: spotItem.ph
            cornerTopLeftRadius: spotItem.radii.topLeft
            cornerTopRightRadius: spotItem.radii.topRight
            cornerBottomLeftRadius: spotItem.radii.bottomLeft
            cornerBottomRightRadius: spotItem.radii.bottomRight
            cornerTopLeft: spotItem.panel ? spotItem.panel.islandCornerTopLeft : "in"
            cornerTopRight: spotItem.panel ? spotItem.panel.islandCornerTopRight : "in"
            cornerBottomLeft: spotItem.panel ? spotItem.panel.islandCornerBottomLeft : "in"
            cornerBottomRight: spotItem.panel ? spotItem.panel.islandCornerBottomRight : "in"
          }
        }

        // Directional pointer badge pointing directly at this island.
        Rectangle {
          id: pointerBadge
          readonly property real nudge: Math.round(spotItem.pulsePhase * Style.space(4))
          width: pointerRow.implicitWidth + Style.space(18)
          height: pointerRow.implicitHeight + Style.space(10)
          radius: Math.round(height / 2)
          color: Util.alpha(Commons.Color.popups.background, 0.95)
          border.width: Math.max(1, Style.space(2))
          border.color: Commons.Color.accent

          x: {
            if (spotItem.badgeSide === "below" || spotItem.badgeSide === "above") {
              return Util.clamp(
                Math.round(spotItem.px + (spotItem.pw - width) / 2),
                Style.space(8),
                Math.max(Style.space(8), highlightWindow.width - width - Style.space(8))
              )
            }
            if (spotItem.badgeSide === "right") {
              return Math.min(highlightWindow.width - width - Style.space(8), Math.round(spotItem.px + spotItem.pw + spotItem.gap + nudge))
            }
            return Math.max(Style.space(8), Math.round(spotItem.px - width - spotItem.gap - nudge))
          }
          y: {
            if (spotItem.badgeSide === "left" || spotItem.badgeSide === "right") {
              return Util.clamp(
                Math.round(spotItem.py + (spotItem.ph - height) / 2),
                Style.space(8),
                Math.max(Style.space(8), highlightWindow.height - height - Style.space(8))
              )
            }
            if (spotItem.badgeSide === "below") {
              return Math.min(highlightWindow.height - height - Style.space(8), Math.round(spotItem.py + spotItem.ph + spotItem.gap + nudge))
            }
            return Math.max(Style.space(8), Math.round(spotItem.py - height - spotItem.gap - nudge))
          }

          RowLayout {
            id: pointerRow
            anchors.centerIn: parent
            spacing: Style.space(6)

            Text {
              visible: spotItem.badgeSide !== "left"
              textFormat: Text.PlainText
              text: spotItem.arrowGlyph
              color: Commons.Color.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              text: spotItem.labelName
              color: Commons.Color.popups.text
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              visible: spotItem.badgeSide === "left"
              textFormat: Text.PlainText
              text: spotItem.arrowGlyph
              color: Commons.Color.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }
      }
    }
  }

  component LeftModules: ModuleList {
    keys: root.mainLayoutSections.left
    region: "left"
    fixedEdge: "start"
  }

  component RightModules: ModuleList {
    keys: root.mainLayoutSections.right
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

    CenterGestureArea { anchors.fill: parent; panel: centerRoot.window }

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
    readonly property bool panelVertical: window ? window.islandVertical : root.vertical
    readonly property int panelBarSize: window ? window.thickness : root.barSize
    readonly property real beginExtent: panelVertical ? beginList.height : beginList.width

    implicitWidth: panelVertical ? panelBarSize : beginList.width + centerBox.width + endList.width
    implicitHeight: panelVertical ? beginList.height + centerBox.height + endList.height : panelBarSize

    ModuleList {
      id: beginList
      keys: sections.active ? root.mainLayoutSections.centerBegin : []
      window: sections.active ? sections.window : null
      pool: sections.pool
      region: "centerBegin"
      fixedEdge: "end"
      x: sections.panelVertical ? Math.round((sections.width - width) / 2) : centerBox.x - width
      y: sections.panelVertical ? centerBox.y - height : Math.round((sections.height - height) / 2)
    }

    ModuleList {
      id: endList
      keys: sections.active ? root.mainLayoutSections.centerEnd : []
      window: sections.active ? sections.window : null
      pool: sections.pool
      region: "centerEnd"
      fixedEdge: sections.besideRight ? "end" : "start"
      x: sections.panelVertical ? Math.round((sections.width - width) / 2) : centerBox.x + centerBox.width
      y: sections.panelVertical ? centerBox.y + centerBox.height : Math.round((sections.height - height) / 2)
    }

    CenterBox {
      id: centerBox
      window: sections.window
      pool: sections.pool
      active: sections.active
      fixedEdge: sections.besideRight ? "end" : "center"
      crossSize: sections.panelVertical ? sections.width : sections.height
      x: sections.panelVertical ? 0 : (sections.besideRight || sections.compact ? beginList.width : Math.round((sections.width - width) / 2))
      y: sections.panelVertical ? (sections.compact ? beginList.height : Math.round((sections.height - height) / 2)) : 0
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
    readonly property bool panelVertical: window ? window.islandVertical : root.vertical
    readonly property bool dragHere: active && !!root.barDragSource && !!window && root.sameScreen(root.barDragScreen, window.screen)
    readonly property bool dropInto: dragHere && root.barDragRegion === "center"
    readonly property real extent: panelVertical ? boxList.height : boxList.width

    width: panelVertical ? crossSize : extent
    height: panelVertical ? extent : crossSize

    Component.onCompleted: root.registerCenterBox(box)
    Component.onDestruction: root.unregisterCenterBox(box)

    ModuleList {
      id: boxList
      keys: box.active ? root.mainLayoutSections.center : []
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
      vertical: box.panelVertical
      length: box.extent
      dropInto: box.dropInto
      x: box.panelVertical ? Math.round((box.width - across) / 2) : 0
      y: box.panelVertical ? 0 : Math.round((box.height - across) / 2)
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
    property bool vertical: root.vertical
    property real length: 0
    property bool dropInto: false
    readonly property real across: Math.max(1, (vertical ? root.barDragGhostWidth : root.barDragGhostHeight) - Style.space(1) * 2)

    width: vertical ? across : Math.max(1, length)
    height: vertical ? Math.max(1, length) : across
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
    readonly property bool panelVertical: window ? window.islandVertical : root.vertical
    readonly property int place: modelData.place
    readonly property var dragged: root.barDragSource
    // How much of the room is open here, along the bar.
    readonly property real length: dragged ? (root.barDragLengths[region + ":" + place] || 0) : 0

    clip: true
    implicitWidth: panelVertical ? (dragged ? dragged.widgetWidth : 0) : length
    implicitHeight: panelVertical ? length : (dragged ? dragged.widgetHeight : 0)
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.alignment: panelVertical
      ? (Qt.AlignHCenter | Qt.AlignTop)
      : (Qt.AlignLeft | Qt.AlignVCenter)

    Component.onCompleted: root.registerDragSpacer(spacer)
    Component.onDestruction: root.unregisterDragSpacer(spacer)

    RoomOutline {}

    Image {
      anchors.centerIn: parent
      width: spacer.dragged ? spacer.dragged.widgetWidth : 0
      height: spacer.dragged ? spacer.dragged.widgetHeight : 0
      source: root.barDragImageUrl
      fillMode: Image.PreserveAspectFit
      smooth: true
      opacity: 0.22
    }
  }

  component CenterGestureArea: MouseArea {
    id: gestureArea

    property var panel: null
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
      var win = panel || root.targetWindow(gestureArea)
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
        root.openSettings(panel ? panel.islandId : "")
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
    readonly property bool panelVertical: window ? window.islandVertical : root.vertical
    // Kept between updates, so a row stays the same object for as long as it
    // is shown (BarModel.sectionRows).
    property var rowMemo: ({})
    readonly property var listRows: BarModel.sectionRows(keys, root.sectionSpacers(region, window), rowMemo)

    visible: listRows.length > 0
    flow: panelVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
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
      keys: root.mainLayoutSections.tray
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

    property var window: null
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
    readonly property var hostWindow: owner && owner.window ? owner.window : (pool ? pool.window : null)
    readonly property string hostScreenName: hostWindow ? hostWindow.panelScreenName : ""
    readonly property string hostIslandId: hostWindow ? hostWindow.islandId : "main"
    readonly property var barCtx: hostWindow ? hostWindow.barContext : root
    readonly property bool hostVertical: hostWindow ? hostWindow.islandVertical : root.vertical
    readonly property int hostBarSize: hostWindow ? hostWindow.thickness : root.barSize
    readonly property int hostTextWeight: hostWindow ? hostWindow.islandTextWeight : ConfigStore.normalizeTextWeight(root.mainIslandCfg.textWeight, 600)
    readonly property real hostTextShadowAlpha: hostWindow ? hostWindow.islandTextShadowAlpha : Math.max(0, Math.min(1, Number(root.mainIslandCfg.textShadow || 0) / 100))
    readonly property color hostTextShadowColor: hostWindow ? hostWindow.islandTextShadowColor : "transparent"
    readonly property bool underFullscreen: !!hostWindow && !!hostWindow.underFullscreen
    readonly property string moduleName: root.entryId(entry)
    readonly property var moduleSettings: root.entrySettings(entry)
    readonly property string customType: root.customModuleType(entry)
    readonly property var registryMetadata: root.barWidgetRegistry.metadataFor(root.canonicalWidgetId(moduleName))
    readonly property bool firstParty: registryMetadata && registryMetadata.firstParty === true
    readonly property string pluginApiId: registered ? root.canonicalWidgetId(moduleName) : "bar-entry:" + moduleName
    readonly property string pluginApiCacheKey: BarModel.pluginBarApiCacheKey(hostScreenName, hostIslandId, pluginApiId)
    // Re-evaluate when the registry mutates (Component reference changes,
    // plugin enabled/disabled, etc.). Reading the `widgets` property creates
    // the binding dependency — the wrapped function call alone wouldn't.
    readonly property bool ownSettingsWidget: !customType && root.canonicalWidgetId(moduleName) === ConfigStore.PLUGIN_ID
    readonly property bool compactVerticalWorkspaces: hostVertical && root.canonicalWidgetId(moduleName) === "omarchy.workspaces"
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
    readonly property real widgetWidth: activeItem && activeItem.visible ? (hostVertical ? hostBarSize : activeItem.implicitWidth) : 0
    readonly property real widgetHeight: activeItem && activeItem.visible ? activeItem.implicitHeight : 0

    parent: owner ? owner.widgetHolder : pool
    width: widgetWidth
    height: widgetHeight
    onWidgetWidthChanged: {
      root.noteWidgetsMoved()
      Qt.callLater(syncWidgetTextStyle)
    }
    onWidgetHeightChanged: {
      root.noteWidgetsMoved()
      Qt.callLater(syncWidgetTextStyle)
    }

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
    onHostWindowChanged: injectProps()
    onHostScreenNameChanged: {
      injectProps()
      Qt.callLater(root.prunePluginBarApis)
    }
    onHostTextWeightChanged: Qt.callLater(syncWidgetTextStyle)
    onHostTextShadowAlphaChanged: Qt.callLater(syncWidgetTextStyle)
    onHostTextShadowColorChanged: Qt.callLater(syncWidgetTextStyle)
    onModuleSettingsChanged: injectProps()
    onFixedEdgeChanged: injectProps()
    onInTraySectionChanged: injectProps()
    onUnderFullscreenChanged: injectProps()

    Connections {
      target: root.canonicalWidgetId(host.moduleName) === "omarchy.workspaces" ? Hyprland.workspaces : null
      function onValuesChanged() { Qt.callLater(host.syncWidgetTextStyle) }
    }

    function isPureIconGlyph(str) {
      var s = String(str || "").trim()
      if (!s) return false
      if (/[A-Za-z0-9]/.test(s)) return false
      var code = s.codePointAt(0)
      return (code >= 0xe000 && code <= 0xf8ff)
        || (code >= 0xf0000 && code <= 0xffffd)
        || (code >= 0x100000 && code <= 0x10fffd)
    }

    function syncWidgetTextStyle() {
      if (typeof root === "undefined" || !root || !activeItem) return
      var weight = host.hostTextWeight
      var useShadow = host.hostTextShadowAlpha > 0
      var shadowCol = host.hostTextShadowColor
      var skipHost = ("sectionHost" in activeItem) ? activeItem.sectionHost : null
      var stack = [activeItem]
      while (stack.length > 0) {
        var node = stack.pop()
        if (!node || node === skipHost) continue
        if ("font" in node && "text" in node && "renderType" in node && "style" in node && "styleColor" in node) {
          if (!host.isPureIconGlyph(node.text)) {
            if (node.font.weight !== weight) node.font.weight = weight
            var targetStyle = useShadow ? Text.Raised : Text.Normal
            if (node.style !== targetStyle) node.style = targetStyle
            if (useShadow) node.styleColor = shadowCol
          }
          continue
        }
        var kids = node.children
        if (kids && kids.length > 0) {
          for (var i = 0; i < kids.length; i++) stack.push(kids[i])
        }
      }
    }

    // Omarchy's Tray.qml hardcodes TrayItem's cross-axis to Style.bar.iconSlot
    // (27px) instead of barSize, which is invisible on the stock 26-28px bar
    // but leaves tray icons centered with inset top/bottom margins on a taller
    // custom bar. Binding each TrayItem's cross-axis to hostBarSize matches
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
        return host.hostVertical ? host.hostBarSize : item.implicitWidth
      })
      item.height = Qt.binding(function() {
        if (!item.visible) return 0
        return host.hostVertical ? item.implicitHeight : host.hostBarSize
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
        ? barCtx : root.pluginBarApiFor(pluginApiId, moduleName, registered, barCtx, hostIslandId, hostScreenName)
      if ("moduleName" in target) target.moduleName = moduleName
      if ("settings" in target) target.settings = moduleSettings
      if ("underFullscreen" in target && ((registered && firstParty) || target.acceptsUnderFullscreen === true))
        target.underFullscreen = underFullscreen
      if (host.isTrayWidget) {
        syncTrayItemCrossAxis()
        Qt.callLater(syncTrayItemCrossAxis)
      }
      syncWidgetTextStyle()
      Qt.callLater(syncWidgetTextStyle)
    }

    Component {
      id: customCommandModuleComponent
      CustomCommandModule { entry: host.entry; bar: host.barCtx }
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
    readonly property bool panelVertical: window ? window.islandVertical : root.vertical
    readonly property string panelPosition: window ? window.islandPosition : root.position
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
      if (mark) return Math.max(Style.space(10), Math.round((panelVertical ? mark.height : mark.width) * 0.55))
      var key = panelVertical ? "openPanelIndicatorHeight" : "openPanelIndicatorWidth"
      var hint = activeItem && key in activeItem ? activeItem[key] : undefined
      if (hint !== undefined && hint !== null && hint > 0) return Math.round(hint)
      return Math.max(Style.space(10), Math.round((panelVertical ? slot.widgetHeight : slot.widgetWidth) * 0.55))
    }
    // A module holding several things a panel can open from (the tray's
    // icons) names the one whose panel is open, and the mark sits under it
    // rather than under the middle of the module.
    readonly property Item panelIndicatorItem: activeItem && "openPanelIndicatorItem" in activeItem ? activeItem.openPanelIndicatorItem : null
    readonly property real panelIndicatorCenter: {
      var mark = panelIndicatorItem
      if (!mark) return (panelVertical ? widgetArea.height : widgetArea.width) / 2
      // A menu opened while the drawer is still sliding open moves with it;
      // mapToItem alone would not re-run as the item moves.
      var reveal = "revealProgress" in activeItem ? activeItem.revealProgress : 0
      var point = mark.mapToItem(widgetArea, mark.width / 2, mark.height / 2)
      return panelVertical ? point.y : point.x
    }
    // The tray, or a clone of it, hosts the tray section in its drawer; one
    // inside the drawer does not, so the section never holds itself.
    readonly property bool hostsTraySection: region !== "tray" && !!activeItem && "sectionHost" in activeItem
    // Its drawer section is outlined while a widget that could go in it is
    // dragged on this monitor (including across islands), as the center box is.
    readonly property bool traySectionShown: hostsTraySection && root.traySectionDragActive && !!window && root.sameScreen(root.barDragScreen, window.screen)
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
    readonly property real liveAlong: panelVertical ? widgetHeight : widgetWidth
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
    implicitWidth: panelVertical ? widgetWidth : alongLength
    implicitHeight: panelVertical ? alongLength : widgetHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.alignment: panelVertical
      ? (Qt.AlignHCenter | Qt.AlignTop)
      : (Qt.AlignLeft | Qt.AlignVCenter)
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

      x: slot.panelVertical ? 0 : slot.widgetAlongOffset
      y: slot.panelVertical ? slot.widgetAlongOffset : 0
      width: slot.panelVertical ? slot.widgetWidth : slot.widgetAreaAlong
      height: slot.panelVertical ? slot.widgetAreaAlong : slot.widgetHeight
      clip: slot.dragSource || slot.removalPending

      RoomOutline { visible: slot.dragSource }

      // The whole tray, lit while a drop would land in its drawer section and
      // dark again the moment the pointer takes the widget out, so in and out
      // of the tray read at a glance. Under the icons, so they stay crisp.
      DropOutline {
        visible: slot.trayDropInto
        vertical: slot.panelVertical
        length: slot.panelVertical ? parent.height : parent.width
        dropInto: true
        color: Util.alpha(Commons.Color.accent, 0.15)
        x: slot.panelVertical ? Math.round((parent.width - across) / 2) : 0
        y: slot.panelVertical ? 0 : Math.round((parent.height - across) / 2)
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
        vertical: slot.panelVertical
        length: slot.panelVertical ? section.height : section.width
        x: slot.panelVertical ? Math.round((parent.width - across) / 2) : section.x
        y: slot.panelVertical ? section.y : Math.round((parent.height - across) / 2)
        z: 40
      }

      Rectangle {
        id: openPanelIndicator

        readonly property int inset: Style.space(2)

        visible: opacity > 0
        opacity: slot.panelOpen && !slot.dragSource ? 0.9 : 0
        color: Commons.Color.accent
        radius: Math.min(width, height) / 2
        width: slot.panelVertical ? Style.space(2) : slot.panelIndicatorExtent
        height: slot.panelVertical ? slot.panelIndicatorExtent : Style.space(2)
        // The mark sits on the module's inner edge — the one facing the
        // desktop — so it underlines a top bar, overlines a bottom one, and
        // points inward from a left or right one. It reads as pointing at the
        // panel that opens on that side.
        // Snap toward the start of the slot, matching native glyph rendering.
        x: slot.panelVertical
          ? (slot.panelPosition === "left" ? parent.width - width - inset : inset)
          : Math.floor(slot.panelIndicatorCenter - width / 2)
        y: slot.panelVertical
          ? Math.floor(slot.panelIndicatorCenter - height / 2)
          : (slot.panelPosition === "top" ? parent.height - height - inset : inset)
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

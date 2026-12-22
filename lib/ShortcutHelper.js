// Pure Hyprland bindings.lua inspection and safe managed-block updates
// for the `omarchy toggle bar` show/hide shortcut.

var BLOCK_START = "-- who-let-the-dock-bar:start"
var BLOCK_END = "-- who-let-the-dock-bar:end"

var PLUGIN_ID = "io.github.kevixx.who-let-the-dock-bar"

var DEFAULT_SHORTCUT = "SUPER + SHIFT + SPACE"

var PRESETS = [
  "SUPER + SHIFT + SPACE",
  "SUPER + ALT + B",
  "SUPER + B",
  "SUPER + SHIFT + CTRL + B"
]

var ISLAND_PRESETS = [
  "SUPER + ALT + B",
  "SUPER + CTRL + ALT + 1",
  "SUPER + CTRL + ALT + 2",
  "SUPER + CTRL + ALT + 3"
]

var SEARCH_PRESETS = [
  "SUPER + SHIFT + SLASH",
  "SUPER + ALT + P",
  "SUPER + ALT + D",
  "ALT + SHIFT + SPACE"
]

var DESKTOP_APPS_PRESETS = [
  "SUPER + CTRL + G",
  "SUPER + ALT + A",
  "SUPER + ALT + H",
  "ALT + SHIFT + G"
]

var ALLOWED_MODS = {
  SUPER: true,
  ALT: true,
  CTRL: true,
  CONTROL: true,
  SHIFT: true
}

var MOD_BITS = {
  SHIFT: 1,
  CTRL: 4,
  CONTROL: 4,
  ALT: 8,
  SUPER: 64
}

var MOD_MASK_ALL = 1 | 4 | 8 | 64

var KEYCODE_TO_KEY = {
  10: "1",
  11: "2",
  12: "3",
  13: "4",
  14: "5",
  15: "6",
  16: "7",
  17: "8",
  18: "9",
  19: "0",
  20: "MINUS",
  21: "EQUAL",
  34: "BRACKETLEFT",
  35: "BRACKETRIGHT",
  49: "GRAVE",
  59: "COMMA",
  60: "PERIOD",
  61: "SLASH",
  65: "SPACE"
}

var KEY_ALIASES = {
  DEL: "DELETE",
  ENTER: "RETURN",
  ESC: "ESCAPE",
  ASCIITILDE: "GRAVE"
}

function sanitizeIslandId(raw) {
  var id = String(raw || "").trim().toLowerCase()
  if (!id || id === "all" || id.length > 32) return ""
  if (!/^[a-z0-9_-]+$/.test(id)) return ""
  return id
}

function sanitizeLabel(raw, fallback) {
  var s = String(raw || "").replace(/[^A-Za-z0-9 _.-]/g, "").replace(/\s+/g, " ").trim()
  if (s.length > 32) s = s.slice(0, 32).trim()
  return s || String(fallback || "Bar Island")
}

function islandToggleCommand(islandId) {
  var id = sanitizeIslandId(islandId)
  if (!id) return ""
  return "omarchy-shell " + PLUGIN_ID + " toggleIsland " + id
}

function searchToggleCommand() {
  return "omarchy-shell " + PLUGIN_ID + " search"
}

function desktopAppsToggleCommand() {
  return "omarchy-shell " + PLUGIN_ID + " toggleDesktopApps"
}

// Validate and normalize a Hyprland key combination like "SUPER + SHIFT + SPACE".
// Strictly allowlists ASCII alphanumerics, underscores, plus, and spaces so the
// output is always safe as a Lua string literal and never accepts quotes or code.
function sanitizeCombo(raw) {
  var text = String(raw || "").trim()
  if (!text || text.length > 48) return ""
  if (!/^[A-Za-z0-9_+ ]+$/.test(text)) return ""
  var parts = text.split("+").map(function(p) { return p.trim() }).filter(function(p) { return p.length > 0 })
  if (parts.length < 2 || parts.length > 5) return ""
  var normalized = []
  for (var i = 0; i < parts.length; i++) {
    var token = parts[i]
    if (!/^[A-Za-z0-9_]+$/.test(token)) return ""
    var upper = token.toUpperCase()
    if (i < parts.length - 1) {
      if (!ALLOWED_MODS[upper]) return ""
      normalized.push(upper === "CONTROL" ? "CTRL" : upper)
    } else {
      normalized.push(upper)
    }
  }
  return normalized.join(" + ")
}

function normalizeKeyName(rawKey) {
  var key = String(rawKey || "").trim().toUpperCase()
  if (!key) return ""
  return KEY_ALIASES[key] || key
}

// Convert a shortcut chord into a modifier-order-independent Hyprland signature
// matching `hyprctl binds -j` (`modmask` bitflags + uppercase key name).
function comboToSpec(raw) {
  var clean = sanitizeCombo(raw)
  if (!clean) return null
  var parts = clean.split(" + ")
  var modmask = 0
  for (var i = 0; i < parts.length - 1; i++) {
    var bit = MOD_BITS[parts[i]] || 0
    if (!bit) return null
    modmask |= bit
  }
  var key = normalizeKeyName(parts[parts.length - 1])
  if (!key) return null
  return {
    combo: clean,
    modmask: modmask,
    key: key,
    sig: String(modmask) + ":" + key
  }
}

function combosEqual(a, b) {
  var sa = comboToSpec(a)
  var sb = comboToSpec(b)
  return !!(sa && sb && sa.sig === sb.sig)
}

function formatHyprBindAction(entry) {
  var desc = String((entry && entry.description) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var disp = String((entry && entry.dispatcher) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var arg = String((entry && entry.arg) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var hlMatch = /^HL\.Dispatcher\(([^)]+)\)$/.exec(disp)
  var cleanDisp = hlMatch ? hlMatch[1] : disp
  var concreteArg = arg && !/^\d+$/.test(arg) ? arg : ""
  if (desc) {
    if (cleanDisp && disp.indexOf("function:") !== 0 && concreteArg) {
      var detail = cleanDisp + " " + concreteArg
      if (detail.length > 64) detail = detail.slice(0, 61) + "..."
      return desc + " (" + detail + ")"
    }
    return desc
  }
  if (disp.indexOf("function:") === 0) return "Custom Hyprland binding"
  if (cleanDisp && concreteArg) return cleanDisp + " " + concreteArg
  return cleanDisp || "Hyprland binding"
}

function buildLiveBindRecord(entry, modmask, rawKey, resolvedKey) {
  var desc = String((entry && entry.description) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var disp = String((entry && entry.dispatcher) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var arg = String((entry && entry.arg) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var keycode = Number(entry && entry.keycode ? entry.keycode : 0) > 0 ? Math.round(Number(entry.keycode)) : 0
  var normRawKey = rawKey ? normalizeKeyName(rawKey) : ""
  var flags = [
    entry && entry.locked === true ? 1 : 0,
    entry && entry.release === true ? 1 : 0,
    entry && entry.repeat === true ? 1 : 0,
    entry && entry.longPress === true ? 1 : 0,
    entry && entry.non_consuming === true ? 1 : 0,
    entry && entry.catch_all === true ? 1 : 0
  ].join("")

  // A binding has stable, distinguishable identity when Hyprland reports
  // concrete dispatcher/argument details rather than an empty dispatcher, bare
  // `function:` without a live closure handle/arg, or an `HL.Dispatcher(...)`
  // wrapper missing its callback argument.
  var isFunctionDisp = disp.indexOf("function:") === 0
  var hasFunctionHandle = isFunctionDisp && disp.slice(9).trim().length > 0
  var isHlWrapper = disp.indexOf("HL.Dispatcher(") === 0
  var hasStableIdentity = isFunctionDisp
    ? (hasFunctionHandle || arg.length > 0)
    : (isHlWrapper ? arg.length > 0 : (disp.length > 0 || arg.length > 0))

  var identity = hasStableIdentity
    ? JSON.stringify([modmask, resolvedKey, normRawKey, keycode, desc, disp, arg, flags])
    : ""

  return {
    label: formatHyprBindAction(entry),
    description: desc,
    dispatcher: disp,
    arg: arg,
    key: normRawKey,
    keycode: keycode,
    flags: flags,
    identity: identity,
    ambiguous: !hasStableIdentity
  }
}

// Parse `hyprctl binds -j` JSON output into a lookup table indexed by canonical
// signature (`"<modmask>:<KEY>"`), resolving both keysym and X11 keycode binds.
// Preserves full per-binding records without deduplicating display labels so
// distinct bindings sharing a description or generic label stay distinguishable.
// Returns `{ ok: true, bindsBySig }` on valid JSON array or `{ ok: false, bindsBySig: {} }`.
function parseHyprlandBindsJson(rawJson) {
  var text = String(rawJson || "").trim()
  if (!text) return { ok: false, bindsBySig: {} }
  var parsed
  try {
    parsed = JSON.parse(text)
  } catch (e) {
    return { ok: false, bindsBySig: {} }
  }
  if (!Array.isArray(parsed)) return { ok: false, bindsBySig: {} }

  var bindsBySig = {}
  for (var i = 0; i < parsed.length; i++) {
    var entry = parsed[i]
    if (!entry || typeof entry !== "object") continue
    if (entry.mouse === true) continue
    if (String(entry.submap || "").trim().length > 0) continue

    var modmask = Number(entry.modmask || 0) & MOD_MASK_ALL
    var rawKey = String(entry.key || "").trim()
    if (rawKey.indexOf("mouse") === 0 || rawKey.indexOf("switch:") === 0) continue

    var key = ""
    if (rawKey) {
      key = normalizeKeyName(rawKey)
    } else if (Number(entry.keycode || 0) > 0) {
      var kc = Math.round(Number(entry.keycode))
      key = KEYCODE_TO_KEY[kc] || ("CODE:" + kc)
    }
    if (!key) continue

    var sig = String(modmask) + ":" + key
    var record = buildLiveBindRecord(entry, modmask, rawKey, key)
    if (!bindsBySig[sig]) bindsBySig[sig] = []
    bindsBySig[sig].push(record)
  }
  return { ok: true, bindsBySig: bindsBySig }
}

function normalizeLiveBindItem(item) {
  if (item && typeof item === "object" && !Array.isArray(item)) {
    var label = String(item.label || "").trim() || formatHyprBindAction(item)
    var identity = String(item.identity || "").trim()
    var ambiguous = item.ambiguous === true || identity.length === 0
    return {
      label: label,
      description: String(item.description || "").trim(),
      dispatcher: String(item.dispatcher || "").trim(),
      arg: String(item.arg || "").trim(),
      key: String(item.key || "").trim(),
      keycode: Number(item.keycode || 0) > 0 ? Math.round(Number(item.keycode)) : 0,
      flags: String(item.flags || ""),
      identity: ambiguous ? "" : identity,
      ambiguous: ambiguous
    }
  }
  var text = String(item || "").trim()
  if (!text) return null
  // Unstructured display-only string has no verifiable execution details.
  return {
    label: text,
    description: "",
    dispatcher: "",
    arg: "",
    key: "",
    keycode: 0,
    flags: "",
    identity: "",
    ambiguous: true
  }
}

function matchesOwnLiveEntry(rec, ownNames, ownCommand) {
  if (!rec) return false
  var nameMatched = false
  if (rec.description && ownNames[rec.description.toLowerCase()] === true) nameMatched = true
  else if (rec.label && ownNames[rec.label.toLowerCase()] === true) nameMatched = true
  if (!nameMatched) return false

  // If Hyprland reports an explicit non-wrapper `exec` command, verify it
  // actually targets our command rather than another binding sharing our label.
  var cmd = String(ownCommand || "").trim()
  if (cmd && rec.dispatcher && rec.dispatcher.indexOf("HL.Dispatcher(") !== 0 && rec.dispatcher.indexOf("function:") !== 0) {
    if (rec.arg && rec.arg.indexOf(cmd) === -1) return false
  }
  return true
}

// Check whether `rawCombo` is already occupied in live Hyprland bindings or by
// another scope of this plugin. Returns null when free (or unambiguously owned
// exclusively by the target scope itself), or
// `{ combo, sig, actions, summary, entries, identities, pluginOwner, isExternal, ambiguous }`.
function findLiveBindingConflict(liveBindsBySig, rawCombo, options) {
  var spec = comboToSpec(rawCombo)
  if (!spec) return null
  var opts = options && typeof options === "object" ? options : {}
  var ownSpec = opts.currentOwnCombo ? comboToSpec(opts.currentOwnCombo) : null
  var isOwnChord = !!(ownSpec && ownSpec.sig === spec.sig)
  var ownCommand = String(opts.ownCommand || "").trim()

  var ownNames = {}
  if (Array.isArray(opts.ownActionNames)) {
    for (var n = 0; n < opts.ownActionNames.length; n++) {
      var nm = String(opts.ownActionNames[n] || "").trim().toLowerCase()
      if (nm) ownNames[nm] = true
    }
  }

  var liveMap = liveBindsBySig && typeof liveBindsBySig === "object" ? liveBindsBySig : {}
  var pluginMap = opts.pluginOwnersBySig && typeof opts.pluginOwnersBySig === "object" ? opts.pluginOwnersBySig : {}
  var rawLive = Array.isArray(liveMap[spec.sig]) ? liveMap[spec.sig] : []
  var pluginOwner = String(pluginMap[spec.sig] || "").trim()

  var parsedLive = []
  var ownMatchIndices = []
  for (var i = 0; i < rawLive.length; i++) {
    var rec = normalizeLiveBindItem(rawLive[i])
    if (!rec) continue
    parsedLive.push(rec)
    if (isOwnChord && matchesOwnLiveEntry(rec, ownNames, ownCommand)) {
      ownMatchIndices.push(parsedLive.length - 1)
    }
  }

  // Only skip our own live binding when ownership is unambiguous (a single
  // matching own entry). Multiple matching entries on the same chord could
  // hide a foreign binding sharing the same description, so treat as conflict.
  var skipOwnIndex = (isOwnChord && ownMatchIndices.length === 1) ? ownMatchIndices[0] : -1
  var ambiguous = isOwnChord && ownMatchIndices.length > 1

  var entries = []
  var identities = []
  var labelCounts = {}
  var labelOrder = []
  for (var j = 0; j < parsedLive.length; j++) {
    if (j === skipOwnIndex) continue
    var item = parsedLive[j]
    entries.push(item)
    if (item.ambiguous || !item.identity) {
      ambiguous = true
    } else {
      identities.push(item.identity)
    }
    if (!labelCounts[item.label]) {
      labelCounts[item.label] = 0
      labelOrder.push(item.label)
    }
    labelCounts[item.label]++
  }

  var isExternal = entries.length > 0 && !pluginOwner
  if (pluginOwner && !isOwnChord && entries.length === 0) {
    labelOrder.push(pluginOwner)
    labelCounts[pluginOwner] = 1
    identities.push("plugin:" + pluginOwner)
  }

  if (entries.length === 0 && labelOrder.length === 0) return null

  var actions = []
  for (var k = 0; k < labelOrder.length; k++) {
    var lbl = labelOrder[k]
    actions.push(labelCounts[lbl] > 1 ? (lbl + " (×" + labelCounts[lbl] + ")") : lbl)
  }

  identities.sort()
  return {
    combo: spec.combo,
    sig: spec.sig,
    actions: actions,
    summary: actions.join(" / "),
    entries: entries,
    identities: identities,
    pluginOwner: pluginOwner,
    isExternal: isExternal,
    ambiguous: ambiguous
  }
}

// Build a canonical owner identity key for a live conflict from the full sorted
// multiset of stable binding identities (modmask, key/keycode, description,
// dispatcher, arg, flags) plus pluginOwner — never from deduplicated display
// labels. Returns "" when ownership is ambiguous or lacks stable details so
// callers always ask again instead of silently replacing an unverified binding.
function conflictOwnerKey(conflict) {
  if (!conflict || typeof conflict !== "object") return ""
  if (conflict.ambiguous === true) return ""
  var sig = String(conflict.sig || "").trim()
  var ids = Array.isArray(conflict.identities) ? conflict.identities : null
  if (!sig || !ids || ids.length === 0) return ""
  var cleaned = []
  for (var i = 0; i < ids.length; i++) {
    var id = String(ids[i] || "").trim()
    if (!id) return ""
    cleaned.push(id)
  }
  cleaned.sort()
  var owner = String(conflict.pluginOwner || "").trim()
  return sig + "::" + JSON.stringify(owner) + "::" + JSON.stringify(cleaned)
}

// True when `currentConflict` can proceed without prompting again given the
// conflict the user explicitly confirmed (`confirmedConflict`).
// - Free chord (`!currentConflict`) -> safe to proceed.
// - Unconfirmed or ambiguous conflict -> must prompt.
// - Confirmed conflict matching the exact live binding identity multiset ->
//   safe to proceed; any replaced, added, or ambiguous binding forces a fresh
//   confirmation dialog.
function isConflictConfirmed(currentConflict, confirmedConflict) {
  if (!currentConflict) return true
  if (!confirmedConflict) return false
  if (currentConflict.ambiguous === true || confirmedConflict.ambiguous === true) return false
  var curKey = conflictOwnerKey(currentConflict)
  var confKey = conflictOwnerKey(confirmedConflict)
  return curKey.length > 0 && curKey === confKey
}

// Scan ~/.config/hypr/bindings.lua top-to-bottom the way Hyprland executes it:
// track active global and per-island bindings while respecting `hl.unbind(...)`
// and `o.rebind(...)` calls that override or clear earlier lines.
function scanBindings(luaText) {
  var text = String(luaText || "")
  var globalCombo = ""
  var searchCombo = ""
  var desktopAppsCombo = ""
  var islands = {}
  var defaultReplaced = false
  if (!text) {
    return { globalCombo: "", searchCombo: "", desktopAppsCombo: "", islands: {}, defaultReplaced: false }
  }

  var lines = text.split(/\r?\n/)
  var cmdPrefix = "omarchy-shell " + PLUGIN_ID + " toggleIsland "
  var searchCmd = searchToggleCommand()
  var desktopAppsCmd = desktopAppsToggleCommand()

  function clearCombo(combo) {
    if (!combo) return
    if (combosEqual(globalCombo, combo)) globalCombo = ""
    if (combosEqual(searchCombo, combo)) searchCombo = ""
    if (combosEqual(desktopAppsCombo, combo)) desktopAppsCombo = ""
    var keys = Object.keys(islands)
    for (var k = 0; k < keys.length; k++) {
      if (combosEqual(islands[keys[k]], combo)) delete islands[keys[k]]
    }
  }

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (!line || line.indexOf("--") === 0) continue

    var unbindMatch = line.match(/hl\.unbind\(\s*"([^"]+)"\s*\)/)
    if (unbindMatch && unbindMatch[1]) {
      var unbound = sanitizeCombo(unbindMatch[1])
      if (unbound) {
        clearCombo(unbound)
        if (combosEqual(unbound, DEFAULT_SHORTCUT)) defaultReplaced = true
      }
      continue
    }

    var bindToggleMatch = line.match(/o\.bind_toggle\(\s*"([^"]+)"\s*,\s*[^,]+,\s*"([^"]+)"/)
    if (bindToggleMatch) {
      var btCombo = sanitizeCombo(bindToggleMatch[1])
      var btTarget = String(bindToggleMatch[2] || "").trim()
      if (btCombo && btTarget === "bar") {
        globalCombo = btCombo
      }
      continue
    }

    var bindMatch = line.match(/o\.(bind|rebind)\(\s*"([^"]+)"\s*,\s*(?:"([^"]*)"|nil)\s*,\s*"([^"]+)"/)
    if (bindMatch) {
      var kind = bindMatch[1]
      var combo = sanitizeCombo(bindMatch[2])
      var cmd = String(bindMatch[4] || "").trim()
      if (!combo) continue
      if (kind === "rebind") {
        clearCombo(combo)
        if (combosEqual(combo, DEFAULT_SHORTCUT)) defaultReplaced = true
      }
      if (cmd.indexOf("omarchy toggle bar") !== -1 || cmd.indexOf("omarchy-toggle-bar") !== -1) {
        globalCombo = combo
      } else if (cmd === searchCmd) {
        searchCombo = combo
      } else if (cmd === desktopAppsCmd) {
        desktopAppsCombo = combo
      } else if (cmd.indexOf(cmdPrefix) === 0) {
        var id = sanitizeIslandId(cmd.slice(cmdPrefix.length))
        if (id) islands[id] = combo
      }
      continue
    }

    var anyRebindMatch = line.match(/o\.rebind\(\s*"([^"]+)"/)
    if (anyRebindMatch && anyRebindMatch[1]) {
      var rebCombo = sanitizeCombo(anyRebindMatch[1])
      if (rebCombo) {
        clearCombo(rebCombo)
        if (combosEqual(rebCombo, DEFAULT_SHORTCUT)) defaultReplaced = true
      }
    }
  }

  return {
    globalCombo: globalCombo,
    searchCombo: searchCombo,
    desktopAppsCombo: desktopAppsCombo,
    islands: islands,
    defaultReplaced: defaultReplaced
  }
}

// Find the active `omarchy toggle bar` binding inside ~/.config/hypr/bindings.lua.
function detectToggleBinding(luaText) {
  return scanBindings(luaText).globalCombo
}

// Find the active multifunctional search bar binding inside ~/.config/hypr/bindings.lua.
function detectSearchBinding(luaText) {
  return scanBindings(luaText).searchCombo
}

// Find the active Wallpaper App Grid show/hide binding inside ~/.config/hypr/bindings.lua.
function detectDesktopAppsBinding(luaText) {
  return scanBindings(luaText).desktopAppsCombo
}

// True when Omarchy's built-in DEFAULT_SHORTCUT (`SUPER + SHIFT + SPACE`) has
// not been unbound or rebound to something else in ~/.config/hypr/bindings.lua.
function isDefaultToggleActive(luaText) {
  var state = scanBindings(luaText)
  if (state.globalCombo) return state.globalCombo === DEFAULT_SHORTCUT
  return !state.defaultReplaced
}

// Split text into logical lines while tracking newline convention and trailing newline.
function splitLines(source) {
  var eol = source.indexOf("\r\n") !== -1 ? "\r\n" : "\n"
  if (source.length === 0) {
    return { lines: [], eol: eol, hadTrailingNewline: false }
  }
  var normalized = source.replace(/\r\n/g, "\n")
  var hadTrailingNewline = normalized.charAt(normalized.length - 1) === "\n"
  var body = hadTrailingNewline ? normalized.slice(0, -1) : normalized
  return {
    lines: body.split("\n"),
    eol: eol,
    hadTrailingNewline: hadTrailingNewline
  }
}

function classifyMarkerLine(trimmed) {
  if (trimmed === BLOCK_START) return "start"
  if (trimmed === BLOCK_END) return "end"
  if (/^--\s*who-let-the-dock-bar(?:\s*[:_-]\s*|\s+)st[a-z0-9_-]*\s*$/i.test(trimmed)) return "broken_start"
  if (/^--\s*who-let-the-dock-bar(?:\s*[:_-]\s*|\s+)en[a-z0-9_-]*\s*$/i.test(trimmed)) return "broken_end"
  if (/^--\s*who-let-the-dock-bar\s*:/i.test(trimmed)) return "broken_marker"
  return ""
}

// Locate standalone marker lines (ignoring marker substrings embedded inside
// unrelated comments, strings, or code). Also flags typo'd near-miss markers
// like `-- who-let-the-dock-bar:strt` as ambiguous so normal writes never
// append a duplicate block underneath a broken one.
// Returns:
//   { status: "none" }
//   { status: "single", startIndex: <int>, endIndex: <int> }
//   { status: "ambiguous" }
function locateManagedBlock(lines) {
  var starts = []
  var ends = []
  var broken = []
  for (var i = 0; i < lines.length; i++) {
    var kind = classifyMarkerLine(lines[i].trim())
    if (kind === "start") starts.push(i)
    else if (kind === "end") ends.push(i)
    else if (kind) broken.push(i)
  }
  if (starts.length === 0 && ends.length === 0 && broken.length === 0) {
    return { status: "none" }
  }
  if (broken.length === 0 && starts.length === 1 && ends.length === 1 && starts[0] < ends[0]) {
    return { status: "single", startIndex: starts[0], endIndex: ends[0] }
  }
  return { status: "ambiguous" }
}

function emptyManagedState() {
  return { globalCombo: "", searchCombo: "", desktopAppsCombo: "", islands: [] }
}

function countManagedStateEntries(state) {
  if (!state || typeof state !== "object") return 0
  var n = 0
  if (comboToSpec(state.globalCombo)) n++
  if (comboToSpec(state.searchCombo)) n++
  if (comboToSpec(state.desktopAppsCombo)) n++
  if (Array.isArray(state.islands)) {
    for (var i = 0; i < state.islands.length; i++) {
      if (state.islands[i] && sanitizeIslandId(state.islands[i].id) && comboToSpec(state.islands[i].combo)) n++
    }
  }
  return n
}

function inspectManagedBodyLines(lines, startIndex, endIndex) {
  var issues = []
  var unbindSigsBefore = {}
  var unbindRecords = []
  var bindSigs = {}
  var cmdPrefix = "omarchy-shell " + PLUGIN_ID + " toggleIsland "
  var searchCmd = searchToggleCommand()
  var desktopAppsCmd = desktopAppsToggleCommand()

  for (var i = startIndex + 1; i < endIndex; i++) {
    var rawLine = String(lines[i] || "")
    var trimmed = rawLine.trim()
    if (!trimmed || trimmed.indexOf("--") === 0) continue

    var unbindExact = trimmed.match(/^hl\.unbind\(\s*"([^"]*)"\s*\)\s*(?:--.*)?$/)
    if (unbindExact) {
      var uSpec = comboToSpec(unbindExact[1])
      if (!uSpec) {
        issues.push({ lineNumber: i + 1, line: trimmed, reason: "invalid_combo" })
      } else {
        unbindSigsBefore[uSpec.sig] = true
        unbindRecords.push({ lineNumber: i + 1, line: trimmed, sig: uSpec.sig })
      }
      continue
    }

    var bindExact = trimmed.match(/^o\.(bind|rebind)\(\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"\s*\)\s*(?:--.*)?$/)
    if (bindExact) {
      var bSpec = comboToSpec(bindExact[2])
      var cmd = String(bindExact[4] || "").trim()
      if (!bSpec) {
        issues.push({ lineNumber: i + 1, line: trimmed, reason: "invalid_combo" })
        continue
      }
      var isKnownCmd = (cmd === "omarchy toggle bar" || cmd === "omarchy-toggle-bar"
        || cmd === searchCmd || cmd === desktopAppsCmd
        || (cmd.indexOf(cmdPrefix) === 0 && sanitizeIslandId(cmd.slice(cmdPrefix.length)) !== ""))
      if (!isKnownCmd) {
        issues.push({ lineNumber: i + 1, line: trimmed, reason: "unknown_command" })
        continue
      }
      if (bindSigs[bSpec.sig]) {
        issues.push({ lineNumber: i + 1, line: trimmed, reason: "duplicate_combo" })
        continue
      }
      bindSigs[bSpec.sig] = true
      if (!unbindSigsBefore[bSpec.sig]) {
        issues.push({ lineNumber: i + 1, line: trimmed, reason: "missing_unbind" })
      }
      continue
    }

    issues.push({ lineNumber: i + 1, line: trimmed, reason: "unrecognized_line" })
  }

  for (var u = 0; u < unbindRecords.length; u++) {
    if (!bindSigs[unbindRecords[u].sig]) {
      issues.push({ lineNumber: unbindRecords[u].lineNumber, line: unbindRecords[u].line, reason: "orphan_unbind" })
    }
  }

  var bodyLines = lines.slice(startIndex + 1, endIndex)
  var validEntries = parseManagedEntries(bodyLines)
  var validCount = countManagedStateEntries(validEntries)
  if (validCount === 0 && issues.length === 0) {
    issues.push({ lineNumber: startIndex + 1, line: String(lines[startIndex] || "").trim(), reason: "empty_block" })
  }

  issues.sort(function(a, b) { return a.lineNumber - b.lineNumber })
  return { issues: issues, validEntries: validEntries, validCount: validCount }
}

// Inspect the managed `-- who-let-the-dock-bar:start ... :end` block inside
// `~/.config/hypr/bindings.lua` for manual edits, typos, syntax errors,
// broken markers, unknown commands, or orphaned/missing unbinds.
function inspectManagedBlock(luaText) {
  var source = String(luaText || "")
  var parsed = splitLines(source)
  var lines = parsed.lines
  var markers = []
  var startLike = []
  var endLike = []
  var otherBroken = []

  for (var i = 0; i < lines.length; i++) {
    var trimmed = lines[i].trim()
    var kind = classifyMarkerLine(trimmed)
    if (!kind) continue
    var rec = { index: i, lineNumber: i + 1, line: trimmed, kind: kind }
    markers.push(rec)
    if (kind === "start" || kind === "broken_start") startLike.push(rec)
    else if (kind === "end" || kind === "broken_end") endLike.push(rec)
    else otherBroken.push(rec)
  }

  if (markers.length === 0) {
    return {
      status: "none",
      ok: true,
      hasBlock: false,
      validEntries: emptyManagedState(),
      validCount: 0,
      issues: [],
      canRepair: false,
      repairableRange: null
    }
  }

  var exactSingle = markers.length === 2
    && markers[0].kind === "start"
    && markers[1].kind === "end"
    && markers[0].index < markers[1].index

  if (exactSingle) {
    var body = inspectManagedBodyLines(lines, markers[0].index, markers[1].index)
    return {
      status: body.issues.length === 0 ? "ok" : "malformed_lines",
      ok: body.issues.length === 0,
      hasBlock: true,
      validEntries: body.validEntries,
      validCount: body.validCount,
      issues: body.issues,
      canRepair: body.issues.length > 0,
      repairableRange: { startIndex: markers[0].index, endIndex: markers[1].index }
    }
  }

  // Broken, typo'd, missing, reversed, or duplicate markers.
  var issues = []
  for (var m = 0; m < markers.length; m++) {
    var mk = markers[m]
    if (mk.kind !== "start" && mk.kind !== "end") {
      issues.push({ lineNumber: mk.lineNumber, line: mk.line, reason: "broken_marker" })
    }
  }

  var hasClearPair = otherBroken.length === 0
    && startLike.length === 1
    && endLike.length === 1
    && startLike[0].index < endLike[0].index

  var validEntries = emptyManagedState()
  var validCount = 0
  var repairableRange = null

  if (hasClearPair) {
    repairableRange = { startIndex: startLike[0].index, endIndex: endLike[0].index }
    var pairBody = inspectManagedBodyLines(lines, repairableRange.startIndex, repairableRange.endIndex)
    validEntries = pairBody.validEntries
    validCount = pairBody.validCount
    for (var pi = 0; pi < pairBody.issues.length; pi++) {
      issues.push(pairBody.issues[pi])
    }
  } else {
    for (var am = 0; am < markers.length; am++) {
      if (markers[am].kind === "start" || markers[am].kind === "end") {
        issues.push({ lineNumber: markers[am].lineNumber, line: markers[am].line, reason: "broken_marker" })
      }
    }
  }

  issues.sort(function(a, b) { return a.lineNumber - b.lineNumber })
  return {
    status: "broken_markers",
    ok: false,
    hasBlock: true,
    validEntries: validEntries,
    validCount: validCount,
    issues: issues,
    canRepair: hasClearPair,
    repairableRange: repairableRange
  }
}

// Safely repair a damaged managed block (malformed lines or typo'd paired
// markers) strictly inside `[startIndex..endIndex]`, never touching personal
// user bindings outside the block. Refuses unpaired/ambiguous markers.
function repairManagedBlock(luaText, fallbackState) {
  var source = String(luaText || "")
  var insp = inspectManagedBlock(source)
  if (insp.ok) {
    return { ok: true, error: "", content: source, changed: false, restoredCount: insp.validCount }
  }
  if (!insp.canRepair || !insp.repairableRange) {
    return { ok: false, error: "ambiguous_markers", content: source, changed: false, restoredCount: 0 }
  }

  var parsed = splitLines(source)
  var startIndex = insp.repairableRange.startIndex
  var endIndex = insp.repairableRange.endIndex
  var targetState = (fallbackState && typeof fallbackState === "object") ? fallbackState : insp.validEntries
  var blockLines = renderManagedBlockLines(targetState)
  var restoredCount = countManagedStateEntries(targetState)

  var nextContent
  if (blockLines.length === 0) {
    var before = parsed.lines.slice(0, startIndex)
    var after = parsed.lines.slice(endIndex + 1)
    while (before.length > 0 && before[before.length - 1].trim() === "") before.pop()
    while (after.length > 0 && after[0].trim() === "") after.shift()
    var trimmedLines
    if (before.length === 0) trimmedLines = after
    else if (after.length === 0) trimmedLines = before
    else trimmedLines = before.concat([""], after)
    nextContent = trimmedLines.length > 0 ? (trimmedLines.join(parsed.eol) + parsed.eol) : ""
  } else {
    var nextLines = parsed.lines.slice(0, startIndex)
      .concat(blockLines)
      .concat(parsed.lines.slice(endIndex + 1))
    nextContent = nextLines.join(parsed.eol) + parsed.eol
  }

  return {
    ok: true,
    error: "",
    content: nextContent,
    changed: nextContent !== source,
    restoredCount: restoredCount
  }
}

// Find all active per-island toggle bindings inside ~/.config/hypr/bindings.lua.
// Matches `o.bind("<combo>", "<label>", "omarchy-shell io.github.kevixx.who-let-the-dock-bar toggleIsland <id>")`.
// Returns a map { [islandId]: combo }.
function detectIslandBindings(luaText) {
  return scanBindings(luaText).islands
}

// Parse entries inside our single managed block so updates to the global bar
// binding or any island binding preserve all other managed bindings intact.
function parseManagedEntries(blockLines) {
  var globalCombo = ""
  var searchCombo = ""
  var desktopAppsCombo = ""
  var islandOrder = []
  var islandsById = {}
  var cmdPrefix = "omarchy-shell " + PLUGIN_ID + " toggleIsland "
  var searchCmd = searchToggleCommand()
  var desktopAppsCmd = desktopAppsToggleCommand()

  for (var i = 0; i < blockLines.length; i++) {
    var line = String(blockLines[i] || "").trim()
    if (!line || line.indexOf("--") === 0) continue
    var match = line.match(/o\.(?:bind|rebind)\(\s*"([^"]+)"\s*,\s*"([^"]*)"\s*,\s*"([^"]+)"/)
    if (!match) continue
    var combo = sanitizeCombo(match[1])
    var label = String(match[2] || "").trim()
    var cmd = String(match[3] || "").trim()
    if (!combo) continue

    if (cmd === "omarchy toggle bar" || cmd === "omarchy-toggle-bar") {
      globalCombo = combo
      continue
    }
    if (cmd === searchCmd) {
      searchCombo = combo
      continue
    }
    if (cmd === desktopAppsCmd) {
      desktopAppsCombo = combo
      continue
    }
    if (cmd.indexOf(cmdPrefix) === 0) {
      var id = sanitizeIslandId(cmd.slice(cmdPrefix.length))
      if (!id) continue
      if (!islandsById[id]) islandOrder.push(id)
      islandsById[id] = { id: id, combo: combo, label: sanitizeLabel(label, "Toggle Bar Island") }
    }
  }

  var islands = []
  for (var j = 0; j < islandOrder.length; j++) {
    islands.push(islandsById[islandOrder[j]])
  }
  return { globalCombo: globalCombo, searchCombo: searchCombo, desktopAppsCombo: desktopAppsCombo, islands: islands }
}

function renderManagedBlockLines(state) {
  var lines = [BLOCK_START]
  var usedSigs = {}
  var count = 0
  var globalSpec = comboToSpec(state.globalCombo)
  if (globalSpec) {
    lines.push('hl.unbind("' + globalSpec.combo + '")')
    lines.push('o.bind("' + globalSpec.combo + '", "Toggle Bar", "omarchy toggle bar")')
    usedSigs[globalSpec.sig] = true
    count++
  }
  var searchSpec = comboToSpec(state.searchCombo)
  if (searchSpec && !usedSigs[searchSpec.sig]) {
    lines.push('hl.unbind("' + searchSpec.combo + '")')
    lines.push('o.bind("' + searchSpec.combo + '", "Search Bar", "' + searchToggleCommand() + '")')
    usedSigs[searchSpec.sig] = true
    count++
  }
  var desktopAppsSpec = comboToSpec(state.desktopAppsCombo)
  if (desktopAppsSpec && !usedSigs[desktopAppsSpec.sig]) {
    lines.push('hl.unbind("' + desktopAppsSpec.combo + '")')
    lines.push('o.bind("' + desktopAppsSpec.combo + '", "Toggle App Grid", "' + desktopAppsToggleCommand() + '")')
    usedSigs[desktopAppsSpec.sig] = true
    count++
  }
  var islands = Array.isArray(state.islands) ? state.islands : []
  for (var i = 0; i < islands.length; i++) {
    var item = islands[i]
    var id = sanitizeIslandId(item && item.id)
    var islandSpec = comboToSpec(item && item.combo)
    if (!id || !islandSpec || usedSigs[islandSpec.sig]) continue
    var label = sanitizeLabel(item.label, "Toggle Bar Island")
    lines.push('hl.unbind("' + islandSpec.combo + '")')
    lines.push('o.bind("' + islandSpec.combo + '", "' + label + '", "' + islandToggleCommand(id) + '")')
    usedSigs[islandSpec.sig] = true
    count++
  }
  if (count === 0) return []
  lines.push(BLOCK_END)
  return lines
}

function writeManagedState(luaText, mutateFn) {
  var source = String(luaText || "")
  var parsed = splitLines(source)
  var loc = locateManagedBlock(parsed.lines)
  if (loc.status === "ambiguous") {
    return { ok: false, error: "ambiguous_markers" }
  }

  var existingLines = loc.status === "single"
    ? parsed.lines.slice(loc.startIndex + 1, loc.endIndex)
    : []
  var state = parseManagedEntries(existingLines)
  var nextState = mutateFn(state)
  if (!nextState) {
    return { ok: false, error: "invalid_combo" }
  }

  var blockLines = renderManagedBlockLines(nextState)
  if (blockLines.length === 0) {
    return removeManagedBinding(source)
  }

  var nextLines
  if (loc.status === "single") {
    nextLines = parsed.lines.slice(0, loc.startIndex)
      .concat(blockLines)
      .concat(parsed.lines.slice(loc.endIndex + 1))
  } else {
    nextLines = parsed.lines.slice()
    while (nextLines.length > 0 && nextLines[nextLines.length - 1].trim() === "") {
      nextLines.pop()
    }
    if (nextLines.length > 0) nextLines.push("")
    nextLines = nextLines.concat(blockLines)
  }

  return {
    ok: true,
    content: nextLines.join(parsed.eol) + parsed.eol
  }
}

// Safely insert or replace the global `omarchy toggle bar` binding inside the
// single well-formed standalone managed block, preserving any per-island bindings
// on other combos and clearing any per-island binding that conflicted with `combo`.
// Returns { ok: true, content: string } or { ok: false, error: "invalid_combo" | "ambiguous_markers" }.
function applyToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }
  return writeManagedState(luaText, function(state) {
    var nextSearch = combosEqual(state.searchCombo, clean) ? "" : state.searchCombo
    var nextDesktopApps = combosEqual(state.desktopAppsCombo, clean) ? "" : state.desktopAppsCombo
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (!combosEqual(state.islands[i].combo, clean)) nextIslands.push(state.islands[i])
    }
    return { globalCombo: clean, searchCombo: nextSearch, desktopAppsCombo: nextDesktopApps, islands: nextIslands }
  })
}

function applySearchToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }
  return writeManagedState(luaText, function(state) {
    var nextGlobal = combosEqual(state.globalCombo, clean) ? "" : state.globalCombo
    var nextDesktopApps = combosEqual(state.desktopAppsCombo, clean) ? "" : state.desktopAppsCombo
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (!combosEqual(state.islands[i].combo, clean)) nextIslands.push(state.islands[i])
    }
    return { globalCombo: nextGlobal, searchCombo: clean, desktopAppsCombo: nextDesktopApps, islands: nextIslands }
  })
}

function removeSearchToggleBinding(luaText) {
  return writeManagedState(luaText, function(state) {
    return { globalCombo: state.globalCombo, searchCombo: "", desktopAppsCombo: state.desktopAppsCombo, islands: state.islands }
  })
}

function applyDesktopAppsToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }
  return writeManagedState(luaText, function(state) {
    var nextGlobal = combosEqual(state.globalCombo, clean) ? "" : state.globalCombo
    var nextSearch = combosEqual(state.searchCombo, clean) ? "" : state.searchCombo
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (!combosEqual(state.islands[i].combo, clean)) nextIslands.push(state.islands[i])
    }
    return { globalCombo: nextGlobal, searchCombo: nextSearch, desktopAppsCombo: clean, islands: nextIslands }
  })
}

function removeDesktopAppsToggleBinding(luaText) {
  return writeManagedState(luaText, function(state) {
    return { globalCombo: state.globalCombo, searchCombo: state.searchCombo, desktopAppsCombo: "", islands: state.islands }
  })
}

// Safely insert or replace a dedicated toggle binding for one island (`main` or
// any extra island ID) inside the managed block, preserving global and sibling
// island bindings on other combos and clearing any conflicting binding that used
// the same combo so Hyprland never shadows an earlier line with `hl.unbind`.
function applyIslandToggleBinding(luaText, islandId, combo, islandName) {
  var id = sanitizeIslandId(islandId)
  if (!id) return { ok: false, error: "invalid_island" }
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }
  var label = sanitizeLabel(islandName ? ("Toggle " + islandName) : "", "Toggle Bar Island")
  return writeManagedState(luaText, function(state) {
    var nextGlobal = combosEqual(state.globalCombo, clean) ? "" : state.globalCombo
    var nextSearch = combosEqual(state.searchCombo, clean) ? "" : state.searchCombo
    var nextDesktopApps = combosEqual(state.desktopAppsCombo, clean) ? "" : state.desktopAppsCombo
    var nextIslands = []
    var replaced = false
    for (var i = 0; i < state.islands.length; i++) {
      var cur = state.islands[i]
      if (cur.id === id) {
        nextIslands.push({ id: id, combo: clean, label: label })
        replaced = true
      } else if (!combosEqual(cur.combo, clean)) {
        nextIslands.push(cur)
      }
    }
    if (!replaced) {
      nextIslands.push({ id: id, combo: clean, label: label })
    }
    return { globalCombo: nextGlobal, searchCombo: nextSearch, desktopAppsCombo: nextDesktopApps, islands: nextIslands }
  })
}

// Safely remove only one island's managed binding, preserving the global bar
// binding and all other islands' bindings. Removes the managed block cleanly if
// nothing remains inside it.
function removeIslandToggleBinding(luaText, islandId) {
  var id = sanitizeIslandId(islandId)
  if (!id) return { ok: false, error: "invalid_island" }
  return writeManagedState(luaText, function(state) {
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (state.islands[i].id !== id) nextIslands.push(state.islands[i])
    }
    return { globalCombo: state.globalCombo, searchCombo: state.searchCombo, desktopAppsCombo: state.desktopAppsCombo, islands: nextIslands }
  })
}

// Safely remove a single well-formed standalone managed block.
// Returns { ok: true, content: string } or { ok: false, error: "ambiguous_markers" }.
function removeManagedBinding(luaText) {
  var source = String(luaText || "")
  var parsed = splitLines(source)
  var loc = locateManagedBlock(parsed.lines)
  if (loc.status === "ambiguous") {
    return { ok: false, error: "ambiguous_markers" }
  }
  if (loc.status === "none") {
    return { ok: true, content: source }
  }

  var before = parsed.lines.slice(0, loc.startIndex)
  var after = parsed.lines.slice(loc.endIndex + 1)
  while (before.length > 0 && before[before.length - 1].trim() === "") before.pop()
  while (after.length > 0 && after[0].trim() === "") after.shift()

  var nextLines
  if (before.length === 0) nextLines = after
  else if (after.length === 0) nextLines = before
  else nextLines = before.concat([""], after)

  return {
    ok: true,
    content: nextLines.length > 0 ? (nextLines.join(parsed.eol) + parsed.eol) : ""
  }
}

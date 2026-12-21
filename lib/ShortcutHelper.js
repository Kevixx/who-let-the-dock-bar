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
  if (desc) return desc
  var disp = String((entry && entry.dispatcher) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  var arg = String((entry && entry.arg) || "").replace(/[\x00-\x1f\x7f]/g, "").trim()
  if (disp.indexOf("function:") === 0) return "Custom Hyprland binding"
  var hlMatch = /^HL\.Dispatcher\(([^)]+)\)$/.exec(disp)
  if (hlMatch) disp = hlMatch[1]
  if (disp && arg && !/^\d+$/.test(arg)) return disp + " " + arg
  return disp || "Hyprland binding"
}

// Parse `hyprctl binds -j` JSON output into a lookup table indexed by canonical
// signature (`"<modmask>:<KEY>"`), resolving both keysym and X11 keycode binds.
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
    var action = formatHyprBindAction(entry)
    if (!bindsBySig[sig]) bindsBySig[sig] = []
    if (bindsBySig[sig].indexOf(action) === -1) {
      bindsBySig[sig].push(action)
    }
  }
  return { ok: true, bindsBySig: bindsBySig }
}

// Check whether `rawCombo` is already occupied in live Hyprland bindings or by
// another scope of this plugin. Returns null when free (or already owned
// exclusively by the target scope itself), or `{ combo, sig, actions, summary, isExternal }`.
function findLiveBindingConflict(liveBindsBySig, rawCombo, options) {
  var spec = comboToSpec(rawCombo)
  if (!spec) return null
  var opts = options && typeof options === "object" ? options : {}
  var ownSpec = opts.currentOwnCombo ? comboToSpec(opts.currentOwnCombo) : null
  var isOwnChord = !!(ownSpec && ownSpec.sig === spec.sig)

  var ownNames = {}
  if (Array.isArray(opts.ownActionNames)) {
    for (var n = 0; n < opts.ownActionNames.length; n++) {
      var nm = String(opts.ownActionNames[n] || "").trim().toLowerCase()
      if (nm) ownNames[nm] = true
    }
  }

  var liveMap = liveBindsBySig && typeof liveBindsBySig === "object" ? liveBindsBySig : {}
  var pluginMap = opts.pluginOwnersBySig && typeof opts.pluginOwnersBySig === "object" ? opts.pluginOwnersBySig : {}
  var liveActions = Array.isArray(liveMap[spec.sig]) ? liveMap[spec.sig] : []
  var pluginOwner = String(pluginMap[spec.sig] || "").trim()

  var actions = []
  for (var i = 0; i < liveActions.length; i++) {
    var a = String(liveActions[i] || "").trim()
    if (!a) continue
    if (isOwnChord && ownNames[a.toLowerCase()] === true) continue
    if (actions.indexOf(a) === -1) actions.push(a)
  }
  var isExternal = actions.length > 0 && !pluginOwner
  if (pluginOwner && !isOwnChord && actions.length === 0) {
    actions.push(pluginOwner)
  }
  if (actions.length === 0) return null

  return {
    combo: spec.combo,
    sig: spec.sig,
    actions: actions,
    summary: actions.join(" / "),
    isExternal: isExternal
  }
}

// Build a canonical owner identity key for a live conflict (`sig` + deduplicated
// sorted owner actions) so clicking Replace can recheck Hyprland and confirm the
// exact same binding owner(s) still occupy the chord.
function conflictOwnerKey(conflict) {
  if (!conflict || typeof conflict !== "object") return ""
  var sig = String(conflict.sig || "").trim()
  var list = Array.isArray(conflict.actions) ? conflict.actions : []
  var cleaned = []
  var seen = {}
  for (var i = 0; i < list.length; i++) {
    var a = String(list[i] || "").trim()
    if (!a || seen[a]) continue
    seen[a] = true
    cleaned.push(a)
  }
  if (!sig || cleaned.length === 0) return ""
  cleaned.sort()
  return sig + "::" + JSON.stringify(cleaned)
}

// True when `currentConflict` can proceed without prompting again given the
// conflict the user explicitly confirmed (`confirmedConflict`).
// - Free chord (`!currentConflict`) -> safe to proceed.
// - Unconfirmed conflict -> must prompt.
// - Confirmed conflict matching the live owner set -> safe to proceed;
//   any changed or added owner forces a fresh confirmation dialog.
function isConflictConfirmed(currentConflict, confirmedConflict) {
  if (!currentConflict) return true
  if (!confirmedConflict) return false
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
  var islands = {}
  var defaultReplaced = false
  if (!text) {
    return { globalCombo: "", searchCombo: "", islands: {}, defaultReplaced: false }
  }

  var lines = text.split(/\r?\n/)
  var cmdPrefix = "omarchy-shell " + PLUGIN_ID + " toggleIsland "
  var searchCmd = searchToggleCommand()

  function clearCombo(combo) {
    if (!combo) return
    if (combosEqual(globalCombo, combo)) globalCombo = ""
    if (combosEqual(searchCombo, combo)) searchCombo = ""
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

// Locate standalone marker lines (ignoring marker substrings embedded inside
// unrelated comments, strings, or code).
// Returns:
//   { status: "none" }
//   { status: "single", startIndex: <int>, endIndex: <int> }
//   { status: "ambiguous" }
function locateManagedBlock(lines) {
  var starts = []
  var ends = []
  for (var i = 0; i < lines.length; i++) {
    var trimmed = lines[i].trim()
    if (trimmed === BLOCK_START) starts.push(i)
    else if (trimmed === BLOCK_END) ends.push(i)
  }
  if (starts.length === 0 && ends.length === 0) {
    return { status: "none" }
  }
  if (starts.length === 1 && ends.length === 1 && starts[0] < ends[0]) {
    return { status: "single", startIndex: starts[0], endIndex: ends[0] }
  }
  return { status: "ambiguous" }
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
  var islandOrder = []
  var islandsById = {}
  var cmdPrefix = "omarchy-shell " + PLUGIN_ID + " toggleIsland "
  var searchCmd = searchToggleCommand()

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
  return { globalCombo: globalCombo, searchCombo: searchCombo, islands: islands }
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
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (!combosEqual(state.islands[i].combo, clean)) nextIslands.push(state.islands[i])
    }
    return { globalCombo: clean, searchCombo: nextSearch, islands: nextIslands }
  })
}

function applySearchToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }
  return writeManagedState(luaText, function(state) {
    var nextGlobal = combosEqual(state.globalCombo, clean) ? "" : state.globalCombo
    var nextIslands = []
    for (var i = 0; i < state.islands.length; i++) {
      if (!combosEqual(state.islands[i].combo, clean)) nextIslands.push(state.islands[i])
    }
    return { globalCombo: nextGlobal, searchCombo: clean, islands: nextIslands }
  })
}

function removeSearchToggleBinding(luaText) {
  return writeManagedState(luaText, function(state) {
    return { globalCombo: state.globalCombo, searchCombo: "", islands: state.islands }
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
    return { globalCombo: nextGlobal, searchCombo: nextSearch, islands: nextIslands }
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
    return { globalCombo: state.globalCombo, searchCombo: state.searchCombo, islands: nextIslands }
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

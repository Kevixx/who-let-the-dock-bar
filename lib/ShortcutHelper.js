// Pure Hyprland bindings.lua inspection and safe managed-block updates
// for the `omarchy toggle bar` show/hide shortcut.

var BLOCK_START = "-- who-let-the-dock-bar:start"
var BLOCK_END = "-- who-let-the-dock-bar:end"

var DEFAULT_SHORTCUT = "SUPER + SHIFT + SPACE"

var PRESETS = [
  "SUPER + SHIFT + SPACE",
  "SUPER + SHIFT + B",
  "SUPER + ALT + SPACE",
  "SUPER + B"
]

var ALLOWED_MODS = {
  SUPER: true,
  ALT: true,
  CTRL: true,
  CONTROL: true,
  SHIFT: true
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

// Find the active `omarchy toggle bar` binding inside ~/.config/hypr/bindings.lua.
function detectToggleBinding(luaText) {
  var text = String(luaText || "")
  if (!text) return ""
  var lines = text.split(/\r?\n/)
  var found = ""
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (!line || line.indexOf("--") === 0) continue
    var isToggleBar = line.indexOf("omarchy toggle bar") !== -1
      || line.indexOf("omarchy-toggle-bar") !== -1
      || /o\.bind_toggle\([^)]*,\s*"bar"\s*\)/.test(line)
    if (!isToggleBar) continue
    var match = line.match(/o\.(?:bind|rebind|bind_toggle)\(\s*"([^"]+)"/)
    if (match && match[1]) {
      var clean = sanitizeCombo(match[1])
      if (clean) found = clean
    }
  }
  return found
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

// Safely insert or replace the single well-formed standalone managed block.
// Returns { ok: true, content: string } or { ok: false, error: "invalid_combo" | "ambiguous_markers" }.
function applyToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return { ok: false, error: "invalid_combo" }

  var source = String(luaText || "")
  var parsed = splitLines(source)
  var loc = locateManagedBlock(parsed.lines)
  if (loc.status === "ambiguous") {
    return { ok: false, error: "ambiguous_markers" }
  }

  var blockLines = [
    BLOCK_START,
    'hl.unbind("' + clean + '")',
    'o.bind("' + clean + '", "Toggle Bar", "omarchy toggle bar")',
    BLOCK_END
  ]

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

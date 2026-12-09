// Pure Hyprland bindings.lua inspection and safe managed-block updates
// for the `omarchy toggle bar` show/hide shortcut.

var BLOCK_START = "-- who-let-the-dock-bar:start"
var BLOCK_END = "-- who-let-the-dock-bar:end"

var PRESETS = [
  "SUPER + ALT + SPACE",
  "SUPER + SHIFT + B",
  "SUPER + SHIFT + SPACE",
  "SUPER + B"
]

var ALLOWED_MODS = {
  SUPER: true,
  ALT: true,
  CTRL: true,
  CONTROL: true,
  SHIFT: true
}

// Validate and normalize a Hyprland key combination like "SUPER + ALT + SPACE".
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
      normalized.push(token.length === 1 ? upper : upper)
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
    if (line.indexOf("omarchy toggle bar") === -1 && line.indexOf("omarchy-toggle-bar") === -1) continue
    var match = line.match(/o\.(?:bind|rebind)\(\s*"([^"]+)"/)
    if (match && match[1]) {
      var clean = sanitizeCombo(match[1])
      if (clean) found = clean
    }
  }
  return found
}

// Return updated bindings.lua content with a clean, idempotent managed block
// that unbinds any prior conflict for the chosen combo and binds `omarchy toggle bar`.
function applyToggleBinding(luaText, combo) {
  var clean = sanitizeCombo(combo)
  if (!clean) return null

  var source = String(luaText || "")
  var block = [
    BLOCK_START,
    'hl.unbind("' + clean + '")',
    'o.bind("' + clean + '", "Toggle Bar", "omarchy toggle bar")',
    BLOCK_END
  ].join("\n")

  var startIdx = source.indexOf(BLOCK_START)
  var endIdx = startIdx >= 0 ? source.indexOf(BLOCK_END, startIdx) : -1
  if (startIdx >= 0 && endIdx > startIdx) {
    var before = source.slice(0, startIdx)
    var after = source.slice(endIdx + BLOCK_END.length)
    return before + block + after
  }

  var trimmed = source.replace(/\s*$/, "")
  return (trimmed.length > 0 ? trimmed + "\n\n" : "") + block + "\n"
}

function removeManagedBinding(luaText) {
  var source = String(luaText || "")
  var startIdx = source.indexOf(BLOCK_START)
  var endIdx = startIdx >= 0 ? source.indexOf(BLOCK_END, startIdx) : -1
  if (startIdx < 0 || endIdx <= startIdx) return source
  var before = source.slice(0, startIdx).replace(/\n+$/, "")
  var after = source.slice(endIdx + BLOCK_END.length).replace(/^\n+/, "")
  if (!before) return after ? after + "\n" : ""
  if (!after) return before + "\n"
  return before + "\n\n" + after
}

// Pure local file & folder search logic for Multifunctional Search:
//   - Query classification: direct path browse (`~`, `~/...`, `/...`),
//     explicit home files-only search (`~ query`), and inline home search
//   - Searches $HOME AND ~/.config by default (pruning heavy browser/cache/VCS
//     bloat) so config files like ~/.config/hypr/monitors.lua or bindings.lua
//     are always found out of the box
//   - Sub-token literal/NFA pattern matching so near-exact filenames like
//     `monitor.lua` cleanly find `monitors.lua` without ReDoS or flag injection
//   - Safe POSIX/fd command argv builder with zero user-string shell interpolation
//   - Multi-token relevance ranking, compact `~/` display formatting, and Nerd
//     Font glyphs per file type / well-known folder
// Zero Qt/QML dependencies so every rule is fast to unit-test in Node.js.

var MAX_QUERY_LEN = 256
var MAX_PATH_LEN = 4096
var INLINE_MIN_QUERY_LEN = 2
var INLINE_MAX_DEPTH = 5
var EXPLICIT_MAX_DEPTH = 6
var MAX_RAW_DIRS = 45
var MAX_RAW_FILES = 55
var MAX_PATH_RAW = 140

var PRUNED_DIRS = [
  ".git",
  "node_modules",
  ".cache",
  ".npm",
  ".cargo",
  ".rustup",
  ".venv",
  "__pycache__",
  ".mozilla",
  ".gradle",
  ".m2",
  "target",
  ".Trash"
]

// Safe bash search script taking ONLY positional arguments (zero user input
// interpolation). Uses `fd --print0` when installed (parallel, .gitignore-aware,
// O(n) Rust NFA/literal matching) and falls back cleanly to `find -print0`
// otherwise. Every pathname is read NUL-delimited and unambiguously percent-
// encoded (`%` -> `%25`, `\n` -> `%0A`, `\r` -> `%0D`, `\t` -> `%09`) before
// emitting `TAG\tENCODED_PATH\n`, so embedded newlines or tabs in any valid
// POSIX pathname can never split records or forge a separate search result.
//
// Positional args:
//   $1 mode           : "path" | "inline" | "explicit"
//   $2 root_dir       : primary directory to search (e.g. $HOME or browse dir)
//   $3 fd_pattern     : literal string (pattern_mode="fixed") or escaped O(n) regex ("regex")
//   $4 pattern_mode   : "fixed" | "regex"
//   $5 find_glob      : pre-escaped POSIX find glob pattern (e.g. "*monitor*lua*")
//   $6 include_hidden : "1" | "0"
//   $7 max_depth      : integer depth cap
//   $8 max_dirs       : max raw directory results
//   $9 max_files      : max raw file results
//   $10 full_path     : "1" | "0"
//   $11 extra_dir     : optional secondary root (e.g. "$HOME/.config") when include_hidden="0"
//   $12 find_glob_alt : optional alternate POSIX find glob for reversed 2-token queries
var FILE_SEARCH_SCRIPT = [
  'mode="$1"',
  'root_dir="$2"',
  'fd_pattern="$3"',
  'pattern_mode="$4"',
  'find_glob="$5"',
  'include_hidden="$6"',
  'max_depth="$7"',
  'max_dirs="$8"',
  'max_files="$9"',
  'full_path="${10}"',
  'extra_dir="${11}"',
  'find_glob_alt="${12}"',
  '[ -d "$root_dir" ] || exit 0',
  'emit_record() {',
  '  local tag="$1"',
  '  local val="$2"',
  '  val="${val//%/%25}"',
  '  val="${val//$\'\\n\'/%0A}"',
  '  val="${val//$\'\\r\'/%0D}"',
  '  val="${val//$\'\\t\'/%09}"',
  '  printf "%s\\t%s\\n" "$tag" "$val"',
  '}',
  'if [ "$mode" = "path" ]; then',
  '  emit_record "S" "$root_dir"',
  '  if command -v fd >/dev/null 2>&1; then',
  '    set -- --max-depth 1 --no-ignore --ignore-case --color never --print0 --max-results "$max_files"',
  '    [ "$pattern_mode" = "fixed" ] && set -- "$@" --fixed-strings',
  '    [ "$include_hidden" = "1" ] && set -- "$@" --hidden',
  '    fd "$@" -- "$fd_pattern" "$root_dir" 2>/dev/null | while IFS= read -r -d "" p; do',
  '      [ "$p" != "/" ] && p="${p%/}"',
  '      [ -n "$p" ] || continue',
  '      if [ -d "$p" ]; then',
  '        emit_record "D" "$p"',
  '      else',
  '        emit_record "F" "$p"',
  '      fi',
  '    done',
  '    exit 0',
  '  fi',
  '  shopt -s nullglob',
  '  count=0',
  '  emit_entry() {',
  '    local e="$1"',
  '    [ -e "$e" ] || [ -L "$e" ] || return 0',
  '    local base="${e##*/}"',
  '    [ "$base" = "." ] || [ "$base" = ".." ] && return 0',
  '    count=$((count + 1))',
  '    [ "$count" -le "$max_files" ] || return 1',
  '    if [ -d "$e" ]; then',
  '      emit_record "D" "$e"',
  '    else',
  '      emit_record "F" "$e"',
  '    fi',
  '    return 0',
  '  }',
  '  prefix="$root_dir"',
  '  [ "$prefix" = "/" ] && prefix=""',
  '  if [ "$include_hidden" = "1" ]; then',
  '    for e in "$prefix"/.[!.]* "$prefix"/..?*; do',
  '      emit_entry "$e" || exit 0',
  '    done',
  '  fi',
  '  for e in "$prefix"/*; do',
  '    emit_entry "$e" || exit 0',
  '  done',
  '  exit 0',
  'fi',
  'if command -v fd >/dev/null 2>&1; then',
  '  run_fd_root() {',
  '    local t_dir="$1"',
  '    local t_hidden="$2"',
  '    local t_dlim="$3"',
  '    local t_flim="$4"',
  '    [ -d "$t_dir" ] || return 0',
  '    set -- --max-depth "$max_depth" --ignore-case --color never --print0',
  '    [ "$pattern_mode" = "fixed" ] && set -- "$@" --fixed-strings',
  '    [ "$t_hidden" = "1" ] && set -- "$@" --hidden',
  '    [ "$full_path" = "1" ] && set -- "$@" --full-path',
  '    set -- "$@" -E .git -E node_modules -E .cache -E .npm -E .cargo -E .rustup -E .venv -E __pycache__ -E .mozilla -E .gradle -E .m2 -E target -E .Trash -E .local/share/Trash -E .cursor -E .gemini -E .pub-cache -E .vscode -E BraveSoftware -E google-chrome -E chromium -E microsoft-edge -E Code -E Cursor -E VSCodium -E discord -E Slack -E obsidian -E spotify -E pulse -E dconf -E cef_user_data -E Cache -E CachedData -E GPUCache -E "Code Cache" -E "Service Worker" -E IndexedDB -E "Local Storage" -E "Session Storage" -E WebStorage',
  '    fd "$@" --type d --max-results "$t_dlim" -- "$fd_pattern" "$t_dir" 2>/dev/null | while IFS= read -r -d "" p; do',
  '      [ "$p" != "/" ] && p="${p%/}"',
  '      [ -n "$p" ] && emit_record "D" "$p"',
  '    done',
  '    fd "$@" --type f --type l --max-results "$t_flim" -- "$fd_pattern" "$t_dir" 2>/dev/null | while IFS= read -r -d "" p; do',
  '      [ "$p" != "/" ] && p="${p%/}"',
  '      [ -n "$p" ] || continue',
  '      if [ -d "$p" ]; then',
  '        emit_record "D" "$p"',
  '      else',
  '        emit_record "F" "$p"',
  '      fi',
  '    done',
  '  }',
  '  run_fd_root "$root_dir" "$include_hidden" "$max_dirs" "$max_files"',
  '  if [ "$include_hidden" != "1" ] && [ -n "$extra_dir" ] && [ -d "$extra_dir" ]; then',
  '    run_fd_root "$extra_dir" "0" "$max_dirs" "$max_files"',
  '  fi',
  '  exit 0',
  'fi',
  'if [ "$full_path" = "1" ]; then',
  '  match_flag="-ipath"',
  'else',
  '  match_flag="-iname"',
  'fi',
  'emit_find_stream() {',
  '  local mode_tag="$1"',
  '  local max_items="$2"',
  '  local count=0',
  '  local p=""',
  '  while IFS= read -r -d "" p; do',
  '    [ -n "$p" ] || continue',
  '    [ "$p" != "/" ] && p="${p%/}"',
  '    if [ "$mode_tag" = "D" ] || [ -d "$p" ]; then',
  '      emit_record "D" "$p"',
  '    else',
  '      emit_record "F" "$p"',
  '    fi',
  '    count=$((count + 1))',
  '    [ "$count" -ge "$max_items" ] && break',
  '  done',
  '  return 0',
  '}',
  'run_find_root() {',
  '  local t_dir="$1"',
  '  local t_hidden="$2"',
  '  [ -d "$t_dir" ] || return 0',
  '  local g2="$find_glob_alt"',
  '  [ -n "$g2" ] || g2="$find_glob"',
  '  if [ "$t_hidden" = "1" ]; then',
  '    find -H "$t_dir" -mindepth 1 -maxdepth "$max_depth" \\( -name .git -o -name node_modules -o -name .cache -o -name .npm -o -name .cargo -o -name .rustup -o -name .venv -o -name __pycache__ -o -name .mozilla -o -name .gradle -o -name .m2 -o -name target -o -name .Trash -o -name .cursor -o -name .gemini -o -name .pub-cache -o -name BraveSoftware -o -name google-chrome -o -name chromium -o -name Code -o -name Cursor -o -name discord -o -name Cache -o -name GPUCache \\) -prune -o -type d \\( "$match_flag" "$find_glob" -o "$match_flag" "$g2" \\) -print0 2>/dev/null | emit_find_stream "D" "$max_dirs"',
  '    find -H "$t_dir" -mindepth 1 -maxdepth "$max_depth" \\( -name .git -o -name node_modules -o -name .cache -o -name .npm -o -name .cargo -o -name .rustup -o -name .venv -o -name __pycache__ -o -name .mozilla -o -name .gradle -o -name .m2 -o -name target -o -name .Trash -o -name .cursor -o -name .gemini -o -name .pub-cache -o -name BraveSoftware -o -name google-chrome -o -name chromium -o -name Code -o -name Cursor -o -name discord -o -name Cache -o -name GPUCache \\) -prune -o \\( -type f -o -type l \\) \\( "$match_flag" "$find_glob" -o "$match_flag" "$g2" \\) -print0 2>/dev/null | emit_find_stream "F" "$max_files"',
  '  else',
  '    find -H "$t_dir" -mindepth 1 -maxdepth "$max_depth" \\( -name ".*" -o -name node_modules -o -name __pycache__ -o -name target -o -name BraveSoftware -o -name google-chrome -o -name chromium -o -name Code -o -name Cursor -o -name discord -o -name Cache -o -name GPUCache \\) -prune -o -type d \\( "$match_flag" "$find_glob" -o "$match_flag" "$g2" \\) -print0 2>/dev/null | emit_find_stream "D" "$max_dirs"',
  '    find -H "$t_dir" -mindepth 1 -maxdepth "$max_depth" \\( -name ".*" -o -name node_modules -o -name __pycache__ -o -name target -o -name BraveSoftware -o -name google-chrome -o -name chromium -o -name Code -o -name Cursor -o -name discord -o -name Cache -o -name GPUCache \\) -prune -o \\( -type f -o -type l \\) \\( "$match_flag" "$find_glob" -o "$match_flag" "$g2" \\) -print0 2>/dev/null | emit_find_stream "F" "$max_files"',
  '  fi',
  '}',
  'run_find_root "$root_dir" "$include_hidden"',
  'if [ "$include_hidden" != "1" ] && [ -n "$extra_dir" ] && [ -d "$extra_dir" ]; then',
  '  run_find_root "$extra_dir" "0"',
  'fi',
  'exit 0'
].join("\n")

function cleanHomeDir(homeDir) {
  var h = String(homeDir || "").trim()
  if (!h || h.charAt(0) !== "/" || /[\x00-\x1f\x7f]/.test(h)) return ""
  while (h.length > 1 && h.charAt(h.length - 1) === "/") h = h.slice(0, -1)
  return h
}

function normalizePosixPath(absPath) {
  var raw = String(absPath || "")
  if (!raw || raw.charAt(0) !== "/" || raw.length > MAX_PATH_LEN || /[\x00-\x1f\x7f]/.test(raw)) return ""
  var parts = raw.split("/")
  var stack = []
  for (var i = 0; i < parts.length; i++) {
    var seg = parts[i]
    if (!seg || seg === ".") continue
    if (seg === "..") {
      if (stack.length > 0) stack.pop()
      continue
    }
    stack.push(seg)
  }
  return "/" + stack.join("/")
}

function decodeRecordPath(encoded) {
  var raw = String(encoded || "")
  if (!raw || /[\x00-\x1f\x7f]/.test(raw)) return ""
  if (/%(?!(?:25|0A|0D|09))/.test(raw)) return ""
  return raw.replace(/%(25|0A|0D|09)/g, function(_, hex) {
    if (hex === "25") return "%"
    if (hex === "0A") return "\n"
    if (hex === "0D") return "\r"
    if (hex === "09") return "\t"
    return ""
  })
}

function isSafeOpenPath(absPath) {
  var p = String(absPath || "")
  if (!p || p.charAt(0) !== "/" || p.length > MAX_PATH_LEN) return false
  if (/[\x00-\x1f\x7f]/.test(p)) return false
  return p === normalizePosixPath(p)
}

function isPathWithinRoot(absPath, rootDir) {
  var p = normalizePosixPath(absPath)
  var root = normalizePosixPath(rootDir)
  if (!p || !root) return false
  if (root === "/") return p.length > 1
  return p.indexOf(root + "/") === 0
}

function isPathWithinSearchScope(absPath, tag, parsed) {
  if (!parsed || parsed.mode === "none" || !parsed.rootDir) return false
  if (!isSafeOpenPath(absPath)) return false
  var root = normalizePosixPath(parsed.rootDir)
  if (!root) return false
  if (parsed.mode === "path") {
    if (tag === "S") return absPath === root
    return parentDirectory(absPath) === root
  }
  if (tag === "S") return false
  if (isPathWithinRoot(absPath, root)) return true
  if (!parsed.includeHidden && parsed.extraDir) {
    var extra = normalizePosixPath(parsed.extraDir)
    if (extra && isPathWithinRoot(absPath, extra)) return true
  }
  return false
}

function isPathAllowedForOpen(absPath, parsed) {
  if (!isSafeOpenPath(absPath)) return false
  if (!parsed || parsed.mode === "none" || !parsed.rootDir) return false
  var root = normalizePosixPath(parsed.rootDir)
  if (!root) return false
  if (absPath === root || isPathWithinRoot(absPath, root)) return true
  if (!parsed.includeHidden && parsed.extraDir) {
    var extra = normalizePosixPath(parsed.extraDir)
    if (extra && (absPath === extra || isPathWithinRoot(absPath, extra))) return true
  }
  return false
}

function baseName(absPath) {
  var p = normalizePosixPath(absPath)
  if (!p) return ""
  if (p === "/") return "/"
  var idx = p.lastIndexOf("/")
  return idx >= 0 ? p.slice(idx + 1) : p
}

function parentDirectory(absPath) {
  var p = normalizePosixPath(absPath)
  if (!p) return ""
  if (p === "/") return "/"
  var idx = p.lastIndexOf("/")
  if (idx <= 0) return "/"
  return p.slice(0, idx)
}

function formatDisplayPath(absPath, homeDir) {
  var p = normalizePosixPath(absPath)
  if (!p) return ""
  var home = cleanHomeDir(homeDir)
  if (home && p === home) return "~"
  if (home && p.indexOf(home + "/") === 0) return "~" + p.slice(home.length)
  return p
}

function formatBrowseQuery(absDirPath, homeDir) {
  var disp = formatDisplayPath(absDirPath, homeDir)
  if (!disp) return ""
  if (disp === "/") return "/"
  return disp.charAt(disp.length - 1) === "/" ? disp : (disp + "/")
}

function tokenizeQuery(term) {
  var raw = String(term || "").trim().toLowerCase()
  if (!raw) return []
  var parts = raw.split(/\s+/)
  var out = []
  for (var i = 0; i < parts.length && out.length < 6; i++) {
    if (parts[i]) out.push(parts[i])
  }
  return out
}

// Splits a query on whitespace and filename separators (`.`, `/`, `_`, `-`) so
// near-exact queries like `monitor.lua` -> ["monitor", "lua"] cleanly match
// `monitors.lua` and `my-file[1]` -> ["my", "file[1]"] stays literal & safe.
function splitSubtokens(term) {
  var raw = String(term || "").trim().toLowerCase()
  if (!raw) return []
  var parts = raw.split(/[\s./_-]+/)
  var out = []
  for (var i = 0; i < parts.length && out.length < 6; i++) {
    if (parts[i]) out.push(parts[i])
  }
  return out
}

function escapeRegexLiteral(text) {
  return String(text || "").replace(/[\\^$.*+?()[\]{}|]/g, "\\$&")
}

function escapeFindGlobLiteral(text) {
  return String(text || "").replace(/[\\*?[\]]/g, "\\$&")
}

function pickSearchToken(tokens) {
  if (!tokens || tokens.length === 0) return ""
  var best = tokens[0]
  for (var i = 1; i < tokens.length; i++) {
    if (tokens[i].length > best.length) best = tokens[i]
  }
  return best
}

// Builds safe, bounded matching patterns for both `fd` (linear-time Rust NFA or
// --fixed-strings) and POSIX `find` (`-iname` / `-ipath`).
// When the query has two whitespace-separated terms (e.g. `hypr monitor` or
// `monitor hypr`), matches EITHER order so path+name queries work both ways.
function buildMatchPatterns(term, tokens, subTokens) {
  var raw = String(term || "").trim().toLowerCase()
  if (!raw) {
    return {
      patternMode: "fixed",
      fdPattern: "",
      findGlob: "*",
      findGlobAlt: ""
    }
  }
  var toks = Array.isArray(tokens) ? tokens : tokenizeQuery(raw)
  if (toks.length === 2) {
    var aSubs = splitSubtokens(toks[0])
    var bSubs = splitSubtokens(toks[1])
    if (aSubs.length === 0) aSubs = [toks[0]]
    if (bSubs.length === 0) bSubs = [toks[1]]
    var aRe = aSubs.map(escapeRegexLiteral).join(".*")
    var bRe = bSubs.map(escapeRegexLiteral).join(".*")
    var aGlob = aSubs.map(escapeFindGlobLiteral).join("*")
    var bGlob = bSubs.map(escapeFindGlobLiteral).join("*")
    var fwdRe = aRe + ".*" + bRe
    var revRe = bRe + ".*" + aRe
    return {
      patternMode: "regex",
      fdPattern: fwdRe === revRe ? fwdRe : ("(?:" + fwdRe + "|" + revRe + ")"),
      findGlob: "*" + aGlob + "*" + bGlob + "*",
      findGlobAlt: aGlob === bGlob ? "" : ("*" + bGlob + "*" + aGlob + "*")
    }
  }
  var subs = Array.isArray(subTokens) && subTokens.length > 0 ? subTokens : splitSubtokens(raw)
  if (subs.length >= 2) {
    var escapedRe = []
    var escapedGlob = []
    for (var i = 0; i < subs.length; i++) {
      escapedRe.push(escapeRegexLiteral(subs[i]))
      escapedGlob.push(escapeFindGlobLiteral(subs[i]))
    }
    return {
      patternMode: "regex",
      fdPattern: escapedRe.join(".*"),
      findGlob: "*" + escapedGlob.join("*") + "*",
      findGlobAlt: ""
    }
  }
  var single = subs.length === 1 ? subs[0] : raw
  return {
    patternMode: "fixed",
    fdPattern: single,
    findGlob: "*" + escapeFindGlobLiteral(single) + "*",
    findGlobAlt: ""
  }
}

// Classifies a raw search query into one of 4 modes:
//   - "path"     : `~`, `~/...`, `/...` (browse a specific directory live)
//   - "explicit" : `~ <query>` (files & folders only search in $HOME + ~/.config)
//   - "inline"   : general query >= 2 chars (interleaved with apps & settings)
//   - "none"     : disabled, empty, terminal prefix, math prefix, or too short
function parseFileQuery(rawQuery, homeDir, options) {
  var opts = options && typeof options === "object" ? options : {}
  var showHidden = opts.showHidden === true
  var home = cleanHomeDir(homeDir)
  var raw = String(rawQuery || "")
  if (!raw || raw.length > MAX_QUERY_LEN || /[\x00-\x1f\x7f]/.test(raw)) {
    return { mode: "none" }
  }
  var trimmed = raw.trim()
  if (!trimmed) return { mode: "none" }

  var first = trimmed.charAt(0)
  // Never run file searches for explicit terminal or forced math prefixes.
  if (first === ">" || first === "$" || first === "=") {
    return { mode: "none" }
  }
  // Skip explicit http(s) URLs.
  if (/^https?:\/\//i.test(trimmed)) {
    return { mode: "none" }
  }

  // 1. Explicit home files-only search: `~ query` (tilde + space + term).
  if (/^~\s+\S/.test(trimmed)) {
    if (!home) return { mode: "none" }
    var expTerm = trimmed.slice(1).trim()
    var expTokens = tokenizeQuery(expTerm)
    var expSubs = splitSubtokens(expTerm)
    if (expTokens.length === 0) return { mode: "none" }
    var expPat = buildMatchPatterns(expTerm, expTokens, expSubs)
    return {
      mode: "explicit",
      rootDir: home,
      extraDir: home + "/.config",
      dirPath: home,
      term: expTerm,
      filterTerm: expTerm,
      tokens: expTokens,
      subTokens: expSubs,
      primaryToken: pickSearchToken(expSubs.length > 0 ? expSubs : expTokens),
      patternMode: expPat.patternMode,
      fdPattern: expPat.fdPattern,
      findGlob: expPat.findGlob,
      findGlobAlt: expPat.findGlobAlt,
      includeHidden: showHidden || expTerm.charAt(0) === ".",
      maxDepth: EXPLICIT_MAX_DEPTH,
      fullPath: expTokens.length > 1 || expTerm.indexOf("/") !== -1
    }
  }

  // 2. Direct path browse mode: `~`, `~/...`, or `/...`.
  if (trimmed === "~" || trimmed.indexOf("~/") === 0 || first === "/") {
    var expanded = trimmed
    if (trimmed === "~") {
      if (!home) return { mode: "none" }
      return {
        mode: "path",
        rootDir: home,
        extraDir: "",
        dirPath: home,
        term: "",
        filterTerm: "",
        tokens: [],
        subTokens: [],
        primaryToken: "",
        patternMode: "fixed",
        fdPattern: "",
        findGlob: "*",
        findGlobAlt: "",
        includeHidden: showHidden,
        maxDepth: 1,
        fullPath: false
      }
    }
    if (trimmed.indexOf("~/") === 0) {
      if (!home) return { mode: "none" }
      expanded = home + trimmed.slice(1)
    }
    var endsWithSlash = expanded.length > 0 && expanded.charAt(expanded.length - 1) === "/"
    var dirPath = ""
    var filterTerm = ""
    if (endsWithSlash) {
      dirPath = normalizePosixPath(expanded)
      filterTerm = ""
    } else {
      var lastSlash = expanded.lastIndexOf("/")
      var rawDir = lastSlash <= 0 ? "/" : expanded.slice(0, lastSlash)
      dirPath = normalizePosixPath(rawDir)
      filterTerm = expanded.slice(lastSlash + 1)
    }
    if (!dirPath) return { mode: "none" }
    var filterTokens = tokenizeQuery(filterTerm)
    var filterSubs = splitSubtokens(filterTerm)
    var pathPat = buildMatchPatterns(filterTerm, filterTokens, filterSubs)
    return {
      mode: "path",
      rootDir: dirPath,
      extraDir: "",
      dirPath: dirPath,
      term: filterTerm,
      filterTerm: filterTerm,
      tokens: filterTokens,
      subTokens: filterSubs,
      primaryToken: pickSearchToken(filterSubs.length > 0 ? filterSubs : filterTokens),
      patternMode: pathPat.patternMode,
      fdPattern: pathPat.fdPattern,
      findGlob: pathPat.findGlob,
      findGlobAlt: pathPat.findGlobAlt,
      includeHidden: showHidden || (filterTerm.length > 0 && filterTerm.charAt(0) === "."),
      maxDepth: 1,
      fullPath: false
    }
  }

  // 3. Inline home search (automatic when typing >= 2 chars).
  if (!home || trimmed.length < INLINE_MIN_QUERY_LEN) {
    return { mode: "none" }
  }
  var inlineTokens = tokenizeQuery(trimmed)
  var inlineSubs = splitSubtokens(trimmed)
  if (inlineTokens.length === 0) return { mode: "none" }
  var inlinePat = buildMatchPatterns(trimmed, inlineTokens, inlineSubs)
  return {
    mode: "inline",
    rootDir: home,
    extraDir: home + "/.config",
    dirPath: home,
    term: trimmed,
    filterTerm: trimmed,
    tokens: inlineTokens,
    subTokens: inlineSubs,
    primaryToken: pickSearchToken(inlineSubs.length > 0 ? inlineSubs : inlineTokens),
    patternMode: inlinePat.patternMode,
    fdPattern: inlinePat.fdPattern,
    findGlob: inlinePat.findGlob,
    findGlobAlt: inlinePat.findGlobAlt,
    includeHidden: showHidden || trimmed.charAt(0) === ".",
    maxDepth: INLINE_MAX_DEPTH,
    fullPath: inlineTokens.length > 1 || trimmed.indexOf("/") !== -1
  }
}

function buildSearchArgv(parsed, options) {
  if (!parsed || parsed.mode === "none" || !parsed.rootDir) return null
  var opts = options && typeof options === "object" ? options : {}
  var maxDirs = opts.maxRawDirs > 0 ? Math.floor(opts.maxRawDirs) : MAX_RAW_DIRS
  var maxFiles = opts.maxRawFiles > 0
    ? Math.floor(opts.maxRawFiles)
    : (parsed.mode === "path" ? MAX_PATH_RAW : MAX_RAW_FILES)
  var depth = parsed.maxDepth > 0 ? Math.floor(parsed.maxDepth) : INLINE_MAX_DEPTH
  return [
    "bash",
    "-c",
    FILE_SEARCH_SCRIPT,
    "bash",
    parsed.mode,
    parsed.rootDir,
    String(parsed.fdPattern || ""),
    String(parsed.patternMode || "fixed"),
    String(parsed.findGlob || "*"),
    parsed.includeHidden ? "1" : "0",
    String(depth),
    String(maxDirs),
    String(maxFiles),
    parsed.fullPath ? "1" : "0",
    String(parsed.extraDir || ""),
    String(parsed.findGlobAlt || "")
  ]
}

function iconForEntry(name, isDir) {
  var lower = String(name || "").toLowerCase()
  if (isDir) {
    if (lower === "downloads") return "󰉍"
    if (lower === "documents") return "󰈙"
    if (lower === "pictures" || lower === "images" || lower === "screenshots" || lower === "wallpapers") return "󰉏"
    if (lower === "music" || lower === "audio") return "󱍙"
    if (lower === "videos" || lower === "movies") return "󰨜"
    if (lower === "desktop") return "󰧨"
    if (lower === ".config" || lower === "config") return "󱁿"
    return "󰉋"
  }
  var dot = lower.lastIndexOf(".")
  var ext = dot > 0 ? lower.slice(dot + 1) : ""
  if (ext === "png" || ext === "jpg" || ext === "jpeg" || ext === "webp" || ext === "gif" || ext === "svg" || ext === "bmp" || ext === "ico") {
    return "󰈟"
  }
  if (ext === "pdf") return "󰈦"
  if (ext === "md" || ext === "txt" || ext === "doc" || ext === "docx" || ext === "odt" || ext === "rtf") {
    return "󰈙"
  }
  if (ext === "mp3" || ext === "flac" || ext === "wav" || ext === "ogg" || ext === "m4a" || ext === "opus") {
    return "󰈣"
  }
  if (ext === "mp4" || ext === "mkv" || ext === "webm" || ext === "mov" || ext === "avi") {
    return "󰈫"
  }
  if (ext === "zip" || ext === "tar" || ext === "gz" || ext === "bz2" || ext === "xz" || ext === "zst" || ext === "7z" || ext === "rar") {
    return "󰀼"
  }
  if (ext === "json" || ext === "jsonc" || ext === "toml" || ext === "yaml" || ext === "yml" || ext === "ini" || ext === "conf" || ext === "cfg" || ext === "env") {
    return ""
  }
  if (ext === "js" || ext === "mjs" || ext === "cjs" || ext === "ts" || ext === "tsx" || ext === "jsx"
      || ext === "qml" || ext === "py" || ext === "rs" || ext === "go" || ext === "lua" || ext === "sh"
      || ext === "bash" || ext === "zsh" || ext === "c" || ext === "h" || ext === "cpp" || ext === "hpp"
      || ext === "css" || ext === "scss" || ext === "html" || ext === "xml" || ext === "sql") {
    return "󰈮"
  }
  return "󰈔"
}

function isWordBoundaryBefore(text, idx) {
  if (idx <= 0) return true
  var ch = text.charAt(idx - 1)
  return ch === " " || ch === "-" || ch === "_" || ch === "." || ch === "/"
}

function isBackupLikeFile(nameLower) {
  return /(?:^|\.)(?:bak|save|orig|tmp|swp)(?:\.[A-Za-z0-9_-]+)?$/.test(nameLower)
    || nameLower.charAt(nameLower.length - 1) === "~"
}

function scoreSingleFileToken(token, nameLower, stemLower, relPathLower) {
  if (!token) return 0
  if (nameLower === token || stemLower === token) return 9600
  if (nameLower.indexOf(token) === 0) return 9100 - Math.min(200, (nameLower.length - token.length) * 4)
  var nameIdx = nameLower.indexOf(token)
  if (nameIdx > 0) {
    if (isWordBoundaryBefore(nameLower, nameIdx)) {
      return 8650 - Math.min(200, nameIdx * 6)
    }
    return 8200 - Math.min(200, nameIdx * 8)
  }
  // Subsequence fuzzy match on filename (e.g. `monitor.lua` -> `monitors.lua`).
  var ti = 0
  var gaps = 0
  var lastPos = -1
  for (var i = 0; i < nameLower.length && ti < token.length; i++) {
    if (nameLower.charAt(i) === token.charAt(ti)) {
      if (lastPos >= 0) gaps += (i - lastPos - 1)
      lastPos = i
      ti++
    }
  }
  if (ti === token.length) {
    return Math.max(7400, 8600 - gaps * 35)
  }
  // Path segment match (useful for multi-word queries like "hypr monitors").
  var pathIdx = relPathLower.indexOf(token)
  if (pathIdx !== -1) {
    return isWordBoundaryBefore(relPathLower, pathIdx) ? 7400 : 7000
  }
  return 0
}

function pathDepth(absPath, homeDir) {
  var disp = formatDisplayPath(absPath, homeDir)
  if (!disp || disp === "~" || disp === "/") return 0
  var trimmed = disp.indexOf("~/") === 0 ? disp.slice(2) : disp.slice(1)
  if (!trimmed) return 0
  return trimmed.split("/").length
}

function scoreFileEntry(entry, parsed, homeDir) {
  var name = entry.name
  var nameLower = name.toLowerCase()
  var dotIdx = entry.isDir ? -1 : nameLower.lastIndexOf(".")
  var stemLower = dotIdx > 0 ? nameLower.slice(0, dotIdx) : nameLower
  var disp = entry.displayPath
  var relLower = disp.toLowerCase()
  var depth = pathDepth(entry.path, homeDir)

  // Path browse with empty filter: list folders before files alphabetically, self dir first.
  if (parsed.mode === "path" && (!parsed.tokens || parsed.tokens.length === 0)) {
    if (entry.isSelfDir) return 10500
    return (entry.isDir ? 9200 : 8800) - Math.min(50, depth * 5)
  }

  var tokens = parsed.tokens || []
  if (tokens.length === 0) return 0

  var termLower = String(parsed.term || "").trim().toLowerCase()
  var isBackup = !entry.isDir && isBackupLikeFile(nameLower) && termLower.indexOf("bak") === -1 && termLower.indexOf("save") === -1
  var effectiveStem = isBackup ? "" : stemLower
  var exactName = (nameLower === termLower)
  var exactStem = (!entry.isDir && !isBackup && stemLower === termLower)
  var backupPenalty = isBackup ? 550 : 0
  var depthPenalty = Math.min(450, Math.max(0, depth - 1) * 75)
  var dirBonus = entry.isDir ? 80 : 0
  var exactBonus = exactName ? 450 : (exactStem ? 180 : 0)
  var modeAdjust = parsed.mode === "inline" ? -250 : 0

  if (tokens.length === 1) {
    var single = scoreSingleFileToken(tokens[0], nameLower, effectiveStem, relLower)
    var subs = parsed.subTokens || []
    if (subs.length >= 2) {
      var subTotal = 0
      var subAllMatched = true
      var subNameMatches = 0
      for (var si = 0; si < subs.length; si++) {
        var ss = scoreSingleFileToken(subs[si], nameLower, effectiveStem, relLower)
        if (ss <= 0) {
          subAllMatched = false
          break
        }
        subTotal += ss
        if (nameLower.indexOf(subs[si]) !== -1) subNameMatches++
      }
      if (subAllMatched) {
        var subAvg = Math.round(subTotal / subs.length) + (subNameMatches === subs.length ? 220 : 0)
        if (subAvg > single) single = subAvg
      }
    }
    if (single <= 0) return 0
    return single + exactBonus + dirBonus - depthPenalty - backupPenalty + modeAdjust
  }

  // Multi-token query: EVERY token must match name or path, with extra credit when
  // all tokens appear directly in the filename.
  var total = 0
  var matchedNameCount = 0
  for (var i = 0; i < tokens.length; i++) {
    var ts = scoreSingleFileToken(tokens[i], nameLower, effectiveStem, relLower)
    if (ts <= 0) return 0
    total += ts
    if (nameLower.indexOf(tokens[i]) !== -1) matchedNameCount++
  }
  var avg = Math.round(total / tokens.length)
  var nameBonus = matchedNameCount === tokens.length ? 300 : (matchedNameCount > 0 ? 120 : -200)
  return avg + nameBonus + exactBonus + dirBonus - depthPenalty - backupPenalty + modeAdjust
}

function parseAndRankResults(stdoutText, parsed, homeDir, options) {
  if (!parsed || parsed.mode === "none") return []
  var opts = options && typeof options === "object" ? options : {}
  var limit = opts.limit > 0 ? Math.floor(opts.limit) : (parsed.mode === "inline" ? 6 : 12)
  var lines = String(stdoutText || "").split("\n")
  var seen = {}
  var ranked = []
  var termLower = String(parsed.term || "").trim().toLowerCase()

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (!line || line.length < 3 || line.charAt(1) !== "\t") continue
    var tag = line.charAt(0)
    if (tag !== "D" && tag !== "F" && tag !== "S") continue
    var absPath = decodeRecordPath(line.slice(2))
    if (!absPath || !isPathWithinSearchScope(absPath, tag, parsed)) continue
    if (seen[absPath]) continue
    seen[absPath] = true

    var isSelfDir = tag === "S"
    var isDir = tag === "D" || isSelfDir
    var name = baseName(absPath)
    if (!name) continue
    var parentPath = isSelfDir ? absPath : parentDirectory(absPath)
    var displayPath = formatDisplayPath(absPath, homeDir)
    var parentDisplay = isSelfDir ? displayPath : formatDisplayPath(parentPath, homeDir)

    var entry = {
      kind: isDir ? "folder" : "file",
      isDir: isDir,
      isSelfDir: isSelfDir,
      path: absPath,
      parentPath: parentPath,
      name: name,
      title: isSelfDir ? displayPath : name,
      subtitle: isSelfDir ? absPath : parentDisplay,
      displayPath: displayPath,
      browseQuery: isDir ? formatBrowseQuery(absPath, homeDir) : "",
      icon: iconForEntry(name, isDir),
      exactName: !isSelfDir && termLower.length > 0 && name.toLowerCase() === termLower
    }

    // In path mode with a filter term, hide the parent directory self-entry unless
    // the filter is empty.
    if (isSelfDir && parsed.filterTerm && parsed.filterTerm.length > 0) continue

    var score = scoreFileEntry(entry, parsed, homeDir)
    if (score <= 0) continue
    entry.score = score
    ranked.push(entry)
  }

  ranked.sort(function(a, b) {
    if (a.score !== b.score) return b.score - a.score
    if (a.isDir !== b.isDir) return a.isDir ? -1 : 1
    return a.name.toLowerCase().localeCompare(b.name.toLowerCase())
  })

  return ranked.slice(0, limit)
}

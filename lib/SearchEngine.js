// Pure multifunctional search engine for Nav Bar (Alfred / Ulauncher style):
//   - Safe recursive-descent math expression evaluator (no eval / Function)
//   - Direct URL detection & default-browser web search using the browser's own
//     configured default search engine (Chromium Preferences or Firefox/Zen --search)
//   - Default-terminal command execution (`> cmd` / `$ cmd` or fallback row)
//   - Unified result ranking combining calculator, terminal, URL, apps, Omarchy
//     settings, local files/folders, and browser search
// Zero Qt/QML dependencies so every rule is fast to unit-test in Node.js.

var FALLBACK_SEARCH_URL = "https://duckduckgo.com/?q={searchTerms}"

// Common local file extensions that should NOT be auto-inferred as bare https://
// domains when the user omits http:// or https:// (e.g. `config.json`, `photo.png`).
var NON_URL_FILE_EXTENSIONS = {
  json: true, jsonc: true, lua: true, qml: true, mjs: true, cjs: true,
  tsx: true, jsx: true, scss: true, less: true, toml: true, yaml: true, yml: true,
  ini: true, conf: true, cfg: true, txt: true, log: true, pdf: true,
  png: true, jpg: true, jpeg: true, webp: true, gif: true, bmp: true, ico: true, svg: true,
  mp3: true, mp4: true, mkv: true, webm: true, mov: true, avi: true, wav: true, flac: true, ogg: true, opus: true,
  zip: true, tar: true, gz: true, bz2: true, xz: true, zst: true, rar: true,
  doc: true, docx: true, xls: true, xlsx: true, ppt: true, pptx: true,
  odt: true, ods: true, odp: true, csv: true, tsv: true, bak: true,
  desktop: true, service: true, socket: true, timer: true, target: true, lock: true,
  env: true, sql: true, sqlite: true, sqlite3: true, iso: true, img: true,
  apk: true, deb: true, rpm: true, appimage: true,
  cpp: true, hpp: true, cxx: true, hxx: true, java: true, kt: true, swift: true,
  rb: true, php: true, html: true, htm: true, xml: true, css: true, wasm: true,
  otf: true, ttf: true, woff: true, woff2: true, patch: true, diff: true
}

var MATH_CONSTANTS = {
  pi: Math.PI,
  e: Math.E,
  tau: Math.PI * 2
}

var MATH_FUNCTIONS = {
  sqrt: { min: 1, max: 1, fn: function(a) { return Math.sqrt(a[0]) } },
  cbrt: { min: 1, max: 1, fn: function(a) { return Math.cbrt ? Math.cbrt(a[0]) : Math.pow(a[0], 1 / 3) } },
  abs: { min: 1, max: 1, fn: function(a) { return Math.abs(a[0]) } },
  round: { min: 1, max: 1, fn: function(a) { return Math.round(a[0]) } },
  floor: { min: 1, max: 1, fn: function(a) { return Math.floor(a[0]) } },
  ceil: { min: 1, max: 1, fn: function(a) { return Math.ceil(a[0]) } },
  sin: { min: 1, max: 1, fn: function(a) { return Math.sin(a[0]) } },
  cos: { min: 1, max: 1, fn: function(a) { return Math.cos(a[0]) } },
  tan: { min: 1, max: 1, fn: function(a) { return Math.tan(a[0]) } },
  asin: { min: 1, max: 1, fn: function(a) { return Math.asin(a[0]) } },
  acos: { min: 1, max: 1, fn: function(a) { return Math.acos(a[0]) } },
  atan: { min: 1, max: 1, fn: function(a) { return Math.atan(a[0]) } },
  log: { min: 1, max: 1, fn: function(a) { return Math.log(a[0]) / Math.LN10 } },
  log10: { min: 1, max: 1, fn: function(a) { return Math.log(a[0]) / Math.LN10 } },
  log2: { min: 1, max: 1, fn: function(a) { return Math.log(a[0]) / Math.LN2 } },
  ln: { min: 1, max: 1, fn: function(a) { return Math.log(a[0]) } },
  exp: { min: 1, max: 1, fn: function(a) { return Math.exp(a[0]) } },
  pow: { min: 2, max: 2, fn: function(a) { return Math.pow(a[0], a[1]) } },
  min: { min: 1, max: 16, fn: function(a) { return Math.min.apply(Math, a) } },
  max: { min: 1, max: 16, fn: function(a) { return Math.max.apply(Math, a) } }
}

// --- Default browser metadata & native search provider detection ---

function browserProfileMeta(desktopId) {
  var id = String(desktopId || "").trim().toLowerCase()
  if (id === "brave-browser.desktop") {
    return {
      browserName: "Brave",
      mode: "chromium",
      configRelDir: "BraveSoftware/Brave-Browser",
      fallbackEngineName: "Brave Search",
      fallbackUrlTemplate: "https://search.brave.com/search?q={searchTerms}"
    }
  }
  if (id === "brave-origin.desktop") {
    return {
      browserName: "Brave Origin",
      mode: "chromium",
      configRelDir: "BraveSoftware/Brave-Origin",
      fallbackEngineName: "Brave Search",
      fallbackUrlTemplate: "https://search.brave.com/search?q={searchTerms}"
    }
  }
  if (id === "google-chrome.desktop") {
    return {
      browserName: "Chrome",
      mode: "chromium",
      configRelDir: "google-chrome",
      fallbackEngineName: "Google",
      fallbackUrlTemplate: "https://www.google.com/search?q={searchTerms}"
    }
  }
  if (id === "chromium.desktop") {
    return {
      browserName: "Chromium",
      mode: "chromium",
      configRelDir: "chromium",
      fallbackEngineName: "Google",
      fallbackUrlTemplate: "https://www.google.com/search?q={searchTerms}"
    }
  }
  if (id === "microsoft-edge.desktop") {
    return {
      browserName: "Edge",
      mode: "chromium",
      configRelDir: "microsoft-edge",
      fallbackEngineName: "Bing",
      fallbackUrlTemplate: "https://www.bing.com/search?q={searchTerms}"
    }
  }
  if (id === "firefox.desktop" || id.indexOf("firefox") !== -1) {
    return {
      browserName: "Firefox",
      mode: "cli-search",
      configRelDir: "",
      fallbackEngineName: "",
      fallbackUrlTemplate: ""
    }
  }
  if (id === "zen.desktop" || id.indexOf("zen") !== -1) {
    return {
      browserName: "Zen",
      mode: "cli-search",
      configRelDir: "",
      fallbackEngineName: "",
      fallbackUrlTemplate: ""
    }
  }
  if (id.indexOf("ladybird") !== -1) {
    return {
      browserName: "Ladybird",
      mode: "fallback",
      configRelDir: "",
      fallbackEngineName: "",
      fallbackUrlTemplate: FALLBACK_SEARCH_URL
    }
  }
  var cleanName = id.replace(/\.desktop$/, "").replace(/^org\.[^.]+\./, "").replace(/[-_]+/g, " ").trim()
  if (cleanName) {
    cleanName = cleanName.charAt(0).toUpperCase() + cleanName.slice(1)
  }
  return {
    browserName: cleanName || "Default Browser",
    mode: "fallback",
    configRelDir: "",
    fallbackEngineName: "",
    fallbackUrlTemplate: FALLBACK_SEARCH_URL
  }
}

// Safely extract the active Chromium-family profile directory name from `Local State`.
function parseChromiumLastProfile(localStateText) {
  var raw = String(localStateText || "").trim()
  if (!raw) return "Default"
  try {
    var parsed = JSON.parse(raw)
    var lastUsed = parsed && parsed.profile && typeof parsed.profile.last_used === "string"
      ? parsed.profile.last_used.trim()
      : ""
    if (lastUsed && lastUsed.indexOf("/") === -1 && lastUsed.indexOf("\\") === -1 && lastUsed.indexOf("..") === -1) {
      return lastUsed
    }
  } catch (e) {}
  return "Default"
}

// Safely extract the user's configured default search provider from Chromium/Brave/Chrome/Edge `Preferences`.
function parseChromiumDefaultSearch(preferencesText) {
  var raw = String(preferencesText || "").trim()
  if (!raw) return null
  try {
    var parsed = JSON.parse(raw)
    var provider = parsed && parsed.default_search_provider_data && typeof parsed.default_search_provider_data === "object"
      ? parsed.default_search_provider_data
      : null
    if (!provider) return null
    var data = (provider.template_url_data && typeof provider.template_url_data === "object")
      ? provider.template_url_data
      : ((provider.mirrored_template_url_data && typeof provider.mirrored_template_url_data === "object")
        ? provider.mirrored_template_url_data
        : null)
    if (!data) return null
    var url = typeof data.url === "string" ? data.url.trim() : ""
    if (!url || !/\{searchTerms\}/i.test(url)) return null
    var name = typeof data.short_name === "string" ? data.short_name.replace(/[\x00-\x1f\x7f]/g, "").trim() : ""
    return {
      name: name,
      urlTemplate: url
    }
  } catch (e) {
    return null
  }
}

// Expand a Chromium OpenSearch URL template (e.g. `{google:baseURL}search?q={searchTerms}&...`)
// into a clean, safe http(s) URL for `query`.
function expandChromiumSearchTemplate(templateUrl, query) {
  var tmpl = String(templateUrl || "").trim()
  var term = String(query || "").trim()
  if (!tmpl || !term) return ""
  var encoded = encodeURIComponent(term)
  var expanded = tmpl
    .replace(/\{google:baseURL\}/gi, "https://www.google.com/")
    .replace(/\{searchTerms\}/gi, encoded)
    .replace(/\{inputEncoding\??\}/gi, "UTF-8")
    .replace(/\{outputEncoding\??\}/gi, "UTF-8")
    .replace(/\{[^}]+\}/g, "")
  // Strip any empty/dangling query parameters left behind by omitted optional tokens.
  expanded = expanded
    .replace(/([?&])&+/g, "$1")
    .replace(/[?&]$/, "")
  if (expanded.indexOf("https://") !== 0 && expanded.indexOf("http://") !== 0) {
    return ""
  }
  return expanded
}

function resolveBrowserSearch(desktopId, detectedProvider) {
  var meta = browserProfileMeta(desktopId)
  if (meta.mode === "cli-search") {
    return {
      browserName: meta.browserName,
      engineName: "",
      launchMode: "cli-search",
      urlTemplate: ""
    }
  }
  if (meta.mode === "chromium" && detectedProvider && detectedProvider.urlTemplate) {
    var testUrl = expandChromiumSearchTemplate(detectedProvider.urlTemplate, "test")
    if (testUrl) {
      return {
        browserName: meta.browserName,
        engineName: String(detectedProvider.name || ""),
        launchMode: "url",
        urlTemplate: detectedProvider.urlTemplate
      }
    }
  }
  return {
    browserName: meta.browserName,
    engineName: meta.fallbackEngineName || "",
    launchMode: "url",
    urlTemplate: meta.fallbackUrlTemplate || FALLBACK_SEARCH_URL
  }
}

// --- Safe recursive-descent math evaluator ---

function preprocessMathInput(raw) {
  var text = String(raw || "").trim()
  if (!text || text.length > 200) return { expr: "", forced: false }
  var forced = false
  if (text.charAt(0) === "=") {
    forced = true
    text = text.slice(1).trim()
  }
  if (!text) return { expr: "", forced: forced }

  // Normalize unicode math symbols and thousand-separator commas inside digits (e.g. 1,200).
  text = text
    .replace(/\u00D7/g, "*")
    .replace(/\u00F7/g, "/")
    .replace(/\u2212|\u2013|\u2014/g, "-")
    .replace(/\u03C0/g, "pi")
    .replace(/\*\*/g, "^")
    .replace(/(\d),(\d{3})(?!\d)/g, "$1$2")

  // Natural percentage phrase: "15% of 240" -> "(15/100)*(240)".
  text = text.replace(/(\d+(?:\.\d+)?)\s*%\s+of\s+(.+)$/i, "($1/100)*($2)")
  return { expr: text, forced: forced }
}

function tokenizeMath(expr) {
  var tokens = []
  var i = 0
  var len = expr.length
  while (i < len) {
    var ch = expr.charAt(i)
    if (ch === " " || ch === "\t" || ch === "\n" || ch === "\r") {
      i++
      continue
    }
    if ((ch >= "0" && ch <= "9") || (ch === "." && i + 1 < len && expr.charAt(i + 1) >= "0" && expr.charAt(i + 1) <= "9")) {
      var start = i
      var hasDot = false
      while (i < len) {
        var c = expr.charAt(i)
        if (c >= "0" && c <= "9") {
          i++
        } else if (c === "." && !hasDot) {
          hasDot = true
          i++
        } else {
          break
        }
      }
      if (i < len && (expr.charAt(i) === "e" || expr.charAt(i) === "E")) {
        var next1 = i + 1 < len ? expr.charAt(i + 1) : ""
        var next2 = i + 2 < len ? expr.charAt(i + 2) : ""
        if ((next1 >= "0" && next1 <= "9") || ((next1 === "+" || next1 === "-") && next2 >= "0" && next2 <= "9")) {
          i++
          if (next1 === "+" || next1 === "-") i++
          while (i < len && expr.charAt(i) >= "0" && expr.charAt(i) <= "9") i++
        }
      }
      var num = Number(expr.slice(start, i))
      if (!isFinite(num)) return null
      tokens.push({ type: "number", value: num })
      continue
    }
    if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")) {
      var idStart = i
      while (i < len) {
        var ic = expr.charAt(i)
        if ((ic >= "a" && ic <= "z") || (ic >= "A" && ic <= "Z") || (ic >= "0" && ic <= "9")) i++
        else break
      }
      var word = expr.slice(idStart, i).toLowerCase()
      if (MATH_CONSTANTS[word] !== undefined) {
        tokens.push({ type: "const", name: word, value: MATH_CONSTANTS[word] })
      } else if (MATH_FUNCTIONS[word]) {
        tokens.push({ type: "func", name: word })
      } else {
        return null
      }
      continue
    }
    if (ch === "+" || ch === "-" || ch === "*" || ch === "/" || ch === "^" || ch === "%") {
      tokens.push({ type: "op", value: ch })
      i++
      continue
    }
    if (ch === "(" || ch === ")" || ch === ",") {
      tokens.push({ type: ch, value: ch })
      i++
      continue
    }
    return null
  }
  return tokens
}

// Insert implicit '*' for natural notation like "2pi", "2(3+4)", "(1+2)(3+4)", "3sqrt(16)".
function insertImplicitMultiply(tokens) {
  if (!tokens || tokens.length === 0) return tokens
  var out = [tokens[0]]
  for (var i = 1; i < tokens.length; i++) {
    var prev = out[out.length - 1]
    var cur = tokens[i]
    var prevEndsValue = prev.type === "number" || prev.type === "const" || prev.type === ")"
    var curStartsValue = cur.type === "const" || cur.type === "func" || cur.type === "("
    if (prevEndsValue && curStartsValue) {
      out.push({ type: "op", value: "*" })
    }
    out.push(cur)
  }
  return out
}

function isLikelyMathTokens(tokens, forced) {
  if (!tokens || tokens.length === 0) return false
  if (forced) return true
  if (tokens.length === 1) {
    return tokens[0].type === "const"
  }
  for (var i = 0; i < tokens.length; i++) {
    var t = tokens[i]
    if (t.type === "op" || t.type === "func" || t.type === "(" || t.type === "const") return true
  }
  return false
}

function formatMathValue(value) {
  if (typeof value !== "number" || !isFinite(value)) return null
  var cleaned = Math.abs(value) < 1e-12 ? 0 : Number(value.toPrecision(12))
  if (!isFinite(cleaned)) return null
  var rawText = String(cleaned)
  if (rawText.indexOf("e") !== -1 || rawText.indexOf("E") !== -1) {
    return { value: cleaned, rawText: rawText, formatted: rawText }
  }
  var parts = rawText.split(".")
  var sign = ""
  var intPart = parts[0]
  if (intPart.charAt(0) === "-") {
    sign = "-"
    intPart = intPart.slice(1)
  }
  var grouped = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  var formatted = parts.length > 1 ? (sign + grouped + "." + parts[1]) : (sign + grouped)
  return { value: cleaned, rawText: rawText, formatted: formatted }
}

function evaluateMath(query) {
  var prep = preprocessMathInput(query)
  if (!prep.expr) return null
  var rawTokens = tokenizeMath(prep.expr)
  if (!rawTokens || rawTokens.length === 0) return null
  if (!isLikelyMathTokens(rawTokens, prep.forced)) return null
  var tokens = insertImplicitMultiply(rawTokens)
  var pos = 0
  var depth = 0
  var MAX_DEPTH = 32

  function peek() { return pos < tokens.length ? tokens[pos] : null }
  function consume() { return tokens[pos++] }

  function parseExpression() {
    var left = parseTerm()
    if (left === null) return null
    while (peek() && peek().type === "op" && (peek().value === "+" || peek().value === "-")) {
      var op = consume().value
      var savedPos = pos
      var rhsNode = parsePercentLiteral()
      var right
      if (rhsNode !== null) {
        right = left * (rhsNode / 100)
      } else {
        pos = savedPos
        right = parseTerm()
        if (right === null) return null
      }
      left = op === "+" ? (left + right) : (left - right)
    }
    return left
  }

  function parsePercentLiteral() {
    var t0 = peek()
    if (!t0 || t0.type !== "number") return null
    var t1 = pos + 1 < tokens.length ? tokens[pos + 1] : null
    if (!t1 || t1.type !== "op" || t1.value !== "%") return null
    var t2 = pos + 2 < tokens.length ? tokens[pos + 2] : null
    if (t2 && (t2.type === "number" || t2.type === "const" || t2.type === "func" || t2.type === "(" || (t2.type === "op" && (t2.value === "*" || t2.value === "/" || t2.value === "^")))) {
      return null
    }
    pos += 2
    return t0.value
  }

  function parseTerm() {
    var left = parsePower()
    if (left === null) return null
    while (peek() && peek().type === "op" && (peek().value === "*" || peek().value === "/" || peek().value === "%")) {
      var op = consume().value
      if (op === "%") {
        var nxt = peek()
        var isModulo = nxt && (nxt.type === "number" || nxt.type === "const" || nxt.type === "func" || nxt.type === "(" || (nxt.type === "op" && (nxt.value === "+" || nxt.value === "-")))
        if (!isModulo) {
          left = left / 100
          continue
        }
        var modRight = parsePower()
        if (modRight === null || modRight === 0) return null
        left = left % modRight
        continue
      }
      var right = parsePower()
      if (right === null) return null
      if (op === "/") {
        if (right === 0) return null
        left = left / right
      } else {
        left = left * right
      }
    }
    return left
  }

  function parsePower() {
    var base = parseUnary()
    if (base === null) return null
    if (peek() && peek().type === "op" && peek().value === "^") {
      consume()
      var exp = parsePower()
      if (exp === null) return null
      return Math.pow(base, exp)
    }
    return base
  }

  function parseUnary() {
    if (peek() && peek().type === "op" && (peek().value === "+" || peek().value === "-")) {
      var op = consume().value
      var v = parseUnary()
      if (v === null) return null
      return op === "-" ? -v : v
    }
    return parsePrimary()
  }

  function parsePrimary() {
    if (++depth > MAX_DEPTH) return null
    var t = peek()
    if (!t) { depth--; return null }

    if (t.type === "number" || t.type === "const") {
      consume()
      depth--
      return t.value
    }

    if (t.type === "func") {
      consume()
      var def = MATH_FUNCTIONS[t.name]
      if (!def || !peek() || peek().type !== "(") { depth--; return null }
      consume()
      var args = []
      if (peek() && peek().type !== ")") {
        while (true) {
          var arg = parseExpression()
          if (arg === null) { depth--; return null }
          args.push(arg)
          if (peek() && peek().type === ",") {
            consume()
            continue
          }
          break
        }
      }
      if (!peek() || peek().type !== ")") { depth--; return null }
      consume()
      if (args.length < def.min || args.length > def.max) { depth--; return null }
      var fnVal = def.fn(args)
      depth--
      return isFinite(fnVal) ? fnVal : null
    }

    if (t.type === "(") {
      consume()
      var inner = parseExpression()
      if (inner === null || !peek() || peek().type !== ")") { depth--; return null }
      consume()
      depth--
      return inner
    }

    depth--
    return null
  }

  var result = parseExpression()
  if (result === null || pos !== tokens.length || !isFinite(result)) return null
  var fmt = formatMathValue(result)
  if (!fmt) return null
  return {
    expression: prep.expr,
    value: fmt.value,
    rawText: fmt.rawText,
    formatted: fmt.formatted
  }
}

// --- Direct URL detection & default-browser search action ---

function detectDirectUrl(raw) {
  var text = String(raw || "").trim()
  if (!text || /\s/.test(text) || text.length > 512) return null

  // Explicit http(s) scheme only (never javascript:, file:, data:, etc.).
  if (/^https?:\/\/[A-Za-z0-9.-]+(?::\d{1,5})?(?:[/?#].*)?$/i.test(text)) {
    return {
      url: text,
      display: text.replace(/^https?:\/\//i, ""),
      explicitScheme: true
    }
  }
  // Reject any other explicit URI scheme.
  if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(text) && !/^localhost:\d+/i.test(text) && !/^\d{1,3}(?:\.\d{1,3}){3}:\d+/.test(text)) {
    return null
  }

  // Localhost / IPv4 with optional port & path.
  if (/^localhost(?::\d{1,5})?(?:[/?#].*)?$/i.test(text) || /^\d{1,3}(?:\.\d{1,3}){3}(?::\d{1,5})?(?:[/?#].*)?$/.test(text)) {
    return {
      url: "http://" + text,
      display: text,
      explicitScheme: false
    }
  }

  // Domain with a valid alphabetic TLD (2–24 chars), e.g. github.com, docs.omarchy.org/bar.
  // Skip bare local file extensions like `config.json` or `bindings.lua`.
  if (/^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,24}(?::\d{1,5})?(?:[/?#].*)?$/.test(text)) {
    var hostOnly = text.split(/[/?#:]/)[0]
    var lastDot = hostOnly.lastIndexOf(".")
    var tld = lastDot >= 0 ? hostOnly.slice(lastDot + 1).toLowerCase() : ""
    if (hostOnly.indexOf(".") === lastDot && NON_URL_FILE_EXTENSIONS[tld] && text.indexOf("/") === -1 && text.indexOf(":") === -1) {
      return null
    }
    return {
      url: "https://" + text,
      display: text,
      explicitScheme: false
    }
  }

  return null
}

function buildBrowserSearchItem(query, browserSearch) {
  var text = String(query || "").trim()
  if (!text) return null
  var bs = browserSearch && typeof browserSearch === "object"
    ? browserSearch
    : resolveBrowserSearch("", null)
  var browserName = String(bs.browserName || "Default Browser")
  var engineName = String(bs.engineName || "")
  if (bs.launchMode === "cli-search") {
    return {
      kind: "web",
      launchMode: "cli-search",
      browserName: browserName,
      engineName: engineName,
      query: text,
      url: ""
    }
  }
  var url = expandChromiumSearchTemplate(bs.urlTemplate || FALLBACK_SEARCH_URL, text)
    || expandChromiumSearchTemplate(FALLBACK_SEARCH_URL, text)
  return {
    kind: "web",
    launchMode: "url",
    browserName: browserName,
    engineName: engineName,
    query: text,
    url: url
  }
}

function buildWebAction(rawQuery, browserSearch) {
  var text = String(rawQuery || "").trim()
  if (!text) return null
  var bs = browserSearch && typeof browserSearch === "object"
    ? browserSearch
    : resolveBrowserSearch("", null)
  var direct = detectDirectUrl(text)
  if (direct) {
    return {
      kind: "url",
      launchMode: "url",
      browserName: String(bs.browserName || "Default Browser"),
      engineName: "",
      query: direct.display,
      url: direct.url,
      explicitScheme: direct.explicitScheme === true
    }
  }
  return buildBrowserSearchItem(text, bs)
}

function parseTerminalCommand(raw) {
  var text = String(raw || "").trim()
  if (!text) return null
  var first = text.charAt(0)
  if (first === ">" || first === "$") {
    return {
      explicit: true,
      command: text.slice(1).trim()
    }
  }
  return null
}

// --- Unified result ranking ---
// `rankedApps` is an array of pre-ranked app items: { id, name, comment, entry, score }.
// `options.settingsMatches` is an optional array of pre-ranked Omarchy menu/setting
// items from OmarchySettingsSearch.searchSettings().
// `options.fileMatches` is an optional array of pre-ranked local file/folder items
// from FileSearch.parseAndRankResults().
function mapFileResult(f) {
  var isFolder = f.kind === "folder" || f.isDir === true
  return {
    kind: isFolder ? "folder" : "file",
    isDir: isFolder,
    isSelfDir: f.isSelfDir === true,
    path: String(f.path || ""),
    parentPath: String(f.parentPath || ""),
    title: String(f.title || f.name || ""),
    subtitle: String(f.subtitle || ""),
    displayPath: String(f.displayPath || ""),
    browseQuery: String(f.browseQuery || ""),
    icon: String(f.icon || (isFolder ? "󰉋" : "󰈔")),
    exactName: f.exactName === true
  }
}

function buildResults(rawQuery, rankedApps, options) {
  var opts = options && typeof options === "object" ? options : {}
  var maxApps = opts.maxApps > 0 ? Math.floor(opts.maxApps) : 6
  var maxSettings = opts.maxSettings > 0 ? Math.floor(opts.maxSettings) : 5
  var maxFiles = opts.maxFiles > 0 ? Math.floor(opts.maxFiles) : 6
  var maxCombined = opts.maxCombined > 0 ? Math.floor(opts.maxCombined) : 8
  var browserSearch = opts.browserSearch || resolveBrowserSearch("", null)
  var fileQueryMode = String(opts.fileQueryMode || "none")
  var text = String(rawQuery || "").trim()
  var textLower = text.toLowerCase()
  var apps = Array.isArray(rankedApps) ? rankedApps : []
  var settings = Array.isArray(opts.settingsMatches) ? opts.settingsMatches : []
  var files = Array.isArray(opts.fileMatches) ? opts.fileMatches : []
  var results = []

  if (!text) {
    for (var i = 0; i < apps.length && i < maxApps; i++) {
      results.push({
        kind: "app",
        id: String(apps[i].id || ""),
        title: String(apps[i].name || ""),
        subtitle: String(apps[i].comment || ""),
        entry: apps[i].entry || null
      })
    }
    return results
  }

  // 0. Explicit terminal prefix (`> cmd` or `$ cmd`) jumps straight to Run in Terminal.
  var termParsed = parseTerminalCommand(text)
  if (termParsed) {
    results.push({
      kind: "terminal",
      command: termParsed.command,
      title: termParsed.command,
      subtitle: ""
    })
    return results
  }

  // 0b. Explicit file-only (`~ query`) or direct path browse (`~`, `~/...`, `/...`)
  //     returns focused file/folder results without app/web clutter.
  if (fileQueryMode === "path" || fileQueryMode === "explicit") {
    var focusedLimit = opts.maxFocusedFiles > 0 ? Math.floor(opts.maxFocusedFiles) : 10
    for (var fi = 0; fi < files.length && fi < focusedLimit; fi++) {
      if (files[fi]) results.push(mapFileResult(files[fi]))
    }
    return results
  }

  var mathResult = evaluateMath(text)
  var webAction = buildWebAction(text, browserSearch)
  var hasExactLocalFile = false
  for (var ef = 0; ef < files.length; ef++) {
    if (files[ef] && files[ef].exactName === true) {
      hasExactLocalFile = true
      break
    }
  }
  var deferInferredUrl = !!(webAction && webAction.kind === "url" && !webAction.explicitScheme && hasExactLocalFile)

  // 1. Live calculator result always ranks first when a valid math expression is typed.
  if (mathResult) {
    results.push({
      kind: "math",
      title: "= " + mathResult.formatted,
      subtitle: mathResult.expression,
      rawText: mathResult.rawText,
      formatted: mathResult.formatted,
      value: mathResult.value
    })
  }

  // 2. Direct URL ranks right at the top (after math if both matched), unless an
  //    exact local file (e.g. README.md or run.sh) matches a bare inferred domain.
  if (webAction && webAction.kind === "url" && !deferInferredUrl) {
    results.push({
      kind: "url",
      launchMode: "url",
      browserName: webAction.browserName,
      title: webAction.query,
      subtitle: webAction.url,
      url: webAction.url
    })
  }

  // 3. Matching desktop applications, Omarchy settings & local files/folders, merged by score.
  var appLimit = mathResult ? Math.min(3, maxApps) : maxApps
  var settingLimit = mathResult ? Math.min(2, maxSettings) : maxSettings
  var fileLimit = mathResult ? Math.min(2, maxFiles) : maxFiles
  var combined = []

  for (var j = 0; j < apps.length && j < appLimit; j++) {
    var appName = String(apps[j].name || "")
    var appScore = typeof apps[j].score === "number" ? apps[j].score : (9000 - j * 10)
    if (appName.trim().toLowerCase() === textLower) appScore += 350
    combined.push({
      score: appScore,
      priority: 0,
      order: j,
      item: {
        kind: "app",
        id: String(apps[j].id || ""),
        title: appName,
        subtitle: String(apps[j].comment || ""),
        entry: apps[j].entry || null
      }
    })
  }

  for (var k = 0; k < settings.length && k < settingLimit; k++) {
    var s = settings[k]
    if (!s) continue
    var settingScore = typeof s.score === "number" ? s.score : (8500 - k * 10)
    combined.push({
      score: settingScore,
      priority: 1,
      order: k,
      item: {
        kind: "setting",
        id: String(s.id || ""),
        title: String(s.title || ""),
        subtitle: String(s.subtitle || ""),
        icon: String(s.icon || ""),
        iconFont: String(s.iconFont || ""),
        route: String(s.route || ""),
        opensMenu: s.opensMenu === true,
        customAction: String(s.customAction || "")
      }
    })
  }

  for (var m = 0; m < files.length && m < fileLimit; m++) {
    var f = files[m]
    if (!f) continue
    var fileScore = typeof f.score === "number" ? f.score : (8200 - m * 10)
    combined.push({
      score: fileScore,
      priority: 2,
      order: m,
      item: mapFileResult(f)
    })
  }

  if (settings.length > 0 || files.length > 0) {
    combined.sort(function(a, b) {
      if (a.score !== b.score) return b.score - a.score
      if (a.priority !== b.priority) return a.priority - b.priority
      return a.order - b.order
    })
  }

  var combinedLimit = mathResult
    ? Math.min(3, Math.max(maxApps, maxCombined))
    : ((settings.length > 0 || files.length > 0) ? Math.max(maxApps, maxCombined) : maxApps)
  for (var c = 0; c < combined.length && c < combinedLimit; c++) {
    results.push(combined[c].item)
  }

  if (deferInferredUrl && webAction && webAction.kind === "url") {
    results.push({
      kind: "url",
      launchMode: "url",
      browserName: webAction.browserName,
      title: webAction.query,
      subtitle: webAction.url,
      url: webAction.url
    })
  }

  // 4. Default browser search (using the browser's own default search engine).
  var searchItem = webAction && webAction.kind === "web"
    ? webAction
    : buildBrowserSearchItem(text, browserSearch)
  if (searchItem) {
    results.push({
      kind: "web",
      launchMode: searchItem.launchMode,
      browserName: searchItem.browserName,
      engineName: searchItem.engineName,
      title: searchItem.query,
      subtitle: searchItem.url,
      url: searchItem.url
    })
  }

  // 5. Fallback "Run in default terminal" row for non-math, non-URL queries so
  //    any command can be run with Down or Alt+Enter even without typing `>`.
  if (!mathResult && (!webAction || webAction.kind !== "url")) {
    results.push({
      kind: "terminal",
      command: text,
      title: text,
      subtitle: ""
    })
  }

  return results
}

// Returns the printable character(s) that should trigger type-to-search from
// the Wallpaper App Grid, or "" when the key press should be ignored (control
// chords, whitespace-only keys like Space/Enter/Tab, arrows, function keys).
function extractTypeToSearchText(rawText, hasForbiddenModifier) {
  if (hasForbiddenModifier) return ""
  var text = String(rawText || "")
  if (!text) return ""
  if (/[\x00-\x1f\x7f]/.test(text)) return ""
  if (text.trim().length === 0) return ""
  return text
}

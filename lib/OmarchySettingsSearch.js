// Pure Omarchy menu/settings parser, index builder, and fuzzy searcher.
// Dynamically parses $OMARCHY_PATH/default/omarchy/omarchy-menu.jsonc,
// optional localized menu catalogs ($OMARCHY_PATH/default/i18n/<lang>/menu.json),
// and ~/.config/omarchy/extensions/omarchy-menu.jsonc with zero hardcoded menus.
// Zero Qt/QML dependencies so every rule is fast to unit-test in Node.js.

// Leaf actions that can terminate the session, power off the machine, or wipe
// system state. Rather than executing them on a single keypress from search,
// route them to their parent Omarchy submenu so the user confirms intentionally.
var DESTRUCTIVE_ACTION_IDS = {
  "system.shutdown": true,
  "system.reboot": true,
  "system.firmware": true,
  "system.hibernate": true,
  "system.logout": true,
  "system.suspend": true,
  "remove.factory-reset": true,
  "remove.preinstalls": true,
  "remove.windows": true
}

function stripJsonc(raw) {
  return String(raw || "")
    .replace(/^\s*\/\/[^\n]*(\n|$)/gm, "")
    .replace(/,(\s*[}\]])/g, "$1")
}

function normalizeStringList(value) {
  if (Array.isArray(value)) {
    var out = []
    for (var i = 0; i < value.length; i++) {
      var s = String(value[i] || "").trim()
      if (s) out.push(s)
    }
    return out
  }
  if (typeof value === "string") {
    var single = value.trim()
    return single ? [single] : []
  }
  return []
}

function normalizeMenuItem(id, raw) {
  var value = raw && typeof raw === "object" ? raw : {}
  var parent = value.parent
  if (parent === undefined) {
    parent = id.indexOf(".") >= 0 ? id.split(".").slice(0, -1).join(".") : "root"
  }
  if (id === "root") parent = ""

  var kind = value.action ? "action" : (value.target ? "link" : "menu")
  var explicit = {}
  var rawKeys = Object.keys(value)
  for (var i = 0; i < rawKeys.length; i++) explicit[rawKeys[i]] = true

  return {
    id: id,
    parent: String(parent || ""),
    kind: kind,
    icon: String(value.icon || "").trim(),
    iconFont: String(value.iconFont || "").trim(),
    label: String(value.label || id).trim(),
    title: String(value.title || "").trim(),
    target: String(value.target || "").trim(),
    description: String(value.description || "").trim(),
    action: String(value.action || "").trim(),
    provider: String(value.provider || "").trim(),
    aliases: normalizeStringList(value.aliases),
    searchTerms: normalizeStringList(value.searchTerms),
    when: String(value.when || "").trim(),
    checked: String(value.checked || "").trim(),
    disabled: String(value.disabled || "").trim(),
    alt: String(value.alt || "").trim(),
    important: value.important === true,
    _explicit: explicit
  }
}

function readMenuJsonc(raw) {
  var stripped = stripJsonc(raw)
  if (!stripped.trim()) return []

  var parsed
  try {
    parsed = JSON.parse(stripped)
  } catch (e) {
    return null
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return null

  var source = (parsed.items && typeof parsed.items === "object" && !Array.isArray(parsed.items))
    ? parsed.items
    : parsed
  var out = []
  var keys = Object.keys(source)
  for (var i = 0; i < keys.length; i++) {
    var id = keys[i]
    var entry = source[id]
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
    out.push(normalizeMenuItem(id, entry))
  }
  return out
}

function parseMenuJsonc(raw) {
  return readMenuJsonc(raw) || []
}

function keepMenuRows(previous, raw, required) {
  var items = readMenuJsonc(raw)
  if (!items || (required && items.length === 0)) {
    return Array.isArray(previous) ? previous : []
  }
  return items
}

function parseCatalog(raw) {
  try {
    var parsed = JSON.parse(String(raw || "{}"))
    return (parsed && typeof parsed === "object" && !Array.isArray(parsed)) ? parsed : {}
  } catch (e) {
    return {}
  }
}

function applyTranslations(items, catalog) {
  var source = Array.isArray(items) ? items : []
  var strings = (catalog && typeof catalog === "object") ? catalog : {}
  var out = []
  for (var i = 0; i < source.length; i++) {
    var entry = source[i]
    var translated = entry && strings[entry.id]
    if (!translated || typeof translated !== "object") {
      out.push(entry)
      continue
    }
    var next = {}
    for (var k in entry) next[k] = entry[k]
    if (translated.label) {
      if (translated.label !== entry.label && entry.label) {
        var terms = Array.isArray(entry.searchTerms) ? entry.searchTerms.slice() : []
        if (terms.indexOf(entry.label) < 0) terms.push(entry.label)
        next.searchTerms = terms
      }
      next.label = String(translated.label).trim()
    }
    if (translated.title) next.title = String(translated.title).trim()
    if (translated.description) next.description = String(translated.description).trim()
    out.push(next)
  }
  return out
}

function mergeMenuSources(defaultItems, userItems) {
  var map = {}
  var order = []
  var sources = [defaultItems || [], userItems || []]
  for (var s = 0; s < sources.length; s++) {
    var list = sources[s]
    var isOverrideLayer = s > 0
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      if (!entry || !entry.id) continue
      var prior = map[entry.id]
      if (!prior) {
        order.push(entry.id)
        var copy = {}
        for (var k in entry) {
          if (k !== "_explicit") copy[k] = entry[k]
        }
        copy.id = entry.id
        map[entry.id] = copy
        continue
      }
      var merged = {}
      for (var kp in prior) merged[kp] = prior[kp]
      var explicit = entry._explicit || null
      for (var k2 in entry) {
        if (k2 === "_explicit" || k2 === "kind") continue
        if (isOverrideLayer && explicit && !explicit[k2]) continue
        merged[k2] = entry[k2]
      }
      merged.id = entry.id
      merged.kind = merged.action ? "action" : (merged.target ? "link" : "menu")
      map[entry.id] = merged
    }
  }
  return { items: map, order: order }
}

function pathLabelsFor(items, id) {
  var labels = []
  var current = items[id]
  var guard = 0
  while (current && current.id !== "root" && guard < 32) {
    labels.unshift(current.label)
    current = current.parent ? items[current.parent] : null
    guard++
  }
  return labels
}

function normalizeWords(value) {
  return String(value || "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[._:/\\›‹-]+/g, " ")
    .toLowerCase()
    .replace(/\s+/g, " ")
    .trim()
}

function splitTokens(value) {
  var text = normalizeWords(value)
  if (!text) return []
  return text.split(/[^a-z0-9%]+/).filter(function(tok) { return tok.length > 0 })
}

function combineToggleLabels(labelA, labelB) {
  var a = String(labelA || "").trim()
  var b = String(labelB || "").trim()
  if (!a) return b
  if (!b || a.toLowerCase() === b.toLowerCase()) return a

  var mA = /^(.+?)\s+(On|Off)$/i.exec(a)
  var mB = /^(.+?)\s+(On|Off)$/i.exec(b)
  if (mA && mB && mA[1].toLowerCase() === mB[1].toLowerCase()) {
    return mA[1].trim()
  }
  return a + " / " + b
}

function uniqueStrings(list) {
  var seen = {}
  var out = []
  for (var i = 0; i < list.length; i++) {
    var s = String(list[i] || "").trim()
    if (!s) continue
    var key = s.toLowerCase()
    if (seen[key]) continue
    seen[key] = true
    out.push(s)
  }
  return out
}

function buildSearchFields(record) {
  var labelNorm = normalizeWords(record.label)
  var titleNorm = normalizeWords(record.title)
  var aliasNorms = record.aliases.map(normalizeWords).filter(Boolean)
  var termNorms = record.searchTerms.map(normalizeWords).filter(Boolean)
  var parentNorm = normalizeWords(record.parentPath)
  var fullPathNorm = normalizeWords(record.fullPath)
  var idNorm = normalizeWords(record.id)
  var descNorm = normalizeWords(record.description)

  var primaryText = [labelNorm, titleNorm].concat(aliasNorms).concat(termNorms).filter(Boolean).join(" ")
  var pathText = [fullPathNorm, titleNorm].concat(aliasNorms).concat(termNorms).concat([idNorm]).filter(Boolean).join(" ")
  var allText = [pathText, descNorm].filter(Boolean).join(" ")

  record._labelNorm = labelNorm
  record._titleNorm = titleNorm
  record._aliasNorms = aliasNorms
  record._parentLabelNorm = parentNorm ? (parentNorm + " " + labelNorm) : labelNorm
  record._fullPathNorm = fullPathNorm
  record._primaryText = primaryText
  record._primaryWords = splitTokens(primaryText)
  record._pathText = pathText
  record._pathWords = splitTokens(pathText)
  record._allText = allText
  record._allWords = splitTokens(allText)
  return record
}

// Build a searchable index from Omarchy's menu JSONC items (plus optional extra entries).
function buildSettingsIndex(defaultItems, userItems, catalog, extraEntries) {
  var translated = applyTranslations(defaultItems, catalog)
  var merged = mergeMenuSources(translated, userItems)
  var items = merged.items
  var order = merged.order

  var records = []
  var togglePairIndex = {}

  for (var i = 0; i < order.length; i++) {
    var id = order[i]
    if (!id || id === "root" || id === "apps" || id.indexOf("apps.") === 0) continue
    var entry = items[id]
    if (!entry) continue

    var labels = pathLabelsFor(items, id)
    var parentLabels = labels.slice(0, -1)
    var parentPath = parentLabels.join(" › ")
    var fullPath = labels.join(" › ")
    var depth = parentLabels.length
    var topSection = id.split(".")[0] || ""

    var hasWhen = entry.when.length > 0
    var hasDisabled = entry.disabled.length > 0
    var isDestructive = DESTRUCTIVE_ACTION_IDS[id] === true

    var opensMenu = true
    var route = id
    if (entry.kind === "link" && entry.target) {
      route = entry.target
      opensMenu = true
    } else if (entry.kind === "menu" || entry.provider.length > 0) {
      route = id
      opensMenu = true
    } else if (entry.kind === "action") {
      if (isDestructive || hasWhen || hasDisabled) {
        route = (entry.parent && entry.parent !== "root") ? entry.parent : id
        opensMenu = true
      } else {
        route = id
        opensMenu = false
      }
    }

    // Collapse sibling `when`-guarded toggle pairs sharing the exact same parent + action
    // (e.g. Nightlight On / Nightlight Off, Hide Bar / Show Bar) into a single clean row
    // while keeping both original labels searchable.
    if (entry.kind === "action" && hasWhen && !hasDisabled && entry.action && entry.parent && entry.parent !== "root") {
      var pairKey = entry.parent + "|" + entry.action
      if (togglePairIndex[pairKey] !== undefined) {
        var existing = records[togglePairIndex[pairKey]]
        var combinedLabel = combineToggleLabels(existing.label, entry.label)
        var mergedTerms = uniqueStrings(
          existing.searchTerms.concat([existing.label, entry.label]).concat(entry.searchTerms)
        )
        var mergedAliases = uniqueStrings(existing.aliases.concat(entry.aliases))
        existing.label = combinedLabel
        existing.fullPath = existing.parentPath ? (existing.parentPath + " › " + combinedLabel) : combinedLabel
        existing.searchTerms = mergedTerms
        existing.aliases = mergedAliases
        existing.important = existing.important || entry.important
        if (!existing.description && entry.description) existing.description = entry.description
        buildSearchFields(existing)
        continue
      }
      togglePairIndex[pairKey] = records.length
    }

    var record = buildSearchFields({
      id: id,
      parent: entry.parent,
      topSection: topSection,
      depth: depth,
      kind: entry.kind,
      icon: entry.icon || "",
      iconFont: entry.iconFont || "",
      label: entry.label,
      title: entry.title,
      description: entry.description,
      aliases: entry.aliases.slice(),
      searchTerms: entry.searchTerms.slice(),
      important: entry.important === true,
      parentPath: parentPath,
      fullPath: fullPath,
      route: route,
      opensMenu: opensMenu,
      customAction: "",
      isDefaultAppChoice: id.indexOf("setup.default.") === 0 && depth >= 3
    })
    records.push(record)
  }

  if (Array.isArray(extraEntries)) {
    for (var e = 0; e < extraEntries.length; e++) {
      var extra = extraEntries[e]
      if (!extra || !extra.id || !extra.label) continue
      var extraParent = String(extra.parentPath || "").trim()
      var extraLabel = String(extra.label).trim()
      records.push(buildSearchFields({
        id: String(extra.id),
        parent: "root",
        topSection: "custom",
        depth: 0,
        kind: "action",
        icon: String(extra.icon || ""),
        iconFont: String(extra.iconFont || ""),
        label: extraLabel,
        title: String(extra.title || ""),
        description: String(extra.description || ""),
        aliases: normalizeStringList(extra.aliases),
        searchTerms: normalizeStringList(extra.searchTerms),
        important: extra.important === true,
        parentPath: extraParent,
        fullPath: extraParent ? (extraParent + " › " + extraLabel) : extraLabel,
        route: "",
        opensMenu: extra.opensMenu === true,
        customAction: String(extra.customAction || ""),
        isDefaultAppChoice: false
      }))
    }
  }

  return records
}

function allTokensMatchText(tokens, text) {
  for (var i = 0; i < tokens.length; i++) {
    if (text.indexOf(tokens[i]) < 0) return false
  }
  return true
}

function allTokensMatchWordPrefix(tokens, words) {
  for (var i = 0; i < tokens.length; i++) {
    var tok = tokens[i]
    var matched = false
    for (var j = 0; j < words.length; j++) {
      if (words[j].indexOf(tok) === 0) {
        matched = true
        break
      }
    }
    if (!matched) return false
  }
  return true
}

function queryHasAny(tokens, candidates) {
  for (var i = 0; i < tokens.length; i++) {
    for (var j = 0; j < candidates.length; j++) {
      if (tokens[i] === candidates[j] || tokens[i].indexOf(candidates[j]) === 0) return true
    }
  }
  return false
}

function scoreSetting(record, queryNorm, queryTokens, intent) {
  if (!record || !queryNorm || queryTokens.length === 0) return -1

  // Keep deep Install / Remove app lists from cluttering short unrelated queries.
  if (record.topSection === "install" && record.depth >= 2 && !intent.wantsInstall && queryNorm.length < 3) {
    return -1
  }
  if (record.topSection === "remove" && record.depth >= 2 && !intent.wantsRemove && queryNorm.length < 3) {
    return -1
  }

  if (!allTokensMatchText(queryTokens, record._allText)) return -1

  var score = -1
  var exactAlias = false
  var prefixAlias = false
  for (var a = 0; a < record._aliasNorms.length; a++) {
    if (record._aliasNorms[a] === queryNorm) { exactAlias = true; break }
    if (record._aliasNorms[a].indexOf(queryNorm) === 0) prefixAlias = true
  }

  var exactPrimary = record._labelNorm === queryNorm
    || (record._titleNorm.length > 0 && record._titleNorm === queryNorm)
    || exactAlias
  var prefixPrimary = record._labelNorm.indexOf(queryNorm) === 0
    || (record._titleNorm.length > 0 && record._titleNorm.indexOf(queryNorm) === 0)
    || prefixAlias

  if (exactPrimary) {
    score = record.isDefaultAppChoice ? 8100 : 9850
  } else if (record._fullPathNorm === queryNorm || record._parentLabelNorm === queryNorm) {
    score = 9600
  } else if (prefixPrimary) {
    var basePrefix = record.isDefaultAppChoice ? 7600 : 9150
    score = basePrefix - Math.min(200, record._labelNorm.length * 2)
  } else if (allTokensMatchWordPrefix(queryTokens, record._primaryWords)) {
    score = record.isDefaultAppChoice ? 7400 : 8700
  } else if (allTokensMatchText(queryTokens, record._primaryText)) {
    score = record.isDefaultAppChoice ? 7000 : 8200
  } else if (allTokensMatchWordPrefix(queryTokens, record._pathWords)) {
    score = 8050
  } else if (allTokensMatchText(queryTokens, record._pathText)) {
    score = 7350
  } else if (allTokensMatchWordPrefix(queryTokens, record._allWords)) {
    score = 6700
  } else {
    score = 6300
  }

  if (record.important) score += 220
  score -= record.depth * 35

  // Demote Install / Remove items unless the user asked to install or remove,
  // so searching an installed app ("brave", "steam") always ranks the App first.
  if (record.topSection === "install" && !intent.wantsInstall) {
    score -= record.depth >= 2 ? 3600 : (record.depth === 1 ? 1200 : 0)
  } else if (record.topSection === "remove" && !intent.wantsRemove) {
    score -= record.depth >= 2 ? 3800 : (record.depth === 1 ? 1300 : 0)
  }

  return score
}

function searchSettings(index, rawQuery, options) {
  var list = Array.isArray(index) ? index : []
  var opts = options && typeof options === "object" ? options : {}
  var limit = opts.limit > 0 ? Math.floor(opts.limit) : 6
  var queryNorm = normalizeWords(rawQuery)
  if (!queryNorm) return []
  var queryTokens = splitTokens(queryNorm)
  if (queryTokens.length === 0) return []

  var intent = {
    wantsInstall: queryHasAny(queryTokens, ["install"]),
    wantsRemove: queryHasAny(queryTokens, ["remove", "uninstall"])
  }

  var scored = []
  for (var i = 0; i < list.length; i++) {
    var rec = list[i]
    var s = scoreSetting(rec, queryNorm, queryTokens, intent)
    if (s < 0) continue
    scored.push({
      record: rec,
      score: s,
      order: i
    })
  }

  scored.sort(function(a, b) {
    if (a.score !== b.score) return b.score - a.score
    if (a.record.depth !== b.record.depth) return a.record.depth - b.record.depth
    return a.order - b.order
  })

  // Deduplicate rows that redirect to a menu route already shown higher up
  // (e.g. searching "clock" shows Clock directly without repeating all 14 format rows).
  var seenMenuRoutes = {}
  var out = []
  for (var j = 0; j < scored.length && out.length < limit; j++) {
    var item = scored[j]
    var r = item.record
    if (r.opensMenu && r.route) {
      if (seenMenuRoutes[r.route] && r.id !== r.route) continue
      if (r.id === r.route) {
        seenMenuRoutes[r.route] = true
      } else {
        // Allow up to one child shortcut per parent menu route so unrelated sibling
        // toggles (e.g. searching "bar") don't stack duplicates of the same parent menu.
        var routeCountKey = "__child:" + r.route
        var prevCount = seenMenuRoutes[routeCountKey] || 0
        if (prevCount >= 2) continue
        seenMenuRoutes[routeCountKey] = prevCount + 1
      }
    }

    var displayTitle = r.title && r.title.toLowerCase().indexOf(r.label.toLowerCase()) >= 0
      ? r.title
      : r.label
    var subtitle = r.parentPath
      ? (r.description ? (r.parentPath + " · " + r.description) : r.parentPath)
      : (r.description || "")

    out.push({
      kind: "setting",
      id: r.id,
      title: displayTitle,
      subtitle: subtitle,
      icon: r.icon || "",
      iconFont: r.iconFont || "",
      route: r.route,
      opensMenu: r.opensMenu,
      customAction: r.customAction || "",
      score: item.score
    })
  }

  return out
}

import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const PLUGIN_ROOT = path.resolve(here, "../..");
const OMARCHY_PATH = process.env.OMARCHY_PATH || "/usr/share/omarchy";

function walkFiles(dir, result = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === ".git") continue;
    const full = path.join(dir, entry.name);
    if (entry.isSymbolicLink()) {
      result.push({ path: full, symlink: true });
    } else if (entry.isDirectory()) {
      walkFiles(full, result);
    } else {
      result.push({ path: full, symlink: false });
    }
  }
  return result;
}

function readText(filePath) {
  return fs.readFileSync(filePath, "utf8");
}

function pluginQmlFiles() {
  return walkFiles(PLUGIN_ROOT)
    .filter((f) => !f.symlink && f.path.endsWith(".qml") && !f.path.includes(`${path.sep}tests${path.sep}`))
    .map((f) => f.path);
}

test("Marketplace root requirements: manifest.json, README.md, LICENSE, zero symlinks", () => {
  const files = walkFiles(PLUGIN_ROOT);
  const symlinks = files.filter((f) => f.symlink).map((f) => path.relative(PLUGIN_ROOT, f.path));
  assert.deepEqual(symlinks, [], `Symlinks are forbidden in plugin folder: ${symlinks.join(", ")}`);

  for (const required of ["manifest.json", "README.md", "LICENSE", "AGENTS.md"]) {
    assert.equal(fs.existsSync(path.join(PLUGIN_ROOT, required)), true, `Missing root file: ${required}`);
  }

  const manifest = JSON.parse(readText(path.join(PLUGIN_ROOT, "manifest.json")));
  assert.equal(manifest.schemaVersion, 1);
  assert.match(manifest.id, /^[a-z0-9][a-z0-9._-]*$/);
  assert.equal(manifest.id.startsWith("omarchy."), false, "Plugin ID must not use reserved omarchy.* namespace");
  assert.ok(String(manifest.author || "").trim().length > 0, "manifest.author required");
  assert.ok(String(manifest.description || "").trim().length > 0, "manifest.description required");

  const validSections = new Set(["left", "centerBegin", "center", "centerEnd", "tray", "right"]);
  assert.ok(validSections.has(manifest.barWidget?.defaultSection), "Invalid barWidget.defaultSection");

  for (const [kind, rel] of Object.entries(manifest.entryPoints || {})) {
    assert.equal(path.isAbsolute(rel), false, `entryPoints.${kind} must be relative`);
    assert.equal(rel.includes(".."), false, `entryPoints.${kind} must not traverse`);
    assert.equal(fs.existsSync(path.join(PLUGIN_ROOT, rel)), true, `entryPoints.${kind} missing: ${rel}`);
  }

  const readme = readText(path.join(PLUGIN_ROOT, "README.md"));
  for (const heading of ["## Dependencies", "## Install", "## Usage", "## Removal"]) {
    assert.ok(readme.includes(heading), `README.md missing section: ${heading}`);
  }
});

test("Automated Security Baseline static audit passes with zero forbidden patterns", () => {
  const forbidden = [
    { name: "pipe-to-shell", re: new RegExp("(?:cu" + "rl|wg" + "et)[^\\n|]*\\|\\s*(?:ba)?sh\\b", "i") },
    { name: "remote-git-clone", re: new RegExp("\\bgi" + "t\\s+cl" + "one\\s+https?://", "i") },
    { name: "unpinned-cargo-git", re: new RegExp("\\bca" + "rgo\\s+in" + "stall[^\\n]*--git\\b", "i") },
    { name: "wildcard-nopasswd", re: new RegExp("NOPASS" + "WD:\\s*ALL", "i") },
    { name: "tmp-pid-file", re: new RegExp("/tm" + "p/[^\\s\"']*\\.pid\\b", "i") },
    { name: "second-quickshell", re: new RegExp("\\bquick" + "shell\\s+-p\\b", "i") }
  ];

  const textExts = new Set([".qml", ".js", ".mjs", ".json", ".md", ".sh", ".lua", ".toml"]);
  const violations = [];
  for (const entry of walkFiles(PLUGIN_ROOT)) {
    if (entry.symlink) continue;
    if (!textExts.has(path.extname(entry.path))) continue;
    const text = readText(entry.path);
    for (const rule of forbidden) {
      if (rule.re.test(text)) {
        violations.push(`${path.relative(PLUGIN_ROOT, entry.path)}: ${rule.name}`);
      }
    }
  }
  assert.deepEqual(violations, [], `Security baseline violations found: ${violations.join("; ")}`);
});

test("Qt 6.12 QML import hygiene and complete i18n key coverage", () => {
  const catalog = JSON.parse(readText(path.join(PLUGIN_ROOT, "i18n/en.json")));
  const missingKeys = [];

  for (const file of pluginQmlFiles()) {
    const src = readText(file);
    if (/\bimport\s+qs\.Commons\b/.test(src)) {
      assert.ok(
        src.includes("import qs.Commons as Commons"),
        `${path.basename(file)} must use qualified import 'import qs.Commons as Commons'`
      );
    }
    const re = /strings\.t\(\s*"([^"]+)"\s*\)/g;
    let m;
    while ((m = re.exec(src)) !== null) {
      if (!(m[1] in catalog)) {
        missingKeys.push(`${path.relative(PLUGIN_ROOT, file)} -> ${m[1]}`);
      }
    }
  }
  assert.deepEqual(missingKeys, [], `Missing i18n/en.json keys: ${missingKeys.join(", ")}`);

  const barWidgetSrc = readText(path.join(PLUGIN_ROOT, "BarWidget.qml"));
  assert.ok(barWidgetSrc.includes("import qs.Ui as Ui"), "BarWidget.qml must use qualified qs.Ui import");
  assert.ok(barWidgetSrc.includes("Ui.BarWidget"), "BarWidget.qml must inherit Ui.BarWidget (avoid recursive inheritance)");
});

test("Omarchy runtime contract: PluginBarApi.qml parity (detects Omarchy updates adding new fields)", (t) => {
  const apiPath = path.join(OMARCHY_PATH, "shell/Ui/PluginBarApi.qml");
  if (!fs.existsSync(apiPath)) {
    t.skip(`Omarchy runtime not installed at ${OMARCHY_PATH}`);
    return;
  }

  const apiSrc = readText(apiPath);
  const barSrc = readText(path.join(PLUGIN_ROOT, "Bar.qml"));

  // Extract every writable property declared on PluginBarApi.qml (excluding readonly markers and required ctor args).
  const expectedProps = [];
  for (const line of apiSrc.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (trimmed.startsWith("readonly ") || trimmed.startsWith("required ")) continue;
    const match = trimmed.match(/^property\s+\S+\s+([A-Za-z0-9_]+)\s*:/);
    if (match) expectedProps.push(match[1]);
  }
  assert.ok(expectedProps.length > 10, "Failed to parse PluginBarApi.qml properties");

  const missingInBar = expectedProps.filter((prop) => {
    const wiredBinding = new RegExp(`\\bapi\\.${prop}\\s*=`);
    const wiredCtor = new RegExp(`\\b${prop}\\s*:`);
    return !wiredBinding.test(barSrc) && !wiredCtor.test(barSrc);
  });
  assert.deepEqual(
    missingInBar,
    [],
    `Omarchy update added PluginBarApi properties not yet wired in Bar.qml: ${missingInBar.join(", ")}`
  );
});

test("Omarchy runtime contract: BarWidget, Tray, and Indicators hooks still exist", (t) => {
  const checks = [
    {
      file: "shell/Ui/BarWidget.qml",
      tokens: ["property QtObject bar", "property string moduleName", "property var settings", "property string fixedEdge", "property bool inTraySection", "property bool underFullscreen"]
    },
    {
      file: "shell/plugins/bar/widgets/Tray.qml",
      tokens: ["drawerExtent", "revealExtent", "sectionHost", "sectionShown", "openPanelIndicatorItem", "revealProgress"]
    },
    {
      file: "shell/plugins/bar/widgets/Indicators.qml",
      tokens: ["revealInactiveIndicators", 'objectName: "hiddenBlockZone"', "readonly property real reach"]
    }
  ];

  for (const check of checks) {
    const full = path.join(OMARCHY_PATH, check.file);
    if (!fs.existsSync(full)) {
      t.skip(`Omarchy runtime file missing: ${full}`);
      return;
    }
    const src = readText(full);
    for (const token of check.tokens) {
      assert.ok(
        src.includes(token),
        `Omarchy runtime drift detected in ${check.file}: expected token '${token}' not found`
      );
    }
  }
});

test("Omarchy runtime contract: required qs.Commons, qs.Ui components & CLI helpers exist", (t) => {
  const shellDir = path.join(OMARCHY_PATH, "shell");
  if (!fs.existsSync(shellDir)) {
    t.skip(`Omarchy shell directory not found at ${shellDir}`);
    return;
  }

  const requiredUi = [
    "BarWidget.qml", "BarIconButton.qml", "WidgetButton.qml", "PopupCard.qml",
    "PopupMenuRow.qml", "OverlayWindow.qml", "BorderSurface.qml",
    "PanelSectionHeader.qml", "PanelSeparator.qml", "PanelSlider.qml",
    "Button.qml", "ButtonGroup.qml", "ToggleSwitch.qml", "TextField.qml",
    "ConfirmDialog.qml", "EdgeMist.qml", "PluginBarApi.qml"
  ];
  for (const uiFile of requiredUi) {
    assert.equal(
      fs.existsSync(path.join(shellDir, "Ui", uiFile)),
      true,
      `Omarchy qs.Ui component missing after update: Ui/${uiFile}`
    );
  }

  const requiredCommons = ["Color.qml", "Style.qml", "Util.qml", "Border.qml", "I18n.qml", "Translations.qml"];
  for (const commonFile of requiredCommons) {
    assert.equal(
      fs.existsSync(path.join(shellDir, "Commons", commonFile)),
      true,
      `Omarchy qs.Commons singleton missing after update: Commons/${commonFile}`
    );
  }

  for (const cli of [
    "omarchy-dock",
    "omarchy-toggle-bar",
    "omarchy-bar",
    "omarchy-menu",
    "omarchy-plugin-validate",
    "omarchy-file-select",
    "omarchy-launch-browser",
    "omarchy-cmd-default-browser",
    "omarchy-launch-terminal",
    "omarchy-remove-launcher-entry"
  ]) {
    assert.equal(
      fs.existsSync(path.join(OMARCHY_PATH, "bin", cli)),
      true,
      `Omarchy CLI helper missing after update: bin/${cli}`
    );
  }

  assert.equal(
    fs.existsSync(path.join(OMARCHY_PATH, "default", "omarchy", "omarchy-menu.jsonc")),
    true,
    "Omarchy default menu JSONC missing after update: default/omarchy/omarchy-menu.jsonc"
  );
});

test("Internal contract: every root.bar member used by DockStrip and BarSearchPill is exposed on barContext", () => {
  const dockSrc = readText(path.join(PLUGIN_ROOT, "components", "DockStrip.qml"));
  const searchSrc = readText(path.join(PLUGIN_ROOT, "components", "BarSearchPill.qml"));
  const barSrc = readText(path.join(PLUGIN_ROOT, "Bar.qml"));
  const ctxMatch = /readonly property QtObject barContext:\s*QtObject\s*\{([\s\S]*?)\n    \}/.exec(barSrc);
  assert.ok(ctxMatch, "barContext block not found in Bar.qml");
  const ctxBody = ctxMatch[1];

  const referenced = new Set();
  for (const src of [dockSrc, searchSrc]) {
    for (const m of src.matchAll(/\broot\.bar\.([A-Za-z_][A-Za-z0-9_]*)\b/g)) {
      referenced.add(m[1]);
    }
  }
  assert.ok(referenced.has("toggleAppGrid"), "Expected DockStrip to call root.bar.toggleAppGrid");
  assert.ok(referenced.has("toggleSearchOverlay"), "Expected BarSearchPill to call root.bar.toggleSearchOverlay");

  const missing = [...referenced].filter((name) => {
    const propRe = new RegExp(`property\\s+\\S+\\s+${name}\\b`);
    const fnRe = new RegExp(`function\\s+${name}\\s*\\(`);
    return !propRe.test(ctxBody) && !fnRe.test(ctxBody);
  });
  assert.deepEqual(
    missing,
    [],
    `Bar components access root.bar members missing from barWindow.barContext: ${missing.join(", ")}`
  );
});

import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { loadLib } from "./load-lib.mjs";

const OmarchySettings = loadLib("OmarchySettingsSearch.js");
const SearchEngine = loadLib("SearchEngine.js");
const AppSearch = loadLib("AppSearch.js");

const SAMPLE_JSONC = `{
  // Root Menu
  "apps": {"icon":"󰀻","label":"Apps","provider":"apps","action":"omarchy-shell omarchy.dock apps"},
  "appearance": {"icon":"󰏘","label":"Appearance","aliases":["style"]},
  "trigger": {"icon":"󱓞","label":"Trigger"},
  "setup": {"icon":"","label":"Setup","aliases":["settings"]},
  "install": {"icon":"󰉉","label":"Install"},
  "remove": {"icon":"󰭌","label":"Remove","aliases":["uninstall"]},
  "system": {"icon":"","label":"System","aliases":["power-menu"]},

  // Appearance
  "appearance.theme": {"icon":"󰸌","label":"Theme","aliases":["theme","themes"],"action":"omarchy-shell shell summon omarchy.image-picker"},
  "appearance.top-bar": {"icon":"󰍜","label":"Menu Bar"},
  "appearance.top-bar.hide": {"icon":"󰈉","label":"Hide Bar","when":"! omarchy-toggle-enabled bar-off","action":"omarchy-toggle-bar"},
  "appearance.top-bar.show": {"icon":"󰈈","label":"Show Bar","when":"omarchy-toggle-enabled bar-off","action":"omarchy-toggle-bar"},
  "appearance.top-bar.background": {"icon":"󰂵","label":"Bar Background"},
  "appearance.top-bar.background.glassy": {"icon":"󰂵","label":"Glassy Bar","checked":"true","action":"omarchy-bar background glassy"},
  "appearance.top-bar.indicators": {"icon":"󰋽","label":"Bar Indicators"},
  "appearance.top-bar.indicators.clock": {"icon":"󰥔","label":"Clock"},
  "appearance.top-bar.indicators.clock.time-24h": {"icon":"󰥔","label":"14:30","when":"true","action":"omarchy-bar set omarchy.clock format HH:mm"},
  "appearance.top-bar.indicators.clock.iso": {"icon":"󰥔","label":"2026-05-03 14:30","when":"true","action":"omarchy-bar set omarchy.clock format yyyy-MM-dd"},

  // Trigger
  "trigger.toggle": {"icon":"󰔎","label":"Toggle","aliases":["toggle"]},
  "trigger.toggle.nightlight-on": {"icon":"󰔎","label":"Nightlight On","when":"off","action":"omarchy-toggle-nightlight"},
  "trigger.toggle.nightlight-off": {"icon":"󰔎","label":"Nightlight Off","when":"on","action":"omarchy-toggle-nightlight"},

  // Setup & Learn URL preservation check
  "setup.default": {"icon":"","label":"Defaults","aliases":["default","defaults"]},
  "setup.default.browser": {"icon":"","label":"Browser","title":"Default Browser"},
  "setup.default.browser.brave": {"icon":"󰖟","label":"Brave","checked":"true","action":"omarchy-default-browser brave"},
  "learn": {"icon":"󰧑","label":"Learn"},
  "learn.hyprland": {"icon":"","label":"Hyprland","action":"omarchy-launch-webapp 'https://wiki.hypr.land/'"},

  // Install / Remove
  "install.style": {"icon":"","label":"Style"},
  "install.style.theme": {"icon":"󰸌","label":"Theme","action":"omarchy-theme-install"},
  "install.browser": {"icon":"","label":"Browser"},
  "install.browser.brave": {"icon":"","label":"Brave","disabled":"omarchy-pkg-present brave-bin","action":"omarchy-install-browser brave"},
  "install.browser.firefox": {"icon":"","label":"Firefox","disabled":"omarchy-pkg-present firefox","action":"omarchy-install-browser firefox"},
  "remove.theme": {"icon":"󰸌","label":"Theme","action":"omarchy-theme-remove"},
  "remove.gaming": {"icon":"","label":"Gaming","title":"Remove"},
  "remove.gaming.steam": {"icon":"","label":"Steam","when":"omarchy-pkg-present steam","action":"omarchy-remove-gaming-steam"},
  "remove.factory-reset": {"icon":"󰑓","label":"Factory Reset","when":"true","action":"omarchy-system-factory-reset"},

  // System
  "system.lock": {"icon":"","label":"Lock","action":"omarchy-system-lock"},
  "system.shutdown": {"icon":"󰐥","label":"Shutdown","action":"omarchy-system shutdown"},
}`;

test("JSONC parsing preserves URLs, handles trailing commas, and keeps previous rows on mid-write failure", () => {
  const parsed = OmarchySettings.parseMenuJsonc(SAMPLE_JSONC);
  assert.ok(parsed.length > 20);
  const hyprLearn = parsed.find((x) => x.id === "learn.hyprland");
  assert.ok(hyprLearn);
  assert.equal(hyprLearn.action, "omarchy-launch-webapp 'https://wiki.hypr.land/'");

  // Mid-write truncated file must keep previous rows instead of wiping the index.
  const kept = OmarchySettings.keepMenuRows(parsed, '{"appearance": {', true);
  assert.equal(kept.length, parsed.length);
  const keptEmptyRequired = OmarchySettings.keepMenuRows(parsed, "// only comments", true);
  assert.equal(keptEmptyRequired.length, parsed.length);
  const clearedOptional = OmarchySettings.keepMenuRows(parsed, "// only comments", false);
  assert.equal(clearedOptional.length, 0);
});

test("buildSettingsIndex merges user extensions, applies translations, collapses toggle pairs, and enforces safe routing", () => {
  const defaultItems = OmarchySettings.parseMenuJsonc(SAMPLE_JSONC);
  const userItems = OmarchySettings.parseMenuJsonc(`{
    "appearance.theme": {"label": "Custom Themes"},
    "setup.custom-tool": {"icon": "󰒓", "label": "My Custom Tool", "action": "my-custom-tool"},
  }`);
  const catalog = {
    "appearance.top-bar.background": { label: "Bar-bakgrunn" }
  };

  const index = OmarchySettings.buildSettingsIndex(defaultItems, userItems, catalog, [{
    id: "nav-bar.settings",
    icon: "󰒓",
    label: "Customize Nav Bar",
    parentPath: "My Nav Bar",
    aliases: ["nav bar", "navbar"],
    customAction: "nav-bar-settings"
  }]);

  // "apps" and "root" are excluded.
  assert.equal(index.find((x) => x.id === "apps"), undefined);
  assert.equal(index.find((x) => x.id === "root"), undefined);

  // User override wins over default label, and new user entry is included.
  const theme = index.find((x) => x.id === "appearance.theme");
  assert.equal(theme.label, "Custom Themes");
  assert.equal(theme.opensMenu, false);
  assert.equal(theme.route, "appearance.theme");

  const customTool = index.find((x) => x.id === "setup.custom-tool");
  assert.ok(customTool);
  assert.equal(customTool.parentPath, "Setup");
  assert.equal(customTool.opensMenu, false);
  assert.equal(customTool.route, "setup.custom-tool");

  // Translation keeps English label searchable.
  const barBgMatches = OmarchySettings.searchSettings(index, "bar background");
  assert.ok(barBgMatches.length > 0);
  assert.equal(barBgMatches[0].id, "appearance.top-bar.background");
  assert.equal(barBgMatches[0].title, "Bar-bakgrunn");
  assert.equal(barBgMatches[0].opensMenu, true);

  // Toggle pairs collapse cleanly into one entry while keeping both original labels searchable.
  const nightlightRows = index.filter((x) => x.id.startsWith("trigger.toggle.nightlight"));
  assert.equal(nightlightRows.length, 1);
  assert.equal(nightlightRows[0].label, "Nightlight");
  assert.equal(nightlightRows[0].opensMenu, true);
  assert.equal(nightlightRows[0].route, "trigger.toggle");
  assert.equal(OmarchySettings.searchSettings(index, "nightlight off")[0].id, nightlightRows[0].id);

  const hideShowRows = index.filter((x) => x.id === "appearance.top-bar.hide" || x.id === "appearance.top-bar.show");
  assert.equal(hideShowRows.length, 1);
  assert.equal(hideShowRows[0].label, "Hide Bar / Show Bar");
  assert.equal(hideShowRows[0].route, "appearance.top-bar");
  assert.equal(hideShowRows[0].opensMenu, true);

  // Destructive actions route safely to their parent submenu instead of firing immediately.
  const shutdown = index.find((x) => x.id === "system.shutdown");
  assert.equal(shutdown.opensMenu, true);
  assert.equal(shutdown.route, "system");
  const factoryReset = index.find((x) => x.id === "remove.factory-reset");
  assert.equal(factoryReset.opensMenu, true);
  assert.equal(factoryReset.route, "remove");

  // Safe unconditional leaf actions run directly via omarchy-menu summon <id>.
  const lock = index.find((x) => x.id === "system.lock");
  assert.equal(lock.opensMenu, false);
  assert.equal(lock.route, "system.lock");
  const glassy = index.find((x) => x.id === "appearance.top-bar.background.glassy");
  assert.equal(glassy.opensMenu, false);
  assert.equal(glassy.route, "appearance.top-bar.background.glassy");

  // Extra custom entry works for Nav Bar settings.
  const navMatch = OmarchySettings.searchSettings(index, "navbar");
  assert.equal(navMatch[0].id, "nav-bar.settings");
  assert.equal(navMatch[0].customAction, "nav-bar-settings");
});

test("searchSettings ranks settings accurately, deduplicates submenu children, and respects install/remove intent", () => {
  const index = OmarchySettings.buildSettingsIndex(OmarchySettings.parseMenuJsonc(SAMPLE_JSONC), [], {});

  // "theme" puts Appearance > Theme first ahead of Install/Remove Theme.
  const themeMatches = OmarchySettings.searchSettings(index, "theme");
  assert.equal(themeMatches[0].id, "appearance.theme");
  assert.equal(themeMatches[0].opensMenu, false);

  // "default browser" matches setup.default.browser by title.
  const browserMatches = OmarchySettings.searchSettings(index, "default browser");
  assert.equal(browserMatches[0].id, "setup.default.browser");
  assert.equal(browserMatches[0].title, "Default Browser");
  assert.equal(browserMatches[0].opensMenu, true);

  // "settings" matches Setup via its alias.
  const settingsMatches = OmarchySettings.searchSettings(index, "settings");
  assert.equal(settingsMatches[0].id, "setup");

  // "clock" shows Clock once without spamming child format rows that redirect to Clock.
  const clockMatches = OmarchySettings.searchSettings(index, "clock");
  assert.equal(clockMatches[0].id, "appearance.top-bar.indicators.clock");
  assert.equal(clockMatches.filter((x) => x.route === "appearance.top-bar.indicators.clock").length, 1);

  // "clock iso" specifically finds the ISO format entry and routes to Clock.
  const isoMatches = OmarchySettings.searchSettings(index, "clock iso");
  assert.equal(isoMatches[0].id, "appearance.top-bar.indicators.clock.iso");
  assert.equal(isoMatches[0].route, "appearance.top-bar.indicators.clock");

  // Explicit "install firefox" / "remove steam" promote Install/Remove items to #1.
  const installFf = OmarchySettings.searchSettings(index, "install firefox");
  assert.equal(installFf[0].id, "install.browser.firefox");
  assert.equal(installFf[0].route, "install.browser");
  assert.equal(installFf[0].opensMenu, true);

  const removeSteam = OmarchySettings.searchSettings(index, "remove steam");
  assert.equal(removeSteam[0].id, "remove.gaming.steam");
  assert.equal(removeSteam[0].route, "remove.gaming");
  assert.equal(removeSteam[0].opensMenu, true);
});

test("SearchEngine.buildResults interleaves Apps and Omarchy Settings cleanly", () => {
  const index = OmarchySettings.buildSettingsIndex(OmarchySettings.parseMenuJsonc(SAMPLE_JSONC), [], {});
  const braveGoogle = SearchEngine.resolveBrowserSearch("brave-browser.desktop", {
    name: "Google",
    urlTemplate: "{google:baseURL}search?q={searchTerms}"
  });

  const desktopApps = [
    { id: "brave-browser", name: "Brave", comment: "Web Browser" },
    { id: "kitty", name: "Kitty", comment: "Terminal Emulator" }
  ];

  // Searching "brave" puts the installed Brave App #1 ahead of Setup/Install Brave settings.
  const rankedBraveApps = AppSearch.sortedEntries(desktopApps, "brave").map((r) => ({
    id: r.entry.id, name: r.entry.name, comment: r.entry.comment, entry: r.entry, score: r.score
  }));
  const braveSettings = OmarchySettings.searchSettings(index, "brave");
  const braveResults = SearchEngine.buildResults("brave", rankedBraveApps, {
    browserSearch: braveGoogle,
    settingsMatches: braveSettings
  });
  assert.equal(braveResults[0].kind, "app");
  assert.equal(braveResults[0].id, "brave-browser");
  assert.ok(braveResults.some((r) => r.kind === "setting"));
  assert.ok(braveResults.some((r) => r.kind === "web"));
  assert.ok(braveResults.some((r) => r.kind === "terminal"));

  // Searching "bar background" ranks the Omarchy setting #1 ahead of web search and terminal.
  const bgSettings = OmarchySettings.searchSettings(index, "bar background");
  const bgResults = SearchEngine.buildResults("bar background", [], {
    browserSearch: braveGoogle,
    settingsMatches: bgSettings
  });
  assert.equal(bgResults[0].kind, "setting");
  assert.equal(bgResults[0].id, "appearance.top-bar.background");
  assert.equal(bgResults[0].route, "appearance.top-bar.background");
  assert.equal(bgResults[0].opensMenu, true);

  // Explicit terminal prefix still skips settings and jumps straight to terminal.
  const termResults = SearchEngine.buildResults("> omarchy-bar background glassy", rankedBraveApps, {
    browserSearch: braveGoogle,
    settingsMatches: bgSettings
  });
  assert.equal(termResults.length, 1);
  assert.equal(termResults[0].kind, "terminal");
});

test("live Omarchy omarchy-menu.jsonc parses and searches cleanly when installed", (t) => {
  const omarchyPath = process.env.OMARCHY_PATH || "/usr/share/omarchy";
  const menuPath = path.join(omarchyPath, "default/omarchy/omarchy-menu.jsonc");
  if (!fs.existsSync(menuPath)) {
    t.skip(`Omarchy menu JSONC not present at ${menuPath}`);
    return;
  }
  const raw = fs.readFileSync(menuPath, "utf8");
  const parsed = OmarchySettings.parseMenuJsonc(raw);
  assert.ok(parsed.length > 100, `Expected >100 menu entries, got ${parsed.length}`);
  const index = OmarchySettings.buildSettingsIndex(parsed, [], {});

  assert.equal(OmarchySettings.searchSettings(index, "theme")[0].id, "appearance.theme");
  assert.equal(OmarchySettings.searchSettings(index, "bar background")[0].id, "appearance.top-bar.background");
  assert.equal(OmarchySettings.searchSettings(index, "default browser")[0].id, "setup.default.browser");
  assert.equal(OmarchySettings.searchSettings(index, "nightlight")[0].route, "trigger.toggle");
  assert.equal(OmarchySettings.searchSettings(index, "timezone")[0].id, "setup.region.timezone");
  assert.equal(OmarchySettings.searchSettings(index, "plugins")[0].id, "setup.plugin");
  assert.equal(OmarchySettings.searchSettings(index, "dns")[0].id, "setup.network.dns");
});

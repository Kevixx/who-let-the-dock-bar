import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const SearchEngine = loadLib("SearchEngine.js");

test("evaluateMath computes arithmetic, precedence, parentheses, exponents, and implicit multiplication", () => {
  assert.equal(SearchEngine.evaluateMath("2 + 2").rawText, "4");
  assert.equal(SearchEngine.evaluateMath("2 + 3 * 4").rawText, "14");
  assert.equal(SearchEngine.evaluateMath("(2 + 3) * 4").rawText, "20");
  assert.equal(SearchEngine.evaluateMath("2^3^2").rawText, "512");
  assert.equal(SearchEngine.evaluateMath("2**10").formatted, "1,024");
  assert.equal(SearchEngine.evaluateMath("0.1 + 0.2").rawText, "0.3");
  assert.equal(SearchEngine.evaluateMath("2(3 + 4)").rawText, "14");
  assert.equal(SearchEngine.evaluateMath("(2 + 3)(4 + 5)").rawText, "45");
  assert.equal(SearchEngine.evaluateMath("1,200 * 3").formatted, "3,600");
  assert.equal(SearchEngine.evaluateMath("-5 + 12").rawText, "7");
  assert.equal(SearchEngine.evaluateMath("10 % 3").rawText, "1");
  assert.equal(SearchEngine.evaluateMath("12 × 12 ÷ 4").rawText, "36");
});

test("evaluateMath supports percentages, constants, and math functions", () => {
  assert.equal(SearchEngine.evaluateMath("15% of 240").rawText, "36");
  assert.equal(SearchEngine.evaluateMath("200 + 15%").rawText, "230");
  assert.equal(SearchEngine.evaluateMath("200 - 20%").rawText, "160");
  assert.equal(SearchEngine.evaluateMath("50%").rawText, "0.5");
  assert.equal(SearchEngine.evaluateMath("sqrt(144) + 3").rawText, "15");
  assert.equal(SearchEngine.evaluateMath("3sqrt(16)").rawText, "12");
  assert.equal(SearchEngine.evaluateMath("max(4, 19, 7)").rawText, "19");
  assert.equal(SearchEngine.evaluateMath("round(pi * 100)").rawText, "314");
  assert.equal(SearchEngine.evaluateMath("log(1000)").rawText, "3");
  assert.equal(SearchEngine.evaluateMath("= 42").rawText, "42");
});

test("evaluateMath ignores plain numbers, app names, division by zero, and unsafe inputs", () => {
  assert.equal(SearchEngine.evaluateMath(""), null);
  assert.equal(SearchEngine.evaluateMath("42"), null);
  assert.equal(SearchEngine.evaluateMath("1password"), null);
  assert.equal(SearchEngine.evaluateMath("brave"), null);
  assert.equal(SearchEngine.evaluateMath("10 / 0"), null);
  assert.equal(SearchEngine.evaluateMath("10 % 0"), null);
  assert.equal(SearchEngine.evaluateMath("2 + (3 *"), null);
  assert.equal(SearchEngine.evaluateMath("process.exit(1)"), null);
});

test("default browser profile detection, Chromium Preferences parsing, and OpenSearch expansion", () => {
  // Chromium Local State profile parsing (rejecting traversal paths).
  assert.equal(SearchEngine.parseChromiumLastProfile('{"profile":{"last_used":"Profile 1"}}'), "Profile 1");
  assert.equal(SearchEngine.parseChromiumLastProfile('{"profile":{"last_used":"../etc"}}'), "Default");
  assert.equal(SearchEngine.parseChromiumLastProfile("not json"), "Default");

  // Chromium Preferences default search provider extraction (Google template from Brave).
  const bravePrefs = JSON.stringify({
    default_search_provider_data: {
      template_url_data: {
        short_name: "Google",
        url: "{google:baseURL}search?q={searchTerms}&{google:RLZ}{google:originalQueryForSuggestion}ie={inputEncoding}"
      }
    }
  });
  const provider = SearchEngine.parseChromiumDefaultSearch(bravePrefs);
  assert.equal(provider.name, "Google");
  assert.equal(
    SearchEngine.expandChromiumSearchTemplate(provider.urlTemplate, "arch linux hyprland"),
    "https://www.google.com/search?q=arch%20linux%20hyprland&ie=UTF-8"
  );

  // Custom browser search engine (e.g. Kagi or SearXNG) works identically with zero hardcoding.
  const customPrefs = JSON.stringify({
    default_search_provider_data: {
      template_url_data: {
        short_name: "Kagi",
        url: "https://kagi.com/search?q={searchTerms}"
      }
    }
  });
  const kagiProvider = SearchEngine.parseChromiumDefaultSearch(customPrefs);
  const resolvedBrave = SearchEngine.resolveBrowserSearch("brave-browser.desktop", kagiProvider);
  assert.equal(resolvedBrave.browserName, "Brave");
  assert.equal(resolvedBrave.engineName, "Kagi");
  assert.equal(resolvedBrave.launchMode, "url");
  const kagiAction = SearchEngine.buildWebAction("wayland blur", resolvedBrave);
  assert.equal(kagiAction.url, "https://kagi.com/search?q=wayland%20blur");

  // Firefox & Zen use native --search CLI flag directly.
  const firefoxSearch = SearchEngine.resolveBrowserSearch("firefox.desktop", null);
  assert.equal(firefoxSearch.browserName, "Firefox");
  assert.equal(firefoxSearch.launchMode, "cli-search");
  const ffAction = SearchEngine.buildWebAction("hyprland ipc", firefoxSearch);
  assert.equal(ffAction.kind, "web");
  assert.equal(ffAction.launchMode, "cli-search");
  assert.equal(ffAction.query, "hyprland ipc");

  const zenSearch = SearchEngine.resolveBrowserSearch("zen.desktop", null);
  assert.equal(zenSearch.browserName, "Zen");
  assert.equal(zenSearch.launchMode, "cli-search");
});

test("detectDirectUrl rejects unsafe schemes and buildResults ranks math, URLs, apps, and default browser search", () => {
  assert.deepEqual(SearchEngine.detectDirectUrl("github.com/omacom"), {
    url: "https://github.com/omacom",
    display: "github.com/omacom",
    explicitScheme: false
  });
  assert.deepEqual(SearchEngine.detectDirectUrl("localhost:3000/api"), {
    url: "http://localhost:3000/api",
    display: "localhost:3000/api",
    explicitScheme: false
  });
  assert.deepEqual(SearchEngine.detectDirectUrl("https://omarchy.org"), {
    url: "https://omarchy.org",
    display: "omarchy.org",
    explicitScheme: true
  });
  assert.equal(SearchEngine.detectDirectUrl("javascript:alert(1)"), null);
  assert.equal(SearchEngine.detectDirectUrl("file:///etc/passwd"), null);
  assert.equal(SearchEngine.detectDirectUrl("hello world"), null);
  // Common local file extensions are NOT misclassified as bare https:// URLs.
  assert.equal(SearchEngine.detectDirectUrl("config.json"), null);
  assert.equal(SearchEngine.detectDirectUrl("bindings.lua"), null);
  assert.equal(SearchEngine.detectDirectUrl("photo.png"), null);
  assert.equal(SearchEngine.detectDirectUrl("report.pdf"), null);
  assert.equal(SearchEngine.detectDirectUrl("Bar.qml"), null);
  // Explicit https:// still works even with file-like endings.
  assert.equal(SearchEngine.detectDirectUrl("https://example.com/config.json").url, "https://example.com/config.json");

  const braveGoogle = SearchEngine.resolveBrowserSearch("brave-browser.desktop", {
    name: "Google",
    urlTemplate: "{google:baseURL}search?q={searchTerms}"
  });
  const sampleApps = [
    { id: "brave-browser", name: "Brave", comment: "Web Browser", entry: { id: "brave-browser" } },
    { id: "code", name: "VS Code", comment: "Code Editor", entry: { id: "code" } }
  ];

  // Empty query lists top apps.
  const empty = SearchEngine.buildResults("", sampleApps, { maxApps: 6, browserSearch: braveGoogle });
  assert.equal(empty.length, 2);
  assert.equal(empty[0].kind, "app");

  // Math ranks #1 ahead of default browser search.
  const mathRes = SearchEngine.buildResults("25 * 48", [], { browserSearch: braveGoogle });
  assert.equal(mathRes[0].kind, "math");
  assert.equal(mathRes[0].title, "= 1,200");
  assert.equal(mathRes[0].rawText, "1200");
  assert.equal(mathRes[1].kind, "web");
  assert.equal(mathRes[1].engineName, "Google");

  // Direct URL ranks #1 with fallback default-browser search below.
  const urlRes = SearchEngine.buildResults("omarchy.org", [], { browserSearch: braveGoogle });
  assert.equal(urlRes[0].kind, "url");
  assert.equal(urlRes[0].url, "https://omarchy.org");
  assert.equal(urlRes[1].kind, "web");

  // Matching apps appear ahead of browser search, with terminal run fallback below.
  const appMatch = SearchEngine.buildResults("brave", [sampleApps[0]], { browserSearch: braveGoogle });
  assert.equal(appMatch[0].kind, "app");
  assert.equal(appMatch[0].id, "brave-browser");
  assert.equal(appMatch[1].kind, "web");
  assert.equal(appMatch[2].kind, "terminal");
  assert.equal(appMatch[2].command, "brave");

  const webOnly = SearchEngine.buildResults("weather in tokyo", [], { browserSearch: braveGoogle });
  assert.equal(webOnly.length, 2);
  assert.equal(webOnly[0].kind, "web");
  assert.equal(webOnly[0].url, "https://www.google.com/search?q=weather%20in%20tokyo");
  assert.equal(webOnly[1].kind, "terminal");
  assert.equal(webOnly[1].command, "weather in tokyo");

  // Explicit `> cmd` or `$ cmd` prefix ranks terminal execution #1.
  const termExplicit = SearchEngine.buildResults("> ls -la | grep foo", sampleApps, { browserSearch: braveGoogle });
  assert.equal(termExplicit.length, 1);
  assert.equal(termExplicit[0].kind, "terminal");
  assert.equal(termExplicit[0].command, "ls -la | grep foo");

  const dollarExplicit = SearchEngine.buildResults("$ fastfetch", sampleApps, { browserSearch: braveGoogle });
  assert.equal(dollarExplicit.length, 1);
  assert.equal(dollarExplicit[0].kind, "terminal");
  assert.equal(dollarExplicit[0].command, "fastfetch");

  // Bare `>` offers opening a fresh default terminal.
  const bareTerm = SearchEngine.buildResults(">", sampleApps, { browserSearch: braveGoogle });
  assert.equal(bareTerm.length, 1);
  assert.equal(bareTerm[0].kind, "terminal");
  assert.equal(bareTerm[0].command, "");
});

test("extractTypeToSearchText accepts printable search characters and ignores modifiers and control/whitespace keys", () => {
  assert.equal(SearchEngine.extractTypeToSearchText("b", false), "b");
  assert.equal(SearchEngine.extractTypeToSearchText("B", false), "B");
  assert.equal(SearchEngine.extractTypeToSearchText("2", false), "2");
  assert.equal(SearchEngine.extractTypeToSearchText(">", false), ">");
  assert.equal(SearchEngine.extractTypeToSearchText("$", false), "$");
  assert.equal(SearchEngine.extractTypeToSearchText("č", false), "č");

  // Modifier chords (Ctrl/Alt/Meta), empty text (arrows/F-keys), whitespace, and control chars are ignored.
  assert.equal(SearchEngine.extractTypeToSearchText("c", true), "");
  assert.equal(SearchEngine.extractTypeToSearchText("", false), "");
  assert.equal(SearchEngine.extractTypeToSearchText(" ", false), "");
  assert.equal(SearchEngine.extractTypeToSearchText("\t", false), "");
  assert.equal(SearchEngine.extractTypeToSearchText("\r", false), "");
  assert.equal(SearchEngine.extractTypeToSearchText("\x1b", false), "");
  assert.equal(SearchEngine.extractTypeToSearchText("\x7f", false), "");
});

test("buildResults integrates local files & folders inline, prioritizes exact local filenames over bare inferred URLs, and isolates path/explicit modes", () => {
  const braveGoogle = SearchEngine.resolveBrowserSearch("brave-browser.desktop", {
    name: "Google",
    urlTemplate: "{google:baseURL}search?q={searchTerms}"
  });
  const sampleApps = [
    { id: "folio", name: "Files", comment: "File Manager", score: 8600, entry: { id: "folio" } },
    { id: "brave-browser", name: "Brave", comment: "Web Browser", score: 9000, entry: { id: "brave-browser" } }
  ];
  const sampleFiles = [
    {
      kind: "folder",
      isDir: true,
      path: "/home/u/Downloads",
      parentPath: "/home/u",
      title: "Downloads",
      subtitle: "~",
      displayPath: "~/Downloads",
      browseQuery: "~/Downloads/",
      icon: "󰉍",
      exactName: true,
      score: 9880
    },
    {
      kind: "file",
      isDir: false,
      path: "/home/u/Documents/README.md",
      parentPath: "/home/u/Documents",
      title: "README.md",
      subtitle: "~/Documents",
      displayPath: "~/Documents/README.md",
      browseQuery: "",
      icon: "󰈙",
      exactName: true,
      score: 9700
    }
  ];

  // Inline mode merges files & folders with apps by relevance score.
  const inlineRes = SearchEngine.buildResults("Downloads", [sampleApps[0]], {
    browserSearch: braveGoogle,
    fileMatches: [sampleFiles[0]],
    fileQueryMode: "inline"
  });
  assert.equal(inlineRes[0].kind, "folder");
  assert.equal(inlineRes[0].title, "Downloads");
  assert.equal(inlineRes[1].kind, "app");
  assert.equal(inlineRes[2].kind, "web");
  assert.equal(inlineRes[3].kind, "terminal");

  // Exact local file match (`README.md`) beats bare inferred URL (`https://README.md`).
  const mdRes = SearchEngine.buildResults("README.md", [], {
    browserSearch: braveGoogle,
    fileMatches: [sampleFiles[1]],
    fileQueryMode: "inline"
  });
  assert.equal(mdRes[0].kind, "file");
  assert.equal(mdRes[0].title, "README.md");
  assert.equal(mdRes[1].kind, "url");

  // Path browse & explicit `~ query` return focused file/folder results without app/web noise.
  const pathRes = SearchEngine.buildResults("~/Downloads/", sampleApps, {
    browserSearch: braveGoogle,
    fileMatches: sampleFiles,
    fileQueryMode: "path"
  });
  assert.equal(pathRes.length, 2);
  assert.equal(pathRes[0].kind, "folder");
  assert.equal(pathRes[1].kind, "file");

  const expRes = SearchEngine.buildResults("~ readme", sampleApps, {
    browserSearch: braveGoogle,
    fileMatches: [sampleFiles[1]],
    fileQueryMode: "explicit"
  });
  assert.equal(expRes.length, 1);
  assert.equal(expRes[0].kind, "file");
});

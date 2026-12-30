import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { loadLib } from "./load-lib.mjs";

const FileSearch = loadLib("FileSearch.js");

test("parseFileQuery classifies path browse, explicit home search, inline search, and ignored prefixes", () => {
  const home = "/home/tester";

  // Ignored queries
  assert.equal(FileSearch.parseFileQuery("", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("a", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("> ls -la", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("$ uname -a", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("= 2 + 2", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("https://omarchy.org", home).mode, "none");
  assert.equal(FileSearch.parseFileQuery("bad\x00query", home).mode, "none");

  // Direct path browse modes
  const tilde = FileSearch.parseFileQuery("~", home);
  assert.equal(tilde.mode, "path");
  assert.equal(tilde.dirPath, home);
  assert.equal(tilde.filterTerm, "");
  assert.equal(tilde.includeHidden, false);

  const subFilter = FileSearch.parseFileQuery("~/Down", home);
  assert.equal(subFilter.mode, "path");
  assert.equal(subFilter.dirPath, home);
  assert.equal(subFilter.filterTerm, "Down");
  assert.equal(subFilter.primaryToken, "down");

  const subDir = FileSearch.parseFileQuery("~/Downloads/", home);
  assert.equal(subDir.mode, "path");
  assert.equal(subDir.dirPath, "/home/tester/Downloads");
  assert.equal(subDir.filterTerm, "");

  const dotFilter = FileSearch.parseFileQuery("~/.con", home);
  assert.equal(dotFilter.mode, "path");
  assert.equal(dotFilter.dirPath, home);
  assert.equal(dotFilter.filterTerm, ".con");
  assert.equal(dotFilter.includeHidden, true);

  const absPath = FileSearch.parseFileQuery("/etc/hos", home);
  assert.equal(absPath.mode, "path");
  assert.equal(absPath.dirPath, "/etc");
  assert.equal(absPath.filterTerm, "hos");

  // Explicit home files-only search (`~ query`)
  const explicit = FileSearch.parseFileQuery("~ budget report", home);
  assert.equal(explicit.mode, "explicit");
  assert.equal(explicit.rootDir, home);
  assert.equal(explicit.term, "budget report");
  assert.equal(explicit.primaryToken, "budget");
  assert.equal(explicit.fullPath, true);
  assert.equal(explicit.maxDepth, FileSearch.EXPLICIT_MAX_DEPTH);

  // Inline search (>= 2 chars)
  const inline = FileSearch.parseFileQuery("bindings.lua", home);
  assert.equal(inline.mode, "inline");
  assert.equal(inline.rootDir, home);
  assert.equal(inline.extraDir, "/home/tester/.config");
  assert.equal(inline.primaryToken, "bindings");
  assert.equal(inline.patternMode, "regex");
  assert.equal(inline.fdPattern, "bindings.*lua");
  assert.equal(inline.findGlob, "*bindings*lua*");
  assert.equal(inline.includeHidden, false);
  assert.equal(inline.fullPath, false);

  // Two-word query matches either order (`hypr monitor` and `monitor hypr`).
  const twoWord = FileSearch.parseFileQuery("monitor hypr", home);
  assert.equal(twoWord.mode, "inline");
  assert.equal(twoWord.fullPath, true);
  assert.equal(twoWord.patternMode, "regex");
  assert.equal(twoWord.fdPattern, "(?:monitor.*hypr|hypr.*monitor)");
  assert.equal(twoWord.findGlob, "*monitor*hypr*");
  assert.equal(twoWord.findGlobAlt, "*hypr*monitor*");

  const inlineHidden = FileSearch.parseFileQuery(".bashrc", home);
  assert.equal(inlineHidden.mode, "inline");
  assert.equal(inlineHidden.includeHidden, true);

  const inlineShowHiddenOpt = FileSearch.parseFileQuery("config", home, { showHidden: true });
  assert.equal(inlineShowHiddenOpt.includeHidden, true);
});

test("path helpers, icons, and safety validation handle home paths and control characters cleanly", () => {
  assert.equal(FileSearch.isSafeOpenPath("/home/tester/Downloads/file.pdf"), true);
  assert.equal(FileSearch.isSafeOpenPath("/"), true);
  assert.equal(FileSearch.isSafeOpenPath("relative/path.txt"), false);
  assert.equal(FileSearch.isSafeOpenPath("/tmp/bad\nname"), false);
  assert.equal(FileSearch.isSafeOpenPath("/home/tester/Downloads/../../etc/passwd"), false);
  assert.equal(FileSearch.isSafeOpenPath(""), false);

  assert.equal(FileSearch.decodeRecordPath("/home/tester/100%250A_report%2525.pdf"), "/home/tester/100%0A_report%25.pdf");
  assert.equal(FileSearch.decodeRecordPath("/home/tester/a%0Ab%09c%0Dd"), "/home/tester/a\nb\tc\rd");
  assert.equal(FileSearch.decodeRecordPath("/home/tester/bad%2Fescape"), "");
  assert.equal(FileSearch.decodeRecordPath("/home/tester/raw\ttab"), "");

  assert.equal(FileSearch.formatDisplayPath("/home/tester", "/home/tester"), "~");
  assert.equal(FileSearch.formatDisplayPath("/home/tester/Downloads/a.pdf", "/home/tester"), "~/Downloads/a.pdf");
  assert.equal(FileSearch.formatDisplayPath("/etc/hosts", "/home/tester"), "/etc/hosts");
  assert.equal(FileSearch.formatBrowseQuery("/home/tester/Downloads", "/home/tester"), "~/Downloads/");
  assert.equal(FileSearch.formatBrowseQuery("/", "/home/tester"), "/");
  assert.equal(FileSearch.parentDirectory("/home/tester/Downloads/a.pdf"), "/home/tester/Downloads");
  assert.equal(FileSearch.parentDirectory("/etc"), "/");

  assert.equal(FileSearch.iconForEntry("Downloads", true), "󰉍");
  assert.equal(FileSearch.iconForEntry("Pictures", true), "󰉏");
  assert.equal(FileSearch.iconForEntry("custom-folder", true), "󰉋");
  assert.equal(FileSearch.iconForEntry("photo.png", false), "󰈟");
  assert.equal(FileSearch.iconForEntry("doc.pdf", false), "󰈦");
  assert.equal(FileSearch.iconForEntry("config.json", false), "");
  assert.equal(FileSearch.iconForEntry("Bar.qml", false), "󰈮");
  assert.equal(FileSearch.iconForEntry("archive.tar.gz", false), "󰀼");
});

test("buildSearchArgv + parseAndRankResults search real files & folders safely under both fd and POSIX find", () => {
  const tmpHome = fs.mkdtempSync(path.join(os.tmpdir(), "omarchy-file-search-"));
  try {
    fs.mkdirSync(path.join(tmpHome, "Downloads"), { recursive: true });
    fs.mkdirSync(path.join(tmpHome, "Documents", "Projects"), { recursive: true });
    fs.mkdirSync(path.join(tmpHome, ".config", "hypr"), { recursive: true });
    fs.mkdirSync(path.join(tmpHome, ".config", "BraveSoftware", "Brave-Browser", "Default"), { recursive: true });
    fs.mkdirSync(path.join(tmpHome, ".secret-dir"), { recursive: true });
    fs.mkdirSync(path.join(tmpHome, "node_modules", "pkg"), { recursive: true });

    fs.writeFileSync(path.join(tmpHome, "Downloads", "budget_2026.pdf"), "pdf", "utf8");
    fs.writeFileSync(path.join(tmpHome, "Documents", "notes.md"), "# notes", "utf8");
    fs.writeFileSync(path.join(tmpHome, "Documents", "my-file[1].txt"), "regex chars", "utf8");
    fs.writeFileSync(path.join(tmpHome, "Documents", "-dash-flag.txt"), "leading dash", "utf8");
    fs.writeFileSync(path.join(tmpHome, "Documents", "Projects", "notes_archive.txt"), "old", "utf8");
    fs.writeFileSync(path.join(tmpHome, ".config", "hypr", "bindings.lua"), "-- hypr", "utf8");
    fs.writeFileSync(path.join(tmpHome, ".config", "hypr", "bindings.lua.save"), "-- save", "utf8");
    fs.writeFileSync(path.join(tmpHome, ".config", "hypr", "monitors.lua"), "-- monitors", "utf8");
    fs.writeFileSync(path.join(tmpHome, ".config", "hypr", "monitors.lua.bak.1796480477"), "-- old", "utf8");
    fs.writeFileSync(
      path.join(tmpHome, ".config", "BraveSoftware", "Brave-Browser", "Default", "monitors_cache.lua"),
      "-- browser cache",
      "utf8"
    );
    fs.writeFileSync(path.join(tmpHome, ".secret-dir", "secret.txt"), "hidden", "utf8");
    fs.writeFileSync(path.join(tmpHome, ".bashrc"), "# bash", "utf8");
    fs.writeFileSync(path.join(tmpHome, "node_modules", "pkg", "budget_ignored.js"), "ignored", "utf8");
    fs.symlinkSync(path.join(tmpHome, "Downloads"), path.join(tmpHome, "dl-link"));

    const runQuery = (rawQuery, opts = {}, envOverride = null) => {
      const parsed = FileSearch.parseFileQuery(rawQuery, tmpHome, opts);
      assert.notEqual(parsed.mode, "none", `Expected active mode for "${rawQuery}"`);
      const argv = FileSearch.buildSearchArgv(parsed);
      const res = spawnSync(argv[0], argv.slice(1), {
        encoding: "utf8",
        env: envOverride || process.env
      });
      assert.equal(res.status, 0, `Search failed for "${rawQuery}": ${res.stderr}`);
      return {
        parsed,
        items: FileSearch.parseAndRankResults(res.stdout, parsed, tmpHome)
      };
    };

    // Build a restricted PATH without `fd` so we exercise the `find -print0` fallback too.
    const noFdBin = path.join(tmpHome, "_nofd_bin");
    fs.mkdirSync(noFdBin);
    for (const tool of ["bash", "sh", "find"]) {
      const candidate = ["/usr/bin/" + tool, "/bin/" + tool].find((p) => fs.existsSync(p));
      if (candidate) fs.symlinkSync(candidate, path.join(noFdBin, tool));
    }
    const noFdEnv = { ...process.env, PATH: noFdBin };

    for (const [label, env] of [["fd-default", process.env], ["posix-find-fallback", noFdEnv]]) {
      // 1. Inline folder search finds Downloads and ranks it #1.
      const dl = runQuery("Downloads", {}, env);
      assert.ok(dl.items.length >= 1, `${label}: expected Downloads match`);
      assert.equal(dl.items[0].kind, "folder");
      assert.equal(dl.items[0].title, "Downloads");
      assert.equal(dl.items[0].subtitle, "~");
      assert.equal(dl.items[0].browseQuery, "~/Downloads/");

      // 2. Inline file search finds budget_2026.pdf and excludes node_modules.
      const budget = runQuery("budget", {}, env);
      assert.ok(budget.items.some((x) => x.title === "budget_2026.pdf"), `${label}: missing budget_2026.pdf`);
      assert.equal(
        budget.items.some((x) => x.path.includes("node_modules")),
        false,
        `${label}: node_modules should be pruned`
      );

      // 3. Multi-word path + name queries work in BOTH orders ("documents notes" and "notes documents").
      const multi = runQuery("documents notes", {}, env);
      assert.ok(multi.items.length >= 1, `${label}: expected multi-token match`);
      assert.equal(multi.items[0].title, "notes.md");
      assert.equal(multi.items[0].subtitle, "~/Documents");

      const multiRev = runQuery("notes documents", {}, env);
      assert.equal(multiRev.items[0]?.title, "notes.md", `${label}: reversed two-word query failed`);

      // 4. Special regex metacharacters and leading-dash filenames never break or inject flags.
      const regexLit = runQuery("my-file[1]", {}, env);
      assert.equal(regexLit.items[0]?.title, "my-file[1].txt", `${label}: literal bracket match failed`);
      const dashLit = runQuery("-dash-flag", {}, env);
      assert.equal(dashLit.items[0]?.title, "-dash-flag.txt", `${label}: leading-dash match failed`);

      // 5. ~/.config is searched by default (pruning browser caches), while other dotfiles stay hidden.
      //    Near-exact `monitor.lua` finds `monitors.lua` ahead of `.bak.*` copies.
      const monitorNear = runQuery("monitor.lua", { showHidden: false }, env);
      assert.equal(monitorNear.items[0]?.title, "monitors.lua", `${label}: monitor.lua should find monitors.lua`);
      assert.equal(monitorNear.items[0]?.subtitle, "~/.config/hypr");
      assert.equal(
        monitorNear.items.some((x) => x.path.includes("BraveSoftware")),
        false,
        `${label}: .config/BraveSoftware cache should be pruned`
      );
      if (monitorNear.items.length > 1) {
        assert.ok(
          monitorNear.items[0].score > monitorNear.items[1].score,
          `${label}: active monitors.lua should outrank backup copy`
        );
      }

      const bindingsCfg = runQuery("bindings.lua", { showHidden: false }, env);
      assert.equal(bindingsCfg.items[0]?.title, "bindings.lua", `${label}: bindings.lua should be found by default`);
      assert.equal(bindingsCfg.items[0]?.exactName, true);
      if (bindingsCfg.items.length > 1) {
        assert.ok(
          bindingsCfg.items[0].score - bindingsCfg.items[1].score >= 500,
          `${label}: bindings.lua should clearly outrank .save backup`
        );
      }

      const hyprRev = runQuery("monitor hypr", { showHidden: false }, env);
      assert.equal(hyprRev.items[0]?.title, "monitors.lua", `${label}: reversed config query should find monitors.lua`);

      const secretHiddenOff = runQuery("secret.txt", { showHidden: false }, env);
      assert.equal(secretHiddenOff.items.length, 0, `${label}: non-.config hidden dir should stay excluded`);
      const secretHiddenOn = runQuery("secret.txt", { showHidden: true }, env);
      assert.equal(secretHiddenOn.items[0]?.title, "secret.txt", `${label}: showHidden=true should find secret.txt`);
      const dotExplicit = runQuery(".bashrc", { showHidden: false }, env);
      assert.equal(dotExplicit.items[0]?.title, ".bashrc", `${label}: leading-dot query should find .bashrc`);

      // 6. Path browse (`~/Downloads/` and `~/.config/hypr/monitor.lua`) lists & filters cleanly.
      const browseDl = runQuery("~/Downloads/", {}, env);
      assert.equal(browseDl.items[0]?.isSelfDir, true);
      assert.equal(browseDl.items[0]?.title, "~/Downloads");
      assert.ok(browseDl.items.some((x) => x.title === "budget_2026.pdf" && x.kind === "file"));

      const browseHyprFilter = runQuery("~/.config/hypr/monitor.lua", {}, env);
      assert.equal(browseHyprFilter.items[0]?.title, "monitors.lua", `${label}: path browse near-exact filter failed`);

      // 7. Symlink pointing to a directory is classified as folder and can be browsed.
      const sym = runQuery("dl-link", {}, env);
      assert.equal(sym.items[0]?.kind, "folder", `${label}: symlink to dir should be folder`);
      const browseSym = runQuery("~/dl-link/", {}, env);
      assert.equal(browseSym.items[0]?.isSelfDir, true);
      assert.ok(
        browseSym.items.some((x) => x.title === "budget_2026.pdf" && x.path === path.join(tmpHome, "dl-link", "budget_2026.pdf")),
        `${label}: browsing symlinked directory should preserve lexical path inside scope`
      );

      // 8. Explicit `~ notes` mode returns matching files cleanly.
      const exp = runQuery("~ notes", {}, env);
      assert.equal(exp.parsed.mode, "explicit");
      assert.equal(exp.items[0]?.title, "notes.md");
    }
  } finally {
    fs.rmSync(tmpHome, { recursive: true, force: true });
  }
});

test("newline-bearing pathnames never split into forged or outside-scope results under fd or find", () => {
  const tmpHome = fs.mkdtempSync(path.join(os.tmpdir(), "omarchy-file-nl-home-"));
  const tmpOutside = fs.mkdtempSync(path.join(os.tmpdir(), "omarchy-file-nl-outside-"));
  try {
    const outsideTarget = path.join(tmpOutside, "outside_secret.txt");
    fs.writeFileSync(outsideTarget, "outside", "utf8");

    const dlDir = path.join(tmpHome, "Downloads");
    fs.mkdirSync(dlDir, { recursive: true });
    fs.writeFileSync(path.join(dlDir, "decoy"), "unrelated file", "utf8");
    fs.writeFileSync(path.join(dlDir, "decoy\nmatchme.txt"), "newline filename", "utf8");
    fs.writeFileSync(path.join(dlDir, "tab\tcr\rmatchme.txt"), "tab cr filename", "utf8");
    fs.writeFileSync(path.join(dlDir, "100%0A_report%25.pdf"), "percent filename", "utf8");
    fs.mkdirSync(path.join(dlDir, "50% off"), { recursive: true });
    fs.writeFileSync(path.join(dlDir, "50% off", "deal.txt"), "percent dir", "utf8");

    // Nested directories whose literal names contain `\n` and `\nF\t`, mirroring
    // the exact absolute path of `outsideTarget` after the embedded newline.
    const relOutside = outsideTarget.slice(1);
    const evilDirPath = path.join(dlDir, "evil\n", path.dirname(relOutside));
    fs.mkdirSync(evilDirPath, { recursive: true });
    fs.writeFileSync(path.join(evilDirPath, path.basename(relOutside)), "nested", "utf8");

    const spoofDirPath = path.join(dlDir, "spoof\nF\t", path.dirname(relOutside));
    fs.mkdirSync(spoofDirPath, { recursive: true });
    fs.writeFileSync(path.join(spoofDirPath, path.basename(relOutside)), "nested spoof", "utf8");

    const noFdBin = path.join(tmpHome, "_nofd_bin");
    fs.mkdirSync(noFdBin);
    for (const tool of ["bash", "sh", "find"]) {
      const candidate = ["/usr/bin/" + tool, "/bin/" + tool].find((p) => fs.existsSync(p));
      if (candidate) fs.symlinkSync(candidate, path.join(noFdBin, tool));
    }
    const noFdEnv = { ...process.env, PATH: noFdBin };

    const runQuery = (rawQuery, opts = {}, envOverride = null) => {
      const parsed = FileSearch.parseFileQuery(rawQuery, tmpHome, opts);
      const argv = FileSearch.buildSearchArgv(parsed);
      const res = spawnSync(argv[0], argv.slice(1), {
        encoding: "utf8",
        env: envOverride || process.env
      });
      assert.equal(res.status, 0, `Search failed for "${rawQuery}": ${res.stderr}`);
      return {
        parsed,
        stdout: res.stdout,
        items: FileSearch.parseAndRankResults(res.stdout, parsed, tmpHome)
      };
    };

    for (const [label, env] of [["fd-default", process.env], ["posix-find-fallback", noFdEnv]]) {
      // Searching for the forged target name must keep each pathname on a single
      // `%0A`/`%09`-encoded wire line and NEVER emit `outsideTarget` or truncated `evil`/`spoof`.
      const forgedInline = runQuery("outside_secret.txt", { showHidden: false }, env);
      const wireLines = forgedInline.stdout.split("\n").filter(Boolean);
      assert.ok(
        wireLines.some((l) => l === `F\t${dlDir}/evil%0A${outsideTarget}`),
        `${label}: expected single %0A-encoded wire record for evil\\n path, got: ${JSON.stringify(wireLines)}`
      );
      assert.ok(
        wireLines.some((l) => l === `F\t${dlDir}/spoof%0AF%09${outsideTarget}`),
        `${label}: expected single %0A/%09-encoded wire record for spoof\\nF\\t path, got: ${JSON.stringify(wireLines)}`
      );
      assert.equal(
        wireLines.some((l) => l === `F\t${outsideTarget}`),
        false,
        `${label}: wire output must never split into a separate outsideTarget line`
      );
      assert.equal(
        forgedInline.items.some((x) => x.path === outsideTarget),
        false,
        `${label}: newline pathname must never forge outside target`
      );
      assert.equal(forgedInline.items.length, 0, `${label}: newline-bearing path must not emit partial results`);

      // Path-browse and inline search for `matchme` must NEVER split `decoy\nmatchme.txt` into `decoy`
      // and must keep `\t`/`\r`-bearing filenames encoded on one line without leaking partial results.
      const splitInline = runQuery("matchme", {}, env);
      assert.equal(splitInline.items.some((x) => x.name === "decoy"), false, `${label}: inline split into decoy`);
      assert.equal(splitInline.items.length, 0, `${label}: control-char filenames must not produce split/unsafe items`);
      assert.ok(
        splitInline.stdout.includes("tab%09cr%0Dmatchme.txt"),
        `${label}: expected %09/%0D wire encoding for tab/CR filename`
      );
      const splitPath = runQuery("~/Downloads/matchme", {}, env);
      assert.equal(splitPath.items.some((x) => x.name === "decoy"), false, `${label}: path-browse split into decoy`);
      assert.equal(splitPath.items.length, 0, `${label}: path-browse control-char filenames must not leak`);

      // Literal percent characters in filenames & folders survive encode/decode bit-for-bit.
      const pctFile = runQuery("report", {}, env);
      assert.equal(pctFile.items[0]?.title, "100%0A_report%25.pdf", `${label}: percent filename corrupted`);
      assert.equal(pctFile.items[0]?.path, path.join(dlDir, "100%0A_report%25.pdf"));

      const pctDir = runQuery("~/Downloads/50% off/", {}, env);
      assert.equal(pctDir.items[0]?.isSelfDir, true, `${label}: percent dir self entry missing`);
      assert.equal(pctDir.items[0]?.path, path.join(dlDir, "50% off"));
      assert.ok(
        pctDir.items.some((x) => x.title === "deal.txt" && x.path === path.join(dlDir, "50% off", "deal.txt")),
        `${label}: file inside percent dir missing`
      );
    }

    // Defense-in-depth: forged out-of-scope or traversal stdout lines are rejected even if fed directly.
    const homeParsed = FileSearch.parseFileQuery("outside_secret.txt", tmpHome, { showHidden: false });
    const forgedOut = [
      "F\t" + outsideTarget,
      "F\t" + path.join(tmpHome, "Downloads", "..", "..", "etc", "passwd"),
      "S\t" + tmpHome,
      "F\t" + path.join(dlDir, "bad%2Fescape.txt")
    ].join("\n") + "\n";
    assert.deepEqual(FileSearch.parseAndRankResults(forgedOut, homeParsed, tmpHome), []);

    // Path-open scope validator blocks outside files and traversal while allowing in-scope files & parent dirs.
    assert.equal(FileSearch.isPathAllowedForOpen(outsideTarget, homeParsed), false);
    assert.equal(FileSearch.isPathAllowedForOpen(path.join(dlDir, "..", "..", "etc", "passwd"), homeParsed), false);
    assert.equal(FileSearch.isPathAllowedForOpen(path.join(dlDir, "100%0A_report%25.pdf"), homeParsed), true);
    assert.equal(FileSearch.isPathAllowedForOpen(tmpHome, homeParsed), true);
    assert.equal(FileSearch.isPathAllowedForOpen(path.join(tmpHome, ".config", "hypr", "monitors.lua"), homeParsed), true);
  } finally {
    fs.rmSync(tmpHome, { recursive: true, force: true });
    fs.rmSync(tmpOutside, { recursive: true, force: true });
  }
});

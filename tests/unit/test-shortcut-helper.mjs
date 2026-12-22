import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { loadLib } from "./load-lib.mjs";

const ShortcutHelper = loadLib("ShortcutHelper.js");

test("default shortcut and first preset match Omarchy SUPER + SHIFT + SPACE", () => {
  assert.equal(ShortcutHelper.DEFAULT_SHORTCUT, "SUPER + SHIFT + SPACE");
  assert.equal(ShortcutHelper.PRESETS[0], "SUPER + SHIFT + SPACE");
});

test("sanitizeCombo normalizes valid combos and rejects injection characters", () => {
  assert.equal(ShortcutHelper.sanitizeCombo("super + control + space"), "SUPER + CTRL + SPACE");
  assert.equal(ShortcutHelper.sanitizeCombo("SUPER + SHIFT + SPACE"), "SUPER + SHIFT + SPACE");
  assert.equal(ShortcutHelper.sanitizeCombo("SPACE"), "");
  assert.equal(ShortcutHelper.sanitizeCombo('SUPER + " ); os.execute("id"'), "");
  assert.equal(ShortcutHelper.sanitizeCombo("BOGUS + B"), "");
});

test("detectToggleBinding handles o.bind, o.rebind, and o.bind_toggle", () => {
  assert.equal(
    ShortcutHelper.detectToggleBinding('o.bind_toggle("SUPER + SHIFT + SPACE", "Toggle top bar", "bar")'),
    "SUPER + SHIFT + SPACE"
  );
  assert.equal(
    ShortcutHelper.detectToggleBinding('o.bind("SUPER + SHIFT + B", "Toggle Bar", "omarchy toggle bar")'),
    "SUPER + SHIFT + B"
  );
  assert.equal(
    ShortcutHelper.detectToggleBinding('-- o.bind("SUPER + B", "Toggle Bar", "omarchy toggle bar")'),
    ""
  );
});

test("applyToggleBinding inserts, updates, and removes managed block cleanly", () => {
  const initial = 'o.bind("SUPER + RETURN", "Terminal", "omarchy-terminal")\n';
  const applied = ShortcutHelper.applyToggleBinding(initial, "SUPER + SHIFT + SPACE");
  assert.equal(applied.ok, true);
  assert.match(applied.content, /-- who-let-the-dock-bar:start/);
  assert.match(applied.content, /o\.bind\("SUPER \+ SHIFT \+ SPACE", "Toggle Bar", "omarchy toggle bar"\)/);

  const updated = ShortcutHelper.applyToggleBinding(applied.content, "SUPER + SHIFT + B");
  assert.equal(updated.ok, true);
  assert.equal((updated.content.match(/-- who-let-the-dock-bar:start/g) || []).length, 1);
  assert.match(updated.content, /SUPER \+ SHIFT \+ B/);

  const same = ShortcutHelper.applyToggleBinding(updated.content, "SUPER + SHIFT + B");
  assert.equal(same.ok, true);
  assert.equal(same.content, updated.content);

  const removed = ShortcutHelper.removeManagedBinding(updated.content);
  assert.equal(removed.ok, true);
  assert.equal(removed.content, initial);
});

test("applyToggleBinding refuses malformed or duplicate markers", () => {
  const broken = "-- who-let-the-dock-bar:start\n-- who-let-the-dock-bar:start\n-- who-let-the-dock-bar:end\n";
  const res = ShortcutHelper.applyToggleBinding(broken, "SUPER + SHIFT + SPACE");
  assert.equal(res.ok, false);
  assert.equal(res.error, "ambiguous_markers");
});

test("per-island shortcuts coexist cleanly with global shortcut and sibling islands", () => {
  const initial = 'o.bind("SUPER + RETURN", "Terminal", "omarchy-terminal")\n';

  // Start with a global shortcut, then add Main + Island 2 shortcuts inside the same managed block.
  const step1 = ShortcutHelper.applyToggleBinding(initial, "SUPER + SHIFT + SPACE");
  assert.equal(step1.ok, true);

  const step2 = ShortcutHelper.applyIslandToggleBinding(step1.content, "main", "SUPER + ALT + 1", "Main");
  assert.equal(step2.ok, true);
  assert.equal((step2.content.match(/-- who-let-the-dock-bar:start/g) || []).length, 1);

  const step3 = ShortcutHelper.applyIslandToggleBinding(step2.content, "island-2", "super + alt + 2", "Media Dock");
  assert.equal(step3.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(step3.content), "SUPER + SHIFT + SPACE");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(step3.content), {
    main: "SUPER + ALT + 1",
    "island-2": "SUPER + ALT + 2"
  });
  assert.match(step3.content, /o\.bind\("SUPER \+ ALT \+ 2", "Toggle Media Dock", "omarchy-shell io\.github\.kevixx\.who-let-the-dock-bar toggleIsland island-2"\)/);

  // Updating the global binding preserves all per-island bindings.
  const step4 = ShortcutHelper.applyToggleBinding(step3.content, "SUPER + SHIFT + B");
  assert.equal(step4.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(step4.content), "SUPER + SHIFT + B");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(step4.content), {
    main: "SUPER + ALT + 1",
    "island-2": "SUPER + ALT + 2"
  });

  // Updating island-2 replaces only island-2.
  const step5 = ShortcutHelper.applyIslandToggleBinding(step4.content, "island-2", "SUPER + ALT + M", "Media Dock");
  assert.equal(step5.ok, true);
  assert.deepEqual(ShortcutHelper.detectIslandBindings(step5.content), {
    main: "SUPER + ALT + 1",
    "island-2": "SUPER + ALT + M"
  });

  // Removing island-2 preserves global + main.
  const step6 = ShortcutHelper.removeIslandToggleBinding(step5.content, "island-2");
  assert.equal(step6.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(step6.content), "SUPER + SHIFT + B");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(step6.content), { main: "SUPER + ALT + 1" });

  // Adding a per-island shortcut to a file with NO global managed binding, then removing it,
  // deletes the managed block cleanly without leaving empty markers behind.
  const solo = ShortcutHelper.applyIslandToggleBinding(initial, "island-2", "SUPER + ALT + 2", "Island 2");
  assert.equal(solo.ok, true);
  assert.deepEqual(ShortcutHelper.detectIslandBindings(solo.content), { "island-2": "SUPER + ALT + 2" });
  const cleared = ShortcutHelper.removeIslandToggleBinding(solo.content, "island-2");
  assert.equal(cleared.ok, true);
  assert.equal(cleared.content, initial);

  // Rejects unsafe island IDs and strips quotes/parens/semicolons out of labels.
  assert.equal(ShortcutHelper.applyIslandToggleBinding(initial, 'bad"; os.execute("id")', "SUPER + ALT + 2", "X").ok, false);
  assert.equal(ShortcutHelper.applyIslandToggleBinding(initial, "all", "SUPER + ALT + 2", "All").ok, false);
  const safeLabel = ShortcutHelper.applyIslandToggleBinding(initial, "island-2", "SUPER + ALT + 2", 'A" ); os.execute("id');
  assert.equal(safeLabel.ok, true);
  assert.match(safeLabel.content, /o\.bind\("SUPER \+ ALT \+ 2", "Toggle A os\.executeid", "omarchy-shell io\.github\.kevixx\.who-let-the-dock-bar toggleIsland island-2"\)/);
});

test("re-assigning an existing combo deduplicates managed entries and respects hl.unbind", () => {
  const initial = 'hl.unbind("SUPER + SHIFT + SPACE")\n';

  // Global owns SUPER + ALT + SPACE.
  const s1 = ShortcutHelper.applyToggleBinding(initial, "SUPER + ALT + SPACE");
  assert.equal(s1.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s1.content), "SUPER + ALT + SPACE");
  assert.equal(ShortcutHelper.isDefaultToggleActive(s1.content), false);

  // Assigning SUPER + ALT + SPACE to Main removes the conflicting global Toggle Bar line.
  const s2 = ShortcutHelper.applyIslandToggleBinding(s1.content, "main", "SUPER + ALT + SPACE", "Main");
  assert.equal(s2.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s2.content), "");
  assert.equal(ShortcutHelper.isDefaultToggleActive(s2.content), false);
  assert.deepEqual(ShortcutHelper.detectIslandBindings(s2.content), { main: "SUPER + ALT + SPACE" });
  assert.equal((s2.content.match(/SUPER \+ ALT \+ SPACE/g) || []).length, 2); // 1 unbind + 1 bind

  // Reclaiming SUPER + ALT + SPACE under All Islands removes Main's conflicting binding.
  const s3 = ShortcutHelper.applyToggleBinding(s2.content, "SUPER + ALT + SPACE");
  assert.equal(s3.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s3.content), "SUPER + ALT + SPACE");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(s3.content), {});
  assert.equal((s3.content.match(/SUPER \+ ALT \+ SPACE/g) || []).length, 2);

  // Moving a combo from island-2 to island-3 removes island-2's duplicate binding while preserving global.
  const s4 = ShortcutHelper.applyIslandToggleBinding(s3.content, "island-2", "SUPER + ALT + 2", "Island 2");
  const s5 = ShortcutHelper.applyIslandToggleBinding(s4.content, "island-3", "SUPER + ALT + 2", "Island 3");
  assert.equal(s5.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s5.content), "SUPER + ALT + SPACE");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(s5.content), { "island-3": "SUPER + ALT + 2" });

  // Legacy broken block where Toggle Main followed Toggle Bar on the same combo:
  // detection must report Toggle Bar as unbound and reclaiming it must heal the file.
  const legacyBroken = [
    'hl.unbind("SUPER + SHIFT + SPACE")',
    "-- who-let-the-dock-bar:start",
    'hl.unbind("SUPER + ALT + SPACE")',
    'o.bind("SUPER + ALT + SPACE", "Toggle Bar", "omarchy toggle bar")',
    'hl.unbind("SUPER + ALT + SPACE")',
    'o.bind("SUPER + ALT + SPACE", "Toggle Main", "omarchy-shell io.github.kevixx.who-let-the-dock-bar toggleIsland main")',
    "-- who-let-the-dock-bar:end",
    ""
  ].join("\n");
  assert.equal(ShortcutHelper.detectToggleBinding(legacyBroken), "");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(legacyBroken), { main: "SUPER + ALT + SPACE" });
  assert.equal(ShortcutHelper.isDefaultToggleActive(legacyBroken), false);

  const healed = ShortcutHelper.applyToggleBinding(legacyBroken, "SUPER + ALT + SPACE");
  assert.equal(healed.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(healed.content), "SUPER + ALT + SPACE");
  assert.deepEqual(ShortcutHelper.detectIslandBindings(healed.content), {});

  // Default shortcut detection when bindings.lua does not touch SUPER + SHIFT + SPACE.
  assert.equal(ShortcutHelper.isDefaultToggleActive('o.bind("SUPER + Q", "Browser", "brave")\n'), true);
  assert.equal(ShortcutHelper.isDefaultToggleActive('o.rebind("SUPER + SHIFT + SPACE", "Other", "kitty")\n'), false);
});

test("search bar shortcut coexists cleanly and deduplicates with global and island shortcuts", () => {
  const initial = 'o.bind("SUPER + Q", "Browser", "brave")\n';
  const s1 = ShortcutHelper.applyToggleBinding(initial, "SUPER + SHIFT + SPACE");
  const s2 = ShortcutHelper.applySearchToggleBinding(s1.content, "SUPER + K");
  assert.equal(s2.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s2.content), "SUPER + SHIFT + SPACE");
  assert.equal(ShortcutHelper.detectSearchBinding(s2.content), "SUPER + K");
  assert.match(s2.content, /o\.bind\("SUPER \+ K", "Search Bar", "omarchy-shell io\.github\.kevixx\.who-let-the-dock-bar search"\)/);

  // Reassigning global combo onto search clears global cleanly; reclaiming restores global.
  const s3 = ShortcutHelper.applySearchToggleBinding(s2.content, "SUPER + SHIFT + SPACE");
  assert.equal(s3.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s3.content), "");
  assert.equal(ShortcutHelper.detectSearchBinding(s3.content), "SUPER + SHIFT + SPACE");

  const s4 = ShortcutHelper.applyToggleBinding(s3.content, "SUPER + SHIFT + SPACE");
  assert.equal(s4.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s4.content), "SUPER + SHIFT + SPACE");
  assert.equal(ShortcutHelper.detectSearchBinding(s4.content), "");

  // Removing search shortcut leaves other bindings untouched.
  const s5 = ShortcutHelper.applySearchToggleBinding(s4.content, "ALT + SHIFT + SPACE");
  const s6 = ShortcutHelper.removeSearchToggleBinding(s5.content);
  assert.equal(s6.ok, true);
  assert.equal(ShortcutHelper.detectSearchBinding(s6.content), "");
  assert.equal(ShortcutHelper.detectToggleBinding(s6.content), "SUPER + SHIFT + SPACE");
});

test("presets avoid occupied stock Omarchy bindings like SUPER+K, SUPER+F, SUPER+SLASH, and SUPER+SHIFT+B", () => {
  const occupiedStock = [
    "SUPER + K",
    "SUPER + F",
    "SUPER + SLASH",
    "SUPER + SHIFT + B",
    "SUPER + ALT + SPACE",
    "SUPER + ALT + 1",
    "SUPER + ALT + 2",
    "SUPER + ALT + 3",
    "ALT + SPACE"
  ];
  for (const preset of ShortcutHelper.SEARCH_PRESETS) {
    assert.ok(ShortcutHelper.sanitizeCombo(preset), `Invalid SEARCH_PRESET: ${preset}`);
    for (const busy of occupiedStock) {
      assert.equal(ShortcutHelper.combosEqual(preset, busy), false, `SEARCH_PRESET ${preset} collides with stock Omarchy ${busy}`);
    }
  }
  for (const preset of ShortcutHelper.DESKTOP_APPS_PRESETS) {
    assert.ok(ShortcutHelper.sanitizeCombo(preset), `Invalid DESKTOP_APPS_PRESET: ${preset}`);
    for (const busy of occupiedStock) {
      assert.equal(ShortcutHelper.combosEqual(preset, busy), false, `DESKTOP_APPS_PRESET ${preset} collides with stock Omarchy ${busy}`);
    }
  }
  for (const preset of ShortcutHelper.ISLAND_PRESETS) {
    assert.ok(ShortcutHelper.sanitizeCombo(preset), `Invalid ISLAND_PRESET: ${preset}`);
    for (const busy of occupiedStock) {
      assert.equal(ShortcutHelper.combosEqual(preset, busy), false, `ISLAND_PRESET ${preset} collides with stock Omarchy ${busy}`);
    }
  }
  for (const preset of ShortcutHelper.PRESETS.slice(1)) {
    assert.ok(ShortcutHelper.sanitizeCombo(preset), `Invalid PRESET: ${preset}`);
    for (const busy of occupiedStock) {
      assert.equal(ShortcutHelper.combosEqual(preset, busy), false, `PRESET ${preset} collides with stock Omarchy ${busy}`);
    }
  }

  // Also verify directly against live installed stock Omarchy Hyprland Lua files when present.
  const omarchyPath = process.env.OMARCHY_PATH || "/usr/share/omarchy";
  const bindingsDir = path.join(omarchyPath, "default/hypr/bindings");
  if (fs.existsSync(bindingsDir)) {
    const stockSigs = new Set();
    const walk = (dir) => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(full);
        else if (entry.name.endsWith(".lua")) {
          const text = fs.readFileSync(full, "utf8");
          for (const m of text.matchAll(/o\.(?:bind|bind_toggle)\(\s*"([^"]+)"/g)) {
            const spec = ShortcutHelper.comboToSpec(m[1]);
            if (spec) stockSigs.add(spec.sig);
          }
        }
      }
    };
    walk(bindingsDir);

    for (const preset of [...ShortcutHelper.SEARCH_PRESETS, ...ShortcutHelper.DESKTOP_APPS_PRESETS, ...ShortcutHelper.ISLAND_PRESETS, ...ShortcutHelper.PRESETS.slice(1)]) {
      const spec = ShortcutHelper.comboToSpec(preset);
      assert.ok(spec, `Expected valid spec for ${preset}`);
      assert.equal(stockSigs.has(spec.sig), false, `Preset ${preset} collides with stock Omarchy default/hypr/bindings`);
    }
  }
});

test("parseHyprlandBindsJson and findLiveBindingConflict detect live keysym, keycode, modifier-order, and own-scope bindings", () => {
  const sampleHyprJson = JSON.stringify([
    { modmask: 64, key: "K", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false },
    { modmask: 64, key: "F", keycode: 0, description: "Full screen", dispatcher: "HL.Dispatcher(fullscreen)", arg: "11", submap: "", mouse: false },
    { modmask: 65, key: "SPACE", keycode: 0, description: "Toggle top bar", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "12", submap: "", mouse: false },
    { modmask: 72, key: "", keycode: 10, description: "Switch to group window 1", dispatcher: "HL.Dispatcher(group)", arg: "13", submap: "", mouse: false },
    { modmask: 8, key: "SPACE", keycode: 0, description: "Toggle dictation", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "14", submap: "", mouse: false },
    { modmask: 64, key: "X", keycode: 0, description: "", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "my-tool", submap: "", mouse: false },
    { modmask: 64, key: "P", keycode: 0, description: "Submap-only bind", dispatcher: "exec", arg: "foo", submap: "resize", mouse: false },
    { modmask: 64, key: "mouse:272", keycode: 0, description: "Move window", dispatcher: "movewindow", arg: "", submap: "", mouse: true }
  ]);

  // Invalid / empty output fails closed (ok: false).
  assert.equal(ShortcutHelper.parseHyprlandBindsJson("").ok, false);
  assert.equal(ShortcutHelper.parseHyprlandBindsJson("{not json").ok, false);
  assert.equal(ShortcutHelper.parseHyprlandBindsJson("{}").ok, false);

  const parsed = ShortcutHelper.parseHyprlandBindsJson(sampleHyprJson);
  assert.equal(parsed.ok, true);

  // Stock SUPER + K (Keybindings) and SUPER + F (Full screen) are caught as live conflicts for Search Bar.
  const kConflict = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + K", {
    currentOwnCombo: "",
    ownActionNames: ["Search Bar"]
  });
  assert.ok(kConflict);
  assert.equal(kConflict.summary, "Keybindings");
  assert.equal(kConflict.isExternal, true);

  const fConflict = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + F", {
    currentOwnCombo: "",
    ownActionNames: ["Search Bar"]
  });
  assert.ok(fConflict);
  assert.equal(fConflict.summary, "Full screen");

  // Keycode binding (`keycode: 10` = "1") is caught for `SUPER + ALT + 1` even in reversed modifier order `ALT + SUPER + 1`.
  const kcConflict = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "ALT + SUPER + 1", {
    currentOwnCombo: "",
    ownActionNames: ["Toggle Island 2"]
  });
  assert.ok(kcConflict);
  assert.equal(kcConflict.summary, "Switch to group window 1");

  // Re-applying own chord (SUPER + SHIFT + SPACE for Toggle Bar) is NOT flagged when Hyprland only has "Toggle top bar".
  const ownOk = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SHIFT + SUPER + SPACE", {
    currentOwnCombo: "SUPER + SHIFT + SPACE",
    ownActionNames: ["Toggle Bar", "Toggle top bar"]
  });
  assert.equal(ownOk, null);

  // Assigning SUPER + SHIFT + SPACE to Search Bar IS flagged as replacing "Toggle top bar".
  const stealBar = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + SHIFT + SPACE", {
    currentOwnCombo: "",
    ownActionNames: ["Search Bar"]
  });
  assert.ok(stealBar);
  assert.equal(stealBar.summary, "Toggle top bar");

  // Unnamed dispatcher binding gets a readable fallback description.
  const unnamed = ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + X", {
    currentOwnCombo: "",
    ownActionNames: ["Search Bar"]
  });
  assert.ok(unnamed);
  assert.equal(unnamed.summary, "exec_cmd my-tool");

  // Unoccupied chord (and submap-only chord SUPER + P) reports no conflict.
  assert.equal(
    ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + SHIFT + SLASH", {
      currentOwnCombo: "",
      ownActionNames: ["Search Bar"]
    }),
    null
  );
  assert.equal(
    ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, "SUPER + P", {
      currentOwnCombo: "",
      ownActionNames: ["Search Bar"]
    }),
    null
  );

  // Modifier-order-independent deduplication in applySearchToggleBinding.
  const s1 = ShortcutHelper.applyToggleBinding("", "SUPER + SHIFT + SPACE");
  const s2 = ShortcutHelper.applySearchToggleBinding(s1.content, "SHIFT + SUPER + SPACE");
  assert.equal(ShortcutHelper.detectToggleBinding(s2.content), "");
  assert.equal(ShortcutHelper.detectSearchBinding(s2.content), "SHIFT + SUPER + SPACE");
});

test("conflictOwnerKey and isConflictConfirmed compare stable binding details and re-prompt when changed or ambiguous", () => {
  const mkConflict = (binds, combo = "SUPER + K", opts = {}) => {
    const parsed = ShortcutHelper.parseHyprlandBindsJson(JSON.stringify(binds));
    assert.equal(parsed.ok, true);
    return ShortcutHelper.findLiveBindingConflict(parsed.bindsBySig, combo, {
      currentOwnCombo: "",
      ownActionNames: ["Search Bar"],
      ...opts
    });
  };

  const initial = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false }
  ]);
  const sameOwner = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false }
  ]);
  const differentOwner = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Launcher", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "20", submap: "", mouse: false }
  ]);
  const addedOwner = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false },
    { modmask: 64, key: "K", keycode: 0, description: "Clipboard", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "21", submap: "", mouse: false }
  ]);
  const multiReordered = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Clipboard", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "21", submap: "", mouse: false },
    { modmask: 64, key: "K", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false }
  ]);
  const otherChord = mkConflict([
    { modmask: 64, key: "F", keycode: 0, description: "Keybindings", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false }
  ], "SUPER + F");

  // Free chord always proceeds; unconfirmed conflict always prompts.
  assert.equal(ShortcutHelper.isConflictConfirmed(null, null), true);
  assert.equal(ShortcutHelper.isConflictConfirmed(null, initial), true);
  assert.equal(ShortcutHelper.isConflictConfirmed(initial, null), false);

  // Exact same live binding details (even in different array order) stay confirmed.
  assert.equal(ShortcutHelper.isConflictConfirmed(sameOwner, initial), true);
  assert.equal(ShortcutHelper.isConflictConfirmed(multiReordered, addedOwner), true);
  assert.equal(ShortcutHelper.conflictOwnerKey(multiReordered), ShortcutHelper.conflictOwnerKey(addedOwner));

  // Owner replacement, added binding, or chord mismatch MUST re-prompt.
  assert.equal(ShortcutHelper.isConflictConfirmed(differentOwner, initial), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(addedOwner, initial), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(initial, addedOwner), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(otherChord, initial), false);

  // Shared description with different dispatcher/arg or flags MUST re-prompt.
  const sameDescA = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "My Tool", dispatcher: "exec", arg: "tool-a", submap: "", mouse: false }
  ]);
  const sameDescB = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "My Tool", dispatcher: "exec", arg: "tool-b", submap: "", mouse: false }
  ]);
  const sameDescRelease = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "My Tool", dispatcher: "exec", arg: "tool-a", release: true, submap: "", mouse: false }
  ]);
  const sameDescTwice = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "My Tool", dispatcher: "exec", arg: "tool-a", submap: "", mouse: false },
    { modmask: 64, key: "K", keycode: 0, description: "My Tool", dispatcher: "exec", arg: "tool-a", submap: "", mouse: false }
  ]);
  assert.equal(ShortcutHelper.isConflictConfirmed(sameDescB, sameDescA), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(sameDescRelease, sameDescA), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(sameDescTwice, sameDescA), false);

  // Distinct Lua `function:` bindings both show "Custom Hyprland binding", yet
  // differ in closure handle / arg and MUST re-prompt instead of matching labels.
  const fnA = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "", dispatcher: "function: 0x5583a001", arg: "11", submap: "", mouse: false }
  ]);
  const fnASame = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "", dispatcher: "function: 0x5583a001", arg: "11", submap: "", mouse: false }
  ]);
  const fnB = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "", dispatcher: "function: 0x5583b002", arg: "12", submap: "", mouse: false }
  ]);
  assert.equal(fnA.summary, "Custom Hyprland binding");
  assert.equal(fnB.summary, "Custom Hyprland binding");
  assert.equal(ShortcutHelper.isConflictConfirmed(fnASame, fnA), true);
  assert.equal(ShortcutHelper.isConflictConfirmed(fnB, fnA), false);

  // Ambiguous live bindings (missing dispatcher/arg, bare function:, HL.Dispatcher
  // without callback arg, or legacy label-only conflict objects) MUST always re-prompt.
  const emptyDisp = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Mystery", dispatcher: "", arg: "", submap: "", mouse: false }
  ]);
  const bareFn = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "", dispatcher: "function:", arg: "", submap: "", mouse: false }
  ]);
  const hlNoArg = mkConflict([
    { modmask: 64, key: "K", keycode: 0, description: "Opaque", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "", submap: "", mouse: false }
  ]);
  const labelOnly = { combo: "SUPER + K", sig: "64:K", actions: ["Keybindings"], summary: "Keybindings", isExternal: true };
  assert.equal(emptyDisp.ambiguous, true);
  assert.equal(bareFn.ambiguous, true);
  assert.equal(hlNoArg.ambiguous, true);
  assert.equal(ShortcutHelper.isConflictConfirmed(emptyDisp, emptyDisp), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(bareFn, bareFn), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(hlNoArg, hlNoArg), false);
  assert.equal(ShortcutHelper.isConflictConfirmed(labelOnly, labelOnly), false);

  // Own-chord ownership ambiguity: duplicate matching own descriptions or a foreign
  // concrete exec command sharing our label MUST NOT be silently skipped.
  const dupOwn = mkConflict([
    { modmask: 65, key: "SPACE", keycode: 0, description: "Toggle Bar", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "10", submap: "", mouse: false },
    { modmask: 65, key: "SPACE", keycode: 0, description: "Toggle Bar", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "99", submap: "", mouse: false }
  ], "SUPER + SHIFT + SPACE", {
    currentOwnCombo: "SUPER + SHIFT + SPACE",
    ownActionNames: ["Toggle Bar", "Toggle top bar"],
    ownCommand: "omarchy toggle bar"
  });
  assert.ok(dupOwn);
  assert.equal(dupOwn.ambiguous, true);

  const foreignSameLabel = mkConflict([
    { modmask: 65, key: "SPACE", keycode: 0, description: "Toggle Bar", dispatcher: "exec", arg: "other-bar-toggle", submap: "", mouse: false }
  ], "SUPER + SHIFT + SPACE", {
    currentOwnCombo: "SUPER + SHIFT + SPACE",
    ownActionNames: ["Toggle Bar", "Toggle top bar"],
    ownCommand: "omarchy toggle bar"
  });
  assert.ok(foreignSameLabel);
  assert.equal(foreignSameLabel.isExternal, true);
});

test("desktop apps grid toggle shortcut coexists cleanly and deduplicates with global, search, and island bindings", () => {
  const initial = 'o.bind("SUPER + Q", "Browser", "brave")\n';
  const s1 = ShortcutHelper.applyToggleBinding(initial, "SUPER + SHIFT + SPACE");
  const s2 = ShortcutHelper.applySearchToggleBinding(s1.content, "SUPER + SHIFT + SLASH");
  const s3 = ShortcutHelper.applyDesktopAppsToggleBinding(s2.content, "SUPER + CTRL + G");
  assert.equal(s3.ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(s3.content), "SUPER + SHIFT + SPACE");
  assert.equal(ShortcutHelper.detectSearchBinding(s3.content), "SUPER + SHIFT + SLASH");
  assert.equal(ShortcutHelper.detectDesktopAppsBinding(s3.content), "SUPER + CTRL + G");
  assert.match(s3.content, /o\.bind\("SUPER \+ CTRL \+ G", "Toggle App Grid", "omarchy-shell io\.github\.kevixx\.who-let-the-dock-bar toggleDesktopApps"\)/);

  // Assigning search's combo to desktopApps deduplicates search cleanly.
  const s4 = ShortcutHelper.applyDesktopAppsToggleBinding(s3.content, "SHIFT + SUPER + SLASH");
  assert.equal(s4.ok, true);
  assert.equal(ShortcutHelper.detectSearchBinding(s4.content), "");
  assert.equal(ShortcutHelper.detectDesktopAppsBinding(s4.content), "SHIFT + SUPER + SLASH");

  // Reclaiming it on search clears desktopApps while keeping global intact.
  const s5 = ShortcutHelper.applySearchToggleBinding(s4.content, "SUPER + SHIFT + SLASH");
  assert.equal(s5.ok, true);
  assert.equal(ShortcutHelper.detectDesktopAppsBinding(s5.content), "");
  assert.equal(ShortcutHelper.detectSearchBinding(s5.content), "SUPER + SHIFT + SLASH");
  assert.equal(ShortcutHelper.detectToggleBinding(s5.content), "SUPER + SHIFT + SPACE");

  // Removing desktopApps binding leaves global and search untouched.
  const s6 = ShortcutHelper.applyDesktopAppsToggleBinding(s5.content, "SUPER + CTRL + G");
  const s7 = ShortcutHelper.removeDesktopAppsToggleBinding(s6.content);
  assert.equal(s7.ok, true);
  assert.equal(ShortcutHelper.detectDesktopAppsBinding(s7.content), "");
  assert.equal(ShortcutHelper.detectSearchBinding(s7.content), "SUPER + SHIFT + SLASH");
  assert.equal(ShortcutHelper.detectToggleBinding(s7.content), "SUPER + SHIFT + SPACE");
});

test("inspectManagedBlock and repairManagedBlock detect and safely heal typos in bindings.lua without touching personal lines", () => {
  const personalPrefix = [
    '-- Personal comment mentioning who-let-the-dock-bar plugin',
    'o.bind("SUPER + Q", "Browser", "/usr/bin/brave")',
    'o.bind("SUPER + E", "Terminal", "/usr/bin/kitty")'
  ].join("\n") + "\n";

  // 1. Clean file with no block (and an unrelated prose comment mentioning the plugin) is healthy.
  const noBlock = ShortcutHelper.inspectManagedBlock(personalPrefix);
  assert.equal(noBlock.ok, true);
  assert.equal(noBlock.status, "none");
  assert.equal(noBlock.hasBlock, false);
  assert.deepEqual(noBlock.issues, []);

  // 2. Clean managed block produced by apply* helpers inspects as completely healthy.
  const applied1 = ShortcutHelper.applyToggleBinding(personalPrefix, "SUPER + ALT + SPACE");
  const applied2 = ShortcutHelper.applySearchToggleBinding(applied1.content, "SUPER + SHIFT + SLASH");
  const cleanInsp = ShortcutHelper.inspectManagedBlock(applied2.content);
  assert.equal(cleanInsp.ok, true);
  assert.equal(cleanInsp.status, "ok");
  assert.equal(cleanInsp.hasBlock, true);
  assert.equal(cleanInsp.validCount, 2);
  assert.deepEqual(cleanInsp.issues, []);
  const savedGoodState = cleanInsp.validEntries;

  // 3. Typo inside the managed block (typo'd command, typo'd hl.unbin, missing quote/paren, invalid mod).
  const withTypos = [
    personalPrefix.trimEnd(),
    "",
    "-- who-let-the-dock-bar:start",
    'hl.unbin("SUPER + ALT + SPACE")',
    'o.bind("SUPER + ALT + SPACE", "Toggle Bar", "omarchy togle bar")',
    'hl.unbind("SUPER + SHIFT + SLASH")',
    'o.bind("SUPER + SHIFT + SLASH", "Search Bar", "omarchy-shell io.github.kevixx.who-let-the-dock-bar search")',
    'o.bind("SUPR + B", "Bad Mod", "omarchy toggle bar")',
    "-- who-let-the-dock-bar:end",
    ""
  ].join("\n");

  const typoInsp = ShortcutHelper.inspectManagedBlock(withTypos);
  assert.equal(typoInsp.ok, false);
  assert.equal(typoInsp.status, "malformed_lines");
  assert.equal(typoInsp.canRepair, true);
  assert.equal(typoInsp.validCount, 1);
  assert.ok(typoInsp.issues.some((i) => i.reason === "unrecognized_line"));
  assert.ok(typoInsp.issues.some((i) => i.reason === "unknown_command"));
  assert.ok(typoInsp.issues.some((i) => i.reason === "invalid_combo"));

  // Default repair keeps surviving valid bindings and strips malformed lines; personal bindings stay intact.
  const repaired = ShortcutHelper.repairManagedBlock(withTypos);
  assert.equal(repaired.ok, true);
  assert.equal(repaired.changed, true);
  assert.equal(repaired.restoredCount, 1);
  assert.equal(ShortcutHelper.inspectManagedBlock(repaired.content).ok, true);
  assert.equal(ShortcutHelper.detectSearchBinding(repaired.content), "SUPER + SHIFT + SLASH");
  assert.equal(ShortcutHelper.detectToggleBinding(repaired.content), "");
  assert.ok(repaired.content.includes('o.bind("SUPER + Q", "Browser", "/usr/bin/brave")'));
  assert.ok(repaired.content.includes('o.bind("SUPER + E", "Terminal", "/usr/bin/kitty")'));

  // Repair with lastGoodState restores both Toggle Bar and Search Bar cleanly.
  const restored = ShortcutHelper.repairManagedBlock(withTypos, savedGoodState);
  assert.equal(restored.ok, true);
  assert.equal(restored.restoredCount, 2);
  assert.equal(ShortcutHelper.inspectManagedBlock(restored.content).ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(restored.content), "SUPER + ALT + SPACE");
  assert.equal(ShortcutHelper.detectSearchBinding(restored.content), "SUPER + SHIFT + SLASH");

  // 4. Orphan hl.unbind / missing hl.unbind mismatch inside the block is caught and repaired.
  const mismatchedUnbind = [
    personalPrefix.trimEnd(),
    "",
    "-- who-let-the-dock-bar:start",
    'hl.unbind("SUPER + ALT + SPACE")',
    'o.bind("SUPER + ALT + B", "Toggle Bar", "omarchy toggle bar")',
    "-- who-let-the-dock-bar:end",
    ""
  ].join("\n");
  const mismatchInsp = ShortcutHelper.inspectManagedBlock(mismatchedUnbind);
  assert.equal(mismatchInsp.ok, false);
  assert.equal(mismatchInsp.status, "malformed_lines");
  assert.ok(mismatchInsp.issues.some((i) => i.reason === "orphan_unbind"));
  assert.ok(mismatchInsp.issues.some((i) => i.reason === "missing_unbind"));
  const fixedMismatch = ShortcutHelper.repairManagedBlock(mismatchedUnbind);
  assert.equal(fixedMismatch.ok, true);
  assert.equal(ShortcutHelper.inspectManagedBlock(fixedMismatch.content).ok, true);
  assert.match(fixedMismatch.content, /hl\.unbind\("SUPER \+ ALT \+ B"\)\no\.bind\("SUPER \+ ALT \+ B"/);

  // 5. Typo'd paired markers (-- who-let-the-dock-bar:strt ... :endd) refuse duplicate appends
  // on normal apply AND can be cleanly repaired in place.
  const typoMarkers = [
    personalPrefix.trimEnd(),
    "",
    "-- who-let-the-dock-bar:strt",
    'hl.unbind("SUPER + ALT + SPACE")',
    'o.bind("SUPER + ALT + SPACE", "Toggle Bar", "omarchy toggle bar")',
    "-- who-let-the-dock-bar:endd",
    ""
  ].join("\n");
  const blockedApply = ShortcutHelper.applySearchToggleBinding(typoMarkers, "SUPER + SHIFT + SLASH");
  assert.equal(blockedApply.ok, false);
  assert.equal(blockedApply.error, "ambiguous_markers");

  const markerInsp = ShortcutHelper.inspectManagedBlock(typoMarkers);
  assert.equal(markerInsp.ok, false);
  assert.equal(markerInsp.status, "broken_markers");
  assert.equal(markerInsp.canRepair, true);
  assert.equal(markerInsp.validCount, 1);
  const fixedMarkers = ShortcutHelper.repairManagedBlock(typoMarkers);
  assert.equal(fixedMarkers.ok, true);
  assert.equal(ShortcutHelper.inspectManagedBlock(fixedMarkers.content).ok, true);
  assert.equal(ShortcutHelper.detectToggleBinding(fixedMarkers.content), "SUPER + ALT + SPACE");

  // 6. Unpaired single :start marker with personal lines after it MUST NOT auto-repair/delete.
  const unclosed = [
    personalPrefix.trimEnd(),
    "-- who-let-the-dock-bar:start",
    'o.bind("SUPER + T", "Personal App", "my-app")',
    ""
  ].join("\n");
  const unclosedInsp = ShortcutHelper.inspectManagedBlock(unclosed);
  assert.equal(unclosedInsp.ok, false);
  assert.equal(unclosedInsp.status, "broken_markers");
  assert.equal(unclosedInsp.canRepair, false);
  const refusedRepair = ShortcutHelper.repairManagedBlock(unclosed);
  assert.equal(refusedRepair.ok, false);
  assert.equal(refusedRepair.error, "ambiguous_markers");
  assert.equal(refusedRepair.content, unclosed);
});

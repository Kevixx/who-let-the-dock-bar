import test from "node:test";
import assert from "node:assert/strict";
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
  const s5 = ShortcutHelper.applySearchToggleBinding(s4.content, "ALT + SPACE");
  const s6 = ShortcutHelper.removeSearchToggleBinding(s5.content);
  assert.equal(s6.ok, true);
  assert.equal(ShortcutHelper.detectSearchBinding(s6.content), "");
  assert.equal(ShortcutHelper.detectToggleBinding(s6.content), "SUPER + SHIFT + SPACE");
});

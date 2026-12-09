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

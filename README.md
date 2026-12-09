# Customize Navigation Bar
A floating pill status bar for **Omarchy 4.5 / 4.6+** with a merged app dock, smooth slide up/down show & hide animations, live visual customization, and built-in toggle shortcut setup — all running natively inside `omarchy-shell` (no second Quickshell process).

- **Plugin ID:** `io.github.kevixx.who-let-the-dock-bar`
- **Repository:** <https://github.com/kevixx/who-let-the-dock-bar>

## Features

- **Merged Bar + App Dock (all in one plugin):** Pinned and running apps are built directly into the bar (no separate dock plugin needed), synced with Omarchy's native `dock.pinned` list (`omarchy dock pin` / `unpin`) and right-click app menus (New Window, Keep/Remove from Dock, Reorder, Quit). Includes a one-click **Dock Merged / Dock Unmerged** toggle button at the top of the Settings panel that merges/unmerges the dock and optionally toggles Omarchy's standalone floating dock in sync.
- **Floating Pill Styling:** Centered floating bar that adapts smoothly to your active Omarchy theme and bar background (`none` transparent, `glassy`, or `opaque`).
- **Live Visual Customization Panel:** Adjust settings with immediate live preview (no restart needed):
  - **Height** (`24–56 px`)
  - **Length Mode** (`Auto Fit`, `Custom %`, or `Full Width`)
  - **Edge Offset** (`0–32 px` floating gap from screen edge)
  - **Corner Radius** (`Pill`, `Custom px`, or `Sharp`)
  - **Section Gap & End Padding**
  - **Overlay vs. Exclusive Zone** (let windows extend behind the pill or reserve bar space)
  - **Dock Placement** (`Left`, `Center L`, `Center R`, or `Right`), icon scale, running apps toggle, and separator line
- **Three Show / Hide Modes + Slide Animation:**
  - **Shortcut Toggle:** Manually show/hide with your keyboard shortcut.
  - **Hover + Timer:** Keep the bar hidden until your pointer touches the screen edge, then auto-hide after a configurable delay (`0.5–15s`) once the pointer leaves.
  - **Shortcut + Timer (No Hover):** Summon the bar only with your shortcut (no hover reveal), then auto-hide cleanly after the timer ends.
  - Smoothly slides the bar down/up (or left/right on vertical bars) with optional opacity fade, respecting `omarchy toggle animations`.
- **Show / Hide Shortcut Setup:** Detects your current `omarchy toggle bar` shortcut in `~/.config/hypr/bindings.lua` and lets you pick a preset, click **Record**, or type a custom combo and apply it live.
- **Horizontal & Vertical Support:** Works on top, bottom, left, and right bar edges across multi-monitor setups.

## Dependencies

- Omarchy `4.5` / `4.6+` (`omarchy-shell` / Quickshell, Hyprland)
- No extra system packages, daemons, or external binaries required.

## Install

### Via Omarchy CLI (recommended)

```bash
omarchy plugin add https://github.com/kevixx/who-let-the-dock-bar --enable
```

If you want to hide the standalone Omarchy dock now that it is merged into the bar:

```bash
omarchy dock visibility off
```

### Manual install

```bash
git clone https://github.com/kevixx/who-let-the-dock-bar.git \
  ~/.config/omarchy/plugins/io.github.kevixx.who-let-the-dock-bar
omarchy-shell shell rescanPlugins
omarchy bar use io.github.kevixx.who-let-the-dock-bar
```

## Usage

### Opening the Customization Panel

Open the live Settings panel in any of three ways:

1. Click the **sliders icon** (`󰘮`) at the end of the bar.
2. **Right-click empty space** anywhere on the bar.
3. Run via IPC (or bind to a hotkey):
   ```bash
   omarchy-shell shell toggle io.github.kevixx.who-let-the-dock-bar
   ```

### Bar Gestures & Layout

- **Drag empty bar space** to move the bar between top, bottom, left, and right edges.
- **Double-click empty bar space** to cycle background style (`none` → `glassy` → `opaque`).
- **Left-click an app icon** to launch or focus/cycle its windows (restores minimized windows automatically).
- **Middle-click an app icon** to launch a new window.
- **Right-click an app icon** to pin/unpin, reorder, open a new window, or quit.

### Show / Hide Shortcut

Open the Settings panel, scroll to **Show / Hide Shortcut**, pick a preset (such as `SUPER + ALT + SPACE` or `SUPER + SHIFT + B`) or enter your own combo, and click **Apply Shortcut**. This writes a clean managed block to `~/.config/hypr/bindings.lua` and reloads Hyprland:

```lua
-- who-let-the-dock-bar:start
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + ALT + SPACE", "Toggle Bar", "omarchy toggle bar")
-- who-let-the-dock-bar:end
```

### Configuration File

All customization options are stored in `~/.config/omarchy/who-let-the-dock-bar.json` and hot-reload on save:

```json
{
  "version": 1,
  "visibilityMode": "manual",
  "autoHideDelay": 2.0,
  "height": 34,
  "lengthMode": "auto",
  "lengthPercent": 85,
  "offset": 4,
  "cornerMode": "pill",
  "cornerRadius": 12,
  "sectionGap": 10,
  "endPadding": 8,
  "reserveSpace": false,
  "showSettingsButton": true,
  "slideAnimation": true,
  "slideDuration": 200,
  "fadeOnHide": true,
  "dockEnabled": true,
  "dockSection": "left",
  "dockIconScale": 0.62,
  "dockShowRunning": true,
  "dockShowDivider": true,
  "syncStandaloneDock": true
}
```

## Removal

Return to the built-in Omarchy bar and remove the plugin:

```bash
omarchy bar reset
omarchy plugin remove io.github.kevixx.who-let-the-dock-bar
```

Optional cleanup:

- Re-enable the stock dock if you hid it: `omarchy dock visibility first-app`
- Remove your saved settings file: `rm -f ~/.config/omarchy/who-let-the-dock-bar.json`
- If you applied a managed shortcut, remove the `-- who-let-the-dock-bar:start` … `-- who-let-the-dock-bar:end` block from `~/.config/hypr/bindings.lua`.

## License

[MIT](LICENSE)

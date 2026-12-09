# Customize Nav Bar
A floating pill status bar for **Omarchy 4.5 / 4.6+** with a merged app dock, smooth slide up/down show & hide animations, live visual customization, and built-in toggle shortcut setup — all running natively inside `omarchy-shell` (no second Quickshell process).

- **Plugin ID:** `io.github.kevixx.who-let-the-dock-bar`
- **Repository:** <https://github.com/kevixx/who-let-the-dock-bar>

## Features

- **Merged Bar + App Dock (all in one plugin):** Pinned and running apps plus Omarchy's Apps grid button are built directly into the bar (no separate dock plugin needed), synced with Omarchy's native `dock.pinned` list (`omarchy dock pin` / `unpin`) and right-click app menus (New Window, Keep/Remove from Dock, Reorder, Quit). Toggling **Merge App Dock into Bar** in the Settings panel automatically hides Omarchy's standalone floating dock when merged and restores it when unmerged.
- **Floating Pill Styling:** Centered floating bar that adapts smoothly to your active Omarchy theme and bar background (`none` transparent, `glassy`, or `opaque`).
- **Live Visual Customization Panel:** Adjust settings with immediate live preview (no restart needed):
  - **Height** (`24–56 px`)
  - **Length Mode** (`Auto Fit` or `Custom %` up to `100%` full width) and **Bar Alignment** (`Left`, `Center`, or `Right` horizontally; `Top`, `Center`, or `Bottom` vertically)
  - **Edge Offset** (independent `0–48 px` **Top**, **Bottom**, **Left**, and **Right** margins)
  - **Corner Radius** (`0–28 px`, default `28 px` full pill) with independent **Top Left**, **Top Right**, **Bottom Left**, and **Bottom Right** toggles
  - **Background Opacity** (`Auto` following your Omarchy Clear/Glassy/Opaque style, or custom `0–100%` without dimming bar icons/text)
  - **Section Gap & End Padding**
  - **Overlay vs. Exclusive Zone** (let windows extend behind the pill or reserve bar space)
  - **Dock Placement** (`Left`, `Center L`, `Center R`, or `Right`), icon scale, running apps toggle, and Apps button toggle
- **Three Show / Hide Modes + Slide Animation:**
  - **Shortcut Toggle:** Manually show/hide with your keyboard shortcut.
  - **Hover + Timer:** Keep the bar hidden until your pointer touches the screen edge, then auto-hide after a configurable delay (`0.5–15s`) once the pointer leaves.
  - **Shortcut + Timer (No Hover):** Summon the bar only with your shortcut (never reveals on hover); stays visible while you hover or interact with it, then auto-hides cleanly once the pointer leaves and the timer ends.
  - Smoothly slides the bar in your chosen direction (**Auto**, **Up**, **Down**, **Left**, or **Right**) with optional opacity fade, respecting `omarchy toggle animations`.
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

On first load, the draggable **Nav Bar** settings icon (`󰘮`) is placed in the right section of your bar so you can drag it anywhere between navbar icons, move it into the tray drawer, drag it off the bar, or toggle it back on from the Settings panel.

**Merge App Dock into Bar** is off by default so your standalone Omarchy dock stays untouched until you turn it on in the Settings panel (toggling it automatically hides the standalone dock when merged and restores it when unmerged).

### Local install (from a downloaded copy)

Download and place this repository at `~/.config/omarchy/plugins/io.github.kevixx.who-let-the-dock-bar`, then register and activate it:

```bash
omarchy-shell shell rescanPlugins
omarchy bar use io.github.kevixx.who-let-the-dock-bar
```

## Usage

### Opening the Customization Panel

Open the live Settings panel in any of three ways:

1. Click the draggable **Nav Bar** sliders icon (`󰘮`) wherever you placed it on the bar (or drag it between other navbar icons, into the tray, or off the bar).
2. **Right-click empty space** anywhere on the bar.
3. Run via IPC (or bind to a hotkey):
   ```bash
   omarchy-shell shell toggle io.github.kevixx.who-let-the-dock-bar
   ```

### Bar Gestures & Layout

- **Drag empty bar space** to move the bar between top, bottom, left, and right edges.
- **Double-click empty bar space** to cycle background style (`none` → `glassy` → `opaque`).
- **Left-click an app icon** to launch or focus/cycle its windows (restores minimized windows automatically).
- **Drag an app icon along the dock** to reorder pinned apps (dragging an unpinned running app pins it in place).
- **Scroll overflowing dock apps** without changing bar height: when many apps are pinned or open, clipped edges softly fade out instead of cutting off sharply, and hovering the dock lets you scroll with the mouse wheel/touchpad or drag the sleek hover scrollbar (the 3×3 Apps button stays pinned in place).
- **Drag an app from the bar's Apps grid** (click the 3×3 Apps button in the bar, or run `omarchy-shell io.github.kevixx.who-let-the-dock-bar apps`) straight onto the bar to pin it at that exact slot. *(Note: Omarchy's built-in `omarchy.dock apps` grid is owned by the standalone dock service and only accepts drops on the standalone dock.)*
- **Middle-click an app icon** to launch a new window.
- **Right-click an app icon** to pin/unpin, reorder, open a new window, or quit.

### Show / Hide Shortcut

The default shortcut is `SUPER + SHIFT + SPACE` (Omarchy's built-in toggle-bar binding). To customize it, open the Settings panel, scroll to **Show / Hide Shortcut**, pick a preset (such as `SUPER + SHIFT + SPACE` or `SUPER + SHIFT + B`) or enter your own combo, and click **Apply Shortcut**. This writes a clean managed block to `~/.config/hypr/bindings.lua` and reloads Hyprland:

```lua
-- who-let-the-dock-bar:start
hl.unbind("SUPER + SHIFT + SPACE")
o.bind("SUPER + SHIFT + SPACE", "Toggle Bar", "omarchy toggle bar")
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
  "barAlignment": "center",
  "offset": 4,
  "offsetTop": 4,
  "offsetRight": 4,
  "offsetBottom": 4,
  "offsetLeft": 4,
  "cornerRadius": 28,
  "cornerTopLeft": true,
  "cornerTopRight": true,
  "cornerBottomLeft": true,
  "cornerBottomRight": true,
  "backgroundOpacity": -1,
  "sectionGap": 10,
  "endPadding": 8,
  "reserveSpace": false,
  "slideAnimation": true,
  "slideDirection": "auto",
  "slideDuration": 200,
  "fadeOnHide": true,
  "dockEnabled": false,
  "dockSection": "left",
  "dockIconScale": 0.62,
  "dockShowRunning": true,
  "dockShowAppsButton": true,
  "standaloneDockVisibility": "first-app"
}
```

## Project Structure & Testing

```text
├── Bar.qml, SettingsPanel.qml, BarWidget.qml   # Omarchy plugin entry points
├── components/                                  # Reusable QML UI (DockStrip, BarAppGrid)
├── lib/                                         # Pure JS logic (ConfigStore, BarModel, DockLogic, AppSearch, ShortcutHelper)
├── i18n/                                        # Translation catalogs
├── tests/                                       # Unit, offscreen Qt 6 QML & Omarchy compatibility tests
├── AGENTS.md                                    # Engineering guide, SOLID rules & upgrade playbook
└── manifest.json                                # Omarchy plugin manifest (schemaVersion: 1)
```

Run the full local test suite (pure JS unit tests, offscreen Qt 6 QML checks, Omarchy update API parity & security baseline audit, `omarchy plugin validate`, and `qmllint`):

```bash
./tests/run.sh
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

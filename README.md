# My Nav Bar
A deeply customizable floating status bar for **Omarchy 4.5 / 4.6+** with split **Bar Islands**, resolution-relative percentage geometry (`0.00` precision), custom icon/text & background colors, local background images with image-only opacity, 5 border styles, directional show & hide slide animations, an optional merged app dock, and built-in toggle shortcut setup — all running natively inside `omarchy-shell` (no second Quickshell process).

- **Plugin ID:** `io.github.kevixx.who-let-the-dock-bar`
- **Repository:** <https://github.com/kevixx/who-let-the-dock-bar>

## Features

- **Bar Islands / Split Bar:** Click **+ New Island** in Settings to spawn independent floating bar groups anywhere on screen — drag any widget directly between islands on screen (or toggle widgets and the merged App Dock per island in Settings). Every island can live on its own screen edge (`Top`, `Bottom`, `Left`, or `Right`, mixing horizontal and vertical bars on the same monitor), free-drag to custom offsets with magnetic edge/center snaps, inherit global styles or define sparse per-island overrides (colors, background images, borders, corners, height, animations) with **Reset Style** / **Copy Main**, and use either synced visibility or an independent visibility mode (`Always`, `Shortcut`, `Hover`, or `Timed`).
- **Merged Bar + App Dock (all in one plugin):** Pinned and running apps plus Omarchy's Apps grid button are built directly into the bar (no separate dock plugin needed), synced with Omarchy's native `dock.pinned` list (`omarchy dock pin` / `unpin`) and right-click app menus (New Window, Keep/Remove from Dock, Reorder, Quit). Toggling **Merge App Dock into Bar** in the Settings panel automatically hides Omarchy's standalone floating dock when merged and restores it when unmerged.
- **Floating Pill Styling, Colors, Images & Borders:** Adapt smoothly to your active Omarchy theme (`none` transparent, `glassy`, or `opaque`), or customize icon/text colors, bar background colors, clipped local background images (with independent image-only opacity), and `Solid`, `Dashed`, `Dotted`, `Double`, or `Glow` borders across any combination of the 4 corners.
- **Live Visual Customization Panel:** Adjust settings with immediate live preview (no restart needed) — every numeric control supports two-decimal (`0.00`) precision, and clicking any value badge lets you type an exact value directly:
  - **Height** (`1.50–15.00%` slider, `0.00–40.00%` typed, scaling proportionally to each monitor's size)
  - **Length Mode** (`Auto Fit` or `Custom %` from `0.00–100.00%`) and **Bar Alignment** (`Left`, `Center`, or `Right` horizontally; `Top`, `Center`, or `Bottom` vertically)
  - **Edge Offset** (independent **Top**, **Bottom**, **Left**, and **Right** screen-percentage margins from `0.00–100.00%`)
  - **Corner Radius** (master `0.00–100.00%` slider plus independent per-corner `0.00–100.00%` sliders and 3-state toggles for **Top Left**, **Top Right**, **Bottom Left**, and **Bottom Right** — mix `In` inner radius, `Out` concave outer flare, and `Straight` 90° corners at any angle/curve size across background color, image, and all 5 border styles)
  - **Section Gap & End Padding** (relative `%` of bar thickness: `0.00–500.00%` gap, `0.00–400.00%` end padding)
  - **Icon & Text Color** (theme default, active accent, vibrant presets, `#RRGGBB` input, or live 2D HSV picker to recolor bar icons, workspaces, clock, and widgets to any color)
  - **Background Color & Opacity** (theme default, accent & preset swatches, `#RRGGBB` input, live 2D HSV picker, and `Auto` or custom `0.00–100.00%` opacity with automatic foreground contrast fallback)
  - **Background Image, Fit Modes & Image-Only Opacity** (pick a local PNG/JPG/WebP/SVG via the desktop file chooser or enter a local path, clipped to the pill's 4-corner radii; choose from **Fill**, **Fit Height**, **Fit Width**, **Stretch**, **Repeat**, or **Screen Cut** — which maps one image across the entire screen so every island reveals the exact slice behind its position — with a dedicated `0.00–100.00%` opacity slider that dims only the background image without affecting bar icons or text)
  - **Bar Border** (**Style**: `None`, `Solid`, `Dashed`, `Dotted`, `Double`, or `Glow`; **Border Color** with swatches, `#RRGGBB`, and 2D HSV picker; **Border Width** as `0.00–100.00%` of bar thickness; and isolated **Border Opacity** `0.00–100.00%` honoring all 4 independent corners)
  - **Overlay vs. Exclusive Zone** (let windows extend behind the pill or reserve bar space)
  - **Dock Placement** (`Left`, `Center L`, `Center R`, or `Right`), **App Icon Size** (`0.00–100.00%` of bar thickness), **App Icon Gap** (`0.00–200.00%` of icon size), running apps toggle, and Apps button toggle
- **Three Show / Hide Modes + Slide Animation:**
  - **Shortcut Toggle:** Manually show/hide with your keyboard shortcut.
  - **Hover + Timer:** Keep the bar hidden until your pointer touches the screen edge, then auto-hide after a configurable delay (`0.00–300.00 s`) once the pointer leaves.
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

- **Drag empty space on any island** to freely reposition that island anywhere on screen — live magnetic guides snap cleanly to screen edges and centers, pulling close to the perpendicular screen edges flips between horizontal and vertical orientation, and dropping writes the exact `barAlignment` and percentage edge offsets directly into that island's settings.
- **Drag any widget across islands** to move clocks, workspaces, system tray, audio, or third-party widgets from Main onto any extra island (or back to Main), and **right-click empty space on any island** to open Settings directly focused on that island.
- **Double-click empty bar space** to cycle background style (`none` → `glassy` → `opaque`).
- **Left-click an app icon** to launch or focus/cycle its windows (restores minimized windows automatically).
- **Drag an app icon along the dock** to reorder pinned apps (dragging an unpinned running app pins it in place).
- **Scroll overflowing dock apps** without changing bar height: when many apps are pinned or open, clipped edges softly fade out instead of cutting off sharply, and hovering the dock lets you scroll with the mouse wheel/touchpad or drag the sleek hover scrollbar (the 3×3 Apps button stays pinned in place).
- **Drag an app from the bar's Apps grid** (click the 3×3 Apps button in the bar, or run `omarchy-shell io.github.kevixx.who-let-the-dock-bar apps`) straight onto the bar to pin it at that exact slot. *(Note: Omarchy's built-in `omarchy.dock apps` grid is owned by the standalone dock service and only accepts drops on the standalone dock.)*
- **Middle-click an app icon** to launch a new window.
- **Right-click an app icon** to pin/unpin, reorder, open a new window, or quit.

### Show / Hide Shortcut

The default global shortcut is `SUPER + SHIFT + SPACE` (Omarchy's built-in toggle-bar binding). Under **All Islands**, you can change the global toggle shortcut; selecting any individual island (**Main**, **Island 2**, etc.) lets you record or pick a **dedicated per-island shortcut** (or click **Clear** to fall back to the global shortcut). All bindings live inside a single managed block in `~/.config/hypr/bindings.lua` and reload Hyprland live:

```lua
-- who-let-the-dock-bar:start
hl.unbind("SUPER + SHIFT + SPACE")
o.bind("SUPER + SHIFT + SPACE", "Toggle Bar", "omarchy toggle bar")
hl.unbind("SUPER + ALT + 2")
o.bind("SUPER + ALT + 2", "Toggle Island 2", "omarchy-shell io.github.kevixx.who-let-the-dock-bar toggleIsland island-2")
-- who-let-the-dock-bar:end
```

### Configuration File

All customization options are stored in `~/.config/omarchy/who-let-the-dock-bar.json` and hot-reload on save:

```json
{
  "version": 2,
  "visibilityMode": "manual",
  "autoHideDelay": 2.0,
  "heightPercent": 3.2,
  "lengthMode": "auto",
  "lengthPercent": 85,
  "barAlignment": "center",
  "offsetTopPercent": 0.4,
  "offsetRightPercent": 0.2,
  "offsetBottomPercent": 0.4,
  "offsetLeftPercent": 0.2,
  "cornerRadiusPercent": 100,
  "cornerTopLeft": "in",
  "cornerTopRight": "in",
  "cornerBottomLeft": "in",
  "cornerBottomRight": "in",
  "cornerTopLeftRadiusPercent": 100,
  "cornerTopRightRadiusPercent": 100,
  "cornerBottomLeftRadiusPercent": 100,
  "cornerBottomRightRadiusPercent": 100,
  "backgroundColor": "",
  "backgroundOpacity": -1,
  "iconColor": "",
  "backgroundImage": "",
  "backgroundImageOpacity": 100,
  "borderStyle": "none",
  "borderColor": "",
  "borderOpacity": 100,
  "borderWidthPercent": 5.0,
  "sectionGapPercent": 30,
  "endPaddingPercent": 24,
  "reserveSpace": false,
  "slideAnimation": true,
  "slideDirection": "auto",
  "slideDuration": 200,
  "fadeOnHide": true,
  "dockEnabled": false,
  "dockSection": "left",
  "dockIconScale": 0.62,
  "dockIconGapPercent": 35,
  "dockShowRunning": true,
  "dockShowAppsButton": true,
  "standaloneDockVisibility": "first-app"
}
```

## Project Structure & Testing

```text
├── Bar.qml, SettingsPanel.qml, BarWidget.qml   # Omarchy plugin entry points
├── components/                                  # Reusable QML UI (DockStrip, BarAppGrid, ColorPickerField, BarBorderOverlay)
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

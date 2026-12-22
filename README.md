# Omarchy Desktop Studio

An all-in-one desktop bar, launcher, and wallpaper home-screen customization studio for **Omarchy 4.5 / 4.6+**: split multi-display **Bar Islands**, resolution-relative percentage geometry (`0.00` precision), custom icon/text typography & colors, clipped local background images with 6 fit modes, 5 border styles, optional **Merged App Dock**, a unified **Multifunctional Search Launcher** (apps, Omarchy settings, live math, terminal commands & default-browser web search — summonable from the bar, the wallpaper app grid, or a shortcut), and a phone-style **Wallpaper App Screen** — all running natively inside `omarchy-shell` (no second Quickshell process).

- **Plugin ID:** `io.github.kevixx.who-let-the-dock-bar`
- **Repository:** <https://github.com/kevixx/who-let-the-dock-bar>

## Features

- **Bar Islands / Split Bar & Multi-Display Targeting:** Click **+ New Island** in Settings to spawn independent floating bar groups anywhere on screen — drag any widget directly between islands on screen (or toggle widgets, the merged App Dock, and the Search button per island in Settings). Every island can live on its own screen edge (`Top`, `Bottom`, `Left`, or `Right`, mixing horizontal and vertical bars on the same monitor), target **All Displays**, **Main Display**, or specific monitors, free-drag to custom offsets with magnetic edge/center snaps, inherit global styles or define sparse per-island overrides with **Reset Style** / **Copy Style From**, reserve window space in any visibility mode, and use synced or per-island visibility (`Always`, `Shortcut`, `Hover`, or `Timed`) with dedicated per-island shortcuts.
- **Unified Multifunctional Search Launcher (Bar + Wallpaper Grid + Shortcut):** A single Alfred / Ulauncher-style overlay (`BarSearchOverlay`) that can be triggered from a compact search icon (`󰍉`) on Main or any Island, from an expanding floating search pill right above the Wallpaper App Grid, via a custom Hyprland shortcut, or via IPC (`omarchy-shell io.github.kevixx.who-let-the-dock-bar search`):
  - **Apps:** Fuzzy desktop application search and instant launch.
  - **Omarchy Settings & Menus:** Dynamically reads Omarchy's live `omarchy-menu.jsonc`, user extensions, and active language catalog — jump straight to any submenu or run safe settings directly via `omarchy-menu summon`.
  - **Quick Math Calculator:** Live expression evaluation (`25 * 48`, `15% of 240`, `sqrt(144) + 3`, `pi`, percentages) with one-keystroke clipboard copy.
  - **Default-Browser Web Search & Direct URLs:** Automatically uses your default browser's own configured search engine (Chromium/Brave/Chrome/Edge OpenSearch profile or Firefox/Zen native `--search`) and opens direct domains/URLs.
  - **Default Terminal Execution:** Prefix with `> cmd` or `$ cmd` (or press `Alt+Enter` on any query) to open your default terminal and run the command directly.
  - **Seamless Grid Pill Expansion & Type-to-Search:** When toggled on under **Search Bar**, clicking the centered search pill above the Wallpaper App Screen — or simply starting to type on the wallpaper app grid — expands the exact same multifunctional launcher downward right over the pill's coordinates with your text already entered.
- **Phone-Style Wallpaper App Screen:** Optional toggle in Settings renders all installed apps directly on your desktop wallpaper (`WlrLayer.Bottom`, cleanly behind open windows with `WlrKeyboardFocus.None`):
  - **Drag-to-Reorder Compact Grid:** Drag any app icon to reorder it smoothly (including holding near screen edges to turn pages or auto-scroll); custom order persists automatically and newly installed apps append alphabetically.
  - **Side (Pages) or Down (Scroll):** Choose horizontal phone-style pages (wheel/swipe/page dots/chevrons) or smooth vertical scrolling with a centered grid and an auto-hiding, draggable right-edge scrollbar (hidden at rest, fades in on scroll or edge hover).
  - **Native Omarchy Right-Click App Menu:** Right-click any app icon on the wallpaper for **Open**, **Keep in Dock** / **Remove from Dock** (synced with the merged dock and `shell.json`), and **Uninstall** (with confirmation dialog).
  - **3 Icon Tile Styles & Full Layout Controls:** Pick **Clean**, **Glassy**, or **Icon Only**, choose displays (`All Displays`, `Main Display`, or specific monitors), and tune **Columns**, **Rows**, **Icon Size (%)**, **App Focus Box Margin (%)**, and independent **Top / Bottom / Left / Right** screen margins.
- **Merged Bar + App Dock (all in one plugin):** Pinned and running apps plus Omarchy's Apps grid button are built directly into the bar (no separate dock plugin needed), synced with Omarchy's native `dock.pinned` list (`omarchy dock pin` / `unpin`) and right-click app menus (New Window, Keep/Remove from Dock, Reorder, Quit). Toggling **Merge App Dock into Bar** in the Settings panel automatically hides Omarchy's standalone floating dock when merged and restores your previous standalone dock mode when unmerged or switching away (while preserving an explicit user `"off"` setting).
- **Floating Pill Styling, Typography, Colors, Images & Borders:** Follows Omarchy's native Bar Background setting (`none` transparent, `glassy`, or `opaque`), and lets you customize icon/text colors, **Text Weight** & **Text Shadow**, bar background colors, clipped local background images (with independent image-only opacity), and `Solid`, `Dashed`, `Dotted`, `Double`, or `Glow` borders across any combination of the 4 corners.
- **Live Visual Customization Panel (with Interactive Side Scrollbar):** Adjust settings with immediate live preview (no restart needed) — every numeric control supports two-decimal (`0.00`) precision, and clicking any value badge lets you type an exact value directly:
  - **Height** (`1.50–15.00%` slider, `0.00–40.00%` typed, scaling proportionally to each monitor's size)
  - **Length Mode** (`Auto Fit` or `Custom %` from `0.00–100.00%`) and **Bar Alignment** (`Left`, `Center`, or `Right` horizontally; `Top`, `Center`, or `Bottom` vertically)
  - **Edge Offset** (independent **Top**, **Bottom**, **Left**, and **Right** screen-percentage margins from `0.00–100.00%`)
  - **Corner Radius** (master `0.00–100.00%` slider plus independent per-corner `0.00–100.00%` sliders and 3-state toggles for **Top Left**, **Top Right**, **Bottom Left**, and **Bottom Right** — mix `In` inner radius, `Out` concave outer flare, and `Straight` 90° corners at any curve size across background color, image, and all 5 border styles)
  - **Section Gap & End Padding** (relative `%` of bar thickness: `0.00–500.00%` gap, `0.00–400.00%` end padding)
  - **Icon & Text Color** (theme default, active accent, vibrant presets, `#RRGGBB` input, or live 2D HSV picker to recolor bar icons, workspaces, clock, and widgets to any color)
  - **Background Color & Opacity** (theme default, accent & preset swatches, `#RRGGBB` input, live 2D HSV picker, and `Auto` or custom `0.00–100.00%` opacity with automatic foreground contrast fallback)
  - **Background Image, Fit Modes & Image-Only Opacity** (pick a local PNG/JPG/WebP/SVG via the desktop file chooser or enter a local path, clipped to the pill's 4-corner radii; choose from **Fill**, **Fit Height**, **Fit Width**, **Stretch**, **Repeat**, or **Screen Cut** — which maps one image across the entire screen so every island reveals the exact slice behind its position — with a dedicated `0.00–100.00%` opacity slider that dims only the background image without affecting bar icons or text)
  - **Bar Border** (**Style**: `None`, `Solid`, `Dashed`, `Dotted`, `Double`, or `Glow`; **Border Color** with swatches, `#RRGGBB`, and 2D HSV picker; **Border Width** as `0.00–100.00%` of bar thickness; and isolated **Border Opacity** `0.00–100.00%` honoring all 4 independent corners)
  - **Reserve Window Space (Overlay vs. Exclusive Zone)** (let windows float behind the bar or push tiled windows aside whenever the island is visible across `Always`, `Shortcut`, `Hover`, and `Timed` modes)
  - **Dock Placement** (`Left`, `Center L`, `Center R`, or `Right`), **App Icon Size** (`0.00–100.00%` of bar thickness), **App Icon Gap** (`0.00–200.00%` of icon size), running apps toggle, and Apps button toggle
- **Four Show / Hide Modes + Custom-Direction Slide Animation:**
  - **Always Visible:** Keeps the bar or island on screen continuously, ignoring shortcuts and timers.
  - **Shortcut Toggle:** Manually show/hide with your keyboard shortcut.
  - **Hover + Timer:** Keep the bar hidden until your pointer touches the screen edge, then auto-hide after a configurable delay (`0.00–300.00 s`) once the pointer leaves.
  - **Shortcut + Timer (No Hover):** Summon the bar only with your shortcut (never reveals on hover); stays visible while you hover or interact with it, then auto-hides cleanly once the pointer leaves and the timer ends.
  - Smoothly slides the bar in your chosen direction (**Auto**, **Up**, **Down**, **Left**, or **Right**) with optional opacity fade, respecting `omarchy toggle animations`.
- **Conflict-Safe Hyprland Shortcut Setup:** Detects existing bindings in `~/.config/hypr/bindings.lua` and probes live Hyprland bindings (`hyprctl binds -j`) before writing. Presets avoid occupied stock Omarchy bindings, and applying an occupied chord opens a confirmation dialog naming the exact current action (with a fresh live recheck on **Replace** so bindings that changed while the dialog was open are never silently overridden).
- **Horizontal & Vertical Support:** Works on top, bottom, left, and right bar edges across multi-monitor setups.

## Dependencies

- Omarchy `4.5` / `4.6+` (`omarchy-shell` / Quickshell, Hyprland)
- No extra system packages, daemons, or external binaries required.

## Install

### Via Omarchy CLI (recommended)

```bash
omarchy plugin add https://github.com/kevixx/who-let-the-dock-bar --enable
```

On first load, the draggable **Omarchy Desktop Studio** settings icon (`󰘮`) is placed in the right section of your bar so you can drag it anywhere between bar widgets, move it into the tray drawer, drag it off the bar, or toggle it back on from the Settings panel.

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

1. Click the draggable **Omarchy Desktop Studio** sliders icon (`󰘮`) wherever you placed it on the bar (or drag it between other bar widgets, into the tray, or off the bar).
2. **Right-click empty space** anywhere on the bar (or right-click the wallpaper search pill).
3. Run via IPC (or bind to a hotkey):
   ```bash
   omarchy-shell shell toggle io.github.kevixx.who-let-the-dock-bar
   ```

### Bar, Dock & Wallpaper Grid Gestures

- **Drag empty space on any island** to freely reposition that island anywhere on screen — live magnetic guides snap cleanly to screen edges and centers, pulling close to the perpendicular screen edges flips between horizontal and vertical orientation, and dropping writes the exact `barAlignment` and percentage edge offsets directly into that island's settings.
- **Drag any widget across islands** to move clocks, workspaces, system tray, audio, or third-party widgets from Main onto any extra island (or back to Main), and **right-click empty space on any island** to open Settings directly focused on that island.
- **Double-click empty bar space** to cycle background style (`none` → `glassy` → `opaque`).
- **Left-click a dock app icon** to launch or focus/cycle its windows (restores minimized windows automatically); **middle-click** to open a new window; **right-click** to pin/unpin, reorder, open a new window, or quit.
- **Drag an app icon along the dock** to reorder pinned apps (dragging an unpinned running app pins it in place).
- **Scroll overflowing dock apps** without changing bar height: clipped edges softly fade out instead of cutting off sharply, and hovering the dock lets you scroll with the mouse wheel/touchpad or drag the sleek hover scrollbar (the 3×3 Apps button stays pinned in place).
- **Drag an app from the bar's Apps grid** (click the 3×3 Apps button in the bar, or run `omarchy-shell io.github.kevixx.who-let-the-dock-bar apps`) straight onto the bar to pin it at that exact slot. *(Note: Omarchy's built-in `omarchy.dock apps` grid is owned by the standalone dock service and only accepts drops on the standalone dock.)*
- **On the Wallpaper App Screen:** left-click any icon to launch, **drag any icon** to reorder across pages or vertical scroll, **right-click any icon** for `Open`, `Keep / Remove from Dock`, or `Uninstall`, hover the right edge (or scroll) in vertical mode to grab the auto-hiding scrollbar, and click the top **Search Pill** (when enabled under **Search Bar**) to expand the multifunctional search launcher right in place.

### Show / Hide & Search Shortcuts

The default global bar shortcut is `SUPER + SHIFT + SPACE` (Omarchy's built-in toggle-bar binding). Under **All Islands**, you can change the global toggle shortcut; selecting any individual island (**Main**, **Island 2**, etc.) lets you set a **dedicated per-island shortcut**; and under **Search Bar**, you can bind an optional shortcut for the multifunctional launcher. All bindings are checked against live Hyprland bindings first, stored inside a single managed block in `~/.config/hypr/bindings.lua`, and reload Hyprland live:

```lua
-- who-let-the-dock-bar:start
hl.unbind("SUPER + SHIFT + SPACE")
o.bind("SUPER + SHIFT + SPACE", "Toggle Bar", "omarchy toggle bar")
hl.unbind("SUPER + SHIFT + SLASH")
o.bind("SUPER + SHIFT + SLASH", "Search Bar", "omarchy-shell io.github.kevixx.who-let-the-dock-bar search")
hl.unbind("SUPER + CTRL + ALT + 2")
o.bind("SUPER + CTRL + ALT + 2", "Toggle Island 2", "omarchy-shell io.github.kevixx.who-let-the-dock-bar toggleIsland island-2")
-- who-let-the-dock-bar:end
```

### Configuration Files & Automatic Recovery

All customization files are listed under **Config Files** in Studio Settings (with copyable paths, live health status, reload, backup restore, and repair actions):

- **Studio config (styling, placement, behavior, islands, dock, search & app grid):** `~/.config/omarchy/omarchy-studio/config.json` (kept within 64 KB; automatic sibling backup at `~/.config/omarchy/omarchy-studio/config.json.bak`).
- **Saved presets library:** `~/.config/omarchy/omarchy-studio/presets.json` (kept within 256 KB; automatic sibling backup at `~/.config/omarchy/omarchy-studio/presets.json.bak`).
- **Managed Hyprland shortcuts:** `~/.config/hypr/bindings.lua` (strictly between `-- who-let-the-dock-bar:start` and `-- who-let-the-dock-bar:end`).

*(Existing installs with legacy `~/.config/omarchy/who-let-the-dock-bar*.json` files are migrated into `~/.config/omarchy/omarchy-studio/` automatically on startup without overwriting existing files.)*

Broken or corrupted JSON files are never silently overwritten — bars and presets fall back to their `.json.bak` auto-backup (or defaults) until you fix, restore, or reset them. Valid JSON with out-of-range or invalid fields is safely clamped on load, and typos or malformed lines inside the `bindings.lua` managed block are flagged in Settings with one-click block repair that leaves your personal bindings untouched:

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
  "textWeight": 600,
  "textShadow": 0,
  "backgroundImage": "",
  "backgroundImageOpacity": 100,
  "backgroundImageFit": "cover",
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
  "standaloneDockVisibility": "first-app",
  "standaloneDockManaged": false,
  "searchEnabled": false,
  "searchSection": "centerEnd",
  "desktopAppsEnabled": false,
  "desktopAppsSearchEnabled": false,
  "desktopAppsScrollDirection": "horizontal",
  "desktopAppsTileStyle": "clean",
  "desktopAppsColumns": 6,
  "desktopAppsRows": 4,
  "desktopAppsIconSizePercent": 5.2,
  "desktopAppsTilePaddingPercent": 28.0
}
```

## Project Structure & Testing

```text
├── Bar.qml, SettingsPanel.qml, BarWidget.qml   # Omarchy plugin entry points
├── components/                                  # Reusable QML UI (DockStrip, BarAppGrid, BarSearchPill, BarSearchOverlay, DefaultBrowserProbe, DesktopAppScreen, ColorPickerField, BarBorderOverlay, PresetsPane, ConfigFilesPane)
├── lib/                                         # Pure JS logic (ConfigStore, PresetStore, BarModel, DockLogic, AppSearch, SearchEngine, OmarchySettingsSearch, DesktopGridLogic, ShortcutHelper)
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
- Remove your saved settings, presets, and backups folder: `rm -rf ~/.config/omarchy/omarchy-studio`
- If you applied a managed shortcut, remove the `-- who-let-the-dock-bar:start` … `-- who-let-the-dock-bar:end` block from `~/.config/hypr/bindings.lua`.

## License

[MIT](LICENSE)

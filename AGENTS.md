# AGENTS.md — Engineering Guide for Omarchy Desktop Studio

This document defines the architecture, coding principles, Omarchy 4.5 / 4.6+ & Marketplace rules, and automated verification workflow for `io.github.kevixx.who-let-the-dock-bar`.

---

## 1. Inspect the Installed Omarchy Runtime First

Before writing or refactoring code, inspect the installed Omarchy runtime so changes match the user's exact Omarchy version (4.5 / 4.6+):

- Read `$OMARCHY_PATH/docs/omarchy-shell.md` (when present) and `$OMARCHY_PATH/shell/README.md` + `$OMARCHY_PATH/shell/plugins/README.md`.
- Read `$OMARCHY_PATH/shell/Ui/PluginBarApi.qml` and `$OMARCHY_PATH/shell/Ui/BarWidget.qml`.
- Inspect the closest built-in plugins under `$OMARCHY_PATH/shell/plugins/bar/` and `$OMARCHY_PATH/shell/plugins/dock/` as structural references.

---

## 2. Repository Structure

```text
io.github.kevixx.who-let-the-dock-bar/
├── AGENTS.md                  # Engineering rules, SOLID guidelines & test playbook (this file)
├── LICENSE                    # MIT license (required at root)
├── README.md                  # Install, usage, dependencies & removal docs (required at root)
├── manifest.json              # Omarchy plugin manifest (schemaVersion: 1, required at root)
├── preview.png                # Marketplace preview screenshot
├── Bar.qml                    # Entry point (bar): floating pill host, visibility modes & widget pool
├── SettingsPanel.qml          # Entry point (panel): live visual customization & shortcut UI
├── BarWidget.qml              # Entry point (bar-widget): draggable settings trigger icon
├── components/                # Focused, reusable QML UI sub-components
│   ├── AnchorMatrixPicker.qml # Photoshop-style 9-point (3x3 radio) box anchor selector
│   ├── BarAppGrid.qml         # Searchable Apps grid overlay with drag-into-bar pinning
│   ├── BarBorderOverlay.qml   # Solid, dashed, dotted, double & glow 4-corner pill borders
│   ├── BarSearchOverlay.qml   # Multifunctional search launcher (apps, Omarchy settings, math, terminal, web)
│   ├── BarSearchPill.qml      # Compact bar icon trigger for the search overlay
│   ├── ColorPickerField.qml   # Swatches, #RRGGBB input & 2D HSV color picker
│   ├── ConfigFilesPane.qml    # On-disk JSON/bindings paths, health status & safe recovery UI
│   ├── DefaultBrowserProbe.qml# Live default browser & native search engine probe
│   ├── DesktopAppScreen.qml   # Phone-style drag-to-reorder wallpaper app screen (WlrLayer.Bottom)
│   ├── DockStrip.qml          # Scrollable embedded app dock, edge-fade mask & context menu
│   ├── PresetsPane.qml        # Save/load studio & selective bar/island presets UI
│   └── SafeFileWriter.qml     # Atomic stdin-piped writer rejecting destination symlinks
├── lib/                       # Pure JS domain modules (no Qt/QML dependencies; unit-testable)
│   ├── AppSearch.js           # Desktop entry matching & relevance ranking
│   ├── BarModel.js            # Section ordering, drag rooms, cutouts & fullscreen math
│   ├── ConfigStore.js         # Config schema, normalization, migrations & pill geometry math
│   ├── DesktopGridLogic.js    # Wallpaper app grid ordering, compact reorder, pagination & geometry
│   ├── DockLogic.js           # Pin ordering, running app merge, scroll & drop calculations
│   ├── FileSearch.js          # Safe local file/folder path browse, fd/find runner & ranking
│   ├── OmarchySettingsSearch.js # Dynamic Omarchy menu JSONC parser, i18n merger & safe route search
│   ├── PresetStore.js         # Selective studio & bar/island preset capture, apply & library storage
│   ├── SearchEngine.js        # Safe math evaluator, default browser search, URL & terminal ranking
│   └── ShortcutHelper.js      # Safe Hyprland bindings.lua managed-block parser/writer
├── i18n/                      # Localization strings
│   └── en.json
└── tests/                     # Automated unit, offscreen QML & Omarchy-update compatibility suite
    ├── run.sh                 # Single-command full verification runner
    ├── unit/                  # Node.js unit tests for every lib/*.js module
    ├── qml/                   # Offscreen Qt 6 QML behavioral regression tests
    └── compat/                # Omarchy runtime API parity, i18n & security baseline checks
```

---

## 3. SOLID & QML Engineering Principles

Apply SOLID rigorously when adding features or fixing bugs:

1. **Single Responsibility (SRP):**
   - Put pure math, normalization, sorting, parsing, and config migration in `lib/*.js` with zero Qt/QML runtime dependencies so every rule is fast to unit test in Node.js.
   - Keep visual sub-surfaces isolated in `components/*.qml` (`DockStrip.qml`, `BarAppGrid.qml`) instead of growing `Bar.qml`.
   - Keep root QML entry points (`Bar.qml`, `SettingsPanel.qml`, `BarWidget.qml`) focused on shell lifecycle, state wiring, and layout composition.
2. **Open / Closed (OCP):**
   - Add new settings declaratively through `lib/ConfigStore.js` (`defaults()` + `normalize()` with backward-compatible fallbacks for existing user configs), localized labels in `i18n/en.json`, and controls in `SettingsPanel.qml`.
   - Never patch or depend on edits inside `/usr/share/omarchy/`.
3. **Liskov Substitution (LSP):**
   - Every bar widget and embedded component must behave consistently in both horizontal (`top` / `bottom`) and vertical (`left` / `right`) bars, honor `root.vertical`, `root.fixedEdge`, `root.underFullscreen`, and `root.barSize`, and render cleanly across Clear (`none`), Glassy, and Opaque bar styles.
   - Hover-reveal widgets (`omarchy.tray`, `omarchy.indicators`) reserve their hidden extent inside `ModuleSlot` so hovering never shifts sibling sections or causes wiggle.
4. **Interface Segregation (ISP):**
   - Expose only the capability-scoped `PluginBarApi` facade to third-party bar widgets; never inject host `Bar` / `Shell` internals, other plugins' private services, or authentication services.
   - Keep `SettingsPanel.qml` decoupled from `Bar.qml` internals via the watched `~/.config/omarchy/omarchy-studio/config.json` file and Omarchy's `shell.mutateShellConfig` / IPC APIs.
5. **Dependency Inversion (DIP):**
   - Depend on `lib/*.js` contracts, `qs.Commons` theme/style tokens (`root.barForeground`, `Commons.Color`, `Style.space()`, `Style.font.*`), and Omarchy's public CLI/IPC commands rather than hardcoded colors, magic pixel constants, or brittle host internals.

---

## 4. Omarchy 4.5 / 4.6+ & Marketplace Rules (Strict)

Every change MUST satisfy all 7 rules:

1. **Namespaced Plugin ID:** Build inside `~/.config/omarchy/plugins/<id>/` using a unique lowercase namespaced ID (`io.github.kevixx.who-let-the-dock-bar`, never `omarchy.*`).
2. **Single Shell Process:** Keep the entire plugin inside `omarchy-shell` — never launch a second Quickshell process.
3. **Capability-Scoped Facades & Lazy Loading:** Expect `PluginBarApi` facades and lazy service-before-widget loading; do not rely on direct host-Bar/Shell internals, other plugins' services, or authentication services.
4. **Qt 6.12-Safe Imports & Theme Tokens:** Use Qt 6.12-safe qualified imports (`import qs.Commons as Commons`, `import qs.Ui as Ui` where type names collide) and theme/style tokens (`root.barForeground`, `Commons.Color`, `Style.space()`, `Style.font.*`) so transparent bars (default in 4.6) and all themes work cleanly.
5. **Full Bar Orientation & Valid Sections:** Support both horizontal and vertical bars (`root.vertical`, `root.fixedEdge`, `root.underFullscreen`) and declare a valid `barWidget.defaultSection` (`left`, `centerBegin`, `center`, `centerEnd`, `tray`, or `right`).
6. **Marketplace-Ready Root:** Keep `manifest.json` (`schemaVersion: 1`, with `author` and `description`), `README.md` (install, usage, dependencies, and removal instructions), and `LICENSE` at the repository root, with zero symlinks anywhere in the plugin folder.
7. **Automated Security Baseline:** Pass all deterministic security checks with zero findings and zero unexpected capabilities:
   - No `curl` / `wget` pipe-to-shell commands anywhere (including docs and tests).
   - No unpinned `cargo` remote git installs or remote repository clone/build snippets in docs or scripts.
   - No wildcard `NOPASSWD` sudoers rules.
   - No `/tmp` PID files for privileged control.

---

## 5. Mandatory Pre-Finish Verification

Before finishing any change, run the full automated suite and fix every error:

```bash
./tests/run.sh
```

And always verify directly with the Omarchy CLI & Qt tools:

```bash
PLUGIN_DIR="$HOME/.config/omarchy/plugins/io.github.kevixx.who-let-the-dock-bar"
OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"

omarchy plugin validate "$PLUGIN_DIR"
qmllint -I "$OMARCHY_PATH/shell" "$PLUGIN_DIR"/*.qml "$PLUGIN_DIR"/components/*.qml
omarchy-restart-shell
omarchy-shell shell rescanPlugins && omarchy plugin list --json
```

> Note: `omarchy-shell shell reloadPlugins` does not clear Qt's QML component cache for already-loaded bar QML files; run `omarchy-restart-shell` when testing QML changes live, then check `quickshell log -p "$OMARCHY_PATH/shell" -t 30 --any-display` for zero runtime errors or binding loops from this plugin.

---

## 6. Testing After an Omarchy Update

Whenever Omarchy upgrades (e.g., 4.6 -> 4.7+), run `./tests/run.sh` immediately. The compatibility checker (`tests/compat/check-omarchy-compat.mjs`) verifies live contracts against `$OMARCHY_PATH`:

- **`PluginBarApi.qml` parity:** Every property and callback declared in `$OMARCHY_PATH/shell/Ui/PluginBarApi.qml` is wired in `Bar.qml`.
- **Host widget hooks:** Built-in `BarWidget.qml`, `Tray.qml`, and `Indicators.qml` still expose the properties used for slot sizing and hover-pocket pre-reservation (`drawerExtent`, `revealExtent`, `revealInactiveIndicators`, `hiddenBlockZone`, `reach`, `sectionHost`, `sectionShown`, `openPanelIndicatorItem`).
- **`qs.Commons` & `qs.Ui` availability:** Every imported Omarchy singleton and UI control still exists under `$OMARCHY_PATH/shell/`.
- **CLI & keybinding defaults:** `omarchy-dock`, `omarchy-toggle-bar`, `omarchy-bar`, `omarchy-plugin-validate`, and default bar toggle bindings are still present.
- **i18n & Security Baseline:** Every `strings.t("...")` key exists in `i18n/en.json`, zero symlinks exist, and no Marketplace security baseline patterns appear in any tracked file.

#!/usr/bin/env bash
# Runs the full local verification suite for io.github.kevixx.who-let-the-dock-bar:
#   1. Node.js unit tests for all pure lib/*.js modules
#   2. Omarchy update compatibility, PluginBarApi parity, i18n, and security baseline audit
#   3. Offscreen Qt 6 QML behavioral regression tests
#   4. Official `omarchy plugin validate` manifest & symlink check
#   5. Qt 6 `qmllint` syntax & error check across all plugin QML files

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"

echo "==> 1. Running pure JS unit tests"
node --test "$PLUGIN_DIR"/tests/unit/test-*.mjs

echo "==> 2. Running Omarchy compatibility, i18n & security baseline tests"
OMARCHY_PATH="$OMARCHY_PATH" node --test "$PLUGIN_DIR"/tests/compat/check-omarchy-compat.mjs

echo "==> 3. Running offscreen Qt 6 QML behavioral tests"
QML_BIN=""
for candidate in /usr/lib/qt6/bin/qml qml6 qml; do
  if command -v "$candidate" >/dev/null 2>&1; then
    QML_BIN="$candidate"
    break
  fi
done
if [[ -n "$QML_BIN" ]]; then
  for qml_test in "$PLUGIN_DIR"/tests/qml/test-*.qml; do
    QML_OUT=$(QT_QPA_PLATFORM=offscreen "$QML_BIN" "$qml_test" 2>&1)
    echo "$QML_OUT" | grep -v "QFSFileEngine::open" | grep -v "qtengine\.configwatcher" || true
    if grep -qE "FAIL:" <<<"$QML_OUT"; then
      exit 1
    fi
  done
else
  echo "SKIP: Qt 6 qml runtime not found in PATH"
fi

echo "==> 4. Running omarchy plugin validate"
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "$PLUGIN_DIR"
  echo "PASS: omarchy plugin validate"
elif [[ -x "$OMARCHY_PATH/bin/omarchy-plugin-validate" ]]; then
  "$OMARCHY_PATH/bin/omarchy-plugin-validate" "$PLUGIN_DIR"
  echo "PASS: omarchy-plugin-validate"
else
  echo "SKIP: omarchy plugin validate not found"
fi

echo "==> 5. Running qmllint"
QMLLINT_BIN=""
for candidate in /usr/lib/qt6/bin/qmllint qmllint6 qmllint; do
  if command -v "$candidate" >/dev/null 2>&1; then
    QMLLINT_BIN="$candidate"
    break
  fi
done
if [[ -n "$QMLLINT_BIN" ]]; then
  LINT_OUT=$("$QMLLINT_BIN" -I "$OMARCHY_PATH/shell" "$PLUGIN_DIR"/*.qml "$PLUGIN_DIR"/components/*.qml 2>&1 || true)
  if grep -qE "^Error:" <<<"$LINT_OUT"; then
    echo "$LINT_OUT" | grep -E "^Error:" >&2
    exit 1
  fi
  echo "PASS: qmllint (0 errors)"
else
  echo "SKIP: qmllint not found"
fi

echo "All checks passed."

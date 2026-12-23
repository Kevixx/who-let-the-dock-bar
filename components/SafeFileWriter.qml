import QtQuick
import Quickshell.Io
import "../lib/ConfigStore.js" as ConfigStore

// Atomic, symlink-safe file writer piping text over stdin into a POSIX sh
// temp-file + rename(2) helper. Rejects live or broken destination symlinks
// (exit code 2) before every write unless `replaceSymlink` is explicitly
// requested by a user-initiated recovery action (which replaces only the link
// entry via `mv -fT`, preserving the link target untouched).
Item {
  id: root

  property string targetPath: ""
  readonly property bool busy: proc.running

  signal written(bool replacedSymlink)
  signal symlinkRejected()
  signal writeFailed(int exitCode)

  property string _activeText: ""
  property bool _activeReplaceSymlink: false
  property bool _hasPending: false
  property string _pendingText: ""
  property bool _pendingReplaceSymlink: false

  function writeText(text, replaceSymlink) {
    if (!root.targetPath) return false
    const payload = String(text === undefined || text === null ? "" : text)
    const replace = replaceSymlink === true
    if (proc.running) {
      root._pendingText = payload
      root._pendingReplaceSymlink = replace || root._pendingReplaceSymlink
      root._hasPending = true
      return true
    }
    root._startWrite(payload, replace)
    return true
  }

  function _startWrite(payload, replaceSymlink) {
    root._activeText = payload
    root._activeReplaceSymlink = replaceSymlink
    proc.command = ConfigStore.buildSafeWriteArgv(root.targetPath, replaceSymlink)
    proc.stdinEnabled = true
    proc.running = true
  }

  Process {
    id: proc
    onStarted: {
      if (stdinEnabled) {
        write(root._activeText)
        root._activeText = ""
        stdinEnabled = false
      }
    }
    onExited: function(code) {
      const wasReplace = root._activeReplaceSymlink
      root._activeReplaceSymlink = false
      if (code === 0) {
        root.written(wasReplace)
      } else if (code === 2) {
        root._hasPending = false
        root._pendingText = ""
        root._pendingReplaceSymlink = false
        root.symlinkRejected()
        return
      } else {
        root.writeFailed(code)
      }
      if (root._hasPending) {
        const nextText = root._pendingText
        const nextReplace = root._pendingReplaceSymlink
        root._hasPending = false
        root._pendingText = ""
        root._pendingReplaceSymlink = false
        root._startWrite(nextText, nextReplace)
      }
    }
  }
}

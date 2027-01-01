#!/bin/bash
# Fails if the sources contain something VieTy promises not to do (docs/architecture.md, section 11).
# This catches accidents. It is not proof against deliberate misuse.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
status=0

# forbid <what> <pattern> [file that may contain it]...
forbid() {
  local what="$1" pattern="$2" found file; shift 2
  found="$(grep -rnE --include='*.swift' "$pattern" Sources || true)"
  for file in "$@"; do found="$(grep -v "^$file:" <<<"$found" || true)"; done
  if [[ -n "$found" ]]; then echo "not allowed, $what:"; echo "$found"; status=1; fi
}

forbid "network" 'URLSession|URLRequest|NWConnection|NWListener|CFSocket|CFStream|import (Network|CFNetwork|WebKit)|[^A-Za-z]socket\(|contentsOf: *URL\(string'
forbid "event taps and synthetic keys" 'CGEventTap|CGEvent\.tapCreate|tapCreate|CGEventPost|\.post\(tap:|postToPid|CGEvent\(keyboardEventSource|IOHIDManager|addGlobalMonitorForEvents'
forbid "Accessibility access" 'AXUIElement|AXIsProcessTrusted|AXObserver'
forbid "switching input sources" 'TISSelectInputSource'
forbid "printing" '(^|[^A-Za-z.])(print|debugPrint|dump|puts|printf|fputs)\(|standardOutput|standardError' Sources/VieTy/InputSourceCommand.swift
forbid "logging" 'NSLog|os_log|OSLog|Logger|syslog' Sources/VieTy/DiagnosticLog.swift
forbid "writing files" 'FileHandle\(forWriting|\.write\(to:|createFile\(|OutputStream|fopen\('

for module in VietEngine TypingCore; do
  found="$(grep -rnE '^ *(@testable )?import (AppKit|Cocoa|Carbon|InputMethodKit|SwiftUI|VieTyShared)' "Sources/$module" || true)"
  if [[ -n "$found" ]]; then echo "not allowed, system interface in $module:"; echo "$found"; status=1; fi
done

# The logo is VT everywhere. VieTyMenu.pdf was the old V icon.
found="$(grep -rn 'VieTyMenu\.pdf' Sources Resources scripts/build-app.sh || true; find Resources dist -name 'VieTyMenu.pdf' 2>/dev/null || true)"
if [[ -n "$found" ]]; then echo "not allowed, old icon:"; echo "$found"; status=1; fi

[[ $status == 0 ]] && echo "source checks passed"
exit $status

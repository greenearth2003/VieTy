# Shared by the scripts that handle bundles. Source it; it does nothing by itself.
ID=org.viety.inputmethod.VieTy
# Not named .app on purpose: macOS could start a second VieTy.app with the same ID instead of the installed one.
STAGED="$ROOT/dist/VieTy.bundle-staging"
DEST="$HOME/Library/Input Methods/VieTy.app"
ADMIN_DEST="/Library/Input Methods/VieTy.app"
SUPPORT="$HOME/Library/Application Support/VieTy"

fail() { echo "Lỗi: $*" >&2; exit 1; }

bundle_id() { plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null || true; }

# Whether VieTy is in the list of input sources: enabled, disabled, or unknown if the program could not say.
# The codes are those of InputSourceCommand.
source_state() {
  local code=0
  "$1" --status >/dev/null 2>&1 || code=$?
  case "$code" in
    0) echo enabled ;;
    2|3) echo disabled ;;
    *) echo unknown ;;
  esac
}

# This user's VieTy processes, wherever they were started from.
viety_pids() {
  local pid path
  for pid in $(pgrep -x -U "$(id -u)" VieTy || true); do
    path="$(ps -o comm= -p "$pid" || true)"
    if [[ "$path" == */Contents/MacOS/VieTy && "$(bundle_id "${path%/Contents/MacOS/VieTy}")" == "$ID" ]]; then
      echo "$pid"
    fi
  done
}

stop_viety() {
  local pid
  for pid in $(viety_pids); do kill "$pid" || true; done
}

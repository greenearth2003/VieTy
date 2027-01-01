#!/bin/bash
# Installs or updates VieTy for this user from dist/. Never selects an input source and never uses sudo.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/viety-common.sh"
BIN="$DEST/Contents/MacOS/VieTy"
NEW="$(dirname "$DEST")/.VieTy.installing"
PREVIOUS="$SUPPORT/Previous/VieTy.bundle-previous"

[[ "$(id -u)" != 0 ]] || fail "đừng chạy bằng sudo."
[[ -d "$STAGED" ]] || fail "chưa có bản build. Hãy chạy scripts/build-app.sh trước."
[[ "$(bundle_id "$STAGED")" == "$ID" ]] || fail "$STAGED không phải là VieTy."
[[ ! -e "$ADMIN_DEST" ]] || fail "đã có một bản ở $ADMIN_DEST. Chỉ nên có một bản VieTy."
[[ ! -e "$DEST" || "$(bundle_id "$DEST")" == "$ID" ]] || fail "$DEST không phải là VieTy."
codesign --verify --deep --strict "$STAGED" || fail "chữ ký của bản build không hợp lệ."

has_moved_old=false
undo() {
  rm -rf "$NEW"
  if $has_moved_old; then rm -rf "$DEST"; mv "$PREVIOUS" "$DEST"; echo "Đã trả lại bản cũ." >&2; fi
}
trap undo ERR

mkdir -p "$(dirname "$DEST")"
rm -rf "$NEW"
ditto "$STAGED" "$NEW"
if [[ -e "$DEST" ]]; then
  mkdir -p "$(dirname "$PREVIOUS")"
  rm -rf "$PREVIOUS"
  mv "$DEST" "$PREVIOUS"
  has_moved_old=true
fi
mv "$NEW" "$DEST"
codesign --verify --deep --strict "$DEST"
trap - ERR

# macOS starts the new copy at the next use.
stop_viety

if ! "$BIN" --status >/dev/null 2>&1; then
  "$BIN" --register >/dev/null 2>&1 || true
  "$BIN" --enable >/dev/null 2>&1 || true
fi
version="$(plutil -extract CFBundleShortVersionString raw "$DEST/Contents/Info.plist")"
if "$BIN" --status >/dev/null 2>&1; then
  echo "Đã cài VieTy $version. Chọn VieTy ở biểu tượng bộ gõ trên thanh menu là gõ được."
  exit 0
fi
cat <<TEXT
Đã cài VieTy $version. Còn một bước cuối, chỉ cần làm một lần:

  1. Trong trang Bàn phím (Keyboard) vừa mở, ở mục Nguồn nhập (Input Sources), bấm Sửa… (Edit…)
  2. Bấm +, chọn Tiếng Việt (Vietnamese), chọn VieTy, rồi bấm Thêm (Add)
  3. Chọn VieTy ở biểu tượng bộ gõ trên thanh menu

Không thấy VieTy ở bước 2? Hãy đăng xuất, đăng nhập lại rồi thử lần nữa.
TEXT
open "x-apple.systempreferences:com.apple.Keyboard-Settings.extension" || true

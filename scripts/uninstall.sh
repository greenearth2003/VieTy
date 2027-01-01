#!/bin/bash
# Removes this user's VieTy. The input source itself can only be removed by the user, and that must come first,
# or an empty entry can stay in the input menu.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/viety-common.sh"

[[ "$(id -u)" != 0 ]] || fail "đừng chạy bằng sudo."
if [[ -e "$ADMIN_DEST" ]]; then
  echo "Có một bản ở $ADMIN_DEST. Hãy xoá bản đó trong Finder, macOS sẽ hỏi mật khẩu quản trị."
fi
[[ -d "$DEST" ]] || { echo "Không có VieTy trong thư mục của bạn."; exit 0; }
[[ "$(bundle_id "$DEST")" == "$ID" ]] || fail "$DEST không phải là VieTy."

case "$(source_state "$DEST/Contents/MacOS/VieTy")" in
  enabled)
    echo "VieTy vẫn còn trong Nguồn nhập. Hãy chuyển sang bộ gõ khác, mở Cài đặt hệ thống > Bàn phím >"
    echo "Nguồn nhập > Sửa, chọn VieTy, bấm dấu trừ, rồi chạy lại lệnh này."
    exit 1 ;;
  disabled) ;;
  *)
    echo "Không đọc được trạng thái của VieTy, có thể vì bản đã cài bị hỏng."
    echo "Hãy mở Cài đặt hệ thống > Bàn phím > Nguồn nhập > Sửa và xem VieTy còn trong danh sách không. Nếu còn, hãy xoá trước."
    read -r -p "VieTy không còn trong danh sách đó? [c/K] " answer || answer=""
    [[ "$answer" == [cC]* ]] || { echo "Chưa gỡ gì cả."; exit 1; } ;;
esac

stop_viety
# Not named .app in the Trash either, so that macOS cannot start it from there.
mv "$DEST" "$HOME/.Trash/VieTy $(date +%Y-%m-%d-%H%M%S).bundle-removed"
rm -rf "$SUPPORT/Previous" "$HOME/Library/Logs/VieTy"
rmdir "$SUPPORT" 2>/dev/null || true
echo "Đã chuyển VieTy vào Thùng rác."

read -r -p "Xoá cả cài đặt và các từ đã học? [c/K] " answer || answer=""
if [[ "$answer" == [cC]* ]]; then
  defaults delete org.viety.shared 2>/dev/null || true
  echo "Đã xoá cài đặt."
else
  echo "Đã giữ lại cài đặt."
fi
echo "Nếu còn một mục trống trong menu bộ gõ, hãy đăng xuất rồi đăng nhập lại."

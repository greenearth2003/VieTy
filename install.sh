#!/bin/sh
# Installs or updates VieTy in ~/Library/Input Methods. It needs no administrator password.
#
#   curl -fsSL https://raw.githubusercontent.com/greenearth2003/VieTy/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/greenearth2003/VieTy/main/install.sh | sh -s uninstall
#
# Set VIETY_VERSION, for example to v0.1.0, to use that release instead of the latest.
set -eu

REPO=greenearth2003/VieTy

fail() {
    echo "install.sh: $*" >&2
    exit 1
}

# Called on the last line, so that a download that breaks off halfway runs nothing.
main() {
    action="${1:-install}"
    case "$action" in install|uninstall) ;; *) fail "chỉ nhận install hoặc uninstall" ;; esac
    [ "$(uname -s)" = Darwin ] || fail "VieTy chỉ chạy trên macOS"
    [ "$(id -u)" != 0 ] || fail "đừng chạy bằng sudo"
    # Not uname -m, which says x86_64 in a terminal running under Rosetta.
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "VieTy cần máy Mac dùng chip Apple (M1 trở lên)"
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "VieTy cần macOS 14 trở lên"

    version="${VIETY_VERSION:-latest}"
    case "$version" in
        latest) url="https://github.com/$REPO/releases/latest/download" ;;
        v[0-9]*) url="https://github.com/$REPO/releases/download/$version" ;;
        *) fail "VIETY_VERSION phải có dạng v0.1.0" ;;
    esac

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 1' HUP INT TERM
    cd "$tmp"

    echo "Đang tải VieTy ($version)…"
    for file in VieTy-arm64.zip SHA256SUMS; do
        curl -fsSL --retry 3 --retry-all-errors --proto '=https' --tlsv1.2 -o "$file" "$url/$file" || fail "không tải được $url/$file"
    done
    shasum -a 256 -c SHA256SUMS >/dev/null || fail "file tải về không khớp mã kiểm tra, chưa cài gì cả"
    ditto -xk VieTy-arm64.zip .

    # Piped into sh, this script is standard input. Questions must be read from the terminal instead.
    if (exec </dev/tty) 2>/dev/null; then
        bash "VieTy/scripts/$action.sh" </dev/tty
    else
        bash "VieTy/scripts/$action.sh" </dev/null
    fi
}

main "$@"

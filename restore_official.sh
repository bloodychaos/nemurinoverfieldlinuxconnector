#!/usr/bin/env bash
# Undo overfield_setup.sh:
#   - remove the hosts line
#   - restore GameAssembly.dll from the .mzbak backup
#   - put PCGameSDK.dll back if it was renamed to .mzoff
# Usage: copy into the OverField game folder, then run:  bash restore_official.sh
# Created by chaos_observer based on Nemurin's overfield-freeserver-tools-20261124 and cleaned up by Claude AI
# Script is provided as is. While have tested no issues with personal use, do ensure a backup is in place
#

set -u

MARKER="# overfield-freeserver"
HOSTS="/etc/hosts"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---- Friendly launch (for double-click use) ----
# If started without a terminal (e.g. from a file manager), reopen inside one so
# the sudo password prompt and messages are visible.
if [ ! -t 0 ] && [ -z "${OVERFIELD_RELAUNCHED:-}" ]; then
    export OVERFIELD_RELAUNCHED=1
    SELF="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
    for t in konsole gnome-terminal kgx xfce4-terminal xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        case "$t" in
            gnome-terminal) exec "$t" -- bash "$SELF" "$@" ;;
            xfce4-terminal) exec "$t" -x bash "$SELF" "$@" ;;
            *)              exec "$t" -e bash "$SELF" "$@" ;;
        esac
    done
fi
# Keep the window open at the end so people can read the result.
trap '[ -t 0 ] && [ -z "${OVERFIELD_NOPAUSE:-}" ] && { echo; read -r -p "Press Enter to close..." _; }' EXIT
RC=0

# ---- Hosts file: drop only our marked line (leaves any other edits intact) ----
TMP="$(mktemp)"
grep -vF "$MARKER" "$HOSTS" > "$TMP"
if sudo tee "$HOSTS" < "$TMP" > /dev/null; then
    echo "hosts entry removed."
else
    echo "ERR could not write $HOSTS"; RC=1
fi
rm -f "$TMP"
sudo resolvectl flush-caches 2>/dev/null || true

# ---- Locate GameAssembly.dll ----
find_dll() {
    local base="$1" hit
    [ -n "$base" ] || return 1
    base="${base/#\~/$HOME}"
    if [ -f "$base" ] && [ "$(basename "$base")" = "GameAssembly.dll" ]; then
        printf '%s\n' "$base"; return 0
    fi
    [ -d "$base" ] || return 1
    hit="$(find "$base" -maxdepth 5 -name GameAssembly.dll -print -quit 2>/dev/null)"
    [ -n "$hit" ] && printf '%s\n' "$hit"
}

TARGET=""
for src in "${1:-}" "${OVERFIELD_DIR:-}" "$SCRIPT_DIR" "$PWD"; do
    TARGET="$(find_dll "$src")" && [ -n "$TARGET" ] && break
    TARGET=""
done
if [ -z "$TARGET" ]; then
    echo "ERR GameAssembly.dll not found; pass its path (or the game folder) as an argument."
    exit 1
fi
DIR="$(dirname "$TARGET")"
BAK="$TARGET.mzbak"

# ---- Restore DLL from backup ----
if [ ! -f "$BAK" ]; then
    echo "ERR backup missing: $BAK"; RC=1
else
    cp -p "$BAK" "$TARGET" && echo "RESTORED $(stat -c %s "$TARGET")"
    for off in $((0x1BC10A2)) $((0x18E7876)); do
        printf 'bytes@0x%X = %s\n' "$off" "$(od -An -tx1 -v -j "$off" -N 6 "$TARGET" | sed 's/^ *//')"
    done
fi

# ---- Restore PCGameSDK.dll if it was moved aside ----
SDK_DIR="$DIR/launcher_Data/Plugins/x86_64"
if [ -f "$SDK_DIR/PCGameSDK.dll.mzoff" ] && [ ! -f "$SDK_DIR/PCGameSDK.dll" ]; then
    mv "$SDK_DIR/PCGameSDK.dll.mzoff" "$SDK_DIR/PCGameSDK.dll" \
        && echo "SDK RESTORED $(stat -c %s "$SDK_DIR/PCGameSDK.dll")"
else
    echo "SDK ok (nothing to restore)"
fi

echo "=== DONE ==="
exit $RC

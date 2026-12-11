#!/usr/bin/env bash
# OverField free-server setup
# Usage: copy into the OverField game folder, then run:  bash overfield_setup.sh
#        (optional: pass the path to GameAssembly.dll or the game folder)
# Created by chaos_observer based on Nemurin's overfield-freeserver-tools-20261124 and cleaned up by Claude AI (mostly on Step 3: Client patching)
# Script is provided as is. While have tested no issues with personal use, do ensure a backup is in place
#

set -u

SERVER_DOMAIN="overfield-server.nemurin.moe"
DISPATCH_HOST="dsp-prod-of.inutan.com"
MARKER="# overfield-freeserver"
HOSTS="/etc/hosts"
EXPECTED_SIZE=137776584   # CN (bilibili) build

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

echo "=========================================================="
echo " OverField free-server setup"
echo "=========================================================="
echo

# ---- Step 1: Check the server address status ----
echo "[1/3] Resolving $SERVER_DOMAIN ..."
OFIP="$(getent ahostsv4 "$SERVER_DOMAIN" | awk 'NR==1{print $1}')"
if [ -z "$OFIP" ]; then
    echo "[FAIL] Could not resolve the server address. Check your connection and retry."
    exit 1
fi
echo "      -> $OFIP"
echo

# ---- Step 2: Update hosts file (needs root, so only this part uses sudo) ----
echo "[2/3] Redirecting $DISPATCH_HOST to the free server."
if [ ! -f "$HOSTS.ofbak" ]; then
    sudo cp -p "$HOSTS" "$HOSTS.ofbak" && echo "      Backed up original hosts to $HOSTS.ofbak"
fi
TMP="$(mktemp)"
grep -vF "$MARKER" "$HOSTS" > "$TMP"
echo "$OFIP $DISPATCH_HOST $MARKER" >> "$TMP"

sudo tee "$HOSTS" < "$TMP" > /dev/null || { echo "[FAIL] Could not write $HOSTS"; rm -f "$TMP"; exit 1; }
rm -f "$TMP"

sudo resolvectl flush-caches 2>/dev/null || true
echo "      Done."
echo

# ---- Step 3: Client patching ----
echo "[3/3] Patching GameAssembly.dll."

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
if [ -z "$TARGET" ] || [ ! -f "$TARGET" ]; then
    read -r -p "GameAssembly.dll not found. Enter the OverField Game folder (Enter = skip): " GAMEDIR
    GAMEDIR="${GAMEDIR%\"}"; GAMEDIR="${GAMEDIR#\"}"
    [ -n "$GAMEDIR" ] && TARGET="$(find_dll "$GAMEDIR")"
fi
if [ -z "$TARGET" ] || [ ! -f "$TARGET" ]; then
    echo "      Patch skipped. Only the hosts change was applied."
    echo "      Without the patch you can't enter the free server from the login screen."
    exit 0
fi
echo "      Target: $TARGET"

SIZE="$(stat -c %s "$TARGET")"
if [ "$SIZE" -ne "$EXPECTED_SIZE" ]; then
    echo "[FAIL] Unexpected size $SIZE, expected $EXPECTED_SIZE (wrong build? global build is 139704264)"
    exit 1
fi

# Run backup once
if [ ! -f "$TARGET.mzbak" ]; then
    cp -p "$TARGET" "$TARGET.mzbak" && echo "      Backup created: $TARGET.mzbak"
else
    echo "      Backup already exists."
fi

read_hex() {  # file offset length -> lowercase hex string
    od -An -tx1 -v -j "$2" -N "$3" "$1" | tr -d ' \n'
}
write_hex() { # file offset hexstring
    local esc
    esc="$(printf '%s' "$3" | sed 's/../\\x&/g')"
    printf "$esc" | dd of="$1" bs=1 seek="$2" conv=notrunc status=none
}

# id name offset orig new
apply_patch() {
    local id="$1" name="$2" off=$(( $3 )) orig="$4" new="$5"
    local n=$(( ${#orig} / 2 )) cur
    cur="$(read_hex "$TARGET" "$off" "$n")"
    if [ "$cur" = "$new" ]; then
        echo "SKIP    #$id $name already patched ($cur)"; return 0
    fi
    if [ "$cur" != "$orig" ]; then
        echo "ABORT   #$id $name unexpected bytes: $cur"; return 1
    fi
    write_hex "$TARGET" "$off" "$new"
    sync
    cur="$(read_hex "$TARGET" "$off" "$n")"
    if [ "$cur" = "$new" ]; then
        echo "PATCHED #$id $name ($cur)"
    else
        echo "FAIL    #$id $name verification mismatch: $cur"; return 1
    fi
}

apply_patch 1 dev-login-ui    0x1BC10A2 "400f95c7"     "90909090"     || exit 1
apply_patch 2 force-input-uid 0x18E7876 "0f8404030000" "90e904030000" || exit 1

echo
echo "=========================================================="
echo " Ready."
echo
echo " Launch the game and enter a 9 digits NUMBER in the account field."
echo " Any number creates a new character; reuse it to log back in."
echo " (Digits only.)"
echo
echo " To return to the official server, run restore_official.sh"
echo "=========================================================="

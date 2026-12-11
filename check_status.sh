#!/usr/bin/env bash
# OverField free-server status check. Changes nothing, needs no sudo.
# Usage: copy into the OverField game folder, then run:  bash check_status.sh
#        (optional: pass the path to GameAssembly.dll or the game folder)
# Created by chaos_observer based on Nemurin's overfield-freeserver-tools-20261124 and cleaned up by Claude AI
# Script is provided as is. While have tested no issues with personal use, do ensure a backup is in place

set -u

SERVER_DOMAIN="overfield-server.nemurin.moe"
DISPATCH_HOST="dsp-prod-of.inutan.com"
MARKER="# overfield-freeserver"
HOSTS="/etc/hosts"
EXPECTED_SIZE=137776584   # CN (bilibili) build

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---- Friendly launch (for double-click use) ----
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
trap '[ -t 0 ] && [ -z "${OVERFIELD_NOPAUSE:-}" ] && { echo; read -r -p "Press Enter to close..." _; }' EXIT

echo "=========================================================="
echo " Current status (nothing is changed)"
echo "=========================================================="
echo

# ---- Check hosts status ----
echo "[hosts]"
HOSTS_LINE="$(grep -F "$MARKER" "$HOSTS" 2>/dev/null)"
if [ -n "$HOSTS_LINE" ]; then
    echo "      $HOSTS_LINE"
else
    echo "      No free-server entry (= connecting to the official server)"
fi
echo

# ---- Check server address status ----
echo "[server address]"
OFIP="$(getent ahostsv4 "$SERVER_DOMAIN" 2>/dev/null | awk 'NR==1{print $1}')"
if [ -n "$OFIP" ]; then
    echo "      $SERVER_DOMAIN -> $OFIP"
    HOSTS_IP="$(printf '%s\n' "$HOSTS_LINE" | awk -v h="$DISPATCH_HOST" '$2==h{print $1; exit}')"
    if [ -n "$HOSTS_IP" ] && [ "$HOSTS_IP" != "$OFIP" ]; then
        echo "      NOTE: hosts points to $HOSTS_IP but the server now resolves to $OFIP."
        echo "            Re-run overfield_setup.sh to update it."
    fi
else
    echo "      Lookup failed"
fi
echo

# ---- Check client patch stats ----
echo "[client patch]"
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
    echo "      Could not find the game folder. Pass its path as an argument."
else
    SIZE="$(stat -c %s "$TARGET")"
    echo "      TARGET $TARGET len=$SIZE"
    if [ "$SIZE" -ne "$EXPECTED_SIZE" ]; then
        echo "      ERR unexpected size, expected $EXPECTED_SIZE (wrong build? global build is 139704264)"
    else
        read_hex() { od -An -tx1 -v -j "$2" -N "$3" "$1" | tr -d ' \n'; }
        spaced()   { printf '%s' "$1" | sed 's/../& /g; s/ $//'; }
        # id name offset orig new
        check_patch() {
            local id="$1" name="$2" off=$(( $3 )) orig="$4" new="$5" cur state="UNKNOWN"
            cur="$(read_hex "$TARGET" "$off" $(( ${#orig} / 2 )))"
            [ "$cur" = "$new" ]  && state="PATCHED"
            [ "$cur" = "$orig" ] && state="ORIGINAL"
            printf '      CHECK #%s %s @0x%X %s (%s)\n' "$id" "$name" "$off" "$state" "$(spaced "$cur")"
        }
        check_patch 1 dev-login-ui    0x1BC10A2 "400f95c7"     "90909090"
        check_patch 2 force-input-uid 0x18E7876 "0f8404030000" "90e904030000"
    fi
    if [ -f "$TARGET.mzbak" ]; then
        echo "      Backup present: $TARGET.mzbak"
    else
        echo "      No backup (.mzbak) found"
    fi
    SDK_DIR="$(dirname "$TARGET")/launcher_Data/Plugins/x86_64"
    if [ -f "$SDK_DIR/PCGameSDK.dll.mzoff" ] && [ ! -f "$SDK_DIR/PCGameSDK.dll" ]; then
        echo "      PCGameSDK.dll is moved aside (.mzoff)"
    fi
fi
echo

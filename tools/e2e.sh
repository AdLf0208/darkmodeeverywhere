#!/usr/bin/env bash
# In-game visual differential for Dark Mode Everywhere (client-ui / client tier).
#
# The product of this mod is a darkened GUI frame: upstream's
# `dark_position_tex.fsh` divides neutral GUI colours by DivideFactor 5.5.
# At pin ee172b7 the port implements that as `screen_render_post` filling the
# open screen's container panel with straight-alpha black (0xD1000000), with the
# jar's enabled toggle and five-mode selector as registered client settings and
# the `/darkmodeeverywhere` client command.
#
# Default leg: launch the port-built game with --offscreen in a survival world
# (so open-inventory opens the standard 176x166 inventory panel), capture the
# default Dark frame, then drive the mode selector and enabled toggle through
# `ctl chat "/darkmodeeverywhere ..."` and capture the panel after each change.
# The same panel ROI (located from `ctl ui`'s slot-9 bounds) is measured on the
# unmodded control game. Assertions:
#   - default Dark: ratio < 0.25 of control (expected 1/5.5 = 0.1818)
#   - mode light: ratio >= 0.90 of control (overlay off)
#   - mode dark: ratio < 0.25 again
#   - enabled false: ratio >= 0.90 (vanilla brightness restored)
#   - enabled true: ratio < 0.25 again
#   - toasted_light / less_perfect_dark / perfect_dark: expected 1/1.5, 1/3, 1/15
# Every chat command's reply is asserted from `ctl messages`.
# The assertions can fail: on vanilla the panel stays bright (ratio ~1.0); with
# the port's dark overlay it drops below 0.25.
# SELFTEST=1 inverts the light-mode assertion (asserts the panel stayed dark)
# and must fail with "(selftest, must fail)" + a non-zero EXIT.
#
# Env: GAME (port-built horizon-client), CTL, CONTROL_GAME (unmodded client),
# RES, SHOT_DIR, LOG, SOCK, SELFTEST, E2E_TMP.
set -euo pipefail

CLONE=${CLONE:-$(cd "$(dirname "$0")/../.." && pwd)}
PORT=${PORT:-$CLONE/ports/darkmodeeverywhere}
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.4.1}}
SOCK=${SOCK:-/tmp/opencode/darkmodeeverywhere-e2e.sock}
SHOT_DIR=${SHOT_DIR:-$PORT/evidence/shots}
LOG=${LOG:-}
SELFTEST=${SELFTEST:-0}
E2E_TMP=${E2E_TMP:-/tmp/opencode}

[ -x "$CTL" ] || { echo "FAIL: missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "FAIL: missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "FAIL: missing prepared 26.4.1 resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "$E2E_TMP/darkmode-home.XXXXXX")
export HORIZON_HOME="$SCRATCH/game"
export HORIZON_LAUNCHER_HOME="$SCRATCH/launcher"
export XDG_DATA_HOME="$SCRATCH/data"
export XDG_CONFIG_HOME="$SCRATCH/config"
export HORIZON_NO_AUDIO=1
mkdir -p "$SHOT_DIR" "$(dirname "$SOCK")" "$SCRATCH/game" "$SCRATCH/config"
: > "$LOG" 2>/dev/null || true

PREFIX=""
if [ "$SELFTEST" = 1 ]; then
    PREFIX="selftest-"
fi

say() {
    echo "$*"
    [ -n "$LOG" ] && echo "$*" >> "$LOG" || true
}
fail() {
    say "FAIL: $*" >&2
    exit 1
}
ctl() { "$CTL" --socket "$SOCK" "$@"; }

cleanup() {
    rc=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    # Kill only the game processes started from this run's scratch directory.
    pkill -f -- "--game-dir $SCRATCH/game" >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5; do
        if rm -rf "$SCRATCH" 2>/dev/null; then break; fi
        sleep 1
    done
    say "EXIT:$rc"
}
trap cleanup EXIT

start_inventory() { # start_inventory GAME_PATH WORLD_NAME UI_FILE
    local game=$1 world=$2 uifile=$3 out
    rm -f "$SOCK"
    mkdir -p "$SCRATCH/game" "$SCRATCH/config"
    ( cd "$SCRATCH" && "$CTL" --socket "$SOCK" launch \
        --game "$game" --world "$world" --seed 20261105 --offscreen --wait \
        --game-dir "$SCRATCH/game" --resources "$RES" ) \
        || fail "launch of $world exited non-zero"
    ctl wait-ready 180 || fail "$world did not become ready"
    ctl wait 5 >/dev/null
    ctl open-inventory >/dev/null || fail "ctl open-inventory failed on $world"
    ctl wait 5 >/dev/null
    out=$(ctl screen)
    say "screen reply ($world): $out"
    case "$out" in
        *'"screen":"inventory"'*|*'"screen": "inventory"'*) ;;
        *) fail "the inventory screen was not open on $world (reply: $out)" ;;
    esac
    ctl ui > "$uifile"
    say "ui ($world, first 400 bytes): $(head -c 400 "$uifile")"
}

stop_game() {
    ctl quit >/dev/null 2>&1 || true
    sleep 3
    rm -f "$SOCK"
}

capture() { # capture SHOT_NAME
    local name=$1
    ctl screenshot "$SHOT_DIR/${PREFIX}$name" >/dev/null || fail "offscreen screenshot failed for $name"
    ctl wait 2 >/dev/null
    say "captured $SHOT_DIR/${PREFIX}$name"
}

assert_inventory_open() { # assert_inventory_open LABEL
    local label=$1 out
    out=$(ctl screen)
    say "screen reply ($label): $out"
    case "$out" in
        *'"screen":"inventory"'*|*'"screen": "inventory"'*) ;;
        *) fail "the inventory screen is not open at $label (reply: $out)" ;;
    esac
}

chat_cmd() { # chat_cmd "LINE WITHOUT SLASH" "EXPECTED REPLY SUBSTRING"
    local line=$1 expected=$2 out msgs
    say "== ctl chat \"/$line\" =="
    out=$(ctl chat "/$line") || fail "ctl chat /$line failed (reply: $out)"
    say "chat reply ($line): $out"
    ctl wait 2 >/dev/null
    msgs=$(ctl messages 10) || fail "ctl messages failed after /$line"
    say "messages after /$line: $msgs"
    if ! printf '%s' "$msgs" | grep -Fq "$expected"; then
        fail "chat reply for /$line did not contain '$expected' (messages: $msgs)"
    fi
}

# Reads the PNG and the `ctl ui` JSON: locates the inventory panel from the
# slot-9 bounds (panel origin = slot origin minus 8,83 GUI px; 176x166 panel),
# falls back to the frame centre, then prints "mean w h x0 y0 x1 y1 source".
panel_luma() { # panel_luma PNG UI_JSON
    python3 - "$1" "$2" <<'PYEOF'
import json, sys
from PIL import Image

png, uifile = sys.argv[1], sys.argv[2]
im = Image.open(png).convert("RGB")
w, h = im.size
ui = {}
try:
    ui = json.load(open(uifile))
    if not isinstance(ui, dict):
        ui = {}
except Exception:
    ui = {}
gui = ui.get("gui_size") or [w, h]
sx, sy = w / float(gui[0]), h / float(gui[1])
slot9 = None
for widget in ui.get("widgets") or []:
    if widget.get("id") == "slot-9" and widget.get("bounds"):
        slot9 = widget["bounds"]
        break
if slot9:
    px, py = slot9[0] - 8.0, slot9[1] - 83.0
    # Interior of the 176x166 panel, clear of the border.
    gx0, gy0, gx1, gy1 = px + 6.0, py + 6.0, px + 170.0, py + 160.0
    source = f"panel-from-slot-9 gui={px:.0f},{py:.0f}"
else:
    gx0, gy0, gx1, gy1 = gui[0] * 0.40, gui[1] * 0.30, gui[0] * 0.60, gui[1] * 0.45
    source = "frame-centre-fallback"
x0, y0 = max(0, int(gx0 * sx)), max(0, int(gy0 * sy))
x1, y1 = min(w, int(gx1 * sx)), min(h, int(gy1 * sy))
if x1 <= x0 or y1 <= y0:
    raise SystemExit("empty ROI")
crop = im.crop((x0, y0, x1, y1))
px = list(crop.getdata())
mean = sum(0.299 * r + 0.587 * g + 0.114 * b for r, g, b in px) / len(px)
print(f"{mean:.2f} {w} {h} {x0} {y0} {x1} {y1} {source}")
PYEOF
}

measure() { # measure LABEL PNG UI_JSON  (sets LUMA W H X0 Y0 X1 Y1 SRC)
    local label=$1 png=$2 uifile=$3 probe
    probe=$(panel_luma "$png" "$uifile") || fail "panel luminance probe failed for $label"
    read -r LUMA W H X0 Y0 X1 Y1 SRC <<< "$probe"
    say "$label panel: mean_luma=$LUMA frame=${W}x${H} roi=($X0,$Y0)-($X1,$Y1) ($SRC)"
}

ratio_of() { python3 -c "print(f'{float(\"$1\") / max(float(\"$2\"), 0.01):.4f}')"; }
ratio_ge() { python3 -c "print(1 if float('$1') >= float('$3') * float('$2') else 0)"; }
ratio_lt() { python3 -c "print(1 if float('$1') < float('$3') * float('$2') else 0)"; }
ratio_between() { python3 -c "print(1 if float('$3') * float('$2') <= float('$1') <= float('$4') * float('$2') else 0)"; }

say "== launch unmodded control game (offscreen) and capture the vanilla inventory =="
if [ -z "$CONTROL_GAME" ] || [ ! -x "$CONTROL_GAME" ]; then
    fail "CONTROL_GAME is required for the vanilla differential (no unmodded game at $CONTROL_GAME)"
fi
start_inventory "$CONTROL_GAME" "DarkModeControl" "$SCRATCH/ui-control.json"
capture "control-inventory.png"
measure "control" "$SHOT_DIR/${PREFIX}control-inventory.png" "$SCRATCH/ui-control.json"
CONTROL_LUMA=$LUMA
CONTROL_W=$W
CONTROL_H=$H
CONTROL_ROI="$X0,$Y0,$X1,$Y1"
stop_game

say "== launch port-built game (offscreen) in the survival inventory =="
start_inventory "$GAME" "DarkModeBuilt" "$SCRATCH/ui-built.json"
capture "dark-inventory.png"
measure "dark (default)" "$SHOT_DIR/${PREFIX}dark-inventory.png" "$SCRATCH/ui-built.json"
DARK_LUMA=$LUMA
[ "$W"x"$H" = "$CONTROL_W"x"$CONTROL_H" ] || fail "capture sizes differ: ${W}x${H} vs ${CONTROL_W}x${CONTROL_H}"
[ "$X0,$Y0,$X1,$Y1" = "$CONTROL_ROI" ] || fail "ROIs differ: $X0,$Y0,$X1,$Y1 vs $CONTROL_ROI"
DARK_RATIO=$(ratio_of "$DARK_LUMA" "$CONTROL_LUMA")
say "inventory panel luminance: dark=$DARK_LUMA control=$CONTROL_LUMA ratio=$DARK_RATIO"

if [ "$SELFTEST" = 1 ]; then
    # Inverted counterfactual on the same built game: assert the panel stayed dark
    # after switching to Light mode.
    chat_cmd "darkmodeeverywhere mode light" "darkmodeeverywhere: mode=light enabled=true"
    capture "light-inventory.png"
    measure "selftest light" "$SHOT_DIR/${PREFIX}light-inventory.png" "$SCRATCH/ui-built.json"
    LIGHT_LUMA=$LUMA
    LIGHT_RATIO=$(ratio_of "$LIGHT_LUMA" "$CONTROL_LUMA")
    if [ "$(ratio_lt "$LIGHT_LUMA" "$CONTROL_LUMA" 0.25)" = 1 ]; then
        fail "SELFTEST run did not fail: the inverted assertion (light mode leaves the panel dark) held, so the light-mode assertion is vacuous: light=$LIGHT_LUMA control=$CONTROL_LUMA ratio=$LIGHT_RATIO"
    fi
    fail "SELFTEST run: the flipped assertion (light mode panel is not darkened) failed as required (selftest, must fail): dark=$DARK_LUMA light=$LIGHT_LUMA control=$CONTROL_LUMA ratio=$LIGHT_RATIO"
fi

if [ "$(python3 -c "print(1 if float('$CONTROL_LUMA') > 80 and float('$DARK_LUMA') < 0.25 * float('$CONTROL_LUMA') and float('$DARK_LUMA') < 100 else 0)")" != 1 ]; then
    fail "inventory panel is not darkened relative to vanilla: dark=$DARK_LUMA control=$CONTROL_LUMA ratio=$DARK_RATIO (expected control>80, dark<0.25*control and dark<100)"
fi

chat_cmd "darkmodeeverywhere mode light" "darkmodeeverywhere: mode=light enabled=true"
assert_inventory_open "after mode light"
capture "light-inventory.png"
measure "mode light" "$SHOT_DIR/${PREFIX}light-inventory.png" "$SCRATCH/ui-built.json"
LIGHT_LUMA=$LUMA
LIGHT_RATIO=$(ratio_of "$LIGHT_LUMA" "$CONTROL_LUMA")
say "mode light: ratio=$LIGHT_RATIO (expected >= 0.90 of control)"
if [ "$(ratio_ge "$LIGHT_LUMA" "$CONTROL_LUMA" 0.90)" != 1 ]; then
    fail "mode light did not restore the panel to vanilla brightness: light=$LIGHT_LUMA control=$CONTROL_LUMA ratio=$LIGHT_RATIO (expected >= 0.90)"
fi

chat_cmd "darkmodeeverywhere mode dark" "darkmodeeverywhere: mode=dark enabled=true"
capture "dark-restored.png"
measure "mode dark restored" "$SHOT_DIR/${PREFIX}dark-restored.png" "$SCRATCH/ui-built.json"
DARK_RESTORED_LUMA=$LUMA
DARK_RESTORED_RATIO=$(ratio_of "$DARK_RESTORED_LUMA" "$CONTROL_LUMA")
say "mode dark restored: ratio=$DARK_RESTORED_RATIO (expected < 0.25)"
if [ "$(ratio_lt "$DARK_RESTORED_LUMA" "$CONTROL_LUMA" 0.25)" != 1 ]; then
    fail "mode dark did not restore the dark overlay: dark=$DARK_RESTORED_LUMA control=$CONTROL_LUMA ratio=$DARK_RESTORED_RATIO (expected < 0.25)"
fi

chat_cmd "darkmodeeverywhere enabled false" "darkmodeeverywhere: enabled=false mode=dark"
capture "disabled-inventory.png"
measure "enabled false" "$SHOT_DIR/${PREFIX}disabled-inventory.png" "$SCRATCH/ui-built.json"
OFF_LUMA=$LUMA
OFF_RATIO=$(ratio_of "$OFF_LUMA" "$CONTROL_LUMA")
say "enabled false: ratio=$OFF_RATIO (expected >= 0.90 of control)"
if [ "$(ratio_ge "$OFF_LUMA" "$CONTROL_LUMA" 0.90)" != 1 ]; then
    fail "enabled false did not restore the vanilla brightness: off=$OFF_LUMA control=$CONTROL_LUMA ratio=$OFF_RATIO (expected >= 0.90)"
fi

chat_cmd "darkmodeeverywhere enabled true" "darkmodeeverywhere: enabled=true mode=dark"
capture "enabled-inventory.png"
measure "enabled true" "$SHOT_DIR/${PREFIX}enabled-inventory.png" "$SCRATCH/ui-built.json"
ON_LUMA=$LUMA
ON_RATIO=$(ratio_of "$ON_LUMA" "$CONTROL_LUMA")
say "enabled true: ratio=$ON_RATIO (expected < 0.25)"
if [ "$(ratio_lt "$ON_LUMA" "$CONTROL_LUMA" 0.25)" != 1 ]; then
    fail "enabled true did not restore the dark overlay: on=$ON_LUMA control=$CONTROL_LUMA ratio=$ON_RATIO (expected < 0.25)"
fi

chat_cmd "darkmodeeverywhere status" "darkmodeeverywhere: status enabled=true mode=dark"

chat_cmd "darkmodeeverywhere mode toasted_light" "darkmodeeverywhere: mode=toasted_light enabled=true"
capture "toasted_light-inventory.png"
measure "mode toasted_light" "$SHOT_DIR/${PREFIX}toasted_light-inventory.png" "$SCRATCH/ui-built.json"
TOASTED_LUMA=$LUMA
TOASTED_RATIO=$(ratio_of "$TOASTED_LUMA" "$CONTROL_LUMA")
say "mode toasted_light: ratio=$TOASTED_RATIO (expected 0.55..0.80, 1/1.5=0.6667)"
if [ "$(ratio_between "$TOASTED_LUMA" "$CONTROL_LUMA" 0.55 0.80)" != 1 ]; then
    fail "mode toasted_light luminance out of range: toasted=$TOASTED_LUMA control=$CONTROL_LUMA ratio=$TOASTED_RATIO (expected 0.55..0.80)"
fi

chat_cmd "darkmodeeverywhere mode less_perfect_dark" "darkmodeeverywhere: mode=less_perfect_dark enabled=true"
capture "less_perfect_dark-inventory.png"
measure "mode less_perfect_dark" "$SHOT_DIR/${PREFIX}less_perfect_dark-inventory.png" "$SCRATCH/ui-built.json"
LESS_LUMA=$LUMA
LESS_RATIO=$(ratio_of "$LESS_LUMA" "$CONTROL_LUMA")
say "mode less_perfect_dark: ratio=$LESS_RATIO (expected 0.25..0.45, 1/3=0.3333)"
if [ "$(ratio_between "$LESS_LUMA" "$CONTROL_LUMA" 0.25 0.45)" != 1 ]; then
    fail "mode less_perfect_dark luminance out of range: less=$LESS_LUMA control=$CONTROL_LUMA ratio=$LESS_RATIO (expected 0.25..0.45)"
fi

chat_cmd "darkmodeeverywhere mode perfect_dark" "darkmodeeverywhere: mode=perfect_dark enabled=true"
capture "perfect_dark-inventory.png"
measure "mode perfect_dark" "$SHOT_DIR/${PREFIX}perfect_dark-inventory.png" "$SCRATCH/ui-built.json"
PERFECT_LUMA=$LUMA
PERFECT_RATIO=$(ratio_of "$PERFECT_LUMA" "$CONTROL_LUMA")
say "mode perfect_dark: ratio=$PERFECT_RATIO (expected 0.02..0.12, 1/15=0.0667)"
if [ "$(ratio_between "$PERFECT_LUMA" "$CONTROL_LUMA" 0.02 0.12)" != 1 ]; then
    fail "mode perfect_dark luminance out of range: perfect=$PERFECT_LUMA control=$CONTROL_LUMA ratio=$PERFECT_RATIO (expected 0.02..0.12)"
fi

say "PASS: mode light panel restored from dark $DARK_LUMA to light $LIGHT_LUMA vs control $CONTROL_LUMA (light ratio $LIGHT_RATIO, dark ratio $DARK_RATIO); mode dark restored ratio $DARK_RESTORED_RATIO; enabled false ratio $OFF_RATIO; enabled true ratio $ON_RATIO; toasted_light $TOASTED_RATIO less_perfect_dark $LESS_RATIO perfect_dark $PERFECT_RATIO; frames captured at $SHOT_DIR"
exit 0

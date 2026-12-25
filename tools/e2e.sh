#!/usr/bin/env bash
# In-game visual differential for Dark Mode Everywhere (client-ui / client tier).
#
# The product of this mod is a darkened GUI frame: upstream's
# `dark_position_tex.fsh` divides neutral GUI colours by DivideFactor 5.5.
# At pin ee172b7 the port implements that as `screen_render_post` filling the
# open screen's container panel with straight-alpha black (0xD1000000).
#
# Default leg: launch the port-built game with --offscreen in a survival world
# (so open-inventory opens the standard 176x166 inventory panel), capture a PNG,
# then do the same on the unmodded control game and compare mean luminance of
# the same panel region (located from `ctl ui`'s slot-9 bounds).
# The assertion can fail: on vanilla the panel stays bright (ratio ~1.0); with
# the port's dark overlay it drops below 0.55 of the control (~0.18).
# SELFTEST=1 inverts the assertion (asserts the panel was NOT darkened) and
# must fail with "(selftest, must fail)" + a non-zero EXIT.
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

capture_inventory() { # capture_inventory GAME_PATH WORLD_NAME SHOT_NAME UI_FILE
    local game=$1 world=$2 shot=$3 uifile=$4 out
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
    ctl screenshot "$SHOT_DIR/$shot" >/dev/null || fail "offscreen screenshot failed on $world"
    ctl wait 2 >/dev/null
    say "captured $SHOT_DIR/$shot"
    ctl quit >/dev/null 2>&1 || true
    sleep 3
    rm -f "$SOCK"
}

# Reads the PNG and the `ctl ui` JSON: locates the inventory panel from the
# slot-9 bounds (panel origin = slot origin minus 8,83 GUI px; 176x166 panel),
# falls back to the frame centre, then prints "mean w h x0 y0 x1 y1".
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

say "== launch port-built game (offscreen) and capture the darkened inventory =="
capture_inventory "$GAME" "DarkModeBuilt" "dark-inventory.png" "$SCRATCH/ui-built.json"
dark_probe=$(panel_luma "$SHOT_DIR/dark-inventory.png" "$SCRATCH/ui-built.json") || fail "panel luminance probe failed for the built game's frame"
read -r DARK_LUMA DARK_W DARK_H DARK_X0 DARK_Y0 DARK_X1 DARK_Y1 DARK_SRC <<< "$dark_probe"
say "dark inventory panel: mean_luma=$DARK_LUMA frame=${DARK_W}x${DARK_H} roi=($DARK_X0,$DARK_Y0)-($DARK_X1,$DARK_Y1) ($DARK_SRC)"

say "== launch unmodded control game (offscreen) and capture the vanilla inventory =="
if [ -z "$CONTROL_GAME" ] || [ ! -x "$CONTROL_GAME" ]; then
    fail "CONTROL_GAME is required for the vanilla differential (no unmodded game at $CONTROL_GAME)"
fi
capture_inventory "$CONTROL_GAME" "DarkModeControl" "control-inventory.png" "$SCRATCH/ui-control.json"
control_probe=$(panel_luma "$SHOT_DIR/control-inventory.png" "$SCRATCH/ui-control.json") || fail "panel luminance probe failed for the control game's frame"
read -r CONTROL_LUMA CONTROL_W CONTROL_H CONTROL_X0 CONTROL_Y0 CONTROL_X1 CONTROL_Y1 CONTROL_SRC <<< "$control_probe"
say "control inventory panel: mean_luma=$CONTROL_LUMA frame=${CONTROL_W}x${CONTROL_H} roi=($CONTROL_X0,$CONTROL_Y0)-($CONTROL_X1,$CONTROL_Y1) ($CONTROL_SRC)"

[ "$DARK_W"x"$DARK_H" = "$CONTROL_W"x"$CONTROL_H" ] || fail "capture sizes differ: ${DARK_W}x${DARK_H} vs ${CONTROL_W}x${CONTROL_H}"
[ "$DARK_X0,$DARK_Y0,$DARK_X1,$DARK_Y1" = "$CONTROL_X0,$CONTROL_Y0,$CONTROL_X1,$CONTROL_Y1" ] || fail "ROIs differ: $DARK_X0,$DARK_Y0,$DARK_X1,$DARK_Y1 vs $CONTROL_X0,$CONTROL_Y0,$CONTROL_X1,$CONTROL_Y1"

RATIO=$(python3 -c "print(f'{float(\"$DARK_LUMA\") / max(float(\"$CONTROL_LUMA\"), 0.01):.4f}')")
say "inventory panel luminance: dark=$DARK_LUMA control=$CONTROL_LUMA ratio=$RATIO"

if [ "$SELFTEST" = 1 ]; then
    # Inverted counterfactual on the same built game: assert the panel was NOT darkened.
    if [ "$(python3 -c "print(1 if float('$DARK_LUMA') >= 0.8 * float('$CONTROL_LUMA') else 0)")" = 1 ]; then
        fail "SELFTEST run did not fail: the inverted assertion (inventory panel is not darkened) held, so the assertion is vacuous"
    fi
    fail "SELFTEST run: the flipped assertion (inventory panel is not darkened) failed as required (selftest, must fail): dark=$DARK_LUMA control=$CONTROL_LUMA ratio=$RATIO"
fi

if [ "$(python3 -c "print(1 if float('$CONTROL_LUMA') > 80 and float('$DARK_LUMA') < 0.55 * float('$CONTROL_LUMA') and float('$DARK_LUMA') < 100 else 0)")" != 1 ]; then
    fail "inventory panel is not darkened relative to vanilla: dark=$DARK_LUMA control=$CONTROL_LUMA ratio=$RATIO (expected control>80, dark<0.55*control and dark<100)"
fi

say "PASS: inventory panel darkened from $CONTROL_LUMA (vanilla control) to $DARK_LUMA (port), ratio $RATIO; frames captured at $SHOT_DIR"
exit 0

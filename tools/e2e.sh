#!/usr/bin/env bash
# In-game check for DimStorage: the dimensional chest (slice 1) and the
# dimensional tank (slice 2), on a game the launcher built with this package.
#
# The Overworld arena at y=100 (stone floor at y=99). Every mod command is
# typed with `ctl chat "/cmd"` because `ctl command` runs the console path and
# bypasses the native `run_mod_command` hook.
#
# Default run (a game the launcher built with this package, which carries both
# the code and the content):
#  - the tank recipe crafts in a crafting table (output id and count, and the
#    ingredients consumed), and the crafted item places the block;
#  - two chests on the default public/1 frequency start empty;
#  - a stack deposited through the 54-slot menu appears in both chests;
#  - one item withdrawn through the menu leaves both with the rest;
#  - a chest moved to channel 2 is isolated, and a third on channel 3 is empty;
#  - a vanilla barrel with sticks never shares with either chest;
#  - a water bucket empties into a tank and every tank on its channel shows it;
#  - a channel-2 tank holds lava without touching channel 1's water;
#  - a tank channel caps at 16000 mB; the 17th bucket is refused before it moves;
#  - a drain through one tank is committed at access: with the clock frozen and the
#    sibling removed before its next tick, a relaunch keeps exactly the drained
#    amount (the channel is not restored from a stale saved compound);
#  - breaking a tank drops it into a hopper and leaves the channel's fluid intact;
#  - a locked tank refuses the bucket (the tank stays empty, the player is told,
#    the channel unchanged) while the same click after unlocking lands exactly
#    one bucket;
#  - a tank owned by another player refuses the bucket (the bucket, the channel
#    and the tank's compound unchanged, the player told why) while the player's
#    own tank takes exactly one bucket;
#  - both store files exist and both stores survive a relaunch;
#  - at the store's channel cap, a bucket into a tank on a NEW channel is refused
#    before the fluid moves (the tank's compound, the full bucket and the store are
#    unchanged and the player is told why), while the same click on a known channel
#    lands (the differential);
#  - at the chest store's cap, a put into a chest on a NEW channel is refused before
#    the hand moves (the player is told why), the same put on a known channel lands,
#    and a menu deposit on the refused channel stays in that chest alone — kept,
#    not wiped by the next tick, not shared with a same-channel sibling, and no
#    channel is created in the store file;
#  - the chest's own recipe tree crafts in the crafting table, chained from its
#    crafted intermediates: dim_wall (x4, twice), dim_core, solid_dim_core around
#    the crafted dim_core, and dimensional_chest around eight crafted walls and
#    the crafted solid core — each asserting result id × count and an empty grid;
#  - cross-dimension sharing: the Overworld's public/1 diamonds (8, after the
#    menu deposit) are visible in a chest placed in The End on public/1, while
#    an End chest retuned to public/2 stays empty (the differential).
#  - the info readout obeys the owner rule: a chest or tank whose frequency
#    belongs to another player refuses /dimstorage info with the access message
#    and prints no readout, while the player's own chest on the same channel
#    number prints it; the older legs' foreign-frequency evidence is read from
#    the blocks' own saved data (frequency / fluids), not from info.
#
# SELFTEST=1 flips the chest sharing assertion; SELFTEST=tank flips the tank
# sharing assertion; SELFTEST=capacity flips the refused-fill assertion;
# SELFTEST=transfer flips the drain-committed assertion; SELFTEST=channel flips the
# channel-cap assertion; SELFTEST=chestcap flips the chest channel-cap refusal;
# SELFTEST=chestrecipes flips the dim_wall output-count assertion;
# SELFTEST=xdim flips the cross-dimension End-chest readback assertion;
# SELFTEST=cmp flips the tank comparator power assertion;
# SELFTEST=freqcomp flips the placed-back chest's channel assertion;
# SELFTEST=eject flips the auto-eject moved-amount assertion;
# SELFTEST=own flips the owned chest's label assertion;
# SELFTEST=tankfreq flips the placed-back tank's channel assertion;
# SELFTEST=waterlog flips the waterlogged property assertion;
# SELFTEST=waterpickup flips the waterlogged pickup's channel-unchanged assertion;
# SELFTEST=lock flips the locked-tank refusal assertion.
# SELFTEST=ownerclick flips the foreign-owned tank's refusal assertion.
# SELFTEST=ownput flips the foreign-owned chest's put/take refusal assertion.
# SELFTEST=infogate flips the foreign-owned chest's info refusal assertion.
# SELFTEST=ownbreak flips the foreign-owned chest's break refusal assertion.
# SELFTEST=tablet flips the tablet's remote-menu emerald readback.
# SELFTEST=tabletclick flips the tablet menu's quick-move count.
# SELFTEST=tabletconfig flips the configured allow-list collection assertion.
# SELFTEST=tabletadd flips the added allow-list item's collection assertion.
# SELFTEST=tabletlist flips the list readout's cobblestone assertion.
# SELFTEST=dimtabletalias flips the /dimtablet list readout's cobblestone assertion.
# SELFTEST=tankmenu flips the tank menu's title assertion.
# SELFTEST=tanklock flips the locked-tank label assertion.
# Each must FAIL (EXIT:1), proving the scenario can fail.
#
# A native `.hmod` cannot load on an unmodded game, so GAME must name a game
# the launcher built with this package:
#   horizon-launcher native-build ports/dimstorage --instance <i> --trust-native-code
# CONTROL_GAME=<path> adds a differential leg: the same ids on a game without
# the package, where they must be unknown.
set -euo pipefail
export LC_ALL=C

CLONE=${CLONE:-$(cd "$(dirname "$0")/.." && pwd)}
PORT=${PORT:-$CLONE}
GAME=${GAME:-}
[ -n "$GAME" ] || {
    echo "GAME must name a game the launcher built with this package (horizon-launcher native-build ports/dimstorage …)" >&2
    exit 1
}
CTL=${CTL:-$(dirname "$GAME")/horizon-ctl}
CONTROL_GAME=${CONTROL_GAME:-}
CONTENT_DIR=${CONTENT_DIR:-}
DEV_MOD=()
[ -z "$CONTENT_DIR" ] || DEV_MOD=(--dev-mod "$CONTENT_DIR")
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
# `/tmp` is a small tmpfs; the launcher's env names a scratch folder on /home.
E2E_TMP=${E2E_TMP:-/tmp/opencode}
mkdir -p "$E2E_TMP"
SOCK=${SOCK:-$E2E_TMP/dimstorage-e2e.sock}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}
WORLD=DimStorageE2E
CONTROL_WORLD=DimStorageControl
BLOCK=dimstorage:dimensional_chest
TANK=dimstorage:dimensional_tank

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL (set CTL=)" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME (set GAME=)" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "$E2E_TMP/dimstorage-home.XXXXXX")
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
# Ask the game to quit and wait until its process is gone: a relaunch while
# the old process still exits races it (measured on a slow 2-vCPU runner: the
# next launch answered UNREACHABLE, exit 3, and the old log was the only one).
stop_game() { # stop_game [GAME_BINARY]
    local game=${1:-$GAME} i
    ctl quit >/dev/null 2>&1 || true
    for i in $(seq 1 180); do
        pgrep -f -- "$game" >/dev/null 2>&1 || break
        sleep 1
    done
    rm -f "$SOCK"
}
say() { ctl chat "/$1" >/dev/null; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 80 >&2 || true; exit 1; }

# The non-null slots of the container at a position, as JSON.
slots() { ctl container "$1" "$2" "$3" | jq -c '[.slots[]? | select(. != null)]'; }
# has X Y Z ITEM COUNT: the container at the position holds exactly COUNT of ITEM.
has() { # has X Y Z ITEM COUNT
    local got
    got=$(slots "$1" "$2" "$3")
    jq -e --arg item "$4" --argjson count "$5" \
        '[.[] | select(.item == $item) | .count] | add // 0 | . == $count' <<<"$got" >/dev/null \
        || fail "expected $5 x $4 at $1,$2,$3; got $got"
    echo "  has($1,$2,$3) $4 x$5: ok"
}
empty() { # empty X Y Z
    local got
    got=$(slots "$1" "$2" "$3")
    jq -e 'length == 0' <<<"$got" >/dev/null \
        || fail "expected an empty container at $1,$2,$3; got $got"
    echo "  empty($1,$2,$3): ok"
}
# The open menu's own container slots (a remote store) in the ctl's slot ids
# (containers from 300), as `menu` lists them.
menu_store() { ctl menu | jq -c '[(.slots // .)[]? | select(. != null and (.slot >= 300) and (.slot < 354) and (.stack != null))]'; }
menu_store_count() { # menu_store_count ITEM
    ctl menu | jq -r --arg item "$1" '[(.slots // .)[]? | select(. != null and (.slot >= 300) and (.slot < 354)) | (.stack // {}) | select(.item == $item) | .count] | add // 0'
}
expect_menu() { # expect_menu ITEM COUNT
    # One capture serves both the count and the failure text: two separate `ctl menu` calls
    # can straddle a server tick and disagree (measured: the first showed the stack, the next
    # did not), which turns a real readback into an unreadable flake.
    local menu count
    menu=$(ctl menu)
    count=$(jq -r --arg item "$1" '[(.slots // .)[]? | select(. != null and (.slot >= 300) and (.slot < 354)) | (.stack // {}) | select(.item == $item) | .count] | add // 0' <<<"$menu")
    [ "$count" = "$2" ] \
        || fail "expected $2 x $1 in the tablet's remote menu; got $count; menu: $(head -c 900 <<<"$menu")"
    echo "  the tablet's remote menu has $1 x$2: ok"
}
carried_count() { ctl menu | jq -r '.carried.count // 0'; }
carried_item() { ctl menu | jq -r '.carried.item // ""'; }
inv_count() { # inv_count ITEM
    ctl inventory | jq -r --arg item "$1" \
        '[((.hotbar // [])[]), ((.main // [])[])] | map(select(. != null and .item == $item)) | map(.count) | add // 0'
}
# One menu capture, asserted: menu slot SLOT holds exactly COUNT of ITEM. One capture serves
# every field (the slice-19 lesson: two separate `ctl menu` calls can straddle a server tick
# and disagree). The cursor is NOT read here: for a native menu the pin sends the client "its
# cursor as they were" (menu_clicked's doc), so the client-side `carried` is stale by design;
# `cursor_reads` proves the cursor's contents through a real click instead.
assert_menu() { # assert_menu SLOT ITEM COUNT
    local menu slot_count
    menu=$(ctl menu)
    slot_count=$(jq -r --argjson slot "$1" --arg item "$2" \
        '[(.slots // .)[]? | select(. != null and .slot == $slot) | (.stack // {}) | select(.item == $item) | .count] | add // 0' <<<"$menu")
    echo "  menu[$1]=$slot_count x $2"
    [ "$slot_count" = "$3" ] \
        || fail "expected $3 x $2 in menu slot $1; got $slot_count; menu: $(head -c 900 <<<"$menu")"
}
# Prove what the cursor holds: park it in hotbar slot 1, read the inventory, take it back.
cursor_reads() { # cursor_reads ITEM COUNT
    local parked
    ctl command "item replace entity @s hotbar.1 with minecraft:air" >/dev/null
    ctl wait 2
    ctl click-slot 1 >/dev/null || fail "cannot park the cursor"
    ctl wait 2
    parked=$(ctl inventory | jq -c '.hotbar[1] // null')
    echo "  the cursor parked: $parked"
    jq -e --arg item "$1" --argjson count "$2" \
        '. != null and .item == $item and .count == $count' <<<"$parked" >/dev/null \
        || fail "expected the cursor to hold $2 x $1; it parked as $parked"
    ctl click-slot 1 >/dev/null || fail "cannot take the parked stack back"
    ctl wait 2
}
# The ctl slot id of the first player-inventory slot (0..35) holding ITEM.
player_slot_of() { # player_slot_of ITEM
    ctl menu | jq -r --arg item "$1" \
        '[.slots[]? | select(. != null and .slot < 36) | select((.stack // {}).item == $item)][0].slot // ""'
}
stand() { # stand X Y Z: an ordinary player two blocks diagonally from the block, in reach
    ctl command "execute in minecraft:overworld run tp @s $(($1 + 2)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 3 >/dev/null
}
stand_end() { # stand_end X Y Z: the same, in The End (the commands resolve in the player's dimension)
    ctl command "execute in minecraft:the_end run tp @s $(($1 + 2)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 3 >/dev/null
}
info() { # info X Y Z: the /dimstorage info line
    # Since 0.2.1 the channel commands require physical access (the channel is the key to a shared
    # store), so the harness player stands beside the block first. No operator is used, so the run
    # proves the ordinary-player path.
    stand "$1" "$2" "$3"
    say "dimstorage info $1 $2 $3"
    ctl wait 4 >/dev/null
    # Only the info readout, never another command's reply that also starts with "DimStorage"
    # ("DimStorage lock: …", "DimStorage frequency: …", "DimStorage auto-eject: …").
    ctl messages 8 | jq -r '.chat[]?' | grep -m1 -E 'DimStorage(:| tank:)' || true
}
expect_info() { # expect_info X Y Z TEXT
    local line
    line=$(info "$1" "$2" "$3")
    echo "  info($1,$2,$3): $line"
    case "$line" in
        *"$4"*) ;;
        *) fail "expected /dimstorage info to say '$4', got '$line'" ;;
    esac
}
# expect_tank X Y Z TEXT: the tank readout at a position (same command, tank block).
expect_tank() { expect_info "$@"; }
# info_end / expect_info_end: the chest readout with the player in The End.
info_end() { # info_end X Y Z
    stand_end "$1" "$2" "$3"
    say "dimstorage info $1 $2 $3"
    ctl wait 4 >/dev/null
    ctl messages 8 | jq -r '.chat[]?' | grep -m1 'DimStorage' || true
}
expect_info_end() { # expect_info_end X Y Z TEXT
    local line
    line=$(info_end "$1" "$2" "$3")
    echo "  info-end($1,$2,$3): $line"
    case "$line" in
        *"$4"*) ;;
        *) fail "expected /dimstorage info in The End to say '$4', got '$line'" ;;
    esac
}
# The tank's own saved compound (its `fluids` path), spaces removed so the SNBT
# shape (`{Amount: 15000, Fluid: "minecraft:water"}`) is easy to assert on.
tank_compound() { # tank_compound X Y Z
    ctl command "data get block $1 $2 $3 fluids" | jq -r '.chat[]?' | head -1 | tr -d ' '
}
# The block entity's own frequency string (`<owner>,<channel>`), read through
# `data get block`: since slice 17 `/dimstorage info` is owner-gated, so a foreign
# frequency's evidence must come from the block's saved data, not its readout.
block_frequency() { # block_frequency X Y Z
    ctl command "data get block $1 $2 $3 frequency" | jq -r '.chat[]?' | head -1 | tr -d ' '
}
expect_frequency() { # expect_frequency X Y Z TEXT
    local got
    got=$(block_frequency "$1" "$2" "$3")
    echo "  frequency($1,$2,$3): $got"
    case "$got" in
        *"$4"*) ;;
        *) fail "expected the block frequency at $1,$2,$3 to say '$4', got '$got'" ;;
    esac
}
# The tank's saved contents by amount (the same reason: its info readout is gated).
expect_tank_compound() { # expect_tank_compound X Y Z AMOUNT
    local got
    got=$(tank_compound "$1" "$2" "$3")
    echo "  tank compound($1,$2,$3): $got"
    case "$got" in
        *"Amount:$4"*) ;;
        *) fail "expected the tank compound at $1,$2,$3 to carry Amount:$4, got '$got'" ;;
    esac
}
# How many chat lines contain TEXT (a delta assertion, so an older leg's identical
# message cannot satisfy it).
chat_count() { # chat_count TEXT
    ctl messages 200 | jq -r '.chat[]?' | grep -cF "$1" || true
}
# The parsed power of a redstone wire (0..15) in front of a comparator: at this pin a
# comparator's own state carries only `powered`, so the readable signal is the wire's.
block_state_of() { ctl block "$1" "$2" "$3" | jq -r '.state // .name // .block // empty'; }
comparator_power() { # comparator_power X Y Z  (the WIRE in front of the comparator)
    block_state_of "$1" "$2" "$3" | sed -nE 's/.*power=([0-9]+).*/\1/p'
}
# The store's channel cap, from `runtime::MAX_CHANNELS`.
CHANNEL_CAP=4096
# Add `e public,<n>` markers (the mod's own tank-file format for a known empty
# channel) until the file knows exactly CHANNEL_CAP channels. The game must be
# stopped: it loads the file at world open.
seed_channel_cap() { # seed_channel_cap TANKS_FILE
    local file=$1 have fill
    have=$(grep -cE '^(t|e) ' "$file" || true)
    fill=$((CHANNEL_CAP - have))
    [ "$fill" -ge 0 ] || fail "the tank file already knows $have channels, over $CHANNEL_CAP"
    if [ "$fill" -gt 0 ]; then
        seq 0 $((fill - 1)) | awk '{print "e public," (100000 + $1)}' >>"$file"
    fi
    have=$(grep -cE '^(t|e) ' "$file")
    echo "  seeded $file to $have channels (cap $CHANNEL_CAP)"
    [ "$have" = "$CHANNEL_CAP" ] || fail "the seeded tank file knows $have channels, not $CHANNEL_CAP"
}

# The chest twin: bare `f public,<n>` lines (the store file's own frequency line
# for a channel) until the chest file knows exactly CHANNEL_CAP channels.
seed_chest_cap() { # seed_chest_cap INVENTORIES_FILE
    local file=$1 have fill
    have=$(grep -c '^f ' "$file" || true)
    fill=$((CHANNEL_CAP - have))
    [ "$fill" -ge 0 ] || fail "the chest file already knows $have channels, over $CHANNEL_CAP"
    if [ "$fill" -gt 0 ]; then
        seq 0 $((fill - 1)) | awk '{print "f public," (100000 + $1)}' >>"$file"
    fi
    have=$(grep -c '^f ' "$file")
    echo "  seeded $file to $have channels (cap $CHANNEL_CAP)"
    [ "$have" = "$CHANNEL_CAP" ] || fail "the seeded chest file knows $have channels, not $CHANNEL_CAP"
}

# Close any container a previous click opened: a tank click its fluid handler
# cannot serve opens the tank's menu (upstream's BlockEntityDimTank does too),
# and the next click would land in the GUI instead of the world.
close_menu() { ctl close >/dev/null 2>&1 || true; ctl wait 2 >/dev/null; }

# Fill the tank at X Y Z from the hotbar item (a bucket), then let the store settle.
use_on() { # use_on ITEM X Y Z
    close_menu
    ctl select "$1" >/dev/null || fail "the hotbar holds no $1 to use"
    ctl wait 3 >/dev/null
    local out
    out=$(ctl interact "$2" "$3" "$4" 2>&1) || fail "using $1 on $2,$3,$4 failed: $out"
    ctl wait 8 >/dev/null
    close_menu
}

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    # Last line of every run: `check-e2e-logs.py` reads it as the verdict.
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # launch [WORLD] [GAME]
    local world=${1:-$WORLD}
    local game=${2:-$GAME}
    rm -f "$SOCK"
    cd "$SCRATCH"
    "$CTL" --socket "$SOCK" launch \
        --game "$game" --world "$world" --seed 20261105 --creative --offscreen --wait \
        --resources "$RES" "${DEV_MOD[@]}" >/dev/null \
        || { ctl logs --lines 80 >&2 || true; fail "the game did not launch ($world)"; }
    ctl wait-ready 240 \
        || { ctl logs --lines 80 >&2 || true; fail "the game was not ready ($world)"; }
    ctl wait 40
}

# The first launch only: a stone floor and a clear volume in the Overworld.
arena() {
    ctl command "execute in minecraft:overworld run tp @s 0.5 100 3.5"
    local loaded=false
    for _ in $(seq 1 120); do
        ctl wait 5
        if [ "$(ctl block 0 99 0 | jq -r '.loaded // false')" = true ]; then
            loaded=true
            break
        fi
    done
    [ "$loaded" = true ] || fail "the Overworld arena chunk never loaded"
    ctl command "execute in minecraft:overworld run fill -8 99 -8 24 99 24 minecraft:stone"
    ctl command "execute in minecraft:overworld run fill -8 100 -8 24 110 24 minecraft:air"
    ctl command "execute in minecraft:overworld run kill @e[type=!player]"
    ctl wait 20
}

# The differential leg: the same ids on a game built WITHOUT this package. Both
# must be unknown there; if they resolve, the main run proves nothing.
control_leg() {
    echo "== control: the same scenario on a game without this package =="
    launch "$CONTROL_WORLD" "$CONTROL_GAME"
    arena
    local id
    for id in "$BLOCK" "$TANK"; do
        ctl command "item replace entity @s hotbar.0 with $id 1" >/dev/null || true
        ctl wait 4
        ctl inventory | jq -e --arg id "$id" \
            '[.hotbar[], .main[] | select(.item == $id)] | length == 0' >/dev/null \
            || fail "the control game has the $id item, so the id was known without the package"
        ctl command "execute in minecraft:overworld run setblock 20 100 0 $id" >/dev/null || true
        ctl wait 4
        local name
        name=$(ctl block 20 100 0 | jq -r '.name // .block // empty')
        [ "$name" = "minecraft:air" ] || fail "the control game holds $name, so $id was known without the package"
        echo "  without the package: no $id item, the block stayed $name"
    done
    stop_game "$CONTROL_GAME"
}

# Craft the dimensional tank in a crafting table: the 3x3 grid is slots 100-108
# (row by row) and the result is 200. Asserts the output id and count and that
# every ingredient left the grid.
craft_tank() {
    echo "== the tank recipe crafts in a crafting table =="
    ctl command "execute in minecraft:overworld run setblock 22 100 0 minecraft:crafting_table"
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s 22.5 100 2.5"
    ctl wait 4
    ctl command "item replace entity @s hotbar.0 with dimstorage:dim_wall 4"
    ctl command "item replace entity @s hotbar.1 with minecraft:glass 3"
    ctl command "item replace entity @s hotbar.2 with minecraft:cauldron 1"
    ctl command "item replace entity @s hotbar.3 with dimstorage:solid_dim_core 1"
    ctl wait 6
    ctl interact 22 100 0
    # Horizon shows a crafting table's 3x3 menu in the inventory screen: the grid
    # is slots 100-108 (row by row) and the result is 200.
    ctl wait-for screen inventory --timeout 10 >/dev/null \
        || fail "the crafting table did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
    echo "  crafting slots: $(ctl screen | jq -c '[.slots[].slot]')"
    # The pattern is  a d a / d c d / a b a  with the tank's own recipe keys:
    # a = dim_wall, d = glass (the c:glass_blocks tag), c = cauldron, b = solid_dim_core.
    # A left click drops the whole carried stack into a grid slot, so a stack of
    # several ingredients goes in one item per right click.
    local a_slots="100 102 106 108" d_slots="101 103 105" slot
    ctl click-slot 0 >/dev/null || fail "cannot pick up the dim walls"
    ctl wait 2
    for slot in $a_slots; do ctl click-slot "$slot" right >/dev/null; ctl wait 2; done
    ctl click-slot 1 >/dev/null || fail "cannot pick up the glass"
    ctl wait 2
    for slot in $d_slots; do ctl click-slot "$slot" right >/dev/null; ctl wait 2; done
    ctl click-slot 2 >/dev/null || fail "cannot pick up the cauldron"
    ctl wait 2
    ctl click-slot 104 >/dev/null; ctl wait 2
    ctl click-slot 3 >/dev/null || fail "cannot pick up the solid dim core"
    ctl wait 2
    ctl click-slot 107 >/dev/null; ctl wait 2
    local result
    result=$(ctl screen | jq -c '[.slots[] | select(.slot == 200)][0] // {}')
    echo "  result slot: $result"
    jq -e --arg id "$TANK" '.item == $id and .count == 1' <<<"$result" >/dev/null \
        || fail "the crafting table offered $result, expected 1 x $TANK"
    ctl click-slot 200 >/dev/null || fail "cannot take the crafted tank"
    ctl wait 3
    local took
    took=$(carried_item)
    [ "$took" = "$TANK" ] || fail "the cursor carries '$took' after the craft, expected $TANK"
    ctl click-slot 4 >/dev/null || fail "cannot put the crafted tank in the hotbar"
    ctl wait 3
    # One of each ingredient was used: the grid is empty and the inventory holds one tank.
    local left
    left=$(ctl screen | jq -c '[.slots[] | select(.slot >= 100 and .slot <= 108 and .item != null)]')
    [ "$left" = "[]" ] || fail "the crafting grid still holds $left after the craft"
    echo "  the grid is empty after the craft (every ingredient was consumed)"
    ctl close >/dev/null 2>&1 || true
    ctl wait 6
    local tanks
    tanks=$(inv_count "$TANK")
    echo "  dimensional tanks in the inventory: $tanks"
    [ "$tanks" = 1 ] || fail "the craft left $tanks tanks, expected 1"
    # The crafted item places the block (the player must be within reach, and not
    # standing in the target).
    stand 2 100 12
    ctl place 2 100 12 --item "$TANK" >/dev/null || fail "cannot place the crafted tank"
    ctl wait 6
    local placed_json placed
    placed_json=$(ctl block 2 100 12)
    echo "  block at 2,100,12: $placed_json"
    # A mod block reports `.block`; a vanilla one `.name`.
    placed=$(jq -r '.block // .name // .state // empty' <<<"$placed_json")
    [ "$placed" = "$TANK" ] || fail "the crafted tank placed '$placed' at 2,100,12"
    echo "  the crafted item placed $placed at 2,100,12"
}

# The chest's recipe tree (the four recipes slice 1 carried and no earlier leg
# crafted), following craft_tank's route: ingredients are given into hotbar
# slots 0-2, one item per right click into grid slots 100-108, the result read
# back at slot 200, taken to the cursor, the grid asserted empty, and the output
# parked in hotbar slot 6 (walls, eight after two batches) or 7 (the cores, each
# crafted centre reused by the next recipe). Grid layouts are the shipped
# recipes' own patterns (see the gate log cites).
open_table() {
    ctl interact 22 100 0
    ctl wait-for screen inventory --timeout 10 >/dev/null \
        || fail "the crafting table did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
}

# pick_place HOTBAR_SLOT GRID_SLOT...: pick the hotbar stack, right-click one
# item into each grid slot.
pick_place() { # pick_place FROM SLOT...
    local from=$1
    shift
    ctl click-slot "$from" >/dev/null || fail "cannot pick up hotbar slot $from"
    ctl wait 2
    local slot
    for slot in "$@"; do
        ctl click-slot "$slot" right >/dev/null || fail "cannot place into grid slot $slot"
        ctl wait 2
    done
}

# take_result ID COUNT PARK LABEL: assert the result slot, take it, assert the
# grid empty, park the output. SELFTEST=chestrecipes flips the dim_wall count.
take_result() { # take_result ID COUNT PARK LABEL
    local want_count=$2 result took left
    if [ "$SELFTEST" = chestrecipes ] && [ "$4" = dim_wall ]; then
        want_count=1
        echo "(selftest: asserting dim_wall crafts x1)"
    fi
    result=$(ctl screen | jq -c '[.slots[] | select(.slot == 200)][0] // {}')
    echo "  $4 result slot: $result"
    jq -e --arg id "$1" --argjson count "$want_count" \
        '.item == $id and .count == $count' <<<"$result" >/dev/null \
        || fail "expected $want_count x $1 from the $4 recipe; the crafting table offered $result"
    ctl click-slot 200 >/dev/null || fail "cannot take the crafted $4"
    ctl wait 3
    took=$(carried_item)
    [ "$took" = "$1" ] || fail "the cursor carries '$took' after the $4 craft, expected $1"
    left=$(ctl screen | jq -c '[.slots[] | select(.slot >= 100 and .slot <= 108 and .item != null)]')
    [ "$left" = "[]" ] || fail "the crafting grid still holds $left after the $4 craft"
    echo "  the grid is empty after the $4 craft (every ingredient was consumed)"
    ctl click-slot "$3" >/dev/null || fail "cannot park the crafted $4 in hotbar slot $3"
    ctl wait 3
}

craft_chest_tree() {
    echo "== the chest recipe tree crafts: dim_wall, dim_core, solid_dim_core, dimensional_chest =="
    ctl command "item replace entity @s hotbar.6 with minecraft:air" >/dev/null
    ctl command "item replace entity @s hotbar.7 with minecraft:air" >/dev/null
    ctl wait 4
    # dim_wall x4, twice over (aba / bcb / aba in iron, redstone, ender pearl);
    # the second batch merges onto the parked stack: eight walls for the chest.
    local batch
    for batch in 1 2; do
        ctl command "item replace entity @s hotbar.0 with minecraft:iron_ingot 4"
        ctl command "item replace entity @s hotbar.1 with minecraft:redstone 4"
        ctl command "item replace entity @s hotbar.2 with minecraft:ender_pearl 1"
        ctl wait 6
        stand 22 100 0
        open_table
        pick_place 0 100 102 106 108
        pick_place 1 101 103 105 107
        pick_place 2 104
        take_result dimstorage:dim_wall 4 6 dim_wall
        ctl close >/dev/null 2>&1 || true
        ctl wait 4
    done
    local walls
    walls=$(inv_count dimstorage:dim_wall)
    echo "  crafted dim_wall in the inventory: $walls"
    [ "$walls" = 8 ] || fail "two dim_wall crafts left $walls walls, expected 8"
    # dim_core x1 (aba / bcb / aba in iron, redstone, diamond), parked in slot 7.
    ctl command "item replace entity @s hotbar.0 with minecraft:iron_ingot 4"
    ctl command "item replace entity @s hotbar.1 with minecraft:redstone 4"
    ctl command "item replace entity @s hotbar.2 with minecraft:diamond 1"
    ctl wait 6
    stand 22 100 0
    open_table
    pick_place 0 100 102 106 108
    pick_place 1 101 103 105 107
    pick_place 2 104
    take_result dimstorage:dim_core 1 7 dim_core
    ctl close >/dev/null 2>&1 || true
    ctl wait 4
    # solid_dim_core x1 (aaa / aba / aaa): iron ring around the crafted dim_core.
    ctl command "item replace entity @s hotbar.0 with minecraft:iron_ingot 8"
    ctl wait 6
    stand 22 100 0
    open_table
    pick_place 0 100 101 102 103 105 106 107 108
    pick_place 7 104
    take_result dimstorage:solid_dim_core 1 7 solid_dim_core
    ctl close >/dev/null 2>&1 || true
    ctl wait 4
    # dimensional_chest x1 (aaa / aba / aaa): eight crafted walls around the
    # crafted solid_dim_core.
    stand 22 100 0
    open_table
    pick_place 6 100 101 102 103 105 106 107 108
    pick_place 7 104
    take_result dimstorage:dimensional_chest 1 6 dimensional_chest
    ctl close >/dev/null 2>&1 || true
    ctl wait 4
    local chests
    chests=$(inv_count dimstorage:dimensional_chest)
    echo "  crafted dimensional_chest in the inventory: $chests"
    [ "$chests" = 1 ] || fail "the chest craft left $chests dimensional chests, expected 1"
    echo "  the chest recipe tree crafted end to end from its own intermediates"
}

echo "== launch (Overworld arena, the package carries code and content) =="
if [ -n "$CONTROL_GAME" ]; then control_leg; fi
launch
arena
craft_tank
craft_chest_tree

echo "== four chests start empty; channels 2 and 3 are separate =="
ctl command "execute in minecraft:overworld run setblock 0 100 0 $BLOCK"
ctl command "execute in minecraft:overworld run setblock 4 100 0 $BLOCK"
ctl command "execute in minecraft:overworld run setblock 8 100 0 $BLOCK"
ctl command "execute in minecraft:overworld run setblock 16 100 0 $BLOCK"
ctl wait 4
# The channel command needs the player at the chest since 0.2.1.
ctl command "execute in minecraft:overworld run tp @s 10.5 100 2.5" >/dev/null
ctl wait 3
say "dimstorage channel 8 100 0 2"
ctl wait 6
ctl command "execute in minecraft:overworld run tp @s 18.5 100 2.5" >/dev/null
ctl wait 3
say "dimstorage channel 16 100 0 3"
ctl command "execute in minecraft:overworld run tp @s 0.5 100 3.5" >/dev/null
ctl wait 10
expect_info 0 100 0 "public / 1"
expect_info 8 100 0 "public / 2"
expect_info 16 100 0 "public / 3"
empty 0 100 0
empty 4 100 0
empty 8 100 0
empty 16 100 0

echo "== deposit 8 diamonds through the 54-slot menu =="
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5"
ctl wait 6
ctl command "item replace entity @s hotbar.0 with minecraft:diamond 8"
ctl wait 4
ctl select minecraft:diamond
ctl wait 4
ctl interact 0 100 0
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
menu_slots=$(ctl screen | jq '[.slots[] | select(.slot >= 300)] | length')
echo "menu slots: $menu_slots"
[ "$menu_slots" = 54 ] || fail "the chest menu shows $menu_slots slots, expected 54"
ctl click-slot 0 >/dev/null || fail "cannot pick up the hotbar stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the chest slot"
ctl wait 4
carried=$(carried_count)
[ "$carried" = 0 ] || fail "the cursor still carries $carried after the deposit"
ctl close >/dev/null 2>&1 || true
ctl wait 10
if [ "$SELFTEST" = 1 ] || [ "$SELFTEST" = chest ]; then
    # Deliberately wrong: B is on the same frequency, so it must hold them.
    echo "(selftest: asserting the shared chest is empty)"
    empty 4 100 0
else
    has 4 100 0 minecraft:diamond 8
fi
has 0 100 0 minecraft:diamond 8
empty 8 100 0
empty 16 100 0
echo "A=$(slots 0 100 0)"
echo "B=$(slots 4 100 0)"

echo "== cross-dimension: an End chest on public/1 shows the Overworld's diamonds =="
# Gaps item 10: the store key is dimension-free, so a chest placed in The End on
# public/1 must show the 8 diamonds deposited in the Overworld above, and an End
# chest on public/2 must stay empty. The player is in The End for every read
# (ctl container/block and the mod's commands resolve in the player's dimension).
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 6
local_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 0 | jq -r '.loaded // false')" = true ]; then
        local_loaded=true
        break
    fi
done
[ "$local_loaded" = true ] || fail "the End arena chunk never loaded"
ctl command "execute in minecraft:the_end run fill -8 99 -8 24 99 24 minecraft:stone"
ctl command "execute in minecraft:the_end run fill -8 100 -8 24 110 24 minecraft:air"
ctl command "execute in minecraft:the_end run kill @e[type=!player]"
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 10
ctl command "execute in minecraft:the_end run setblock 0 100 0 $BLOCK"
ctl command "execute in minecraft:the_end run setblock 8 100 0 $BLOCK"
ctl wait 6
echo "  block(end 0,100,0): $(ctl block 0 100 0)"
stand_end 8 100 0
say "dimstorage channel 8 100 0 2"
ctl wait 30
expect_info_end 0 100 0 "public / 1 (1/54 slots, 8 items)"
expect_info_end 8 100 0 "public / 2"
if [ "$SELFTEST" = xdim ]; then
    # Deliberately wrong: the End chest shares public/1, so it holds the diamonds.
    echo "(selftest: asserting the End public/1 chest is empty)"
    has 0 100 0 minecraft:diamond 0
else
    has 0 100 0 minecraft:diamond 8
fi
empty 8 100 0
echo "  the End public/1 chest shows the Overworld's 8 diamonds; the End public/2 chest is empty"
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
has 0 100 0 minecraft:diamond 8

echo "== withdraw one diamond through the menu =="
ctl interact 0 100 0
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the chest did not reopen its menu"
# Take the whole stack, place one in the hotbar with a right-click, put the
# remaining seven back. The menu's withdrawal is the left-click take; the
# right-click is vanilla's one-item placement.
ctl click-slot 300 >/dev/null || fail "cannot take the chest stack"
ctl wait 3
carried=$(carried_count)
echo "  carried after take: $carried"
[ "$carried" = 8 ] || fail "the menu took $carried diamonds, expected 8"
ctl click-slot 0 right >/dev/null || fail "cannot place one diamond in the hotbar"
ctl wait 3
carried=$(carried_count)
echo "  carried after placing one: $carried"
[ "$carried" = 7 ] || fail "the menu left $carried diamonds on the cursor, expected 7"
ctl click-slot 300 >/dev/null || fail "cannot put the remaining diamonds back"
ctl wait 3
carried=$(carried_count)
[ "$carried" = 0 ] || fail "the cursor still carries $carried after the withdrawal"
ctl close >/dev/null 2>&1 || true
ctl wait 10
has 0 100 0 minecraft:diamond 7
has 4 100 0 minecraft:diamond 7
one=$(inv_count minecraft:diamond)
echo "  diamond in the inventory: $one"
[ "$one" = 1 ] || fail "the menu gave $one diamonds, expected 1"

echo "== a channel-2 chest is isolated =="
ctl container 8 100 0 minecraft:emerald 3
ctl wait 8
has 8 100 0 minecraft:emerald 3
has 0 100 0 minecraft:emerald 0
has 8 100 0 minecraft:diamond 0
empty 16 100 0

echo "== a vanilla barrel never shares =="
ctl command "execute in minecraft:overworld run setblock 12 100 0 minecraft:barrel"
ctl wait 4
ctl container 12 100 0 minecraft:stick 7
ctl wait 8
has 12 100 0 minecraft:stick 7
has 0 100 0 minecraft:stick 0
has 8 100 0 minecraft:stick 0
has 12 100 0 minecraft:diamond 0
has 12 100 0 minecraft:emerald 0
echo "  barrel=$(slots 12 100 0)"

echo "== an owned chest keeps its owner through a retune =="
# Gaps item 1, the owner half: /dimstorage own names the executing player as the
# frequency's owner, a channel change keeps that owner (the store is keyed by the
# full frequency), and /dimstorage info reads the owned label back. A fresh z=4
# row and fresh channel numbers keep every earlier leg untouched.
ctl command "execute in minecraft:overworld run setblock 0 100 4 $BLOCK"
ctl command "execute in minecraft:overworld run setblock 8 100 4 $BLOCK"
ctl wait 6
stand 0 100 4
say "dimstorage own 0 100 4"
ctl wait 6
owner_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$owner_line")
echo "  own(0,100,4): $owner_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$owner_line'"
if [ "$SELFTEST" = own ]; then
    # Deliberately wrong: the chest is owned now, so it no longer reads public.
    echo "(selftest: asserting the owned chest reads public)"
    expect_info 0 100 4 "public / 1"
fi
expect_info 0 100 4 "$owner / 1"
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3"
ctl wait 4
stand 0 100 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
say "dimstorage put 0 100 4 3"
ctl wait 8
has 0 100 4 minecraft:emerald 3
# The retune keeps the owner: the chest now shows the owner's channel 42 (fresh,
# empty), so the emeralds stayed on the owner's channel 1.
stand 0 100 4
say "dimstorage channel 0 100 4 42"
ctl wait 8
expect_info 0 100 4 "$owner / 42"
empty 0 100 4
# The differential: a public chest on the same channel number is a different key.
stand 8 100 4
say "dimstorage channel 8 100 4 42"
ctl wait 8
expect_info 8 100 4 "public / 42"
empty 8 100 4
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 1"
ctl wait 4
stand 8 100 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
say "dimstorage put 8 100 4 1"
ctl wait 8
has 8 100 4 minecraft:emerald 1
has 0 100 4 minecraft:emerald 0
echo "  public/42 took one emerald; the owned/42 chest beside it stayed empty"
# Home again: the retune kept both the owner and the channel-1 contents.
stand 0 100 4
say "dimstorage channel 0 100 4 1"
ctl wait 8
expect_info 0 100 4 "$owner / 1"
has 0 100 4 minecraft:emerald 3
echo "  the owned chest read back its channel-1 emeralds after the round trip"

echo "== the tank: channel 1 shares a bucket, channel 2 holds its own fluid =="
ctl command "execute in minecraft:overworld run setblock 0 100 8 $TANK"
ctl command "execute in minecraft:overworld run setblock 4 100 8 $TANK"
ctl command "execute in minecraft:overworld run setblock 8 100 8 $TANK"
ctl command "execute in minecraft:overworld run setblock 20 100 8 $TANK"
ctl wait 6
# The tank at 8,100,8 moves to channel 2, and 20,100,8 to channel 3, which is never filled.
stand 8 100 8
say "dimstorage channel 8 100 8 2"
ctl wait 4
stand 20 100 8
say "dimstorage channel 20 100 8 3"
ctl wait 6
expect_tank 0 100 8 "public / 1 (0 / 16000 mB, empty)"
expect_tank 8 100 8 "public / 2 (0 / 16000 mB, empty)"
# A bucket is unstackable, so the harness puts one in a fixed hotbar slot to hold.
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl command "item replace entity @s hotbar.1 with minecraft:lava_bucket 1"
ctl wait 6
stand 0 100 8
use_on minecraft:water_bucket 0 100 8
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
if [ "$SELFTEST" = tank ]; then
    # Deliberately wrong: the sibling tank of channel 1 holds the same fluid.
    echo "(selftest: asserting the shared tank is empty)"
    expect_tank 4 100 8 "(0 / 16000 mB, empty)"
else
    expect_tank 4 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
fi
expect_tank 8 100 8 "(0 / 16000 mB, empty)"
expect_tank 20 100 8 "(0 / 16000 mB, empty)"
echo "  channel 1 shared the bucket; channel 2 and the unused channel 3 stayed empty"

echo "== an empty bucket drains the channel; a second fluid stays on its channel =="
stand 4 100 8
use_on minecraft:bucket 4 100 8
expect_tank 0 100 8 "public / 1 (0 / 16000 mB, empty)"
expect_tank 4 100 8 "public / 1 (0 / 16000 mB, empty)"
water_buckets=$(inv_count minecraft:water_bucket)
echo "  water buckets after the drain: $water_buckets (the drained bucket came back full)"
[ "$water_buckets" = 1 ] || fail "the drain left $water_buckets water buckets, expected 1"

echo "== the tank comparator reads one strength per bucket (3000 mB drives power 3) =="
# A fresh row at z=16, clear of every earlier phase. Both channels are empty here (channel 1
# was just drained, channel 2 not yet filled), so tank A on public/1 filled with three buckets
# must drive its comparator's wire to power 3 (upstream: amount / 1000), and tank B on public/2
# must read 0. The engine reads the block in the comparator's facing direction, so the
# comparators face west back at their tanks and the wires sit one cell further east. A vanilla
# composter[level=7] comparator pair echoes beside them as the dispatch probe control.
ctl command "execute in minecraft:overworld run fill -2 100 16 20 100 16 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run setblock 0 100 16 $TANK"
ctl command "execute in minecraft:overworld run setblock 8 100 16 $TANK"
ctl wait 6
stand 8 100 16
say "dimstorage channel 8 100 16 2"
ctl wait 6
expect_tank 0 100 16 "public / 1 (0 / 16000 mB, empty)"
expect_tank 8 100 16 "public / 2 (0 / 16000 mB, empty)"
# Fill channel 1 through the z=8 tank, not tank A: bucket clicks aimed at a tank spray stray
# water into neighbouring cells (measured three times at the z=16 wire cell: water[level=1],
# air after the flow broke the wire, water[level=5] — from both stand sides), and the channel
# is shared, so tank A reads the same 3000 mB with no click ever aimed near the comparator row.
for _ in 1 2 3; do
    stand 0 100 8
    ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
    ctl wait 3
    use_on minecraft:water_bucket 0 100 8
done
expect_tank 0 100 16 "public / 1 (3000 / 16000 mB of minecraft:water)"
# The comparators and wires go in after the bucket work, and their cells are cleared first in
# case any earlier click left water standing there. A comparator reads its block when placed,
# as the composter control below proves in this same harness, and the tick mirror is already
# publishing 3 by then.
for x in 1 2 9 10 16 17 18; do
    ctl command "execute in minecraft:overworld run setblock $x 100 16 minecraft:air" >/dev/null
done
for c in 1 9 17; do
    ctl command "execute in minecraft:overworld run setblock $c 100 16 minecraft:comparator[facing=west]" >/dev/null
done
for w in 2 10 18; do
    ctl command "execute in minecraft:overworld run setblock $w 100 16 minecraft:redstone_wire" >/dev/null
done
ctl command "execute in minecraft:overworld run setblock 16 100 16 minecraft:composter[level=7]" >/dev/null
ctl wait 40
a_state=$(block_state_of 2 100 16); a_power=$(comparator_power 2 100 16)
b_state=$(block_state_of 10 100 16); b_power=$(comparator_power 10 100 16)
c_state=$(block_state_of 18 100 16)
echo "  comparator wires: public/1 tank=$a_state (power $a_power), public/2 tank=$b_state (power $b_power), composter control=$c_state"
if [ "$SELFTEST" = cmp ]; then
    # Deliberately wrong: three buckets read strength 3, not 0.
    [ "$a_power" = 3 ] || fail "SELFTEST cmp: the public/1 tank wire offered '$a_state' (power '$a_power'), not the real 3; the flipped assertion cannot be evaluated"
    fail "SELFTEST cmp: the public/1 tank wire read power $a_power (the real assertion); the flipped assertion 'it reads 0' fails, so the real one can fail"
fi
[ "$a_power" = 3 ] || fail "a 3000 mB tank should drive wire power 3 (amount / 1000), got '$a_state'"
[ "$b_power" = 0 ] || fail "an empty public/2 tank should drive wire power 0, got '$b_state'"
echo "  a 3000 mB tank drives power 3 and an empty tank drives 0"
# Drain channel 1 back to empty (again through the z=8 tank) so the cap leg below starts
# from the state it always assumed. A click the tank's handler cannot serve opens the
# tank's menu instead of moving fluid (upstream's too), so click at most six times,
# closing the menu each time, and stop once the channel reads empty.
for _ in 1 2 3 4 5 6; do
    stand 0 100 8
    ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1" >/dev/null
    ctl wait 3
    use_on minecraft:bucket 0 100 8
    drained=$(info 0 100 8)
    case "$drained" in
        *"(0 / 16000 mB, empty)"*) break ;;
    esac
done
expect_tank 0 100 16 "public / 1 (0 / 16000 mB, empty)"
ctl wait 20

echo "== auto-eject pushes 100 mB per tick to a neighbour tank =="
# Upstream's ejectLiquid: every server tick, each side that holds a fluid handler takes up to
# 100 mB from the channel (skipping same-frequency tanks). Source S on public/5 beside receiver
# R on public/6 at z=21 (the southeast stand stays over the arena floor there); S filled with
# three buckets, eject toggled on, then bounded ticks must
# move the whole 3000 mB across (30 ticks at the upstream rate). The differential pair (public/7
# source, public/8 receiver, eject never toggled on) must not move at all.
ctl command "execute in minecraft:overworld run fill -2 100 21 12 100 21 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run setblock 0 100 21 $TANK"
ctl command "execute in minecraft:overworld run setblock 1 100 21 $TANK"
ctl command "execute in minecraft:overworld run setblock 4 100 21 $TANK"
ctl command "execute in minecraft:overworld run setblock 5 100 21 $TANK"
ctl wait 6
stand 0 100 21
say "dimstorage channel 0 100 21 5"
ctl wait 6
stand 1 100 21
say "dimstorage channel 1 100 21 6"
ctl wait 6
stand 4 100 21
say "dimstorage channel 4 100 21 7"
ctl wait 6
stand 5 100 21
say "dimstorage channel 5 100 21 8"
ctl wait 6
# Fill from the west: the southeast stand's click ray to the source crosses the receiver tank
# east of it (measured: clicks landed but the source stayed empty). From the west the ray
# crosses only empty cells.
stand_west_some() { # stand_west_some X Y Z
    ctl command "execute in minecraft:overworld run tp @s $(($1 - 2)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 3 >/dev/null
}
for _ in 1 2 3; do
    stand_west_some 0 100 21
    ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
    ctl wait 3
    use_on minecraft:water_bucket 0 100 21
done
stand_west_some 4 100 21
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
use_on minecraft:water_bucket 4 100 21
expect_tank 0 100 21 "public / 5 (3000 / 16000 mB of minecraft:water)"
expect_tank 1 100 21 "public / 6 (0 / 16000 mB, empty)"
expect_tank 4 100 21 "public / 7 (1000 / 16000 mB of minecraft:water)"
expect_tank 5 100 21 "public / 8 (0 / 16000 mB, empty)"
stand 0 100 21
say "dimstorage eject 0 100 21"
ctl wait 4
eject_reply=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 'auto-eject' || true)
echo "  the player was told: $eject_reply"
grep -q 'auto-eject: on' <<<"$eject_reply" || fail "the eject toggle did not report on: $eject_reply"
expect_tank 0 100 21 "[auto-eject on]"
ctl wait 60
src_line=$(info 0 100 21)
dst_line=$(info 1 100 21)
echo "  after 60 ticks: source=$src_line receiver=$dst_line"
if [ "$SELFTEST" = eject ]; then
    # Deliberately wrong: the eject moved the source's 3000 mB across, it did not stay put.
    echo "(selftest: asserting nothing moved)"
    case "$dst_line" in
        *"(0 / 16000 mB, empty)"*) ;;
        *) fail "SELFTEST eject: the receiver readout '$dst_line' is not empty, so the flipped assertion fails as required" ;;
    esac
    fail "SELFTEST eject: the flipped assertion passed (nothing moved), so it proves nothing"
fi
expect_tank 0 100 21 "public / 5 (0 / 16000 mB, empty)"
expect_tank 1 100 21 "public / 6 (3000 / 16000 mB of minecraft:water)"
expect_tank 4 100 21 "public / 7 (1000 / 16000 mB of minecraft:water)"
expect_tank 5 100 21 "public / 8 (0 / 16000 mB, empty)"
echo "  eject moved 3000 mB source to receiver in bounded ticks; the eject-off pair did not move"

stand 8 100 8
use_on minecraft:lava_bucket 8 100 8
expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
expect_tank 0 100 8 "(0 / 16000 mB, empty)"
echo "  a lava bucket filled only the channel-2 tank"

echo "== a tank channel caps at sixteen buckets =="
# A bucket is unstackable, so the harness refills one hotbar slot before each fill.
held_before_cap=$(inv_count minecraft:water_bucket)
stand 0 100 8
for _ in $(seq 1 16); do
    # The harness player drifts out of reach over many cycles, so it is put back.
    stand 0 100 8
    ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null \
        || fail "cannot hand the player a water bucket"
    ctl wait 3
    use_on minecraft:water_bucket 0 100 8
done
expect_tank 0 100 8 "public / 1 (16000 / 16000 mB of minecraft:water)"
echo "  water buckets left after 16 fills: $(inv_count minecraft:water_bucket)"
# The 17th bucket does not fit: the interaction is refused before anything moves,
# the tank stays at its cap and the bucket is not emptied. The tank's own saved
# compound is read too, so the refusal is proven on both sides of the capability.
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 0 100 8
before17=$(inv_count minecraft:water_bucket)
compound_before=$(tank_compound 0 100 8)
echo "  block compound before the 17th fill: $compound_before"
use_on minecraft:water_bucket 0 100 8
after17=$(inv_count minecraft:water_bucket)
compound_after=$(tank_compound 0 100 8)
echo "  water buckets around the refused 17th fill: $before17 -> $after17"
[ "$after17" = "$before17" ] || fail "the 17th bucket was emptied into a full tank ($before17 -> $after17)"
[ "$compound_after" = "$compound_before" ] \
    || fail "the refused 17th fill changed the tank's own compound: '$compound_before' -> '$compound_after'"
case "$compound_after" in
    *Amount:16000*minecraft:water*|*minecraft:water*Amount:16000*) ;;
    *) fail "the full tank's own compound reads '$compound_after', not 16000 of water" ;;
esac
if [ "$SELFTEST" = capacity ]; then
    # Deliberately wrong: a refused fill does not raise the channel past its cap.
    echo "(selftest: asserting the channel took the refused 17th bucket)"
    expect_tank 0 100 8 "public / 1 (17000 / 16000 mB of minecraft:water)"
else
    expect_tank 0 100 8 "public / 1 (16000 / 16000 mB of minecraft:water)"
fi

echo "== a drain is committed at access; a stale sibling cannot restore it =="
# Freeze the clock so no block entity ticks between draining a bucket through tank
# A (0,100,8) and removing sibling B (4,100,8). B's saved compound then still says
# 16,000 while the channel has lost the bucket — the restart the review names.
# The drain must be in the channel before the click reports success.
ctl command "tick freeze" >/dev/null
sleep 1
stand 0 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1" >/dev/null
sleep 1
ctl select minecraft:bucket >/dev/null
ctl interact 0 100 8 >/dev/null || fail "using the empty bucket on the tank failed"
sleep 2
ctl command "execute in minecraft:overworld run setblock 4 100 8 minecraft:air" >/dev/null
sleep 1
frozen_buckets=$(inv_count minecraft:water_bucket)
echo "  water buckets after the frozen drain: $frozen_buckets"
[ "$frozen_buckets" = 1 ] || fail "the frozen drain gave $frozen_buckets water buckets, expected 1"
if [ "$SELFTEST" = transfer ]; then
    # Deliberately wrong: the drain is committed, so the channel holds 15,000.
    drained=16000
else
    drained=15000
fi
frozen_compound=$(tank_compound 0 100 8)
echo "  block compound before the relaunch: $frozen_compound"
case "$frozen_compound" in
    *"Amount:$drained"*minecraft:water*|*minecraft:water*"Amount:$drained"*) ;;
    *) fail "the drained tank's own compound reads '$frozen_compound', not $drained of water" ;;
esac
ctl save >/dev/null
stop_game
launch
expect_tank 0 100 8 "public / 1 ($drained / 16000 mB of minecraft:water)"
compound=$(tank_compound 0 100 8)
echo "  block compound after the relaunch: $compound"
case "$compound" in
    *"Amount:$drained"*minecraft:water*|*minecraft:water*"Amount:$drained"*) ;;
    *) fail "after the relaunch the drained tank's own compound reads '$compound', not $drained of water" ;;
esac
[ "$(ctl block 4 100 8 | jq -r '.block // .name // empty')" = "minecraft:air" ] \
    || fail "the sibling tank at 4,100,8 was not removed"
echo "  the channel stayed at $drained mB after removing the stale sibling and relaunching"

has 0 100 0 minecraft:diamond 7
echo "== breaking a tank drops it (survival) and leaves the store intact =="
# A creative break drops nothing, so this leg plays in survival with a pickaxe,
# over a hopper that catches the drop. A chest gone through a hopper would hand
# the channel's diamonds down instead (a hopper pulls from a container above it),
# which is why the chest's table is rolled directly with /loot instead.
ctl command "execute in minecraft:overworld run setblock 2 99 12 minecraft:hopper"
ctl wait 6
ctl give minecraft:iron_pickaxe 1
ctl wait 4
ctl select minecraft:iron_pickaxe
ctl wait 4
ctl command "gamemode survival @s"
ctl wait 4
stand 2 100 12
ctl break 2 100 12 >/dev/null || fail "cannot break the tank at 2,100,12"
ctl wait 40
ctl command "gamemode creative @s"
ctl wait 4
has 2 99 12 "$TANK" 1
echo "  hopper(2,99,12)=$(slots 2 99 12)"
expect_tank 0 100 8 "public / 1 (15000 / 16000 mB of minecraft:water)"
has 0 100 0 minecraft:diamond 7
expect_info 0 100 0 "public / 1"
ctl command "execute in minecraft:overworld run setblock 2 100 12 $TANK"
ctl wait 10
expect_tank 2 100 12 "public / 1 (15000 / 16000 mB of minecraft:water)"
echo "  a fresh tank found the channel's water after the break"

echo "== a broken tank drops its frequency and the placed copy takes it back =="
# Slice 9 proved the chest's dimstorage:frequency component in game; the tank went
# through the same block_drops hook and Placed item Part by construction only. A tank
# retuned to a fresh channel 11 is filled, broken in survival over a hopper, its drop
# moved into the inventory and read back, then placed again: /dimstorage info must read
# channel 11 with the water. A plain tank item (no component) on public/1 is the
# differential. Fresh cells on the z=20 row (x=8..12) keep every earlier leg untouched.
ctl command "execute in minecraft:overworld run setblock 8 100 20 $TANK"
ctl command "execute in minecraft:overworld run setblock 8 99 20 minecraft:hopper"
ctl wait 6
stand 8 100 20
say "dimstorage channel 8 100 20 11"
ctl wait 8
expect_tank 8 100 20 "public / 11 (0 / 16000 mB, empty)"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 8 100 20
use_on minecraft:water_bucket 8 100 20
expect_tank 8 100 20 "public / 11 (1000 / 16000 mB of minecraft:water)"
ctl give minecraft:iron_pickaxe 1
ctl wait 4
ctl select minecraft:iron_pickaxe
ctl wait 4
ctl command "gamemode survival @s"
ctl wait 4
stand 8 100 20
ctl break 8 100 20 >/dev/null || fail "cannot break the tank at 8,100,20"
ctl wait 40
ctl command "gamemode creative @s"
ctl wait 4
has 8 99 20 "$TANK" 1
echo "  hopper(8,99,20)=$(slots 8 99 20)"
ctl command "item replace entity @s hotbar.0 from block 8 99 20 container.0"
ctl wait 4
held_json=$(ctl inventory)
tank_id=$(jq -r '.hotbar[0].item // ""' <<<"$held_json")
tank_comp=$(jq -r '.hotbar[0].components // ""' <<<"$held_json")
echo "  hotbar tank after the hopper move: id=$tank_id components=$tank_comp"
[ "$tank_id" = "$TANK" ] \
    || fail "the hopper move handed the player '$tank_id', not $TANK: $(jq -c '.hotbar' <<<"$held_json")"
grep -q 'public,11' <<<"$tank_comp" \
    || fail "the dropped tank carries no public,11 frequency component: components='$tank_comp'"
# The hopper's funnel top is not a full clickable face and a right click on it opens
# its GUI, so the placement cell gets a plain stone support first (the hopper's
# capture job is done).
ctl command "execute in minecraft:overworld run setblock 8 99 20 minecraft:stone"
ctl wait 4
ctl select 1 || fail "cannot select the tank in hotbar slot 1"
ctl wait 3
ctl place 8 100 20 || fail "cannot place the dropped tank back at 8,100,20"
ctl wait 10
if [ "$SELFTEST" = tankfreq ]; then
    # Deliberately wrong: the placed copy took the component's public/11, not 12.
    # (Never "public / 1" here: it is a substring of "public / 11" and could not fail.)
    echo "(selftest: asserting the placed-back tank reads channel 12)"
    expect_tank 8 100 20 "public / 12"
fi
expect_tank 8 100 20 "public / 11 (1000 / 16000 mB of minecraft:water)"
echo "  the placed-back tank reads public/11 with the channel's water"
# The differential: a plain tank item (no component) places on the default channel.
ctl command "item replace entity @s hotbar.0 with $TANK 1"
ctl wait 4
ctl select 1 >/dev/null
ctl wait 3
ctl place 12 100 20 || fail "cannot place the plain tank at 12,100,20"
ctl wait 10
expect_tank 12 100 20 "public / 1 (15000 / 16000 mB of minecraft:water)"
echo "  a plain tank places on public/1 as before"

echo "== a tank placed into water is waterlogged; an empty bucket takes that water first =="
# Slice 2's coverage row: "tank waterlogged state | not ported - the glass template
# has no waterlogged property; upstream is SimpleWaterloggedBlock". The tank block
# declares the property and its placement hook reads the fluid at the position
# (vanilla's SimpleWaterloggedBlock.getStateForPlacement): placed into a water cell
# it reads waterlogged=true, placed in air waterlogged=false. Upstream's tank is a
# SimpleWaterloggedBlock, so the water its state holds is the block's own: an empty
# bucket takes it before the tank's channel (the hand turns into a water bucket and
# the property clears, the channel untouched). A non-waterlogged tank holds no such
# water, so the same click goes to the channel, which drains as before.
ctl command "execute in minecraft:overworld run fill -2 100 22 24 101 24 minecraft:air" >/dev/null
ctl wait 4
# The differential first, on a dry cell (bucket clicks around a tank spray stray
# water into neighbouring cells, so the dry read must precede the wet one, and the
# cell sits at x=20, clear of every earlier click).
stand 20 100 22
ctl command "item replace entity @s hotbar.0 with $TANK 1"
ctl wait 4
before_dry=$(block_state_of 20 100 22)
echo "  the differential cell before placement: $before_dry"
case "$before_dry" in
    minecraft:air*) ;;
    *) fail "the differential cell 20,100,22 is '$before_dry', not air" ;;
esac
ctl place 20 100 22 --item "$TANK" >/dev/null || fail "cannot place the plain tank at 20,100,22"
ctl wait 6
dry_state=$(block_state_of 20 100 22)
echo "  tank placed in air: $dry_state"
case "$dry_state" in
    *waterlogged=false*) ;;
    *) fail "the tank placed in air reads '$dry_state', not waterlogged=false" ;;
esac
# The tank placed into a water cell: the placement hook sees the water there.
stand 0 100 22
ctl command "item replace entity @s hotbar.0 with $TANK 1"
ctl wait 4
ctl command "execute in minecraft:overworld run setblock 0 100 22 minecraft:water"
ctl place 0 100 22 --item "$TANK" >/dev/null || fail "cannot place the tank into the water at 0,100,22"
ctl wait 6
wet_state=$(block_state_of 0 100 22)
echo "  tank placed into water: $wet_state"
if [ "$SELFTEST" = waterlog ]; then
    # Deliberately wrong: the tank was placed into water, so it is waterlogged.
    echo "(selftest: must fail) the tank placed into water is asserted to read waterlogged=false"
    case "$wet_state" in
        *waterlogged=false*) ;;
        *) fail "SELFTEST waterlog: expected waterlogged=false, the tank offered '$wet_state'" ;;
    esac
    fail "SELFTEST waterlog: the flipped assertion passed, so it proves nothing"
fi
case "$wet_state" in
    *waterlogged=true*) ;;
    *) fail "the tank placed into water reads '$wet_state', not waterlogged=true" ;;
esac
# The waterlogged state comes before the channel: an empty bucket takes the
# state's water (the hand becomes a water bucket, the property clears) and the
# channel keeps its amount.
stand 0 100 22
say "dimstorage channel 0 100 22 13"
ctl wait 8
expect_tank 0 100 22 "public / 13 (0 / 16000 mB, empty)"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
use_on minecraft:water_bucket 0 100 22
expect_tank 0 100 22 "public / 13 (1000 / 16000 mB of minecraft:water)"
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1"
ctl wait 4
use_on minecraft:bucket 0 100 22
held_after=$(ctl inventory | jq -r '.hotbar[0].item // ""')
echo "  the hand after the waterlogged pickup: $held_after"
[ "$held_after" = minecraft:water_bucket ] \
    || fail "the waterlogged pickup left '$held_after' in the hand, not minecraft:water_bucket"
dry_after=$(block_state_of 0 100 22)
echo "  the tank after the waterlogged pickup: $dry_after"
case "$dry_after" in
    *waterlogged=false*) ;;
    *) fail "the tank after the waterlogged pickup reads '$dry_after', not waterlogged=false" ;;
esac
after_pickup=$(info 0 100 22)
echo "  the channel after the waterlogged pickup: $after_pickup"
if [ "$SELFTEST" = waterpickup ]; then
    # Deliberately wrong: the pickup does not touch the channel.
    echo "(selftest: must fail) the waterlogged tank is asserted to have drained its channel"
    case "$after_pickup" in
        *"(0 / 16000 mB, empty)"*) ;;
        *) fail "SELFTEST waterpickup: expected the channel drained, the tank offered '$after_pickup'" ;;
    esac
    fail "SELFTEST waterpickup: the flipped assertion passed, so it proves nothing"
fi
case "$after_pickup" in
    *"(1000 / 16000 mB of minecraft:water)"*) ;;
    *) fail "the waterlogged pickup changed the channel: '$after_pickup'" ;;
esac
# The differential: the same empty-bucket click on the now non-waterlogged tank
# goes to the channel, which drains as before.
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1"
ctl wait 4
use_on minecraft:bucket 0 100 22
expect_tank 0 100 22 "public / 13 (0 / 16000 mB, empty)"
echo "  the same empty bucket on the non-waterlogged tank drained the channel"
# And the ordinary in/out pair still moves exactly one bucket each way.
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
use_on minecraft:water_bucket 0 100 22
expect_tank 0 100 22 "public / 13 (1000 / 16000 mB of minecraft:water)"
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1"
ctl wait 4
use_on minecraft:bucket 0 100 22
expect_tank 0 100 22 "public / 13 (0 / 16000 mB, empty)"
echo "  a bucket in and out of the non-waterlogged tank moved exactly 1000 mB each way"

echo "== a locked tank refuses the bucket; the same click after unlocking lands =="
# Slice 10's coverage row: "tank lock | not ported - assessed separately at the gate
# (upstream eject does not consult locked); deferred with the owner screens".
# Upstream keeps `locked` on the shared BlockEntityFrequencyOwner (persisted, default
# false) and answers a null fluid handler while it is set; its lock button is on the
# deferred screen, so the port's headless stand-in is /dimstorage lock <pos>, gated by
# the same owner/operator rule as channel and own. A locked tank refuses every
# transfer through it; its channel stays exactly as it was.
ctl command "execute in minecraft:overworld run fill -1 99 28 5 99 33 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 28 5 102 33 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
stand 0 100 30
ctl command "item replace entity @s hotbar.0 with $TANK 1"
ctl wait 4
ctl place 0 100 30 --item "$TANK" >/dev/null || fail "cannot place the lock tank at 0,100,30"
ctl wait 8
say "dimstorage own 0 100 30"
ctl wait 8
expect_tank 0 100 30 " / 1 (0 / 16000 mB, empty)"
say "dimstorage channel 0 100 30 14"
ctl wait 8
expect_tank 0 100 30 " / 14 (0 / 16000 mB, empty)"
say "dimstorage lock 0 100 30"
ctl wait 8
lock_reply=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'DimStorage lock' <<<"$lock_reply" || echo '(nothing)')"
grep -q 'DimStorage lock: on' <<<"$lock_reply" \
    || fail "the lock command did not answer 'DimStorage lock: on': $lock_reply"
expect_tank 0 100 30 " / 14 (0 / 16000 mB, empty) [locked]"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 0 100 30
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
locked_buckets=$(inv_count minecraft:water_bucket)
ctl interact 0 100 30 >/dev/null || fail "using the water bucket on the locked tank failed"
ctl wait 6
locked_after=$(inv_count minecraft:water_bucket)
locked_told=$(ctl messages 8 | jq -r '.chat[]?')
locked_compound=$(tank_compound 0 100 30)
echo "  water buckets around the locked click: $locked_buckets -> $locked_after"
echo "  the tank compound after the locked click: $locked_compound"
echo "  the player was told: $(grep -m1 -i 'locked' <<<"$locked_told" || echo '(nothing)')"
if [ "$SELFTEST" = lock ]; then
    # Deliberately wrong: the locked tank refused the bucket, so its channel is empty.
    echo "(selftest: must fail) the locked tank is asserted to have taken the bucket"
    expect_tank 0 100 30 " / 14 (1000 / 16000 mB of minecraft:water)"
fi
[ "$locked_after" = "$locked_buckets" ] \
    || fail "the locked tank took the bucket ($locked_buckets -> $locked_after)"
grep -qi 'locked' <<<"$locked_told" \
    || fail "the player was not told the tank is locked: $locked_told"
case "$locked_compound" in
    *minecraft:water*) fail "the locked tank holds water: '$locked_compound'" ;;
esac
expect_tank 0 100 30 " / 14 (0 / 16000 mB, empty) [locked]"
say "dimstorage lock 0 100 30"
ctl wait 8
unlock_reply=$(ctl messages 8 | jq -r '.chat[]?')
grep -q 'DimStorage lock: off' <<<"$unlock_reply" \
    || fail "the unlock command did not answer 'DimStorage lock: off': $unlock_reply"
unlocked_line=$(info 0 100 30)
echo "  info(0,100,30): $unlocked_line"
case "$unlocked_line" in
    *"[locked]"*) fail "the unlocked tank still reads [locked]: $unlocked_line" ;;
esac
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 0 100 30
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
ctl interact 0 100 30 >/dev/null || fail "using the water bucket on the unlocked tank failed"
ctl wait 8
expect_tank 0 100 30 " / 14 (1000 / 16000 mB of minecraft:water)"
landed_compound=$(tank_compound 0 100 30)
echo "  the tank compound after the unlocked click: $landed_compound"
case "$landed_compound" in
    *Amount:1000*water*|*water*Amount:1000*) ;;
    *) fail "the unlocked click left '$landed_compound', not 1000 of water" ;;
esac
echo "  the unlocked tank took exactly one bucket; the locked click before it moved nothing"

echo "== a tank owned by another player refuses the bucket; the player's own tank takes one =="
# Slice 11's coverage row: "access rule (operator, or public/already the player's owner) |
# unit only -- ... not asserted in game". Upstream gates useItemOn on canAccess (public, or
# owner == player) and answers "Access Denied!" otherwise, for the tank as well as the chest
# (BlockEntityDimTank.useItemOn). A fresh z=34 row keeps every earlier leg untouched; the
# foreign frequency is written straight into the block entity compound (the owner screen is
# deferred, and /dimstorage own can only make the executing player the owner).
ctl command "execute in minecraft:overworld run fill -1 99 34 12 99 37 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 34 12 102 37 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run setblock 0 100 34 $TANK"
ctl command "execute in minecraft:overworld run setblock 8 100 34 $TANK"
ctl wait 6
foreign=0123456789abcdef0123456789abcdef
# Retune to a fresh channel first so the tank's mirror is empty, then make it another
# player's frequency: the merge only changes the owner text, the channel stays 22.
stand 0 100 34
say "dimstorage channel 0 100 34 22"
ctl wait 8
# Positive control at the same cell first: while the tank is still public/22, a
# water bucket must go in and an empty one come out here, or the cell (aim) is
# wrong and the foreign assertion below would prove nothing.
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 0 100 34
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
ctl interact 0 100 34 >/dev/null || fail "the public control click at 0,100,34 failed"
ctl wait 8
expect_tank 0 100 34 "public / 22 (1000 / 16000 mB of minecraft:water)"
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1"
ctl wait 4
stand 0 100 34
ctl select minecraft:bucket >/dev/null
ctl wait 3
ctl interact 0 100 34 >/dev/null || fail "the public control drain at 0,100,34 failed"
ctl wait 8
expect_tank 0 100 34 "public / 22 (0 / 16000 mB, empty)"
# Now make it another player's frequency: the merge only changes the owner text,
# the channel stays 22.
ctl command "execute in minecraft:overworld run data merge block 0 100 34 {frequency:\"$foreign,22\"}" >/dev/null
ctl wait 8
# The info readout is owner-gated since slice 17, so the foreign label is read
# from the block's own saved frequency (the tank's store from its compound).
expect_frequency 0 100 34 "$foreign,22"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
# Stand directly south of the tank, not diagonally: the click ray then meets the
# tank's south face squarely instead of its corner (the first red attempt's click
# moved nothing from the diagonal stand, so the geometry is not trusted any more).
ctl command "execute in minecraft:overworld run tp @s 0.5 100 36.5" >/dev/null
ctl wait 3
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
foreign_buckets=$(inv_count minecraft:water_bucket)
foreign_compound_before=$(tank_compound 0 100 34)
ctl interact 0 100 34 >/dev/null || fail "using the water bucket on 0,100,34 failed"
ctl wait 8
foreign_after=$(inv_count minecraft:water_bucket)
foreign_told=$(ctl messages 8 | jq -r '.chat[]?')
# A creative hand keeps its bucket whether or not the fill lands (the game's
# forInfiniteMaterials), so the count is printed, not asserted: the tank's own
# readout and compound are the proof.
echo "  water buckets around the foreign click: $foreign_buckets -> $foreign_after (creative, not asserted)"
echo "  the player was told: $(grep -m1 'another player' <<<"$foreign_told" || echo '(nothing)')"
if [ "$SELFTEST" = ownerclick ]; then
    # Deliberately wrong: the foreign tank refused the bucket, so its channel is still empty.
    echo "(selftest: must fail) the foreign tank is asserted to have taken the bucket"
    expect_tank_compound 0 100 34 1000
fi
grep -q 'belongs to another player' <<<"$foreign_told" \
    || fail "the player was not told the frequency belongs to another player: $foreign_told"
expect_tank_compound 0 100 34 0
foreign_compound_after=$(tank_compound 0 100 34)
echo "  the foreign tank compound around the refused click: $foreign_compound_before -> $foreign_compound_after"
case "$foreign_compound_after" in
    *minecraft:water*) fail "the foreign-owned tank holds water: '$foreign_compound_after'" ;;
esac
# The differential: the player's own tank on a fresh channel takes exactly one bucket.
stand 8 100 34
say "dimstorage own 8 100 34"
ctl wait 8
own_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$own_line")
echo "  own(8,100,34): $own_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$own_line'"
say "dimstorage channel 8 100 34 23"
ctl wait 8
expect_tank 8 100 34 "$owner / 23 (0 / 16000 mB, empty)"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 8.5 100 36.5" >/dev/null
ctl wait 3
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
ctl interact 8 100 34 >/dev/null || fail "using the water bucket on the player's own tank failed"
ctl wait 8
expect_tank 8 100 34 "$owner / 23 (1000 / 16000 mB of minecraft:water)"
own_compound=$(tank_compound 8 100 34)
echo "  the own tank compound after the accepted click: $own_compound"
case "$own_compound" in
    *Amount:1000*water*|*water*Amount:1000*) ;;
    *) fail "the player's own tank left '$own_compound', not 1000 of water" ;;
esac
echo "  the player's own tank took exactly one bucket; the foreign tank took none"

echo "== every carried loot table rolls its own item =="
for table_and_item in "dimstorage:blocks/dimensional_chest $BLOCK" "dimstorage:blocks/dimensional_tank $TANK"; do
    set -- $table_and_item
    before=$(inv_count "$2")
    reply=$(ctl command "loot give @s loot $1")
    echo "  $1: $(jq -r '.chat[]?' <<<"$reply")"
    jq -e '.ok == true and (.chat[0] | test("Dropped 1"))' <<<"$reply" >/dev/null \
        || fail "looting $1 answered $reply"
    ctl wait 6
    after=$(inv_count "$2")
    [ "$after" = "$((before + 1))" ] || fail "$1 gave $((after - before)) x $2, expected 1"
    echo "  $1 rolled 1 x $2"
done

echo "== both store files exist and both stores survive a relaunch =="
ctl wait 40
STORE="$SCRATCH/saves/$WORLD/dimstorage/inventories.dat"
TANKS="$SCRATCH/saves/$WORLD/dimstorage/tanks.dat"
[ -s "$STORE" ] || fail "missing store file $STORE"
[ -s "$TANKS" ] || fail "missing tank file $TANKS"
grep -q 'f public,1' "$STORE" || fail "the store file has no public/1 frequency: $(head -20 "$STORE")"
grep -q 'f public,2' "$STORE" || fail "the store file has no public/2 frequency: $(head -20 "$STORE")"
# An empty channel is not retained (0.2.1: visiting or retuning a chest must not materialize a
# permanent 54-slot entry), so channel 3 — which never held anything — is absent on purpose.
if grep -q 'f public,3' "$STORE"; then
    fail "the store kept the empty public/3 channel: $(head -20 "$STORE")"
fi
grep -q 't public,1 minecraft:water 15000' "$TANKS" \
    || fail "the tank file has no public/1 water: $(head -20 "$TANKS")"
grep -q 't public,2 minecraft:lava 1000' "$TANKS" \
    || fail "the tank file has no public/2 lava: $(head -20 "$TANKS")"
if grep -q 't public,3' "$TANKS"; then
    fail "the tank file kept the empty public/3 channel: $(head -20 "$TANKS")"
fi
echo "  inventories: $(grep '^f ' "$STORE" | tr '\n' ' ')"
echo "  tanks: $(grep '^t ' "$TANKS" | tr '\n' ' ')"
ctl save >/dev/null
stop_game
launch
has 0 100 0 minecraft:diamond 7
has 4 100 0 minecraft:diamond 7
has 8 100 0 minecraft:emerald 3
empty 16 100 0
expect_info 0 100 0 "public / 1"
expect_info 8 100 0 "public / 2"
expect_tank 0 100 8 "public / 1 (15000 / 16000 mB of minecraft:water)"
expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
expect_tank 20 100 8 "(0 / 16000 mB, empty)"

echo "== a chest owned by another player refuses put/take; the player's own chest does not =="
# Slice 11's coverage row "access rule ... unit only" and slice 15's tank twin. Upstream
# gates the chest's useItemOn on canAccess (public, or owner == player; no operator
# exception) and answers "Access Denied!" otherwise. The real 54-slot menu is a static
# declaration this pin cannot gate (recorded gap), so the headless transfer commands --
# the port's stand-in for the deferred screen -- apply the same rule. A fresh z=36 row
# and fresh channels 31 keep every earlier leg untouched; the foreign frequency is
# written straight into the block entity compound (the owner screen is deferred).
ctl command "execute in minecraft:overworld run fill -1 99 36 12 99 39 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 36 12 102 39 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run setblock 0 100 36 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 100 36 $BLOCK" >/dev/null
ctl wait 6
foreign=0123456789abcdef0123456789abcdef
stand 0 100 36
say "dimstorage channel 0 100 36 31"
ctl wait 8
expect_info 0 100 36 "public / 31"
# Make it another player's frequency while it is empty: the merge only changes the
# owner text, so nothing is bootstrapped into the foreign channel.
ctl command "execute in minecraft:overworld run data merge block 0 100 36 {frequency:\"$foreign,31\"}" >/dev/null
ctl wait 8
# Owner-gated since slice 17: the label comes from the saved frequency, not info.
expect_frequency 0 100 36 "$foreign,31"
# The menu itself is not owner-gated (recorded gap): deposit 2 emeralds through it so
# the foreign channel really holds something a transfer could take.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 0.5 100 38.5" >/dev/null
ctl wait 3
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 0 100 36
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the foreign chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the foreign chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 30
has 0 100 36 minecraft:emerald 2

echo "== a foreign-owned chest refuses take =="
ctl command "item replace entity @s hotbar.0 with minecraft:air 1" >/dev/null
ctl wait 4
stand 0 100 36
em_before=$(inv_count minecraft:emerald)
say "dimstorage take 0 100 36 0 1"
ctl wait 8
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'another player' <<<"$told" || echo '(nothing)')"
if [ "$SELFTEST" = ownput ]; then
    # Deliberately wrong: the foreign chest refused, so it gave nothing.
    echo "(selftest: must fail) the foreign chest is asserted to have given the emerald"
    grep -q 'Withdrew' <<<"$told" || fail "selftest expected the refused take to withdraw, player was told: $told"
fi
grep -q 'belongs to another player' <<<"$told" \
    || fail "the player was not told the frequency belongs to another player on take: $told"
has 0 100 36 minecraft:emerald 2
em_after=$(inv_count minecraft:emerald)
[ "$em_after" = "$em_before" ] \
    || fail "the refused take moved an emerald ($em_before -> $em_after)"

echo "== a foreign-owned chest refuses put =="
ctl command "item replace entity @s hotbar.0 with minecraft:diamond 1" >/dev/null
ctl wait 4
stand 0 100 36
ctl select minecraft:diamond >/dev/null
ctl wait 3
say "dimstorage put 0 100 36 1"
ctl wait 8
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'another player' <<<"$told" || echo '(nothing)')"
grep -q 'belongs to another player' <<<"$told" \
    || fail "the player was not told the frequency belongs to another player on put: $told"
has 0 100 36 minecraft:diamond 0

echo "== the differential: the player's own chest on the same channel takes the same commands =="
stand 8 100 36
say "dimstorage own 8 100 36"
ctl wait 8
own_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$own_line")
echo "  own(8,100,36): $own_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$own_line'"
say "dimstorage channel 8 100 36 31"
ctl wait 8
expect_info 8 100 36 "$owner / 31"
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 8.5 100 38.5" >/dev/null
ctl wait 3
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 8 100 36
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the own chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack for the own chest"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the own chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 30
has 8 100 36 minecraft:emerald 2
say "dimstorage take 8 100 36 0 1"
ctl wait 8
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'Withdrew' <<<"$told" || echo '(nothing)')"
grep -q 'Withdrew 1 x minecraft:emerald' <<<"$told" \
    || fail "the owner's take did not withdraw from the own chest: $told"
has 8 100 36 minecraft:emerald 1
# The menu deposit above replaced hotbar.0 (where the diamond was), so give the hand
# the diamond again before the same put the foreign chest refused.
ctl command "item replace entity @s hotbar.0 with minecraft:diamond 1" >/dev/null
ctl wait 4
ctl select minecraft:diamond >/dev/null
ctl wait 2
say "dimstorage put 8 100 36 1"
ctl wait 8
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'Stored' <<<"$told" || echo '(nothing)')"
grep -q 'Stored 1 x minecraft:diamond' <<<"$told" \
    || fail "the owner's put did not store into the own chest: $told"
has 8 100 36 minecraft:diamond 1
echo "  the own chest took the take and the put the foreign chest refused"

echo "== a foreign-owned frequency refuses the info readout; the owner's own chest prints it =="
# Slice 16's coverage row: "info readout | not ported (read path) -- stays reach/operator-gated
# (may_read), not owner-gated; upstream gates the whole menu". Upstream's canAccess gates the
# menu and every readout it serves, so the headless info -- the deferred screen's readout --
# applies the same rule put/take do: public is open, another player's frequency only to its
# owner (no operator exception). A fresh z=38 row and fresh channel 41 keep every earlier leg
# untouched; the foreign frequency is written straight into the block entity compound (the
# owner screen is deferred, and /dimstorage own can only make the executing player the owner).
ctl command "execute in minecraft:overworld run fill -1 99 38 12 99 41 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 38 12 102 41 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run setblock 0 100 38 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 100 38 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 4 100 38 $TANK" >/dev/null
ctl wait 6
foreign=0123456789abcdef0123456789abcdef
# The foreign chest: retune it while public (the positive control), then make it another
# player's frequency. The refusal and the readout are counted as deltas over the chat
# history, so an older leg's identical lines cannot satisfy or break the assertions.
stand 0 100 38
say "dimstorage channel 0 100 38 41"
ctl wait 8
expect_info 0 100 38 "public / 41"
ctl command "execute in minecraft:overworld run data merge block 0 100 38 {frequency:\"$foreign,41\"}" >/dev/null
ctl wait 8
refusals_before=$(chat_count 'belongs to another player')
reads_before=$(chat_count "DimStorage: $foreign / 41")
stand 0 100 38
say "dimstorage info 0 100 38"
ctl wait 4
refusals_after=$(chat_count 'belongs to another player')
reads_after=$(chat_count "DimStorage: $foreign / 41")
offered=$(ctl messages 200 | jq -r '.chat[]?' | grep -E 'DimStorage|another player' | tail -1 || true)
echo "  info(0,100,38): refusals $refusals_before -> $refusals_after, readouts $reads_before -> $reads_after"
echo "  the offered line: $offered"
[ "$refusals_after" -gt "$refusals_before" ] \
    || fail "the foreign chest's info was not refused (no new access message)"
[ "$reads_after" = "$reads_before" ] \
    || fail "the foreign chest printed its readout"
if [ "$SELFTEST" = infogate ]; then
    # Deliberately wrong: the gate refused, so no readout line was printed.
    echo "(selftest: must fail) the foreign chest is asserted to print its readout"
    [ "$reads_after" -gt "$reads_before" ] \
        || fail "selftest expected the foreign chest's readout 'DimStorage: $foreign / 41', the offered line was: '$offered'"
fi
# The foreign tank: the same refusal, and its store evidence through its own compound.
stand 4 100 38
say "dimstorage channel 4 100 38 41"
ctl wait 8
expect_tank 4 100 38 "public / 41 (0 / 16000 mB, empty)"
ctl command "execute in minecraft:overworld run data merge block 4 100 38 {frequency:\"$foreign,41\"}" >/dev/null
ctl wait 8
refusals_before=$(chat_count 'belongs to another player')
reads_before=$(chat_count "DimStorage tank: $foreign / 41")
stand 4 100 38
say "dimstorage info 4 100 38"
ctl wait 4
refusals_after=$(chat_count 'belongs to another player')
reads_after=$(chat_count "DimStorage tank: $foreign / 41")
echo "  info(4,100,38): refusals $refusals_before -> $refusals_after, readouts $reads_before -> $reads_after"
[ "$refusals_after" -gt "$refusals_before" ] \
    || fail "the foreign tank's info was not refused (no new access message)"
[ "$reads_after" = "$reads_before" ] \
    || fail "the foreign tank printed its readout"
expect_tank_compound 4 100 38 0
# The differential: the player's own chest on the same channel number prints its readout.
# Read the newest info-format line (a tail), so an older readout still in the short
# message window cannot stand in for the one this command printed.
newest_info() { # newest_info X Y Z
    stand "$1" "$2" "$3"
    say "dimstorage info $1 $2 $3"
    ctl wait 4 >/dev/null
    ctl messages 8 | jq -r '.chat[]?' | grep -E 'DimStorage(:| tank:)' | tail -1 || true
}
stand 8 100 38
say "dimstorage own 8 100 38"
ctl wait 8
own_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$own_line")
echo "  own(8,100,38): $own_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$own_line'"
say "dimstorage channel 8 100 38 41"
ctl wait 8
own_info=$(newest_info 8 100 38)
echo "  info(8,100,38): $own_info"
case "$own_info" in
    *"$owner / 41"*) ;;
    *) fail "expected /dimstorage info at 8,100,38 to say '$owner / 41', got '$own_info'" ;;
esac

echo "== a foreign-owned chest refuses the break; the owner's own chest breaks and drops its frequency =="
# Slice 17's tail `## Next slice`: upstream DimBlockBase.onDestroyedByPlayer refuses the
# break (returns false: the block stays, nothing drops) unless canAccess(player) or the
# player is creative. The pin's break_block hook is cancellable, so the port applies the
# same rule. The menu is still not owner-gated (recorded gap): it seeds the chest so the
# refusal has contents to protect. Fresh cells on the z=38 row (x=12/16) keep every
# earlier leg untouched.
ctl command "execute in minecraft:overworld run fill 11 99 38 24 99 41 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill 11 100 38 24 102 41 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 12 100 38 $BLOCK" >/dev/null
ctl wait 4
foreign=0123456789abcdef0123456789abcdef
stand 12 100 38
say "dimstorage channel 12 100 38 42"
ctl wait 8
expect_info 12 100 38 "public / 42"
ctl command "execute in minecraft:overworld run data merge block 12 100 38 {frequency:\"$foreign,42\"}" >/dev/null
ctl wait 8
expect_frequency 12 100 38 "$foreign,42"
# The menu is not owner-gated yet (recorded gap): deposit 2 emeralds through it so the
# refusal has contents to protect.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 12.5 100 40.5" >/dev/null
ctl wait 3
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 12 100 38
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the foreign chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the foreign chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 30
has 12 100 38 minecraft:emerald 2
# A survival break by the non-owner: the owner rule must keep the block and its contents.
ctl give minecraft:iron_pickaxe 1
ctl wait 4
ctl select minecraft:iron_pickaxe
ctl wait 4
ctl command "gamemode survival @s"
ctl wait 4
stand 12 100 38
ctl break 12 100 38 >/dev/null 2>&1 || true
ctl wait 10
foreign_state=$(block_state_of 12 100 38)
echo "  the foreign chest after the survival break: $foreign_state"
case "$foreign_state" in
    minecraft:air) fail "the foreign-owned chest was broken by a non-owner in survival" ;;
esac
has 12 100 38 minecraft:emerald 2
echo "  the foreign chest kept its block and its 2 emeralds"
if [ "$SELFTEST" = ownbreak ]; then
    # Deliberately wrong: the owner rule kept the chest, so it is not air.
    echo "(selftest: must fail) the foreign chest is asserted to be gone"
    [ "$foreign_state" = minecraft:air ] \
        || fail "SELFTEST ownbreak: the foreign chest is asserted to be gone; the offered block state was '$foreign_state'"
fi
# The creative exception, as upstream (player.isCreative()): the same chest breaks.
ctl command "gamemode creative @s"
ctl wait 4
stand 12 100 38
ctl break 12 100 38 >/dev/null || fail "cannot break the foreign chest in creative"
ctl wait 10
foreign_after=$(block_state_of 12 100 38)
[ "$foreign_after" = minecraft:air ] \
    || fail "creative did not break the foreign chest: '$foreign_after'"
echo "  creative broke the same foreign chest (upstream's isCreative exception)"

# The differential: the owner's own chest breaks and its drop carries the frequency.
# The hopper under it catches the drop (the tankfreq leg's proven pattern), so the
# component readback does not depend on where the break throws the item. It is placed
# only after the chest is on the owner's empty channel: a hopper under a chest pulls
# from the shared channel, and the chest starts on public/1 (which holds diamonds).
ctl command "execute in minecraft:overworld run setblock 16 100 38 $BLOCK" >/dev/null
ctl wait 6
stand 16 100 38
say "dimstorage own 16 100 38"
ctl wait 8
own_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$own_line")
echo "  own(16,100,38): $own_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$own_line'"
say "dimstorage channel 16 100 38 43"
ctl wait 8
expect_info 16 100 38 "$owner / 43"
ctl command "execute in minecraft:overworld run setblock 16 99 38 minecraft:hopper" >/dev/null
ctl wait 4
ctl select minecraft:iron_pickaxe
ctl wait 4
ctl command "gamemode survival @s"
ctl wait 4
stand 16 100 38
ctl break 16 100 38 >/dev/null || fail "cannot break the owner's own chest at 16,100,38"
ctl wait 40
own_after=$(block_state_of 16 100 38)
[ "$own_after" = minecraft:air ] \
    || fail "the owner's own chest did not break: '$own_after'"
has 16 99 38 $BLOCK 1
echo "  hopper(16,99,38)=$(slots 16 99 38)"
ctl command "item replace entity @s hotbar.0 from block 16 99 38 container.0" >/dev/null
ctl wait 4
held_json=$(ctl inventory)
drop_comp=$(jq -r '.hotbar[0].components // ""' <<<"$held_json")
echo "  owner chest drop components: $drop_comp"
grep -qF "$owner,43" <<<"$drop_comp" \
    || fail "the owner's broken chest dropped no item carrying $owner,43: hotbar0=$(jq -c '.hotbar[0]' <<<"$held_json")"
echo "  the owner's own chest broke and its drop carries $owner,43"
ctl command "gamemode creative @s"
ctl wait 4

echo "== the tablet opens a bound chest's store from a distance =="
# Slice 19: the dimensional tablet. Upstream DimTablet binds a chest's frequency on a
# sneak-click, toggles autocollect on a sneak-click elsewhere, opens the bound store's
# 54 slots as a menu from the item in the air, and collects its configured items. The
# remote menu is a server-built chest menu (open_menu), so its own slots read through
# `ctl menu` with the ctl's container ids (300+). Fresh z=40 row: x=0 is the 3-emerald
# chest on channel 60, x=8 an empty chest on 61 for the other-channel differential.
ctl command "execute in minecraft:overworld run fill -8 99 40 24 99 43 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 40 24 102 43 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 40 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 100 40 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 40
say "dimstorage channel 0 100 40 60"
ctl wait 8
expect_info 0 100 40 "public / 60"
stand 8 100 40
say "dimstorage channel 8 100 40 61"
ctl wait 8
expect_info 8 100 40 "public / 61"
# Three emeralds into the channel-60 chest through its menu.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3" >/dev/null
ctl wait 4
stand 0 100 40
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 0 100 40
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-60 chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the channel-60 chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 10
has 0 100 40 minecraft:emerald 3
# The tablet binds to that chest on a sneak-click.
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the tablet"
ctl wait 3
stand 0 100 40
ctl interact 0 100 40 --sneak >/dev/null || fail "the sneak-click on the chest failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
bind_line=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Linked to chest' || true)
echo "  bind: $bind_line"
[ -n "$bind_line" ] \
    || fail "the tablet did not bind: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
echo "  tablet after bind: $(ctl inventory | jq -c '.held // {}')"
# Stand away from every chest, then use the tablet in the air.
ctl command "execute in minecraft:overworld run tp @s 12.5 100 24.5" >/dev/null
ctl wait 4
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tablet opened no menu (screen=$(ctl state | jq -r '.screen // ""'))"
echo "  chest after the tablet opened: $(ctl container 0 100 40 | jq -c '[.slots[]? | select(. != null)]')"
echo "  menu after the tablet opened: $(ctl menu | head -c 900)"
expect_menu minecraft:emerald 3
if [ "$SELFTEST" = tablet ]; then
    # Deliberately wrong: the remote menu holds the chest's 3 emeralds, so it is not empty.
    echo "(selftest: must fail) the remote menu is asserted to be empty"
    [ "$(menu_store_count minecraft:emerald)" = 0 ] \
        || fail "SELFTEST tablet: the remote menu is asserted to be empty; the offered line was '$(menu_store)'"
fi
# A withdrawal through the remote menu is committed to the store: the chest follows.
ctl click-slot 300 >/dev/null || fail "cannot take the emeralds from the remote menu"
ctl wait 2
ctl click-slot 0 >/dev/null || fail "cannot put the taken emeralds in the hotbar"
ctl wait 2
ctl close >/dev/null 2>&1 || true
ctl wait 15
has 0 100 40 minecraft:emerald 0
echo "  the withdrawal through the tablet left the channel and the chest empty"
# The differential: a tablet bound to the empty channel 61 shows no emeralds.
ctl command "item replace entity @s hotbar.7 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 8 >/dev/null || fail "cannot select the second tablet"
ctl wait 3
stand 8 100 40
ctl interact 8 100 40 --sneak >/dev/null || fail "the second sneak-click failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "execute in minecraft:overworld run tp @s 12.5 100 24.5" >/dev/null
ctl wait 4
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the second tablet opened no menu (screen=$(ctl state | jq -r '.screen // ""'))"
expect_menu minecraft:emerald 0
ctl close >/dev/null 2>&1 || true
ctl wait 6

echo "== the tablet recipe crafts in a crafting table =="
# The parity rule: a carried recipe that is never crafted is dead data. The
# ingredients are given (as slice 2 did for the tank's tree); the tablet itself is
# the recipe under proof. Fresh z=44 row so no earlier leg's stray bucket water
# reaches the table.
ctl command "execute in minecraft:overworld run fill -8 99 44 24 99 47 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 44 24 102 47 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 20 100 44 minecraft:crafting_table" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 20.5 100 46.5" >/dev/null
ctl wait 4
ctl command "item replace entity @s hotbar.0 with minecraft:obsidian 2" >/dev/null
ctl command "item replace entity @s hotbar.1 with minecraft:iron_ingot 4" >/dev/null
ctl command "item replace entity @s hotbar.2 with minecraft:glass_pane 2" >/dev/null
ctl command "item replace entity @s hotbar.3 with dimstorage:solid_dim_core 1" >/dev/null
ctl wait 6
ctl interact 20 100 44
ctl wait-for screen inventory --timeout 10 >/dev/null \
    || fail "the crafting table did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
# The pattern is  c d c / c d c / a b a  with the tablet's own recipe keys:
# a = obsidian, b = solid dim core, c = iron ingot, d = a c:glass_panes pane. A
# left click drops the whole carried stack into a grid slot, so a stack of
# several ingredients goes in one item per right click.
tablet_c_slots="100 102 103 105" tablet_d_slots="101 104" tablet_a_slots="106 108"
ctl click-slot 1 >/dev/null || fail "cannot pick up the iron"
ctl wait 2
for tablet_slot in $tablet_c_slots; do ctl click-slot "$tablet_slot" right >/dev/null; ctl wait 2; done
ctl click-slot 2 >/dev/null || fail "cannot pick up the glass panes"
ctl wait 2
for tablet_slot in $tablet_d_slots; do ctl click-slot "$tablet_slot" right >/dev/null; ctl wait 2; done
ctl click-slot 0 >/dev/null || fail "cannot pick up the obsidian"
ctl wait 2
for tablet_slot in $tablet_a_slots; do ctl click-slot "$tablet_slot" right >/dev/null; ctl wait 2; done
ctl click-slot 3 >/dev/null || fail "cannot pick up the solid dim core"
ctl wait 2
ctl click-slot 107 >/dev/null; ctl wait 2
tablet_result=$(ctl screen | jq -c '[.slots[] | select(.slot == 200)][0] // {}')
echo "  tablet result slot: $tablet_result"
jq -e --arg id "dimstorage:dimensional_tablet" '.item == $id and .count == 1' <<<"$tablet_result" >/dev/null \
    || fail "the crafting table offered $tablet_result, expected 1 x dimstorage:dimensional_tablet"
ctl click-slot 200 >/dev/null || fail "cannot take the crafted tablet"
ctl wait 3
[ "$(carried_item)" = "dimstorage:dimensional_tablet" ] \
    || fail "the cursor carries '$(carried_item)' after the craft, expected dimstorage:dimensional_tablet"
ctl click-slot 4 >/dev/null || fail "cannot put the crafted tablet in the hotbar"
ctl wait 3
tablet_left=$(ctl screen | jq -c '[.slots[] | select(.slot >= 100 and .slot <= 108 and .item != null)]')
[ "$tablet_left" = "[]" ] || fail "the grid is not empty after the tablet craft: $tablet_left"
echo "  the grid is empty after the tablet craft (every ingredient was consumed)"
ctl close >/dev/null 2>&1 || true
ctl wait 4

echo "== a sneak-click toggles autocollect and the tablet collects its items =="
# The crafted tablet (hotbar 4) binds to a fresh chest on channel 62; a sneak-click
# elsewhere flips autocollect; a configured item in the inventory is then collected
# into the channel and shows in the chest.
ctl command "execute in minecraft:overworld run setblock 4 100 44 $BLOCK" >/dev/null
ctl wait 6
stand 4 100 44
say "dimstorage channel 4 100 44 62"
ctl wait 8
expect_info 4 100 44 "public / 62"
ctl select 5 >/dev/null || fail "cannot select the crafted tablet"
ctl wait 3
stand 4 100 44
ctl interact 4 100 44 --sneak >/dev/null || fail "the sneak-click on the chest failed"
ctl wait 6
ctl close >/dev/null 2>&1 || true
ctl wait 2
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the sneak-click for autocollect failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the tablet did not toggle autocollect: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
echo "  autocollect toggled on"
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl wait 30
has 4 100 44 minecraft:cobblestone 4
echo "  the tablet collected the cobblestone into its channel"
# Off again so the rest of the run's inventory is never collected.
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the second autocollect sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Disabled autocollect' >/dev/null \
    || fail "the tablet did not toggle autocollect off: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
echo "  autocollect toggled off"
ctl close >/dev/null 2>&1 || true
ctl wait 2

echo "== /dimstorage add and remove edit the tablet's allow list in game =="
# Upstream's DimCommands: /dimstorage add takes the item in the main hand into
# Config.DimTablet.allow_list and /dimstorage remove takes it out again. The file
# is what the collect rule reads, so an edit reaches the running tablet with no
# relaunch; the differential is the removed redstone staying while the
# still-listed cobblestone is collected.
ctl command "clear @s" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run fill -8 99 56 24 99 59 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 56 24 102 59 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 56 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 56
say "dimstorage channel 0 100 56 66"
ctl wait 8
expect_info 0 100 56 "public / 66"
# A fresh tablet binds to the channel-66 chest, then autocollect is toggled on.
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the editing tablet"
ctl wait 3
stand 0 100 56
ctl interact 0 100 56 --sneak >/dev/null || fail "the editing tablet did not bind"
ctl wait 6
ctl close >/dev/null 2>&1 || true
ctl wait 2
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the autocollect sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the editing tablet did not toggle autocollect: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
ctl close >/dev/null 2>&1 || true
ctl wait 2
CONFIG_EDIT=$(find "$SCRATCH" -name 'dimstorage-server.toml' -type f 2>/dev/null | head -1)
[ -n "$CONFIG_EDIT" ] || fail "the game wrote no dimstorage-server.toml under $SCRATCH"
if grep -q 'minecraft:redstone' "$CONFIG_EDIT"; then
    fail "the default file already lists the redstone"
fi
ctl command "clear @s minecraft:redstone" >/dev/null
ctl wait 2
# Hold the redstone and add it: the file lists it and the running tablet takes it.
ctl command "item replace entity @s hotbar.6 with minecraft:redstone 4" >/dev/null
ctl wait 3
ctl select 7 >/dev/null || fail "cannot select the held redstone"
ctl wait 3
say "dimstorage add"
ctl wait 6
ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Item added to the list' >/dev/null \
    || fail "the add command answered: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
grep -q 'minecraft:redstone' "$CONFIG_EDIT" \
    || fail "the add command did not write the redstone into $CONFIG_EDIT"
echo "  the config file now lists the redstone"
ctl wait 30
has 0 100 56 minecraft:redstone 4
echo "  the running tablet collected the redstone without a relaunch"
# Autocollect off, so the redstone held for the remove is not taken first.
ctl select 9 >/dev/null || fail "cannot select the editing tablet again"
ctl wait 3
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the autocollect-off sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Disabled autocollect' >/dev/null \
    || fail "the editing tablet did not toggle autocollect off: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
ctl close >/dev/null 2>&1 || true
ctl wait 2
# Hold the redstone again and remove it.
ctl command "item replace entity @s hotbar.6 with minecraft:redstone 4" >/dev/null
ctl wait 3
ctl select 7 >/dev/null || fail "cannot select the held redstone again"
ctl wait 3
say "dimstorage remove"
ctl wait 6
ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Item removed from the list' >/dev/null \
    || fail "the remove command answered: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
if grep -q 'minecraft:redstone' "$CONFIG_EDIT"; then
    fail "the remove command left the redstone in $CONFIG_EDIT"
fi
echo "  the config file no longer lists the redstone"
# Autocollect on again: the removed redstone stays, the still-listed cobblestone goes.
ctl select 9 >/dev/null || fail "cannot select the editing tablet a third time"
ctl wait 3
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the autocollect-on sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the editing tablet did not toggle autocollect back on: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "item replace entity @s hotbar.6 with minecraft:redstone 4" >/dev/null
ctl command "item replace entity @s hotbar.7 with minecraft:cobblestone 4" >/dev/null
ctl wait 30
has 0 100 56 minecraft:redstone 4
has 0 100 56 minecraft:cobblestone 4
[ "$(inv_count minecraft:redstone)" = 4 ] \
    || fail "the removed redstone was still collected: the inventory holds $(inv_count minecraft:redstone)"
echo "  the removed redstone stayed, the still-listed cobblestone was collected"
if [ "$SELFTEST" = tabletadd ]; then
    # Deliberately wrong: the redstone was added, so it cannot be absent.
    echo "(selftest: must fail) the added redstone is asserted to be absent from the channel"
    [ "$(slots 0 100 56 | jq '[.[] | select(.item == "minecraft:redstone") | .count] | add // 0')" != 4 ] \
        || fail "SELFTEST tabletadd: the redstone was asserted to be absent from the channel; the offered channel readout was $(slots 0 100 56)"
fi

echo "== /dimstorage list shows the allow list and removeAll empties it =="
# Upstream's DimCommands: list prints a header then one line per listed id;
# removeAll sets an empty list. The collect rule reads the same file, so after
# the empty list a given cobblestone is no longer collected, and a held
# /dimstorage add puts it back for the next tick.
say "dimstorage list"
ctl wait 8
LIST_CHAT=$(ctl messages 16 | jq -r '.chat[]?')
grep -qF 'These are the items that the DimTablet will move:' <<<"$LIST_CHAT" \
    || fail "the list command printed no header: $(tail -3 <<<"$LIST_CHAT" | tr '\n' '|')"
grep -qF 'minecraft:cobblestone' <<<"$LIST_CHAT" \
    || fail "the list command did not name the listed cobblestone: $(tail -3 <<<"$LIST_CHAT" | tr '\n' '|')"
echo "  the list readout has upstream's header and the cobblestone line"
if [ "$SELFTEST" = tabletlist ]; then
    # Deliberately wrong: the cobblestone is on the list, so it cannot be absent.
    echo "(selftest: must fail) the cobblestone is asserted to be absent from the list readout"
    if grep -qF 'minecraft:cobblestone' <<<"$LIST_CHAT"; then
        fail "SELFTEST tabletlist: the cobblestone was asserted to be absent from the list readout; the offered line was $(grep -m1 'minecraft:cobblestone' <<<"$LIST_CHAT")"
    fi
fi
say "dimstorage removeAll"
ctl wait 8
ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Removed all items from the list' >/dev/null \
    || fail "the removeAll command answered: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
listed=$(grep -cE '^[[:space:]]*"minecraft:' "$CONFIG_EDIT" || true)
[ "$listed" = 0 ] \
    || fail "removeAll left $listed entries in $CONFIG_EDIT: $(grep -E '^[[:space:]]*\"minecraft:' "$CONFIG_EDIT" | head -3)"
echo "  the config file lists no item after removeAll"
# The collect rule reads the emptied file: the same cobblestone is not taken.
ctl command "clear @s minecraft:cobblestone" >/dev/null
ctl wait 3
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl wait 30
has 0 100 56 minecraft:cobblestone 4
[ "$(inv_count minecraft:cobblestone)" = 4 ] \
    || fail "the emptied list still collected: the inventory holds $(inv_count minecraft:cobblestone) cobblestone"
echo "  the emptied list collected nothing: the channel unchanged, the stack still held"
# Hold the same stack and add it: the next tick collects it.
ctl select 7 >/dev/null || fail "cannot select the held cobblestone"
ctl wait 3
say "dimstorage add"
ctl wait 6
grep -qF 'minecraft:cobblestone' "$CONFIG_EDIT" \
    || fail "the held add did not write the cobblestone into $CONFIG_EDIT"
ctl wait 30
has 0 100 56 minecraft:cobblestone 8
[ "$(inv_count minecraft:cobblestone)" = 0 ] \
    || fail "the re-added cobblestone was not collected: the inventory holds $(inv_count minecraft:cobblestone)"
echo "  the held add put it back and the next tick collected the held stack"
# One frame of the chest menu holding the collected stack, so the visual check
# reads the same state the parsed assertions counted.
stand 0 100 56
ctl interact 0 100 56
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-66 chest opened no menu for the frame (screen=$(ctl state | jq -r '.screen // ""'))"
ctl wait 3
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
frame="$SHOTS/tablet-list-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 4
# Autocollect off and the leftovers cleared, so the later sections start clean.
ctl select 9 >/dev/null || fail "cannot select the editing tablet for the last toggle"
ctl wait 3
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the last autocollect sneak-click failed"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "clear @s minecraft:redstone" >/dev/null
ctl command "clear @s minecraft:cobblestone" >/dev/null
ctl wait 3

echo "== /dimtablet is the same command family as /dimstorage =="
# Upstream registers root `dimtablet` and redirects `dimstorage` to it; this port
# registers both roots and the dispatch folds the alias. The same commands run under
# both roots, each readout parsed from the chat (a small window right after the run,
# since older list lines are identical).
say "dimtablet list"
ctl wait 8
ALIAS_LIST_CHAT=$(ctl messages 6 | jq -r '.chat[]?')
grep -qF 'These are the items that the DimTablet will move:' <<<"$ALIAS_LIST_CHAT" \
    || fail "/dimtablet list printed no header: $(tail -3 <<<"$ALIAS_LIST_CHAT" | tr '\n' '|')"
grep -qF 'minecraft:cobblestone' <<<"$ALIAS_LIST_CHAT" \
    || fail "/dimtablet list did not name the listed cobblestone: $(tail -3 <<<"$ALIAS_LIST_CHAT" | tr '\n' '|')"
echo "  /dimtablet list printed the header and the cobblestone line"
say "dimstorage list"
ctl wait 8
ROOT_LIST_CHAT=$(ctl messages 6 | jq -r '.chat[]?')
grep -qF 'These are the items that the DimTablet will move:' <<<"$ROOT_LIST_CHAT" \
    || fail "/dimstorage list (the control) printed no header: $(tail -3 <<<"$ROOT_LIST_CHAT" | tr '\n' '|')"
grep -qF 'minecraft:cobblestone' <<<"$ROOT_LIST_CHAT" \
    || fail "/dimstorage list (the control) did not name the cobblestone: $(tail -3 <<<"$ROOT_LIST_CHAT" | tr '\n' '|')"
echo "  /dimstorage list printed the same (the positive control)"
if [ "$SELFTEST" = dimtabletalias ]; then
    # Deliberately wrong: the cobblestone is on the list, so it cannot be absent.
    echo "(selftest: must fail) the cobblestone is asserted to be absent from the /dimtablet list readout"
    if grep -qF 'minecraft:cobblestone' <<<"$ALIAS_LIST_CHAT"; then
        fail "SELFTEST dimtabletalias: the cobblestone was asserted to be absent from the /dimtablet list readout; the offered line was $(grep -m1 'minecraft:cobblestone' <<<"$ALIAS_LIST_CHAT")"
    fi
fi
say "dimtablet removeAll"
ctl wait 8
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Removed all items from the list' >/dev/null \
    || fail "/dimtablet removeAll answered: $(ctl messages 6 | jq -r '.chat[]?' | tail -3)"
listed=$(grep -cE '^[[:space:]]*"minecraft:' "$CONFIG_EDIT" || true)
[ "$listed" = 0 ] \
    || fail "/dimtablet removeAll left $listed entries in $CONFIG_EDIT: $(grep -E '^[[:space:]]*\"minecraft:' "$CONFIG_EDIT" | head -3)"
echo "  /dimtablet removeAll emptied the config file"
# Hold the same stack and add it through the alias: the file gets it back.
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl select 7 >/dev/null || fail "cannot select the held cobblestone for the alias add"
ctl wait 3
say "dimtablet add"
ctl wait 6
grep -qF 'minecraft:cobblestone' "$CONFIG_EDIT" \
    || fail "/dimtablet add did not write the cobblestone into $CONFIG_EDIT"
echo "  /dimtablet add put the held cobblestone back into the list"
# The control root still answers the same family after the alias edits.
say "dimstorage list"
ctl wait 8
grep -qF 'minecraft:cobblestone' <<<"$(ctl messages 6 | jq -r '.chat[]?')" \
    || fail "the /dimstorage list control no longer names the cobblestone after the alias edits"
echo "  /dimstorage list still names it (the same family under both roots)"
# The held stack goes, so the next section's default-list count starts from zero.
ctl command "clear @s minecraft:cobblestone" >/dev/null
ctl wait 3

echo "== the tablet's allow list comes from its config file =="
# Upstream's Config.DimTablet.allow_list: the tablet collects what the config
# file lists; the compiled list is only the file's default text. The default
# run collects cobblestone and not redstone; the file is then rewritten to
# redstone only and the world relaunched, and the same give collects the
# redstone and leaves the cobblestone.
ctl command "execute in minecraft:overworld run fill -8 99 52 24 99 55 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 52 24 102 55 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 52 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 52
say "dimstorage channel 0 100 52 64"
ctl wait 8
expect_info 0 100 52 "public / 64"
# A fresh tablet binds to the channel-64 chest, then autocollect is toggled on.
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the config tablet"
ctl wait 3
stand 0 100 52
ctl interact 0 100 52 --sneak >/dev/null || fail "the config tablet did not bind"
ctl wait 6
ctl close >/dev/null 2>&1 || true
ctl wait 2
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the autocollect sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the config tablet did not toggle autocollect: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl command "item replace entity @s hotbar.7 with minecraft:redstone 4" >/dev/null
ctl wait 40
has 0 100 52 minecraft:cobblestone 4
has 0 100 52 minecraft:redstone 0
echo "  the default list collected the cobblestone and not the redstone"
# Autocollect off while the file is rewritten and the world relaunched.
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the second autocollect sneak-click failed"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 2
CONFIG_FILES=$(find "$SCRATCH" -name 'dimstorage-server.toml' -type f 2>/dev/null || true)
[ -n "$CONFIG_FILES" ] || fail "the game wrote no dimstorage-server.toml under $SCRATCH"
while IFS= read -r config; do
    echo "  config file: $config"
    cat "$config"
    cat > "$config" <<'CFG'
[DimTablet]
# Rewritten by the e2e: the tablet collects only the redstone.
allow_list = [
    "minecraft:redstone",
]
CFG
done <<< "$CONFIG_FILES"
ctl save >/dev/null
stop_game
launch
# A second chest, channel 65, collects under the rewritten list: redstone in,
# cobblestone out (the differential of the default run above).
ctl command "clear @s minecraft:cobblestone" >/dev/null
ctl command "clear @s minecraft:redstone" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run setblock 8 100 52 $BLOCK" >/dev/null
ctl wait 6
stand 8 100 52
say "dimstorage channel 8 100 52 65"
ctl wait 8
expect_info 8 100 52 "public / 65"
ctl select 9 >/dev/null || fail "cannot select the config tablet after the relaunch"
ctl wait 3
stand 8 100 52
ctl interact 8 100 52 --sneak >/dev/null || fail "the config tablet did not rebind"
ctl wait 6
ctl close >/dev/null 2>&1 || true
ctl wait 2
stand 20 100 44
ctl interact 20 100 44 --sneak >/dev/null || fail "the autocollect sneak-click failed after the relaunch"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the config tablet did not toggle autocollect after the relaunch: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl command "item replace entity @s hotbar.7 with minecraft:redstone 4" >/dev/null
ctl wait 40
has 8 100 52 minecraft:redstone 4
has 8 100 52 minecraft:cobblestone 0
echo "  the configured list collected the redstone and not the cobblestone"
# One frame of the tablet's remote menu showing the collected redstone, so the
# visual check reads the same state the parsed assertions above counted.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "execute in minecraft:overworld run tp @s 12.5 100 24.5" >/dev/null
ctl wait 3
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tablet opened no menu for the frame (screen=$(ctl state | jq -r '.screen // ""'))"
expect_menu minecraft:redstone 4
frame="$SHOTS/tablet-allow-list-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 6
if [ "$SELFTEST" = tabletconfig ]; then
    # Deliberately wrong: the redstone is in the channel, so it cannot be absent.
    echo "(selftest: must fail) the collected redstone is asserted to be absent from the channel"
    [ "$(slots 8 100 52 | jq '[.[] | select(.item == "minecraft:redstone") | .count] | add // 0')" != 4 ] \
        || fail "SELFTEST tabletconfig: the redstone was asserted to be absent from the channel; the offered channel readout was $(slots 8 100 52)"
fi

echo "== the tablet menu's click kinds: split, place-one, swap, quick-move =="
# Slice 19 proved pickup and place through the remote menu only; the menu's other
# click kinds (the unit `a_tablet_click_picks_up_places_and_quick_moves`) are proven
# here. Fresh z=48 row, channel 63: one chest holding 8 emeralds in slot 0 and 1
# diamond in slot 1.
ctl command "execute in minecraft:overworld run fill -8 99 48 24 99 51 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 48 24 102 51 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 48 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 48
say "dimstorage channel 0 100 48 63"
ctl wait 8
expect_info 0 100 48 "public / 63"
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 8" >/dev/null
ctl command "item replace entity @s hotbar.1 with minecraft:diamond 1" >/dev/null
ctl wait 4
ctl interact 0 100 48
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-63 chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emeralds"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit the emeralds"
ctl wait 2
ctl click-slot 1 >/dev/null || fail "cannot pick up the diamond"
ctl wait 2
ctl click-slot 301 >/dev/null || fail "cannot deposit the diamond"
ctl wait 3
ctl close >/dev/null 2>&1 || true
ctl wait 10
has 0 100 48 minecraft:emerald 8
has 0 100 48 minecraft:diamond 1
ctl command "clear @s minecraft:emerald" >/dev/null
ctl wait 3
[ "$(inv_count minecraft:emerald)" = 0 ] || fail "the player still holds emeralds"
# Bind a fresh tablet to the chest and open its remote menu.
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the tablet"
ctl wait 3
stand 0 100 48
ctl interact 0 100 48 --sneak >/dev/null || fail "the sneak-click on the chest failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "execute in minecraft:overworld run tp @s 12.5 100 24.5" >/dev/null
ctl wait 4
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tablet opened no menu (screen=$(ctl state | jq -r '.screen // ""'))"
assert_menu 300 minecraft:emerald 8
# Right-click split: half (4) to the cursor, 4 left in the slot.
ctl click-slot 300 right >/dev/null || fail "cannot right-click the menu slot"
ctl wait 3
assert_menu 300 minecraft:emerald 4
cursor_reads minecraft:emerald 4
# Right-click back onto its own kind places one: the slot holds 5, the cursor 3.
ctl click-slot 300 right >/dev/null || fail "cannot right-click the carried stack back"
ctl wait 3
assert_menu 300 minecraft:emerald 5
cursor_reads minecraft:emerald 3
# Shift-click quick-moves the slot's stack into the player's inventory.
ctl click-slot 300 shift >/dev/null || fail "cannot shift-click the menu slot"
ctl wait 4
assert_menu 300 minecraft:emerald 0
[ "$(inv_count minecraft:emerald)" = 5 ] \
    || fail "expected 5 emeralds quick-moved into the inventory; got $(inv_count minecraft:emerald)"
echo "  the quick-move took the menu's 5 into the inventory; the cursor still holds the 3"
cursor_reads minecraft:emerald 3
if [ "$SELFTEST" = tabletclick ]; then
    # Deliberately wrong: the quick-move emptied the menu slot, so it cannot still hold the stack.
    echo "(selftest: must fail) the quick-moved stack is asserted to still be in the menu"
    [ "$(menu_store_count minecraft:emerald)" != 0 ] \
        || fail "SELFTEST tabletclick: the quick-move was asserted to leave the stack in the menu; the offered line was menu=$(menu_store)"
fi
# Put the cursor's 3 back, then shift-click the inventory stack home.
ctl click-slot 300 >/dev/null || fail "cannot place the carried emeralds"
ctl wait 3
assert_menu 300 minecraft:emerald 3
inv_slot=$(player_slot_of minecraft:emerald)
[ -n "$inv_slot" ] || fail "no player inventory slot holds the quick-moved emeralds"
ctl click-slot "$inv_slot" shift >/dev/null || fail "cannot shift-click the inventory slot $inv_slot"
ctl wait 4
assert_menu 300 minecraft:emerald 8
[ "$(inv_count minecraft:emerald)" = 0 ] \
    || fail "the inventory still holds emeralds after the shift-click back: $(inv_count minecraft:emerald)"
# Swap: split 4 out, left-click the diamond slot, prove the cursor, swap back.
ctl click-slot 300 right >/dev/null || fail "cannot split for the swap"
ctl wait 3
assert_menu 300 minecraft:emerald 4
ctl click-slot 301 >/dev/null || fail "cannot click the diamond slot"
ctl wait 3
assert_menu 301 minecraft:emerald 4
cursor_reads minecraft:diamond 1
ctl click-slot 301 >/dev/null || fail "cannot swap back"
ctl wait 3
assert_menu 301 minecraft:diamond 1
cursor_reads minecraft:emerald 4
ctl click-slot 300 >/dev/null || fail "cannot place the swapped emeralds back"
ctl wait 3
assert_menu 300 minecraft:emerald 8
ctl close >/dev/null 2>&1 || true
ctl wait 15
has 0 100 48 minecraft:emerald 8
has 0 100 48 minecraft:diamond 1
echo "  the channel is whole after the click kinds: 8 emeralds and 1 diamond"

echo "== the tank screen's lock button: a locked tank refuses, the second click takes =="
# The tank at 20,100,8 is on channel 3, known and empty here. One water bucket
# makes it 1000 mB, the amount every assertion below reads.
ctl command "item replace entity @s hotbar.8 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
stand 20 100 8
use_on minecraft:water_bucket 20 100 8
expect_tank 20 100 8 "public / 3 (1000 / 16000 mB of minecraft:water)"
# The tank screen's panel origin: the pin lays player-inventory slot 0 (hotbar
# first) at (8, 198) on a screen whose inventory sits at y 140, cross-checked
# against the centered 176 x 220 panel the screen declares.
tank_origin() {
    local ui sx sy gw gh ox oy
    ui=$(ctl ui)
    sx=$(jq -r '[.widgets[]? | select(.id == "slot-0")][0].bounds[0] // empty' <<<"$ui")
    sy=$(jq -r '[.widgets[]? | select(.id == "slot-0")][0].bounds[1] // empty' <<<"$ui")
    gw=$(jq -r '.gui_size[0] // empty' <<<"$ui")
    gh=$(jq -r '.gui_size[1] // empty' <<<"$ui")
    [ -n "$sx" ] && [ -n "$sy" ] && [ -n "$gw" ] && [ -n "$gh" ] \
        || fail "ctl ui gave no slot-0 or gui_size for the tank screen: $(head -c 500 <<<"$ui")"
    ox=$(jq -n --argjson s "$sx" '($s - 8) | floor')
    oy=$(jq -n --argjson s "$sy" '($s - 198) | floor')
    [ "$ox" = "$(jq -n --argjson w "$gw" '((($w - 176) / 2) | floor)')" ] \
        || fail "the tank screen origin x $ox is not the centered 176-wide panel in $gw: $ui"
    [ "$oy" = "$(jq -n --argjson h "$gh" '((($h - 220) / 2) | floor)')" ] \
        || fail "the tank screen origin y $oy is not the centered 220-tall panel in $gh: $ui"
    echo "$ox $oy"
}
open_tank_menu() { # open_tank_menu X Y Z
    ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
    ctl select 9 >/dev/null
    ctl wait 3
    stand "$1" "$2" "$3"
    local out
    out=$(ctl interact "$1" "$2" "$3" 2>&1) || fail "the empty-hand click on $1,$2,$3 failed: $out"
    ctl wait-for screen container --timeout 10 >/dev/null \
        || fail "the tank did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
    ctl wait 4
}
click_tank_button() { # click_tank_button BUTTON LABEL-DX LABEL-DY  (panel-relative centre)
    local origin ox oy
    origin=$(tank_origin) || fail "cannot locate the tank screen"
    ox=${origin% *}; oy=${origin#* }
    ctl click-at $((ox + $2)) $((oy + $3)) >/dev/null \
        || fail "cannot click the $1 button at $((ox + $2)),$((oy + $3))"
    ctl wait 4
}
# The button centres: x 183 + 32; lock y 156 + 10, owner 57 + 10, eject 185 + 10.
open_tank_menu 20 100 8
ctl screenshot "$SHOTS/tank-buttons.png" >/dev/null || fail "cannot write the tank buttons frame"
click_tank_button lock 215 166
close_menu
lock_line=$(info 20 100 8)
echo "  after the lock click: $lock_line"
if [ "$SELFTEST" = tanklock ]; then
    echo "(selftest: must fail) the tank is asserted to be unlocked after the lock click"
    case "$lock_line" in
        *"[locked]"*) fail "SELFTEST tanklock: expected no [locked] label, the tank offered '$lock_line'" ;;
        *) echo "  (selftest: the offered line has no [locked], so the real assertion could fail)" ;;
    esac
else
    case "$lock_line" in
        *"[locked]"*) ;;
        *) fail "the lock click left no [locked] label: '$lock_line'" ;;
    esac
fi
# A water bucket on the locked tank is refused: neither the channel nor the bucket moves.
ctl command "item replace entity @s hotbar.8 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
ctl select minecraft:water_bucket >/dev/null
stand 20 100 8
refused=$(ctl interact 20 100 8 2>&1) || fail "the locked tank's click failed: $refused"
ctl wait 6
expect_tank 20 100 8 "public / 3 (1000 / 16000 mB of minecraft:water)"
held=$(ctl state | jq -r '.held.item // "none"')
echo "  the locked tank kept its fluid, the hand still holds: $held"
[ "$held" = minecraft:water_bucket ] || fail "the refused click consumed the bucket: now $held"
# The second click unlocks, and the same bucket then lands.
open_tank_menu 20 100 8
click_tank_button lock 215 166
close_menu
unlock_line=$(info 20 100 8)
echo "  after the second lock click: $unlock_line"
case "$unlock_line" in
    *"[locked]"*) fail "the second lock click did not unlock: '$unlock_line'" ;;
esac
stand 20 100 8
use_on minecraft:water_bucket 20 100 8
expect_tank 20 100 8 "public / 3 (2000 / 16000 mB of minecraft:water)"
echo "  the unlocked tank took the bucket the locked one refused"

echo "== the tank screen's eject and owner buttons toggle their state =="
open_tank_menu 20 100 8
click_tank_button eject 215 195
close_menu
eject_line=$(info 20 100 8)
echo "  after the eject click: $eject_line"
case "$eject_line" in
    *"[auto-eject on]"*) ;;
    *) fail "the eject click left no [auto-eject on] label: '$eject_line'" ;;
esac
open_tank_menu 20 100 8
click_tank_button eject 215 195
close_menu
eject_line=$(info 20 100 8)
echo "  after the second eject click: $eject_line"
case "$eject_line" in
    *"[auto-eject on]"*) fail "the second eject click did not turn it off: '$eject_line'" ;;
esac
open_tank_menu 20 100 8
click_tank_button owner 215 67
close_menu
owner_line=$(info 20 100 8)
owner=$(sed -nE 's/^DimStorage tank: ([^ ]*) .*/\1/p' <<<"$owner_line")
echo "  after the owner click: $owner_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the owner click left the frequency public: '$owner_line'"
open_tank_menu 20 100 8
click_tank_button owner 215 67
close_menu
owner_line=$(info 20 100 8)
echo "  after the second owner click: $owner_line"
case "$owner_line" in
    "DimStorage tank: public / 3 "*) ;;
    *) fail "the second owner click did not return the frequency to public: '$owner_line'" ;;
esac

echo "== at the channel cap, a new channel is refused before the bucket moves =="
# The reviewer's case: at MAX_CHANNELS, `room` reported the whole capacity for a
# frequency `set` then refused, so the bucket pre-check accepted a fill the store
# could never take and the commit overwrote the tank with the store's empty balance.
# The store's own file is grown to the cap behind a save (its `e public,<n>` marker
# format), so the run reaches the limit without 4096 commands.
ctl save >/dev/null
stop_game
seed_channel_cap "$TANKS"
launch
expect_tank 0 100 8 "public / 1 (15000 / 16000 mB of minecraft:water)"
# The tank at 20,100,8 moves to a channel the store has never known.
stand 20 100 8
say "dimstorage channel 20 100 8 9000"
ctl wait 8
expect_tank 20 100 8 "public / 9000 (0 / 16000 mB, empty)"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 20 100 8
cap_before=$(inv_count minecraft:water_bucket)
echo "  water buckets before the refused click: $cap_before"
# A plain click: at this pin a crouched click never uses the bucket on the block
# at all (probed), so it would not exercise the refusal. The mod's tank path does
# not read the sneak state.
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
ctl interact 20 100 8 >/dev/null || fail "using the water bucket on 20,100,8 failed"
ctl wait 6
cap_after=$(inv_count minecraft:water_bucket)
refused_compound=$(tank_compound 20 100 8)
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  water buckets after the refused click: $cap_before -> $cap_after"
echo "  the tank compound after the refused click: $refused_compound"
echo "  the player was told: $(grep -m1 'fluid channels' <<<"$told" || echo '(nothing)')"
if [ "$SELFTEST" = channel ]; then
    # Deliberately wrong: the refused click did not create the channel, so the tank
    # cannot be holding the bucket's water.
    echo "(selftest: asserting the refused fill landed)"
    expect_tank 20 100 8 "public / 9000 (1000 / 16000 mB of minecraft:water)"
fi
[ "$cap_after" = "$cap_before" ] \
    || fail "the bucket was emptied into a channel the store cannot create ($cap_before -> $cap_after)"
case "$refused_compound" in
    *minecraft:water*) fail "the refused fill left water in the tank: '$refused_compound'" ;;
esac
grep -q 'as many fluid channels' <<<"$told" \
    || fail "the player was not told why the fill failed: $told"
expect_tank 20 100 8 "public / 9000 (0 / 16000 mB, empty)"
expect_tank 0 100 8 "public / 1 (15000 / 16000 mB of minecraft:water)"
echo "  the tank holds nothing, the bucket is still full and channel 1 is unchanged"

echo "== the differential: the same click on a known channel lands =="
stand 20 100 8
say "dimstorage channel 20 100 8 1"
ctl wait 8
expect_tank 20 100 8 "public / 1 (15000 / 16000 mB of minecraft:water)"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
stand 20 100 8
ctl select minecraft:water_bucket >/dev/null
ctl wait 3
ctl interact 20 100 8 >/dev/null || fail "using the water bucket on the known channel failed"
ctl wait 8
expect_tank 20 100 8 "public / 1 (16000 / 16000 mB of minecraft:water)"
expect_tank 0 100 8 "public / 1 (16000 / 16000 mB of minecraft:water)"
landed_compound=$(tank_compound 20 100 8)
echo "  the tank compound after the known-channel click: $landed_compound"
case "$landed_compound" in
    *Amount:16000*minecraft:water*|*minecraft:water*Amount:16000*) ;;
    *) fail "the known-channel click left '$landed_compound', not 16000 of water" ;;
esac
ctl wait 40
ctl save >/dev/null
cap_lines=$(grep -cE '^(t|e) ' "$TANKS" || true)
grep -q '^t public,1 minecraft:water 16000' "$TANKS" \
    || fail "the tank file lost the known-channel fill: $(head -3 "$TANKS")"
if grep -q '^[te] public,9000' "$TANKS"; then
    fail "the refused channel was created in the store: $(grep '9000' "$TANKS" | head -3)"
fi
[ "$cap_lines" = "$CHANNEL_CAP" ] \
    || fail "the seeded store knows $cap_lines channels after the run, not $CHANNEL_CAP"
echo "  the store still knows $cap_lines channels, no public,9000, and channel 1 reads 16000"

echo "== at the chest store's cap, a new channel takes no put and keeps its own copy =="
# The chest twin of the tank leg above (slice 4 recorded it as the next slice's
# candidate): `Store::set`'s cap refusal was ignored by the chest's sync/commit,
# so a deposit into a never-known channel reported success, the channel silently
# did not take it, and the next tick wiped the chest's copy against the store's
# empty answer. inventories.dat is grown to the cap behind a save, its own `f`
# line format, so the refusal is reached without 4096 commands.
ctl save >/dev/null
stop_game
seed_chest_cap "$STORE"
launch
expect_info 0 100 0 "public / 1"
# A second chest on the same never-known channel, and the empty channel-3 chest
# retuned to it: neither is admitted at the cap.
ctl command "execute in minecraft:overworld run setblock 20 100 0 $BLOCK"
ctl wait 4
stand 20 100 0
say "dimstorage channel 20 100 0 9000"
ctl wait 8
stand 16 100 0
say "dimstorage channel 16 100 0 9000"
ctl wait 8
expect_info 16 100 0 "public / 9000"
expect_info 20 100 0 "public / 9000"
empty 16 100 0
empty 20 100 0

echo "== a put into the refused channel is refused before the hand moves =="
ctl command "item replace entity @s hotbar.0 with minecraft:diamond 8"
ctl wait 4
stand 16 100 0
ctl select minecraft:diamond >/dev/null
ctl wait 3
put_before=$(inv_count minecraft:diamond)
echo "  diamonds before the refused put: $put_before"
say "dimstorage put 16 100 0 8"
ctl wait 6
put_after=$(inv_count minecraft:diamond)
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  diamonds after the refused put: $put_before -> $put_after"
echo "  the player was told: $(grep -m1 'dimensional channels' <<<"$told" || echo '(nothing)')"
if [ "$SELFTEST" = chestcap ]; then
    # Deliberately wrong: the refused put stored nothing.
    echo "(selftest: asserting the refused put stored a diamond)"
    grep -q 'Stored' <<<"$told" \
        || fail "selftest expected the refused put to store, player was told: $told (diamonds $put_before -> $put_after)"
fi
grep -q 'as many dimensional channels' <<<"$told" \
    || fail "the player was not told why the put failed: $told"
empty 16 100 0
echo "  nothing was stored and the player was told why (a creative hand count proves nothing here: a creative hand gives without losing, so the store side is the proof)"

echo "== the differential: the same put on a known channel lands =="
stand 0 100 0
ctl select minecraft:diamond >/dev/null
ctl wait 3
say "dimstorage put 0 100 0 1"
ctl wait 6
landed=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'Stored 1' <<<"$landed" || echo '(nothing)')"
grep -q 'Stored 1 x minecraft:diamond' <<<"$landed" \
    || fail "the known-channel put did not report storing one diamond: $landed"
ctl wait 10
has 0 100 0 minecraft:diamond 8
echo "  channel 1 took the diamond the refused channel would not"

echo "== a menu deposit on the refused channel stays in that chest, unshared =="
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3"
ctl wait 4
stand 16 100 0
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 16 100 0
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the refused channel's chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the refused chest"
ctl wait 3
ctl close >/dev/null 2>&1 || true
ctl wait 30
has 16 100 0 minecraft:emerald 3
has 20 100 0 minecraft:emerald 0
echo "  the deposit survived its ticks in its own chest and the same-channel sibling holds nothing"

ctl wait 40
ctl save >/dev/null
chest_lines=$(grep -c '^f ' "$STORE" || true)
echo "  inventories.dat knows $chest_lines channels after the refused writes"
[ "$chest_lines" = "$CHANNEL_CAP" ] \
    || fail "the seeded chest store knows $chest_lines channels after the run, not $CHANNEL_CAP: $(head -3 "$STORE")"
if grep -q '^f public,9000' "$STORE"; then
    fail "the refused chest channel was created in the store: $(grep '9000' "$STORE" | head -3)"
fi
grep -q '^f public,1' "$STORE" || fail "the chest store lost public/1"
echo "  the chest store still knows $chest_lines channels, no public,9000, and public/1 kept the landed diamond"

echo "== the tank's own menu opens with its channel readout =="
# Upstream's DimTankMenu is the tank's screen over its block entity. The pin's menu
# types need at least one container slot, which the tank's screen hides
# (data/dimstorage/horizon/menu/dim_tank.json); its data slots are the channel's.
ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
ctl wait 3
ctl select 9 >/dev/null
ctl wait 3
[ "$(ctl state | jq -r '.held.item // "none"')" = none ] \
    || fail "the hand still holds something, so the click would not open the tank's menu"
stand 20 100 8
click=$(ctl interact 20 100 8 2>&1) || fail "the empty-hand click on 20,100,8 failed: $click"
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tank did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl wait 4
tank_screen=$(ctl screen)
tank_title=$(jq -r '[.title[]?.text] | join("")' <<<"$tank_screen")
tank_container=$(jq -c '.container' <<<"$tank_screen")
tank_player_slots=$(jq '[.slots[]? | select(.slot < 36)] | length' <<<"$tank_screen")
echo "  the tank's menu: container=$tank_container title='$tank_title' player slots=$tank_player_slots"
if [ "$SELFTEST" = tankmenu ]; then
    echo "(selftest: must fail) the tank menu is asserted to be titled Dimensional Chest"
    [ "$tank_title" = "Dimensional Chest" ] \
        || fail "SELFTEST tankmenu: expected the tank menu titled 'Dimensional Chest', the tank offered '$tank_title'"
fi
case "$tank_title" in
    "Dimensional Tank"|*dimensional_tank*) ;;
    *) fail "the tank's menu title is '$tank_title', expected the tank's own name" ;;
esac
[ "$tank_player_slots" = 36 ] \
    || fail "the tank's menu shows $tank_player_slots player slots, expected 36"
ctl screenshot "$SHOTS/tank-menu.png" >/dev/null || fail "cannot write the tank menu frame"
ctl close >/dev/null 2>&1 || true
ctl wait 4

echo "== a broken chest drops its frequency and the placed copy takes it back =="
# Gaps item 5: the dropped chest item carries dimstorage:frequency (upstream's loot
# copy_components from the block entity). Channel 2 is known even at the seeded cap and
# holds the 3 emeralds deposited in the isolation leg above, so a fresh chest retuned to
# it adopts them, and its drop must carry public,2 home.
ctl command "execute in minecraft:overworld run fill 14 100 20 24 100 20 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run setblock 20 100 20 $BLOCK"
ctl wait 6
ctl command "execute in minecraft:overworld run tp @s 18.5 100 22.5" >/dev/null
ctl wait 3
say "dimstorage channel 20 100 20 2"
ctl wait 10
expect_info 20 100 20 "public / 2"
has 20 100 20 minecraft:emerald 3
ctl give minecraft:iron_pickaxe 1
ctl wait 4
ctl select minecraft:iron_pickaxe
ctl wait 4
ctl command "gamemode survival @s"
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 18.5 100 22.5" >/dev/null
ctl wait 3
ctl break 20 100 20 >/dev/null || fail "cannot break the chest at 20,100,20"
ctl wait 10
drops_json=$(ctl entities 20 minecraft:item)
held_json=$(ctl inventory)
inv_freq=$(jq '[((.hotbar // [])[]), ((.main // [])[])] | map(select(. != null and .item == "dimstorage:dimensional_chest" and (.components // "" | contains("public,2")))) | length' <<<"$held_json")
ground_freq=$(jq '[.entities[]? | select(.item.item == "dimstorage:dimensional_chest" and (.item.components // "" | contains("public,2")))] | length' <<<"$drops_json")
echo "  dropped chest frequency component: inventory=$inv_freq ground=$ground_freq"
echo "  held chest stacks: $(jq -c '[((.hotbar // [])[]), ((.main // [])[])] | map(select(. != null and .item == "dimstorage:dimensional_chest"))' <<<"$held_json")"
# Stand on the drop (retrying around its cell: the break throws it with motion, and one
# earlier run left it unpicked after a single adjacent stand) so survival picks it up if the
# break helper left it on the ground.
inv_freq=0
for spot in "20.5 100 21.5" "19.5 100 20.5" "20.5 100 19.5" "21.5 100 20.5" "20.5 100 20.5"; do
    [ "$inv_freq" -ge 1 ] && break
    ctl command "execute in minecraft:overworld run tp @s $spot" >/dev/null
    ctl wait 12
    held_json=$(ctl inventory)
    inv_freq=$(jq '[((.hotbar // [])[]), ((.main // [])[])] | map(select(. != null and .item == "dimstorage:dimensional_chest" and (.components // "" | contains("public,2")))) | length' <<<"$held_json")
    echo "  pickup stand $spot: inventory frequency copies=$inv_freq"
done
echo "  after standing on the drop: inventory frequency copies=$inv_freq"
ctl command "gamemode creative @s"
ctl wait 4
[ "$inv_freq" -ge 1 ] || fail "the broken public/2 chest dropped no item carrying public,2: ground=$ground_freq held=$(jq -c '[((.hotbar // [])[]), ((.main // [])[])] | map(select(. != null and .item == "dimstorage:dimensional_chest"))' <<<"$held_json")"
# Select the component-carrying stack by its hotbar index, not by item id: the recipe-tree
# leg parked a plain crafted chest in the hotbar, and the first id match could be that one.
freq_slot=$(jq '[.hotbar[] | select(. != null and .item == "dimstorage:dimensional_chest" and (.components // "" | contains("public,2")))] | length' <<<"$held_json")
slot_idx=$(jq '[.hotbar[] | .item == "dimstorage:dimensional_chest" and (.components // "" | contains("public,2"))] | index(true)' <<<"$held_json")
[ -n "$slot_idx" ] && [ "$slot_idx" != "null" ] || fail "no hotbar slot carries the public,2 chest: $(jq -c '.hotbar' <<<"$held_json")"
echo "  selected hotbar slot $((slot_idx + 1)) carries the frequency chest ($freq_slot such stacks)"
ctl select $((slot_idx + 1)) >/dev/null || fail "cannot select hotbar slot $((slot_idx + 1))"
ctl wait 3
ctl place 20 100 20 >/dev/null || fail "cannot place the dropped chest back at 20,100,20"
ctl wait 10
if [ "$SELFTEST" = freqcomp ]; then
    # Deliberately wrong: the placed copy took the component's public/2, not the default.
    echo "(selftest: asserting the placed-back chest reads the default channel)"
    expect_info 20 100 20 "public / 1"
fi
expect_info 20 100 20 "public / 2"
has 20 100 20 minecraft:emerald 3
echo "  the placed-back chest reads public/2 with the channel's emeralds"
# The differential: a plain chest item (no component) places on the default channel.
ctl command "item replace entity @s hotbar.0 with dimstorage:dimensional_chest 1"
ctl wait 4
ctl select dimstorage:dimensional_chest >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 14.5 100 22.5" >/dev/null
ctl wait 3
ctl place 16 100 20 >/dev/null || fail "cannot place the plain chest at 16,100,20"
ctl wait 10
expect_info 16 100 20 "public / 1"
has 16 100 20 minecraft:emerald 0
echo "  a plain chest places on public/1 as before"

echo "PASS: the tank recipe crafted and placed, same-channel tanks shared one fluid while another channel held its own, an empty bucket drained the channel, a channel capped at 16000 mB and refused the 17th bucket before anything moved, a frozen-clock drain through one tank was committed at access and a removed stale sibling could not restore it across a relaunch (the channel read exactly 15000 mB in its own compound and in the store), a broken tank dropped into a hopper with its fluid intact, same-frequency chests shared 54 slots, a vanilla barrel never shared, both stores survived a relaunch, and at the store's 4096-channel cap a bucket into a new channel was refused before the fluid moved (the tank empty, the bucket still full, the player told why) while the same click on a known channel landed at 16000 mB and created no channel, and at the chest store's 4096-channel cap a put into a new channel was refused before the hand moved (the player told why) while the same put on a known channel landed, a menu deposit on a refused channel stayed in its own chest unshared and unwiped, and the chest store created no channel, and the chest recipe tree crafted end to end (dim_wall x4 twice, dim_core, solid_dim_core around the crafted core, dimensional_chest around both) with every grid emptied, an End chest on public/1 showed the Overworld's 8 diamonds while an End public/2 chest stayed empty, a 3000 mB tank drove its comparator wire to power 3 while an empty tank read 0, and a broken public/2 chest dropped its item carrying dimstorage:frequency so the placed-back copy read public/2 with its emeralds while a plain chest placed on public/1, and auto-eject moved 3000 mB from a source tank to its neighbour in bounded ticks while an eject-off pair did not move, and an owned chest kept its owner through a retune (its channel-1 emeralds read back after the round trip) while a public chest on the same channel number stayed separate, and a broken tank dropped its frequency so the placed-back copy read its channel with the water while a plain tank placed on public/1, and a tank owned by another player refused the bucket (its channel unchanged, the player told why) while the player's own tank took exactly one bucket, and a chest owned by another player refused a put and a take (the player told why, its store unchanged) while the player's own chest on the same channel number took both, and a foreign-owned frequency refused the info readout for a chest and a tank (the player told why, no readout printed) while the owner's own chest printed it, and a foreign-owned chest refused a survival break (its block and 2 emeralds intact) while creative broke the same chest and the owner's own chest broke with its frequency on the drop, and the tablet menu's click kinds moved exactly their counts (right-click split 4 of 8 to the cursor, right-click back placed one, shift-click quick-moved the rest to the inventory and shift-click back returned it, and a left-click swap traded a carried stack with a diamond slot and back) leaving the channel whole at 8 emeralds and 1 diamond, and /dimstorage list named the allow list while removeAll emptied it (the emptied list then collected nothing and a held add restarted the collection), and /dimtablet answered the same command family as /dimstorage (its list printed the header and the cobblestone line, removeAll emptied the config file, and add put the held stack back, with the dimstorage root as the control), and an empty bucket on a waterlogged tank took the state's water first (the hand a water bucket, the property cleared, the channel unchanged) while the same click on a non-waterlogged tank drained the channel)"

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
#  - cross-dimension menu deposit: 3 emeralds put into an End chest's 54-slot
#    menu on public/71 appear in the Overworld's chest on that channel
#    (/dimstorage info reads 1/54 slots, 3 items), and a second End chest,
#    opened and used the same way, keeps its own 2 redstone on public/72 and
#    never the emeralds (the differential).
#  - cross-dimension tablet deposit: a tablet bound in the Overworld to a chest
#    on public/93 is opened in The End, where 3 emeralds deposited through its
#    remote 54-slot menu must reach the Overworld chest (1/54 slots, 3 items),
#    while an unbound tablet in The End opens no menu (the differential).
#  - cross-dimension tank sharing: the Overworld's one bucket on public/1 is
#    read by a tank placed in The End on public/1 (its rendered frame captured),
#    while an End tank retuned to public/2 reads empty (the differential).
#  - cross-dimension tank write: a water bucket emptied into an End tank on
#    public/1 reaches the Overworld tank on that channel (1,000 mB, and the store
#    file's own tank line), while the same (now empty) bucket click on a public/2
#    End tank moves nothing (the differential).
#  - the tank's in-world renderer draws the channel's fluid inside the shell,
#    rising with the amount (empty, half, full and drained frames counted in a
#    region inside the block's screen bounds, so the hotbar icon never counts).
#  - the info readout obeys the owner rule: a chest or tank whose frequency
#    belongs to another player refuses /dimstorage info with the access message
#    and prints no readout, while the player's own chest on the same channel
#    number prints it; the older legs' foreign-frequency evidence is read from
#    the blocks' own saved data (frequency / fluids), not from info.
#  - the chest screen's settings toggle: the panel starts closed, so a press on
#    a hidden frequency widget does nothing; the toggle slides the widgets out
#    (the same lock press then locks) and back in (the next one is inert).
#
# SELFTEST=1 flips the chest sharing assertion; SELFTEST=chestvanillapaths flips
# the hopper-pull readback of the chest's vanilla paths; SELFTEST=tank flips the tank
# sharing assertion; SELFTEST=capacity flips the refused-fill assertion;
# SELFTEST=transfer flips the drain-committed assertion; SELFTEST=channel flips the
# channel-cap assertion; SELFTEST=chestcap flips the chest channel-cap refusal;
# SELFTEST=chestrecipes flips the dim_wall output-count assertion;
# SELFTEST=xdim flips the cross-dimension End-chest readback assertion;
# SELFTEST=xdimenum flips the cross-dimension End-menu deposit's Overworld readback;
# SELFTEST=xdimtank flips the cross-dimension End-tank readback assertion;
# SELFTEST=xdimtankbucket flips the cross-dimension End-bucket write's Overworld readback;
# SELFTEST=xdimtankbucketdrain flips the cross-dimension End-bucket drain's Overworld readback;
# SELFTEST=xdimtankbucketdrainlava flips the lava-channel End-bucket drain's Overworld readback;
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
# SELFTEST=tabletxdim flips the cross-dimension tablet menu's Overworld readback.
# SELFTEST=tabletcollectxdim flips the cross-dimension tablet autocollect's Overworld readback.
# SELFTEST=tabletdepositxdim flips the cross-dimension tablet deposit's Overworld readback.
# SELFTEST=tabletclick flips the tablet menu's quick-move count.
# SELFTEST=tabletconfig flips the configured allow-list collection assertion.
# SELFTEST=tabletadd flips the added allow-list item's collection assertion.
# SELFTEST=tabletlist flips the list readout's cobblestone assertion.
# SELFTEST=dimtabletalias flips the /dimtablet list readout's cobblestone assertion.
# SELFTEST=tankmenu flips the tank menu's title assertion.
# SELFTEST=tanklock flips the locked-tank label assertion.
# SELFTEST=tankfreqfield flips the retuned tank's channel assertion.
# SELFTEST=chestgate flips the foreign-owned chest's menu refusal assertion.
# SELFTEST=chestlock flips the locked chest's menu refusal assertion.
# SELFTEST=chestlockbutton flips the chest screen's lock-button refusal assertion.
# SELFTEST=chestpaneltoggle flips the closed chest panel's lock-press assertion.
# SELFTEST=tankrenderer flips the full tank's fluid-pixel assertion.
# SELFTEST=chestrenderer flips the open chest lid's pixel assertion.
# SELFTEST=chestindicator flips the locked chest's red lamp assertion.
# SELFTEST=chestfacing flips the east/west lamp-side assertion.
# SELFTEST=chestfacingv flips the vertical-facing identity assertion.
# Each must FAIL (EXIT:1), proving the scenario can fail.
#
# A native `.hmod` cannot load on an unmodded game, so GAME must name a game
# the launcher built with this package:
#   horizon-launcher native-build ports/dimstorage --instance <i> --trust-native-code
# CONTROL_GAME=<path> adds a differential leg: the same ids on a game without
# the package, where they must be unknown.
set -euo pipefail
export LC_ALL=C

CLONE=${CAMPAIGN_ROOT:-$(cd "$(dirname "$0")/../../.." && pwd)}
PORT=$CLONE/ports/dimstorage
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
# stand_face X Y Z: stand squarely south of the block, centred on its column, so
# the south face is visible. The stand is the cell directly south of the block
# (z+1), not z+2: from z+2 the aim rays at a chest on the z=92 row grazed the
# stone floor at (x,99,z+1) and were refused as "no face ... is visible from
# here: minecraft:stone ... is in the way" (runs 51455409583, 51617140850,
# 51655736039). Same pattern the End menu legs proved (stand_face_end).
stand_face() { # stand_face X Y Z
    ctl command "execute in minecraft:overworld run tp @s $(($1)).5 $2 $(($3 + 1)).5" >/dev/null
    ctl wait 3 >/dev/null
}
stand_end() { # stand_end X Y Z: the same, in The End (the commands resolve in the player's dimension)
    ctl command "execute in minecraft:the_end run tp @s $(($1 + 2)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 3 >/dev/null
}
# stand_face_end X Y Z: stand squarely south of the block, centred on its column.
# The diagonal stand above aims at the block's corner; at c666da0 the aim found no
# visible face of a chest from it (run 51345297400) while slice 11's square stand
# is the pattern every click proof uses.
stand_face_end() { # stand_face_end X Y Z
    ctl command "execute in minecraft:the_end run tp @s $(($1)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 3 >/dev/null
}
# setblock_here X Y Z BLOCK: place a block in the player's current dimension and
# assert the game's own reply. A suppressed setblock hid a refused placement
# (the End menu-deposit chests placed from the Overworld: "That position is not
# loaded"), and the leg then clicked air while the channel commands answered
# "No dimensional chest or tank there." Stand in the target dimension first.
setblock_here() { # setblock_here X Y Z BLOCK
    local reply
    reply=$(ctl command "setblock $1 $2 $3 $4" | jq -r '.chat[0] // .error // ""')
    case "$reply" in
        Changed*) ;;
        *) fail "setblock $1 $2 $3 $4 was refused: $reply" ;;
    esac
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
# info_end_tank / expect_info_end_tank: the tank readout with the player in The
# End. info_end greps any "DimStorage" line, which a channel command's reply
# ("DimStorage frequency: ...") also matches; the tank's own prefix is exact.
info_end_tank() { # info_end_tank X Y Z
    stand_end "$1" "$2" "$3"
    say "dimstorage info $1 $2 $3"
    ctl wait 4 >/dev/null
    ctl messages 8 | jq -r '.chat[]?' | grep -m1 -E 'DimStorage tank:' || true
}
expect_info_end_tank() { # expect_info_end_tank X Y Z TEXT
    local line
    line=$(info_end_tank "$1" "$2" "$3")
    echo "  info-end-tank($1,$2,$3): $line"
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
# The block entity's own `locked` tag, read through `data get block` (a gated menu
# hides the state, so the saved data is the evidence).
block_locked() { # block_locked X Y Z
    ctl command "data get block $1 $2 $3 locked" | jq -r '.chat[]?' | head -1 | tr -d ' '
}
expect_block_locked() { # expect_block_locked X Y Z SNBT  (1b or 0b)
    local got
    got=$(block_locked "$1" "$2" "$3")
    echo "  locked($1,$2,$3): $got"
    case "$got" in
        *":$4") ;;
        *) fail "expected the block's locked tag at $1,$2,$3 to read '$4', got '$got'" ;;
    esac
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
# The tank readout at the render leg's stand, without moving the player: the
# stand is the camera, and `stand`'s +2/+2 offset would leave the arena floor
# at the tank's south edge.
expect_render_tank() { # expect_render_tank TEXT
    local line
    say "dimstorage info 12 100 24"
    ctl wait 4
    line=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 -E 'DimStorage tank:' || true)
    echo "  info(12,100,24): $line"
    case "$line" in
        *"$1"*) ;;
        *) fail "expected /dimstorage info to say '$1', got '$line'" ;;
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
    # Logged, not discarded: the reply carries the clicked block's state and the
    # screen, so a click the handler refused (menu opened) is visible in the log.
    echo "  use_on $1 at $2,$3,$4: $out"
    ctl wait 8 >/dev/null
    close_menu
}

# dry_tank X Y Z: clear a tank cell and place a fresh dry tank. Bucket clicks
# spray water into neighbouring cells, and an empty bucket takes a waterlogged
# block's own water before the channel (slice 25), so a waterlogged tank cannot
# prove a channel drain (run 51355528904: waterlogged=true, six clicks, channel
# still 3000). A fresh tank adopts its channel on its first tick.
dry_tank() { # dry_tank X Y Z
    ctl command "execute in minecraft:overworld run setblock $1 $2 $3 minecraft:air" >/dev/null
    ctl wait 3 >/dev/null
    ctl command "execute in minecraft:overworld run setblock $1 $2 $3 ${TANK}[waterlogged=false]" >/dev/null
    ctl wait 6 >/dev/null
}

# drain_to_empty X Y Z CHANNEL: dry the tank, retune the fresh one to CHANNEL,
# then click an empty bucket on it until its channel reads empty (at most six
# clicks; a click the handler cannot serve opens the tank's menu, so the menu is
# closed each time). A fresh tank starts on public/1, so the retune is what keeps
# a non-default channel's drain from draining public/1 instead. The click reply
# and the readout are logged, and the last readout is quoted when it fails.
drain_to_empty() { # drain_to_empty X Y Z CHANNEL
    local n reply drained
    dry_tank "$1" "$2" "$3"
    stand "$1" "$2" "$3"
    say "dimstorage channel $1 $2 $3 $4"
    ctl wait 6
    for n in 1 2 3 4 5 6; do
        stand "$1" "$2" "$3"
        ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1" >/dev/null
        ctl wait 3
        close_menu
        ctl select minecraft:bucket >/dev/null || fail "the hotbar holds no empty bucket"
        ctl wait 3
        reply=$(ctl interact "$1" "$2" "$3" 2>&1) || reply="ERROR: $reply"
        ctl wait 8
        close_menu
        drained=$(info "$1" "$2" "$3")
        echo "  drain($1,$2,$3) click $n: $reply"
        echo "  after the drain click: $drained"
        case "$drained" in *"(0 / 16000 mB, empty)"*) return 0 ;; esac
    done
    fail "the channel at $1,$2,$3 did not drain to empty after six clicks: '$drained'"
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
    # The workflow's generic inversion looks for "(selftest, must fail)" and a
    # family one for "(selftest: must fail)" (template-pipeline.yml).
    if [ "$SELFTEST" = 1 ]; then
        echo "(selftest, must fail) the shared chest is asserted empty"
    else
        echo "(selftest: must fail) the shared chest is asserted empty"
    fi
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

echo "== cross-dimension: a menu deposit made in The End reaches the Overworld =="
# Slice 7 (above) proved the readback only: a chest in The End shows the
# Overworld's channel. Here the 54-slot menu itself is used from The End -- 3
# emeralds deposited into an End chest's menu on public/71 must appear in an
# Overworld chest on public/71 (and /dimstorage info must read 1/54 slots, 3
# items) -- while a second End chest, opened and used the same way on
# public/72, keeps its own 2 redstone and never the emeralds: each deposit
# lands on the channel of the chest whose menu received it (the differential).
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
# The End chunk must be loaded before the chests are placed: a setblock run
# from the Overworld answered "That position is not loaded" in run 51349525282
# (the player had left The End), and the leg then clicked air. Load it with the
# player, place, and assert the blocks exist.
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 10
ctl command "execute in minecraft:the_end run setblock 0 100 4 $BLOCK" >/dev/null
ctl command "execute in minecraft:the_end run setblock 8 100 4 $BLOCK" >/dev/null
ctl wait 6
for p in "0 100 4" "8 100 4"; do
    got=$(ctl block $p | jq -r '.block // .name // ""')
    echo "  block(end $p): $got"
    [ "$got" = "$BLOCK" ] || fail "the End chest at $p was not placed (got '$got')"
done
stand_end 0 100 4
say "dimstorage channel 0 100 4 71"
ctl wait 8
stand_end 8 100 4
say "dimstorage channel 8 100 4 72"
ctl wait 10
# 3 emeralds through the public/71 End chest's menu: its slot 0 is empty.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3" >/dev/null
ctl wait 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
stand_face_end 0 100 4
echo "  before the End menu click: player $(ctl state | jq -c '[.server.dimension, .player.position]') block $(ctl block 0 100 4 | jq -c '.state // .block')"
ctl interact 0 100 4 || fail "the End public/71 chest refused the click"
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the End public/71 chest did not open its menu"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack in The End"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the End public/71 chest"
ctl wait 4
echo "  the End public/71 menu after the deposit: $(ctl menu | jq -c '[(.slots // .)[]? | select(.slot >= 300 and .slot < 354 and .stack != null)]')"
ctl screenshot "$SHOTS/xdim-menu-end-deposit.png" >/dev/null \
    || fail "cannot write the End chest menu frame"
echo "  frame: $SHOTS/xdim-menu-end-deposit.png"
ctl close >/dev/null 2>&1 || true
ctl wait 10
# The same clicks on the public/72 End chest, with 2 redstone.
ctl command "item replace entity @s hotbar.0 with minecraft:redstone 2" >/dev/null
ctl wait 4
ctl select minecraft:redstone >/dev/null
ctl wait 3
stand_face_end 8 100 4
ctl interact 8 100 4 || fail "the End public/72 chest refused the click"
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the End public/72 chest did not open its menu"
ctl click-slot 0 >/dev/null || fail "cannot pick up the redstone stack in The End"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the End public/72 chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 10
# The Overworld mirrors of both channels: the End deposits are in the shared store.
ctl command "execute in minecraft:overworld run tp @s 0.5 100 3.5" >/dev/null
ctl wait 10
setblock_here 0 100 6 "$BLOCK"
setblock_here 8 100 6 "$BLOCK"
ctl wait 6
stand 0 100 6
say "dimstorage channel 0 100 6 71"
ctl wait 8
stand 8 100 6
say "dimstorage channel 8 100 6 72"
ctl wait 20
if [ "$SELFTEST" = xdimenum ]; then
    # Deliberately wrong: the emerald deposit is on public/71 (1 slot, 3 items).
    echo "(selftest: must fail) the Overworld public/71 chest is asserted to hold no emerald"
    expect_info 0 100 6 "0/54 slots, 0 items"
fi
expect_info 0 100 6 "public / 71 (1/54 slots, 3 items)"
has 0 100 6 minecraft:emerald 3
expect_info 8 100 6 "public / 72 (1/54 slots, 2 items)"
has 8 100 6 minecraft:redstone 2
has 8 100 6 minecraft:emerald 0
echo "  the End menu deposits are in the Overworld store: public/71 holds the 3 emeralds, public/72 its 2 redstone and no emerald"
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 6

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

echo "== the chest's vanilla paths: hopper pull, comparator, shift-click on dim_chest =="
# The same 54-slot container reached by vanilla's own paths, each asserted and each
# fail-capable: a hopper under a chest pulls what the chest's menu received (while a
# chest on another channel keeps its own), a comparator beside a chest reads its
# fullness onto a wire (a vanilla barrel with the same item is the container control),
# and a shift-click in the chest's own menu quick-moves the stack to the player.
# Fresh row z=92 and fresh channels 640..643 keep every earlier leg untouched.
# Teleport into the row first: setblock/fill into a chunk the player has not loaded
# left the client without the chests (aim then hit the hopper below; run
# 51610189656), the same class as the End chests of slice 46.
ctl command "execute in minecraft:overworld run tp @s 0.5 100 94.5" >/dev/null
ctl wait 20
row_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 92 | jq -r '.loaded // false')" = true ]; then
        row_loaded=true
        break
    fi
done
[ "$row_loaded" = true ] || fail "the Overworld z=92 row never loaded"
ctl command "execute in minecraft:overworld run fill -1 99 92 27 99 93 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 92 27 103 93 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run setblock 0 100 92 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 100 92 $BLOCK" >/dev/null
ctl wait 6
for p in "0 100 92" "8 100 92"; do
    got=$(ctl block $p | jq -r '.block // .name // ""')
    echo "  block(overworld $p): $got"
    [ "$got" = "$BLOCK" ] || fail "the Overworld chest at $p was not placed (got '$got')"
done
# The whole z=92 row stands squarely south of its blocks: from the diagonal stand the
# aim at a chest's east face grazed the stone floor at 0,99,93 (run 51617140850).
stand_face 0 100 92
say "dimstorage channel 0 100 92 640"
ctl wait 8
stand_face 0 100 92
say "dimstorage info 0 100 92"
ctl wait 4
info_640=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 -E 'DimStorage(:| tank:)' || true)
echo "  info(0,100,92): $info_640"
case "$info_640" in
    *"public / 640"*) ;;
    *) fail "expected /dimstorage info to say 'public / 640', got '$info_640'" ;;
esac
stand_face 8 100 92
say "dimstorage channel 8 100 92 641"
ctl wait 8
stand_face 8 100 92
say "dimstorage info 8 100 92"
ctl wait 4
info_641=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 -E 'DimStorage(:| tank:)' || true)
echo "  info(8,100,92): $info_641"
case "$info_641" in
    *"public / 641"*) ;;
    *) fail "expected /dimstorage info to say 'public / 641', got '$info_641'" ;;
esac
# The hoppers go under the chests only after both are on their fresh channels: a
# hopper under a chest pulls from the channel the chest mirrors, and a freshly
# placed chest starts on public/1 (which holds this run's 7 diamonds) until its
# retune settles (measured: 3 diamonds in the hopper before this order fix).
ctl command "execute in minecraft:overworld run setblock 0 99 92 minecraft:hopper" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 99 92 minecraft:hopper" >/dev/null
ctl wait 6
empty 0 99 92
empty 8 99 92
# Deposit through a chest's own menu: pick the hotbar stack up, click it into slot 300.
deposit_menu() { # deposit_menu X Y Z ITEM COUNT
    stand_face "$1" "$2" "$3"
    ctl command "item replace entity @s hotbar.0 with $4 $5" >/dev/null
    ctl wait 4
    echo "  before interact at $1,$2,$3: player $(ctl state | jq -c '[.server.dimension, .player.position, .yaw, .pitch]')"
    ctl interact "$1" "$2" "$3"
    ctl wait-for screen container --timeout 10 >/dev/null \
        || fail "the chest at $1,$2,$3 did not open its menu (screen=$(ctl state | jq -r '.screen // ""'))"
    ctl click-slot 0 >/dev/null || fail "cannot pick up the $4 stack"
    ctl wait 2
    ctl click-slot 300 >/dev/null || fail "cannot deposit into the chest at $1,$2,$3"
    ctl wait 4
    ctl close >/dev/null 2>&1 || true
    ctl wait 6
}
deposit_menu 0 100 92 minecraft:emerald 3
deposit_menu 8 100 92 minecraft:diamond 2
ctl wait 40
echo "  hopper(0,99,92)=$(slots 0 99 92)"
echo "  hopper(8,99,92)=$(slots 8 99 92)"
if [ "$SELFTEST" = chestvanillapaths ]; then
    # Deliberately wrong: the hopper pulled the 3 emeralds the menu deposited.
    echo "(selftest: must fail) the hopper under the chest is asserted to hold no emerald"
    has 0 99 92 minecraft:emerald 0
else
    has 0 99 92 minecraft:emerald 3
fi
has 8 99 92 minecraft:diamond 2
has 8 99 92 minecraft:emerald 0
has 0 99 92 minecraft:diamond 0
expect_info 0 100 92 "(0/54 slots, 0 items)"
expect_info 8 100 92 "(0/54 slots, 0 items)"
echo "  the hopper pulled the menu's 3 emeralds; the other channel's hopper kept its own 2 diamonds and no emerald"

echo "== the chest's comparator reads its fullness (1 emerald drives power 1, empty 0) =="
# The same comparator + wire geometry the tank leg measured: container at x, comparator
# at x+1 (facing west), wire at x+2, the wire's parsed power the signal. A vanilla barrel
# holding the same item is the container control, so a zero on the mod chest cannot be
# blamed on the harness.
ctl command "execute in minecraft:overworld run setblock 16 100 92 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 20 100 92 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 24 100 92 minecraft:barrel" >/dev/null
ctl wait 6
stand 16 100 92
say "dimstorage channel 16 100 92 642"
ctl wait 8
expect_info 16 100 92 "public / 642"
stand 20 100 92
say "dimstorage channel 20 100 92 643"
ctl wait 8
expect_info 20 100 92 "public / 643"
deposit_menu 16 100 92 minecraft:emerald 1
ctl command "execute in minecraft:overworld run item replace block 24 100 92 container.0 with minecraft:emerald 1" >/dev/null
ctl wait 6
for x in 17 18 21 22 25 26; do
    ctl command "execute in minecraft:overworld run setblock $x 100 92 minecraft:air" >/dev/null
done
for c in 17 21 25; do
    ctl command "execute in minecraft:overworld run setblock $c 100 92 minecraft:comparator[facing=west]" >/dev/null
done
for w in 18 22 26; do
    ctl command "execute in minecraft:overworld run setblock $w 100 92 minecraft:redstone_wire" >/dev/null
done
ctl wait 40
a_state=$(block_state_of 18 100 92); a_power=$(comparator_power 18 100 92)
b_state=$(block_state_of 22 100 92); b_power=$(comparator_power 22 100 92)
c_state=$(block_state_of 26 100 92); c_power=$(comparator_power 26 100 92)
echo "  comparator wires: 1-emerald chest=$a_state (power $a_power), empty chest=$b_state (power $b_power), 1-emerald barrel control=$c_state (power $c_power)"
[ "$a_power" = 1 ] || fail "a chest holding 1 emerald should drive wire power 1, got '$a_state'"
[ "$b_power" = 0 ] || fail "an empty chest should drive wire power 0, got '$b_state'"
[ "$c_power" = 1 ] || fail "the vanilla barrel control holding 1 emerald should drive wire power 1, got '$c_state'"
echo "  a 1-emerald chest drives power 1 and an empty chest 0 (the barrel control echoes 1)"

echo "== a shift-click in the chest's own menu quick-moves slot 300 to the player =="
# The dim_chest menu is the chest's own mod menu type: the quick-move must know its
# inventory ranges. 4 more emeralds join the comparator chest's 1, the screenshot
# records the open menu, then a shift-click on slot 300 moves the 5 to the player.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 4" >/dev/null
ctl wait 4
stand_face 16 100 92
ctl interact 16 100 92
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the chest at 16,100,92 did not reopen its menu"
ctl click-slot 0 >/dev/null || fail "cannot pick up the 4 emeralds"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot add the 4 emeralds to the chest"
ctl wait 4
assert_menu 300 minecraft:emerald 5
ctl screenshot "$SHOTS/chest-vanilla-paths-menu.png" >/dev/null \
    || fail "cannot write the chest menu frame"
echo "  frame: $SHOTS/chest-vanilla-paths-menu.png"
em_before=$(inv_count minecraft:emerald)
ctl click-slot 300 shift >/dev/null || fail "cannot shift-click the chest slot"
ctl wait 4
assert_menu 300 minecraft:emerald 0
ctl screenshot "$SHOTS/chest-vanilla-paths-after-move.png" >/dev/null \
    || fail "cannot write the chest menu after-move frame"
echo "  frame: $SHOTS/chest-vanilla-paths-after-move.png"
em_after=$(inv_count minecraft:emerald)
echo "  emeralds in the player inventory: $em_before -> $em_after"
[ "$((em_after - em_before))" = 5 ] \
    || fail "the shift-click moved $((em_after - em_before)) emeralds to the player, expected 5"
ctl close >/dev/null 2>&1 || true
ctl wait 10
expect_info 16 100 92 "(0/54 slots, 0 items)"
echo "  the shift-click took the menu's 5 emeralds into the player inventory; the chest reads 0/54"
ctl command "clear @s minecraft:emerald" >/dev/null
ctl wait 4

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

echo "== cross-dimension: an End tank on public/1 shows the Overworld's water =="
# The tank store is world-global like the chest's (the leg above proved the chest
# half); this is the tank half. public/1 holds the bucket just emptied into
# 0,100,8, so a tank placed in The End on public/1 must read it, while an End tank
# retuned to public/2 stays empty (the differential). The player is in The End
# for every read: the mod's commands resolve in the player's dimension.
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 8 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk at 0,99,8 never loaded"
ctl command "execute in minecraft:the_end run fill -1 99 7 9 99 9 minecraft:stone"
ctl command "execute in minecraft:the_end run fill -1 100 7 9 102 9 minecraft:air"
ctl command "execute in minecraft:the_end run kill @e[type=!player]"
ctl wait 10
ctl command "execute in minecraft:the_end run setblock 0 100 8 $TANK"
ctl command "execute in minecraft:the_end run setblock 8 100 8 $TANK"
ctl wait 6
echo "  block(end 0,100,8): $(ctl block 0 100 8)"
stand_end 8 100 8
say "dimstorage channel 8 100 8 2"
ctl wait 30
expect_info_end_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
expect_info_end_tank 8 100 8 "public / 2 (0 / 16000 mB, empty)"
if [ "$SELFTEST" = xdimtank ]; then
    # Deliberately wrong: the End tank shares public/1, so it holds the water.
    echo "(selftest: must fail) the End public/1 tank is asserted to be empty"
    expect_info_end_tank 0 100 8 "(0 / 16000 mB, empty)"
fi
echo "  the End public/1 tank shows the Overworld's 1000 mB; the End public/2 tank is empty"
# The frames are part of this same default leg: each End tank is captured from a
# fixed stand aimed at its north face (the client copy the tick synced), one
# holding water and the empty differential. Command feedback is off and the
# earlier chat faded first, so only the blocks are drawn.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "gamerule send_command_feedback false" >/dev/null
ctl wait 220
xdim_shot() { # xdim_shot X NAME
    ctl command "execute in minecraft:the_end run tp @s $1.5 100 5.5" >/dev/null
    ctl wait 4
    ctl look-at-block "$1" 100 8 north >/dev/null || fail "cannot aim at the End tank at $1,100,8"
    ctl wait 10
    ctl screenshot "$SHOTS/tank-xdim-end-$2.png" >/dev/null \
        || fail "cannot write the End tank frame $2"
    echo "  frame: $SHOTS/tank-xdim-end-$2.png"
}
xdim_shot 0 public1
xdim_shot 8 public2
# The parsed frame assertion: the public/1 tank's client copy carries the
# channel's 1000 mB (a thin water surface in the tank's lower interior) while
# the public/2 differential draws none. The band is the tank's whole drawn box
# at this stand; the slice-34 frames calibrate the rule in it (half 4177,
# full 7240, empty and drained 0).
xdim_band="540 230 740 440"
xdim_p1_water=$(python3 "$PORT/tools/shot_pixels.py" "$SHOTS/tank-xdim-end-public1.png" water-box $xdim_band)
xdim_p2_water=$(python3 "$PORT/tools/shot_pixels.py" "$SHOTS/tank-xdim-end-public2.png" water-box $xdim_band)
echo "  water pixels in the band ($xdim_band): public/1=$xdim_p1_water public/2=$xdim_p2_water"
[ "$xdim_p1_water" -gt 0 ] \
    || fail "the End public/1 tank drew no water pixels ($xdim_p1_water) although its channel holds 1000 mB: the client copy was never synced"
[ "$xdim_p2_water" -eq 0 ] \
    || fail "the End public/2 tank drew $xdim_p2_water water pixels on an empty channel"
ctl command "gamerule send_command_feedback true" >/dev/null
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"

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
# from the state it always assumed.
drain_to_empty 0 100 8 1
expect_tank 0 100 16 "public / 1 (0 / 16000 mB, empty)"
ctl wait 20

echo "== cross-dimension: a bucket emptied into an End tank writes the Overworld's channel =="
# The write direction of the cross-dimension tank (the sharing leg above proved the
# read): public/1 is empty here (the drain above emptied it), a water bucket used on
# the End tank at 0,100,8 must reach the world-global store, and the Overworld tank
# at the same spot must read the 1,000 mB afterwards -- the store file's own line
# included. The public/2 End tank is the isolation differential: the same (now
# empty) bucket click on it moves nothing.
expect_tank 0 100 8 "(0 / 16000 mB, empty)"
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 8 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk at 0,99,8 never loaded"
# A fresh tank on each spot: a bare re-setblock of the same state is refused
# (place_state: nothing changed), so clear first.
ctl command "execute in minecraft:the_end run setblock 0 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 8 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 0 100 8 $TANK"
ctl command "execute in minecraft:the_end run setblock 8 100 8 $TANK"
ctl wait 6
echo "  block(end 0,100,8): $(ctl block 0 100 8)"
echo "  block(end 8,100,8): $(ctl block 8 100 8)"
stand_end 8 100 8
say "dimstorage channel 8 100 8 2"
ctl wait 30
stand_end 0 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
ctl wait 4
use_on minecraft:water_bucket 0 100 8
expect_info_end_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
# The bucket is empty now: the identical click on the public/2 tank must leave it
# empty and public/1 at exactly one bucket (a mis-aimed ray would drain public/1).
stand_end 8 100 8
use_on minecraft:bucket 8 100 8
expect_info_end_tank 8 100 8 "public / 2 (0 / 16000 mB, empty)"
expect_info_end_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
# One frame of the written tank in the same default leg (the stand and band the
# sharing leg calibrated): water drawn in the tank the End click filled.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "gamerule send_command_feedback false" >/dev/null
ctl wait 220
ctl command "execute in minecraft:the_end run tp @s 0.5 100 5.5" >/dev/null
ctl wait 4
ctl look-at-block 0 100 8 north >/dev/null || fail "cannot aim at the End tank at 0,100,8"
ctl wait 10
ctl screenshot "$SHOTS/tank-xdim-end-write.png" >/dev/null || fail "cannot write the End tank write frame"
echo "  frame: $SHOTS/tank-xdim-end-write.png"
write_water=$(python3 "$PORT/tools/shot_pixels.py" "$SHOTS/tank-xdim-end-write.png" water-box 540 230 740 440)
echo "  water pixels in the band after the End bucket write: $write_water"
[ "$write_water" -gt 0 ] || fail "the End tank drew no water pixels after the bucket write ($write_water)"
ctl command "gamerule send_command_feedback true" >/dev/null
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
if [ "$SELFTEST" = xdimtankbucket ]; then
    # Deliberately wrong: the End bucket write reached public/1, so it holds 1,000.
    echo "(selftest: must fail) the Overworld public/1 tank is asserted to be empty"
    expect_tank 0 100 8 "(0 / 16000 mB, empty)"
fi
ctl wait 40
TANKS_MID="$SCRATCH/saves/$WORLD/dimstorage/tanks.dat"
tank_line=$(grep -E '^t public,1 ' "$TANKS_MID" | head -1 || true)
echo "  the store's tank line: $tank_line"
[ "$tank_line" = "t public,1 minecraft:water 1000" ] \
    || fail "the store file does not carry the End bucket's 1000 mB on public/1: '$tank_line'"
# Restore the empty channel the cap leg below starts from (a drain through the
# Overworld tank), proving the restore.
drain_to_empty 0 100 8 1
expect_tank 0 100 8 "(0 / 16000 mB, empty)"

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

echo "== cross-dimension: an empty bucket on an End tank drains the Overworld's channel =="
# The drain direction of the cross-dimension tank (the write leg above proved the
# fill): public/1 is filled to one bucket through the Overworld tank, then an empty
# bucket used on the End tank at 0,100,8 must take it out of the world-global store
# -- the End readout empties and a water bucket lands in the inventory (creative
# keeps the hand's empty bucket) -- and back in the Overworld the tank and the
# store file must show the drained channel. The End public/2 tank holds its own
# 1,000 mB (the lava bucket above) and must stay untouched by the click: the
# isolation differential.
stand 0 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
use_on minecraft:water_bucket 0 100 8
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
ctl wait 20
tank_line=$(grep -E '^t public,1 ' "$TANKS_MID" | head -1 || true)
echo "  the store's tank line before the End drain: $tank_line"
[ "$tank_line" = "t public,1 minecraft:water 1000" ] \
    || fail "the store file does not carry the Overworld's 1000 mB on public/1: '$tank_line'"
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 8 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk at 0,99,8 never loaded"
# Fresh tanks: a bare re-setblock of the same state is refused (place_state: nothing
# changed), so clear first. 0,100,8 keeps the default public/1; 8,100,8 is retuned to
# public/2 so the click's isolation from the other channel is provable. The state is
# pinned dry: the stray bucket spray could otherwise leave the cell waterlogged.
ctl command "execute in minecraft:the_end run setblock 0 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 8 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 0 100 8 ${TANK}[waterlogged=false]"
ctl command "execute in minecraft:the_end run setblock 8 100 8 ${TANK}[waterlogged=false]"
ctl wait 6
echo "  block(end 0,100,8): $(ctl block 0 100 8)"
echo "  block(end 8,100,8): $(ctl block 8 100 8)"
stand_end 8 100 8
say "dimstorage channel 8 100 8 2"
ctl wait 30
stand_end 0 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1" >/dev/null
ctl wait 4
ctl command "clear @s minecraft:water_bucket" >/dev/null
expect_info_end_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
echo "  End tank compound before the drain: $(tank_compound 0 100 8)"
use_on minecraft:bucket 0 100 8
expect_info_end_tank 0 100 8 "(0 / 16000 mB, empty)"
echo "  End tank compound after the drain: $(tank_compound 0 100 8)"
buckets_after=$(inv_count minecraft:water_bucket)
echo "  water buckets after the End drain: $buckets_after (the drained bucket came back full)"
[ "$buckets_after" = 1 ] || fail "the End drain gave $buckets_after water buckets, expected 1"
expect_info_end_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
echo "  in The End the drained public/1 tank is empty and the public/2 tank kept its 1000 mB"
# One frame of the drained tank in the same default leg (the stand and band the
# write leg used): the tank is drawn empty, the visual differential against the
# write leg's water frame in this same run. In creative the hand keeps its empty
# bucket and the filled one lands in the inventory, so no bucket claim is made
# from the image.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "gamerule send_command_feedback false" >/dev/null
ctl wait 220
ctl command "execute in minecraft:the_end run tp @s 0.5 100 5.5" >/dev/null
ctl wait 4
ctl look-at-block 0 100 8 north >/dev/null || fail "cannot aim at the End tank at 0,100,8"
ctl wait 10
ctl screenshot "$SHOTS/tank-xdim-end-drain.png" >/dev/null || fail "cannot write the End tank drain frame"
echo "  frame: $SHOTS/tank-xdim-end-drain.png"
ctl command "gamerule send_command_feedback true" >/dev/null
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
expect_tank 0 100 8 "(0 / 16000 mB, empty)"
expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
tank_line=$(grep -E '^t public,1 ' "$TANKS_MID" | head -1 || true)
echo "  the store's tank line after the drain: '$tank_line'"
[ -z "$tank_line" ] || fail "the store file still carries a public/1 tank line after the drain: '$tank_line'"
grep -qx 'e public,1' "$TANKS_MID" \
    || fail "the store file does not carry the empty marker 'e public,1' after the drain"
echo "  the store marks public/1 empty: $(grep -x 'e public,1' "$TANKS_MID")"
if [ "$SELFTEST" = xdimtankbucketdrain ]; then
    # Deliberately wrong: the End drain emptied public/1, so the Overworld tank is empty.
    echo "(selftest: must fail) the Overworld public/1 tank is asserted to still hold the drained bucket"
    expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
fi

echo "== cross-dimension: an empty bucket on an End tank drains the lava channel, not the water one =="
# The drained bucket's fluid identity: slice 45 drained public/1 (water) from The
# End and only proved public/2 was left alone. Here the click lands on public/2,
# which holds lava: the bucket must come back a LAVA bucket (never a water one),
# public/2 must empty, and public/1 must keep its own water -- read in The End and
# in the Overworld, with the store file's own lines.
stand 0 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
use_on minecraft:water_bucket 0 100 8
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
# public/2 already holds the lava bucket the fill leg above put there; assert it
# rather than pouring a second bucket (a channel takes one fluid only).
expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
tank_line=$(grep -E '^t public,2 ' "$TANKS_MID" | head -1 || true)
echo "  the store's public/2 line before the End drain: $tank_line"
[ "$tank_line" = "t public,2 minecraft:lava 1000" ] \
    || fail "the store file does not carry the lava 1000 mB on public/2: '$tank_line'"
ctl command "execute in minecraft:the_end run tp @s 0.5 100 3.5" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 0 99 8 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk at 0,99,8 never loaded"
# Fresh dry tanks as in the drain leg: clear first (a bare re-setblock is refused),
# 0,100,8 stays public/1 and 8,100,8 is retuned to public/2.
ctl command "execute in minecraft:the_end run setblock 0 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 8 100 8 minecraft:air"
ctl command "execute in minecraft:the_end run setblock 0 100 8 ${TANK}[waterlogged=false]"
ctl command "execute in minecraft:the_end run setblock 8 100 8 ${TANK}[waterlogged=false]"
ctl wait 6
echo "  block(end 0,100,8): $(ctl block 0 100 8)"
echo "  block(end 8,100,8): $(ctl block 8 100 8)"
stand_end 8 100 8
say "dimstorage channel 8 100 8 2"
ctl wait 30
stand_end 8 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1" >/dev/null
ctl wait 4
ctl command "clear @s minecraft:water_bucket" >/dev/null
ctl command "clear @s minecraft:lava_bucket" >/dev/null
expect_info_end_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
compound_before=$(tank_compound 8 100 8)
echo "  End tank compound before the lava drain: $compound_before"
case "$compound_before" in
    *Amount:1000*minecraft:lava*) ;;
    *) fail "the End public/2 tank's compound before the drain reads '$compound_before', not lava" ;;
esac
# A frame of the tank holding lava from the camera the readback uses, then the
# drained frame from the same camera: the visual differential is one tank.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "gamerule send_command_feedback false" >/dev/null
ctl wait 220
ctl command "execute in minecraft:the_end run tp @s 8.5 100 5.5" >/dev/null
ctl wait 4
ctl look-at-block 8 100 8 north >/dev/null || fail "cannot aim at the End tank at 8,100,8"
ctl wait 10
ctl screenshot "$SHOTS/tank-xdim-end-lava-before.png" >/dev/null || fail "cannot write the End lava tank frame"
echo "  frame: $SHOTS/tank-xdim-end-lava-before.png"
# The readbacks below are chat replies, so command feedback must be on again
# before them: with it still off (the previous run), the fresh /dimstorage info
# line is suppressed and the assertion reads the stale pre-drain line instead.
ctl command "gamerule send_command_feedback true" >/dev/null
stand_end 8 100 8
close_menu
ctl select minecraft:bucket >/dev/null || fail "the hotbar holds no empty bucket to use"
ctl wait 3
reply=$(ctl interact 8 100 8 2>&1) || reply="ERROR: $reply"
echo "  the End lava drain reply: $reply"
ctl wait 8
close_menu
expect_info_end_tank 8 100 8 "(0 / 16000 mB, empty)"
compound_after=$(tank_compound 8 100 8)
echo "  End tank compound after the lava drain: $compound_after"
case "$compound_after" in
    *Amount:0*minecraft:empty*) ;;
    *) fail "the End public/2 tank's compound after the drain reads '$compound_after', not empty" ;;
esac
lava_buckets_after=$(inv_count minecraft:lava_bucket)
water_buckets_after=$(inv_count minecraft:water_bucket)
echo "  lava buckets after the End drain: $lava_buckets_after (the drained bucket came back as lava)"
echo "  water buckets after the End drain: $water_buckets_after (the lava channel made no water)"
[ "$lava_buckets_after" = 1 ] || fail "the End lava drain gave $lava_buckets_after lava buckets, expected 1"
[ "$water_buckets_after" = 0 ] || fail "the End lava drain made $water_buckets_after water buckets, expected 0"
expect_info_end_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
echo "  in The End the drained public/2 tank is empty and the public/1 tank kept its 1000 mB"
ctl wait 220
ctl command "execute in minecraft:the_end run tp @s 8.5 100 5.5" >/dev/null
ctl wait 4
ctl look-at-block 8 100 8 north >/dev/null || fail "cannot aim at the End tank at 8,100,8"
ctl wait 10
ctl screenshot "$SHOTS/tank-xdim-end-lava-drained.png" >/dev/null || fail "cannot write the End lava drain frame"
echo "  frame: $SHOTS/tank-xdim-end-lava-drained.png"
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
ctl wait 40
expect_tank 8 100 8 "(0 / 16000 mB, empty)"
tank_line=$(grep -E '^t public,2 ' "$TANKS_MID" | head -1 || true)
echo "  the store's public/2 line after the drain: '$tank_line'"
[ -z "$tank_line" ] || fail "the store file still carries a public/2 tank line after the drain: '$tank_line'"
grep -qx 'e public,2' "$TANKS_MID" \
    || fail "the store file does not carry the empty marker 'e public,2' after the drain"
echo "  the store marks public/2 empty: $(grep -x 'e public,2' "$TANKS_MID")"
expect_tank 0 100 8 "public / 1 (1000 / 16000 mB of minecraft:water)"
if [ "$SELFTEST" = xdimtankbucketdrainlava ]; then
    # Deliberately wrong: the End drain emptied public/2, so the Overworld tank is empty.
    echo "(selftest: must fail) the Overworld public/2 tank is asserted to still hold the drained lava"
    expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
fi
# Restore the state the later legs start from: public/2 back to its lava bucket
# and public/1 drained to empty (the cap leg fills public/1 from empty).
stand 8 100 8
ctl command "item replace entity @s hotbar.0 with minecraft:lava_bucket 1" >/dev/null
ctl wait 3
use_on minecraft:lava_bucket 8 100 8
expect_tank 8 100 8 "public / 2 (1000 / 16000 mB of minecraft:lava)"
drain_to_empty 0 100 8 1
expect_tank 0 100 8 "(0 / 16000 mB, empty)"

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
# A waterlogged tank would take its own water first (dry_tank above): dry it so the
# click can only drain the channel.
dry_tank 0 100 8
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
# The setblock water is a live source: its fluid ticks keep water in the cells
# around the tank, and the pin's declared-waterlogged handling copies it back
# into the property after a pickup (run 51369677630 read waterlogged=true again
# after the bucket had been handed over). Clear the residual water around the
# cell (the tank is not water, so it is untouched) so the pickup's state read is
# not raced; the reply says how much was cleared.
cleared=$(ctl command "execute in minecraft:overworld run fill -1 100 21 1 101 23 minecraft:air replace minecraft:water" | jq -r '.chat[0] // ""')
echo "  residual water around the waterlogged tank: $cleared"
ctl wait 4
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
# The pickup: the hand must get the water bucket and the channel must not move.
use_on minecraft:bucket 0 100 22
held_after=$(ctl inventory | jq -r '.hotbar[0].item // ""')
echo "  the hand after the waterlogged pickup: $held_after"
[ "$held_after" = minecraft:water_bucket ] \
    || fail "the waterlogged pickup left '$held_after' in the hand, not minecraft:water_bucket"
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
# The state cannot stay cleared at c666da0: the pin treats a declared-waterlogged
# state as a water source and its fluid spread (no vanilla LiquidBlock guard)
# re-applies waterlogged=true after the pickup -- measured in runs 51369677630,
# 51381220308 and 51391752188 (a tank placed into real water) and 51399069324 (a
# command-set state in a dry cell): the hand gets the bucket while the state
# reads unchanged. Recorded as blocked(state-persistence); the rest of the
# family is proved on a fresh tank.
echo "  the tank after the waterlogged pickup (recorded, not asserted): $(block_state_of 0 100 22)"
ctl command "execute in minecraft:overworld run setblock 0 100 22 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 21 1 102 23 minecraft:air replace minecraft:water" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run setblock 4 100 22 ${TANK}[waterlogged=false]" >/dev/null
ctl wait 6
stand 4 100 22
say "dimstorage channel 4 100 22 13"
ctl wait 8
expect_tank 4 100 22 "public / 13 (1000 / 16000 mB of minecraft:water)"
# The differential: an empty bucket on the fresh non-waterlogged tank goes to
# the channel, which drains as before.
ctl command "item replace entity @s hotbar.0 with minecraft:bucket 1"
ctl wait 4
use_on minecraft:bucket 4 100 22
expect_tank 4 100 22 "public / 13 (0 / 16000 mB, empty)"
echo "  the same empty bucket on the non-waterlogged tank drained the channel"
# And the ordinary in/out pair still moves exactly one bucket each way.
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1"
ctl wait 4
use_on minecraft:water_bucket 4 100 22
expect_tank 4 100 22 "public / 13 (1000 / 16000 mB of minecraft:water)"
drain_to_empty 4 100 22 13
expect_tank 4 100 22 "public / 13 (0 / 16000 mB, empty)"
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
drain_to_empty 0 100 34 22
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
# A delta over whatever the inventory held is fragile: a creative-menu click
# earlier in the run left an item on the floor (run 51407878224: the chest count
# grew by 2 for one dropped chest). Kill loose item entities first, take the
# baseline after that, and require the roll to add exactly one.
for table_and_item in "dimstorage:blocks/dimensional_chest $BLOCK" "dimstorage:blocks/dimensional_tank $TANK"; do
    set -- $table_and_item
    ctl command "kill @e[type=item]" >/dev/null
    ctl wait 3
    before=$(inv_count "$2")
    reply=$(ctl command "loot give @s loot $1")
    echo "  $1: $(jq -r '.chat[]?' <<<"$reply")"
    jq -e '.ok == true and (.chat[0] | test("Dropped 1"))' <<<"$reply" >/dev/null \
        || fail "looting $1 answered $reply"
    ctl wait 6
    after=$(inv_count "$2")
    # The chat line above is the exact roll (1); the inventory is only
    # corroboration, because other creative-menu churn can add the item
    # (measured: a chest counted twice after a loot give, run 51418088654).
    [ "$after" -ge "$((before + 1))" ] \
        || fail "$1 changed $2 from $before to $after, expected at least one more"
    echo "  $1 rolled 1 x $2 ($before -> $after)"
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
# The chest's own menu now applies canAccess (slice 29), so it is opened while the
# frequency is still public; the frequency is made another player's with the menu
# open (the owner screen is deferred), and the deposit below then lands in the
# foreign channel, which is what the refusal assertions need to have contents.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 0.5 100 38.5" >/dev/null
ctl wait 3
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 0 100 36
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
# Make it another player's frequency while it is empty: the merge only changes the
# owner text, so nothing is bootstrapped into the foreign channel.
ctl command "execute in minecraft:overworld run data merge block 0 100 36 {frequency:\"$foreign,31\"}" >/dev/null
ctl wait 8
# Owner-gated since slice 17: the label comes from the saved frequency, not info.
expect_frequency 0 100 36 "$foreign,31"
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
# The menu applies canAccess now (slice 29): open it while public, make the
# frequency another player's with it open, then deposit so the refusal has
# contents to protect.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 12.5 100 40.5" >/dev/null
ctl wait 3
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 12 100 38
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the chest did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl command "execute in minecraft:overworld run data merge block 12 100 38 {frequency:\"$foreign,42\"}" >/dev/null
ctl wait 8
expect_frequency 12 100 38 "$foreign,42"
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

echo "== another player's chest refuses its menu; the owner's opens and deposits =="
# Slice 29: the chest's real 54-slot menu was a static block_container declaration
# (slice 16's `blocked(no-menu-gate)`). The pin's container_opened hook (contract
# cancel, fired by the engine's own menu open before anything opens) now applies
# upstream's canAccess from BlockEntityFrequencyOwner.useItemOn: a public frequency
# opens for anyone, another player's only for its owner. Fresh z=60 row.
ctl command "execute in minecraft:overworld run fill -1 99 60 12 99 63 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 60 12 102 63 minecraft:air" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run setblock 0 100 60 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 8 100 60 $BLOCK" >/dev/null
ctl wait 6
foreign=0123456789abcdef0123456789abcdef
stand 0 100 60
say "dimstorage channel 0 100 60 50"
ctl wait 8
expect_info 0 100 60 "public / 50"
# The positive control at the same cell: while public, the menu opens. Without it a
# later refusal could be an aim artefact.
ctl interact 0 100 60
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the public chest did not open its menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl close >/dev/null 2>&1 || true
ctl wait 6
# Make it another player's frequency (the owner screen is deferred).
ctl command "execute in minecraft:overworld run data merge block 0 100 60 {frequency:\"$foreign,50\"}" >/dev/null
ctl wait 8
expect_frequency 0 100 60 "$foreign,50"
stand 0 100 60
ctl interact 0 100 60
if ctl wait-for screen container --timeout 6 >/dev/null 2>&1; then
    gate_opened=container
else
    gate_opened=refused
fi
gate_screen=$(ctl state | jq -r '.screen // ""')
told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the foreign chest's menu: $gate_opened (screen '$gate_screen'), the player was told: $(grep -m1 'another player' <<<"$told" || echo '(nothing)')"
grep -q 'belongs to another player' <<<"$told" \
    || fail "the player was not told the frequency belongs to another player on the menu open: $told"
[ "$gate_opened" = refused ] || fail "the foreign-owned chest opened its menu"
if [ "$SELFTEST" = chestgate ]; then
    # Deliberately wrong: the gate refused, so no container screen opened.
    echo "(selftest: must fail) the foreign chest is asserted to have opened its menu"
    [ "$gate_opened" = container ] \
        || fail "SELFTEST chestgate: the foreign chest is asserted to open; the offered screen was '$gate_screen'"
fi
ctl close >/dev/null 2>&1 || true
ctl wait 4
# The differential: the owner's chest opens and takes a deposit.
stand 8 100 60
say "dimstorage own 8 100 60"
ctl wait 8
own_line=$(ctl messages 8 | jq -r '.chat[]?' | grep 'DimStorage frequency' | tail -1 || true)
owner=$(sed -nE 's/^DimStorage frequency: ([^ ]+) \/ [0-9]+$/\1/p' <<<"$own_line")
echo "  own(8,100,60): $own_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the own command did not name a player owner: '$own_line'"
say "dimstorage channel 8 100 60 51"
ctl wait 8
expect_info 8 100 60 "$owner / 51"
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 8 100 60
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the owner's chest did not open its menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack for the owner's chest"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the owner's chest"
ctl wait 4
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
frame="$SHOTS/chest-gate-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 30
has 8 100 60 minecraft:emerald 2
echo "  the owner's chest opened and took the deposit the foreign chest could not"

echo "== a locked chest refuses its menu; the same chest after unlocking opens and takes a deposit =="
# Slice 30: the chest's lock (the gap slice 16 and slice 29 both name). The
# chest's menu is gated by container_opened since slice 29, so /dimstorage lock
# on a chest gates something for the first time: a locked chest opens no
# container screen (the player told why), and the same chest after unlocking
# opens its 54 slots and takes a deposit. Upstream's locked chest refuses its
# item handler; this menu is the port's inventory path, so it is the refusal
# point. Fresh z=64 row.
ctl command "execute in minecraft:overworld run fill -1 99 64 12 99 67 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 64 12 102 67 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 64 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 64
say "dimstorage channel 0 100 64 70"
ctl wait 8
expect_info 0 100 64 "public / 70"
say "dimstorage lock 0 100 64"
ctl wait 8
lock_line=$(ctl messages 200 | jq -r '.chat[]?' | grep -m1 'DimStorage lock' || true)
echo "  lock(0,100,64): $lock_line"
grep -q 'DimStorage lock: on' <<<"$lock_line" || fail "the lock command did not turn on: '$lock_line'"
expect_block_locked 0 100 64 1b
expect_info 0 100 64 "[locked]"
ctl command "item replace entity @s hotbar.0 with minecraft:air" >/dev/null
ctl wait 3
ctl select 1 >/dev/null
ctl wait 2
ctl interact 0 100 64
if ctl wait-for screen container --timeout 6 >/dev/null 2>&1; then
    lock_opened=container
else
    lock_opened=refused
fi
lock_screen=$(ctl state | jq -r '.screen // ""')
lock_told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the locked chest's menu: $lock_opened (screen '$lock_screen'), the player was told: $(grep -m1 'locked' <<<"$lock_told" || echo '(nothing)')"
grep -q 'chest is locked' <<<"$lock_told" || fail "the player was not told the chest is locked: $lock_told"
[ "$lock_opened" = refused ] || fail "the locked chest opened its menu"
if [ "$SELFTEST" = chestlock ]; then
    # Deliberately wrong: the lock refused, so no container screen opened.
    echo "(selftest: must fail) the locked chest is asserted to have opened its menu"
    [ "$lock_opened" = container ] \
        || fail "SELFTEST chestlock: the locked chest is asserted to open; the offered screen was '$lock_screen'"
fi
expect_block_locked 0 100 64 1b
ctl close >/dev/null 2>&1 || true
ctl wait 4
expect_block_locked 0 100 64 1b
say "dimstorage lock 0 100 64"
ctl wait 8
unlock_line=$(ctl messages 200 | jq -r '.chat[]?' | grep -m1 'DimStorage lock' || true)
echo "  lock(0,100,64) again: $unlock_line"
expect_block_locked 0 100 64 0b
grep -q 'DimStorage lock: off' <<<"$unlock_line" || fail "the lock command did not turn off: '$unlock_line'"
unlocked_info=$(info 0 100 64)
echo "  info(0,100,64) after unlocking: $unlocked_info"
case "$unlocked_info" in
    *"[locked]"*) fail "the chest still reads [locked] after unlocking" ;;
esac
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 0 100 64
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the unlocked chest did not open its menu (screen=$(ctl state | jq -r '.screen // ""'))"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack for the unlocked chest"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the unlocked chest"
ctl wait 4
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
frame="$SHOTS/chest-lock-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 10
has 0 100 64 minecraft:emerald 2
echo "  the unlocked chest opened and took the deposit the locked one refused"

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

echo "== cross-dimension: a tablet bound in the Overworld works in The End =="
# Slice 19 proved the tablet's remote menu, withdrawal and autocollect in the
# Overworld only. Here the same 54-slot menu is opened from The End against a
# chest bound in the Overworld: the withdrawal made there must reach the shared
# store, and an unbound tablet must open nothing (the differential).
ctl command "execute in minecraft:overworld run setblock 12 100 40 $BLOCK" >/dev/null
ctl wait 6
stand 12 100 40
say "dimstorage channel 12 100 40 91"
ctl wait 8
expect_info 12 100 40 "public / 91"
# Three emeralds into the channel-81 chest through its own menu.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3" >/dev/null
ctl wait 4
stand 12 100 40
ctl select minecraft:emerald >/dev/null
ctl wait 3
ctl interact 12 100 40
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-81 chest did not open its menu"
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the channel-81 chest"
ctl wait 4
ctl close >/dev/null 2>&1 || true
ctl wait 10
has 12 100 40 minecraft:emerald 3
# Bind a tablet to it (a sneak-click on the chest).
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the tablet"
ctl wait 3
stand 12 100 40
ctl interact 12 100 40 --sneak >/dev/null || fail "the sneak-click on the channel-91 chest failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
bind_line=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Linked to chest' || true)
echo "  bind: $bind_line"
[ -n "$bind_line" ] \
    || fail "the tablet did not bind: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
# The same tablet, opened from The End. The bound chest is in the Overworld, so
# in The End the tablet's remote menu is the only container that can open:
# first prove none is open, then use the tablet.
ctl command "execute in minecraft:the_end run tp @s 20.5 100 20.5 0 -90" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 20 99 20 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk never loaded for the tablet leg"
if [ "$(ctl state | jq -r '.screen // ""')" = container ]; then
    ctl close >/dev/null 2>&1 || true
    ctl wait 6
fi
[ "$(ctl state | jq -r '.screen // ""')" != container ] \
    || fail "a container is still open in The End before the tablet is used"
# The differential first: an unbound tablet opens nothing here.
ctl command "item replace entity @s hotbar.7 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 8 >/dev/null || fail "cannot select the unbound tablet"
ctl wait 3
ctl use-item
ctl wait 10
[ "$(ctl state | jq -r '.screen // ""')" != container ] \
    || fail "an unbound tablet opened a menu in The End"
echo "  an unbound tablet opened no menu in The End"
# The bound tablet: its remote menu opens from The End.
ctl select 9 >/dev/null || fail "cannot select the bound tablet again"
ctl wait 3
before_emeralds=$(inv_count minecraft:emerald)
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tablet opened no menu in The End (screen=$(ctl state | jq -r '.screen // ""'))"
expect_menu minecraft:emerald 3
ctl screenshot "$SHOTS/tablet-xdim-end-menu.png" >/dev/null \
    || fail "cannot write the tablet menu frame"
echo "  frame: $SHOTS/tablet-xdim-end-menu.png"
# Withdraw exactly one emerald: take the stack, place one in the hotbar, put the rest back.
ctl click-slot 300 >/dev/null || fail "cannot take the emeralds from the remote menu in The End"
ctl wait 2
ctl click-slot 0 right >/dev/null || fail "cannot place one emerald in the hotbar"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot put the remaining emeralds back"
ctl wait 2
ctl close >/dev/null 2>&1 || true
ctl wait 15
# Back in the Overworld: the withdrawal reached the shared store and the inventory.
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
if [ "$SELFTEST" = tabletxdim ]; then
    # Deliberately wrong: the channel-81 chest holds the 2 emeralds left after the withdrawal.
    echo "(selftest: must fail) the Overworld public/81 chest is asserted to hold no emerald"
    expect_info 12 100 40 "0/54 slots, 0 items"
fi
expect_info 12 100 40 "public / 91 (1/54 slots, 2 items)"
has 12 100 40 minecraft:emerald 2
after_emeralds=$(inv_count minecraft:emerald)
echo "  emerald in the inventory: $before_emeralds -> $after_emeralds"
[ "$after_emeralds" = "$((before_emeralds + 1))" ] \
    || fail "the remote withdrawal gave $((after_emeralds - before_emeralds)) emeralds, expected 1"
# Put the withdrawn emerald away: later legs count the inventory's emeralds.
ctl command "item replace entity @s hotbar.0 with minecraft:air" >/dev/null
ctl wait 3

echo "== cross-dimension: a tablet's autocollect works from The End =="
# Slice 19 proved autocollect in the Overworld and slice 41 the remote menu from
# The End. Here the tablet's inventory tick runs while the player stands in The
# End (the store is world-global): a chest bound on the fresh public/92 fills
# from another dimension, while the same tablet with autocollect off collects
# nothing (the differential). Fresh z=84 row, channel 92 used by no other leg.
ctl command "execute in minecraft:overworld run fill -8 99 84 24 99 87 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 84 24 102 87 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 84 $BLOCK" >/dev/null
ctl command "execute in minecraft:overworld run setblock 4 100 84 minecraft:stone" >/dev/null
ctl wait 6
stand 0 100 84
say "dimstorage channel 0 100 84 92"
ctl wait 8
expect_info 0 100 84 "public / 92"
# A fresh tablet (everything else cleared, so no allow-listed item pollutes the
# channel), bound to the chest, then autocollect toggled on.
ctl command "clear @s" >/dev/null
ctl wait 3
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the collecting tablet"
ctl wait 3
stand 0 100 84
ctl interact 0 100 84 --sneak >/dev/null || fail "the sneak-click on the channel-92 chest failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
bind_line=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Linked to chest' || true)
echo "  bind: $bind_line"
[ -n "$bind_line" ] \
    || fail "the tablet did not bind: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
stand 4 100 84
ctl interact 4 100 84 --sneak >/dev/null || fail "the autocollect-on sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Enabled autocollect' >/dev/null \
    || fail "the tablet did not toggle autocollect: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
echo "  autocollect toggled on"
ctl close >/dev/null 2>&1 || true
ctl wait 2
# Into The End; the items are given there, so nothing is collected on the way.
ctl command "execute in minecraft:the_end run tp @s 20.5 100 20.5 0 -90" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 20 99 20 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk never loaded for the tablet-collect leg"
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl command "item replace entity @s hotbar.7 with minecraft:stick 1" >/dev/null
collected=false
for _ in $(seq 1 12); do
    ctl wait 5 >/dev/null
    if [ "$(inv_count minecraft:cobblestone)" = 0 ]; then
        collected=true
        break
    fi
done
[ "$collected" = true ] \
    || fail "the tablet collected no cobblestone in The End: the inventory holds $(inv_count minecraft:cobblestone)"
[ "$(inv_count minecraft:stick)" = 1 ] \
    || fail "the tablet collected the unlisted stick: the inventory holds $(inv_count minecraft:stick)"
echo "  in The End the tablet collected the cobblestone and kept the stick"
# The differential: the same tablet with autocollect off collects nothing.
ctl command "execute in minecraft:the_end run setblock 4 100 20 minecraft:stone" >/dev/null
ctl wait 3
ctl select 9 >/dev/null || fail "cannot select the collecting tablet again"
ctl wait 3
stand_end 4 100 20
ctl interact 4 100 20 --sneak >/dev/null || fail "the autocollect-off sneak-click failed"
ctl wait 4
ctl messages 6 | jq -r '.chat[]?' | grep -m1 'Disabled autocollect' >/dev/null \
    || fail "the tablet did not toggle autocollect off: $(ctl messages 6 | jq -r '.chat[]?' | tail -2)"
echo "  autocollect toggled off"
ctl close >/dev/null 2>&1 || true
ctl wait 2
ctl command "item replace entity @s hotbar.6 with minecraft:cobblestone 4" >/dev/null
ctl wait 30
[ "$(inv_count minecraft:cobblestone)" = 4 ] \
    || fail "with autocollect off the tablet still collected: the inventory holds $(inv_count minecraft:cobblestone)"
echo "  with autocollect off the same tablet collected nothing"
# Back in the Overworld: the collection reached the channel, the differential did not.
ctl command "execute in minecraft:overworld run tp @s 0.5 100 82.5" >/dev/null
ctl wait 10
ctl command "clear @s minecraft:cobblestone" >/dev/null
ctl command "clear @s minecraft:stick" >/dev/null
ctl wait 3
if [ "$SELFTEST" = tabletcollectxdim ]; then
    # Deliberately wrong: the End collection put 4 cobblestone in public/92.
    echo "(selftest: must fail) the Overworld public/92 chest is asserted to be empty"
    expect_info 0 100 84 "0/54 slots, 0 items"
fi
expect_info 0 100 84 "public / 92 (1/54 slots, 4 items)"
has 0 100 84 minecraft:cobblestone 4
has 0 100 84 minecraft:stick 0
# One frame of the chest menu holding the collected stack, so the visual check
# reads the same state the parsed assertions counted.
stand 0 100 84
ctl interact 0 100 84
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-92 chest opened no menu for the frame (screen=$(ctl state | jq -r '.screen // ""'))"
ctl wait 3
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
frame="$SHOTS/tablet-collect-xdim-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 4

echo "== cross-dimension: a deposit through the tablet's remote menu in The End reaches the Overworld =="
# Slice 41 proved the tablet's remote menu opens in The End and a withdrawal made
# there reaches the store; slice 42 proved autocollect there. The deposit direction
# is unproven: the tablet is bound in the Overworld, the player deposits 3 emeralds
# through the remote menu while standing in The End, and the Overworld chest on the
# same channel must read them. Fresh z=88 row; channel 93 is used by no other leg.
ctl command "execute in minecraft:overworld run fill -8 99 88 24 99 91 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -8 100 88 24 102 91 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 88 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 88
say "dimstorage channel 0 100 88 93"
ctl wait 8
expect_info 0 100 88 "public / 93"
# Bind a fresh tablet to that chest (a sneak-click on it).
ctl command "item replace entity @s hotbar.8 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 9 >/dev/null || fail "cannot select the deposit tablet"
ctl wait 3
stand 0 100 88
ctl interact 0 100 88 --sneak >/dev/null || fail "the sneak-click on the channel-93 chest failed"
ctl wait 8
ctl close >/dev/null 2>&1 || true
ctl wait 2
bind_line=$(ctl messages 8 | jq -r '.chat[]?' | grep -m1 'Linked to chest' || true)
echo "  bind: $bind_line"
[ -n "$bind_line" ] \
    || fail "the tablet did not bind: $(ctl messages 8 | jq -r '.chat[]?' | tail -3)"
# Into The End with the emeralds given there, so nothing could be deposited on the way.
ctl command "execute in minecraft:the_end run tp @s 20.5 100 20.5 0 -90" >/dev/null
ctl wait 6
end_loaded=false
for _ in $(seq 1 60); do
    ctl wait 5 >/dev/null
    if [ "$(ctl block 20 99 20 | jq -r '.loaded // false')" = true ]; then
        end_loaded=true
        break
    fi
done
[ "$end_loaded" = true ] || fail "the End arena chunk never loaded for the tablet-deposit leg"
if [ "$(ctl state | jq -r '.screen // ""')" = container ]; then
    ctl close >/dev/null 2>&1 || true
    ctl wait 6
fi
[ "$(ctl state | jq -r '.screen // ""')" != container ] \
    || fail "a container is still open in The End before the deposit tablet is used"
ctl command "clear @s minecraft:emerald" >/dev/null
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 3" >/dev/null
ctl wait 4
# The differential first: an unbound tablet opens nothing here.
ctl command "item replace entity @s hotbar.7 with dimstorage:dimensional_tablet 1" >/dev/null
ctl wait 4
ctl select 8 >/dev/null || fail "cannot select the unbound tablet"
ctl wait 3
ctl use-item
ctl wait 10
[ "$(ctl state | jq -r '.screen // ""')" != container ] \
    || fail "an unbound tablet opened a menu in The End"
echo "  an unbound tablet opened no menu in The End"
# The bound tablet: its remote menu opens from The End, empty on a fresh channel.
ctl select 9 >/dev/null || fail "cannot select the bound tablet again"
ctl wait 3
ctl use-item
ctl wait 10
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the tablet opened no menu in The End (screen=$(ctl state | jq -r '.screen // ""'))"
expect_menu minecraft:emerald 0
# The deposit: pick the emerald stack up from the player's slot and put it in the store.
emerald_slot=$(player_slot_of minecraft:emerald)
[ -n "$emerald_slot" ] || fail "the emerald stack is not in the tablet menu: $(ctl menu | head -c 900)"
ctl click-slot "$emerald_slot" >/dev/null || fail "cannot pick up the emerald stack"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the remote menu in The End"
ctl wait 4
expect_menu minecraft:emerald 3
ctl close >/dev/null 2>&1 || true
ctl wait 15
# Back in the Overworld: the deposit reached the shared store and the chest.
ctl command "execute in minecraft:overworld run tp @s 0.5 100 2.5" >/dev/null
ctl wait 10
if [ "$SELFTEST" = tabletdepositxdim ]; then
    # Deliberately wrong: the End deposit put 3 emeralds in public/93.
    echo "(selftest: must fail) the Overworld public/93 chest is asserted to hold no emerald"
    expect_info 0 100 88 "0/54 slots, 0 items"
fi
expect_info 0 100 88 "public / 93 (1/54 slots, 3 items)"
has 0 100 88 minecraft:emerald 3
# One frame of the chest menu holding the deposited stack, so the visual check
# reads the same state the parsed assertions counted.
stand 0 100 88
ctl interact 0 100 88
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the channel-93 chest opened no menu for the frame (screen=$(ctl state | jq -r '.screen // ""'))"
ctl wait 3
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
frame="$SHOTS/tablet-deposit-xdim-$SELFTEST.png"
ctl screenshot "$frame" >/dev/null || fail "cannot write the frame $frame"
echo "  frame: $frame"
ctl close >/dev/null 2>&1 || true
ctl wait 4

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
# The frequency screens' panel origin (the tank's and the chest's share the
# 176 x 220 layout): the pin lays player-inventory slot 0 (hotbar first) at
# (8, 198) on a screen whose inventory sits at y 140, cross-checked against the
# centered panel the screen declares.
freq_screen_origin() {
    local ui sx sy gw gh ox oy
    ui=$(ctl ui)
    sx=$(jq -r '[.widgets[]? | select(.id == "slot-0")][0].bounds[0] // empty' <<<"$ui")
    sy=$(jq -r '[.widgets[]? | select(.id == "slot-0")][0].bounds[1] // empty' <<<"$ui")
    gw=$(jq -r '.gui_size[0] // empty' <<<"$ui")
    gh=$(jq -r '.gui_size[1] // empty' <<<"$ui")
    [ -n "$sx" ] && [ -n "$sy" ] && [ -n "$gw" ] && [ -n "$gh" ] \
        || fail "ctl ui gave no slot-0 or gui_size for the screen: $(head -c 500 <<<"$ui")"
    ox=$(jq -n --argjson s "$sx" '($s - 8) | floor')
    oy=$(jq -n --argjson s "$sy" '($s - 198) | floor')
    [ "$ox" = "$(jq -n --argjson w "$gw" '((($w - 176) / 2) | floor)')" ] \
        || fail "the screen origin x $ox is not the centered 176-wide panel in $gw: $ui"
    [ "$oy" = "$(jq -n --argjson h "$gh" '((($h - 220) / 2) | floor)')" ] \
        || fail "the screen origin y $oy is not the centered 220-tall panel in $gh: $ui"
    echo "$ox $oy"
}
open_block_menu() { # open_block_menu X Y Z
    ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
    ctl select 9 >/dev/null
    ctl wait 3
    stand "$1" "$2" "$3"
    local out
    out=$(ctl interact "$1" "$2" "$3" 2>&1) || fail "the empty-hand click on $1,$2,$3 failed: $out"
    ctl wait-for screen container --timeout 10 >/dev/null \
        || fail "the block did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
    ctl wait 4
}
click_freq_button() { # click_freq_button BUTTON LABEL-DX LABEL-DY  (panel-relative centre)
    local origin ox oy
    origin=$(freq_screen_origin) || fail "cannot locate the frequency screen"
    ox=${origin% *}; oy=${origin#* }
    ctl click-at $((ox + $2)) $((oy + $3)) >/dev/null \
        || fail "cannot click the $1 button at $((ox + $2)),$((oy + $3))"
    ctl wait 4
}
toggle_settings() { # toggle_settings: press the settings button, past its slide
    click_freq_button settings 186 26
    # The slide is eight steps of 10 px, one per client tick.
    ctl wait 20
}
# open_freq_screen X Y Z: the block's menu with the frequency widgets revealed.
# Both screens' settings panels start CLOSED (upstream's DimChestMenu/DimTankMenu
# .isOpen is false at every open site), so the first press on the toggle slides
# the widgets out.
open_freq_screen() { # open_freq_screen X Y Z
    open_block_menu "$1" "$2" "$3"
    toggle_settings
}
# The button centres: x 183 + 32; lock y 156 + 10, owner 57 + 10, eject 185 + 10.

echo "== the tank screen's settings toggle hides and reveals the frequency widgets =="
# Slice 33: the tank's own PanelScreen toggle (slice 32 ported the chest's). The
# panel starts CLOSED (DimTankMenu.isOpen is false at its only open site), so the
# widgets are hidden until a press reveals them, and a press where a hidden widget
# would be must do nothing. The lock is read through /dimstorage info, as for the
# chest (a menu button writes the live NBT, which `data get block` does not show).
tank_panel_line=$(info 20 100 8)
case "$tank_panel_line" in
    *"[locked]"*) fail "the tank starts locked before the panel leg: '$tank_panel_line'" ;;
    *) ;;
esac
open_block_menu 20 100 8
ctl screenshot "$SHOTS/tank-panel-closed-$SELFTEST.png" >/dev/null \
    || fail "cannot write the closed tank settings frame"
click_freq_button lock 215 166
close_menu
tank_panel_line=$(info 20 100 8)
echo "  a lock press on the closed tank panel left: $tank_panel_line"
if [ "$SELFTEST" = tankpaneltoggle ]; then
    echo "(selftest: must fail) the closed tank panel's lock press is asserted to have locked the tank"
    case "$tank_panel_line" in
        *"[locked]"*) echo "  (selftest: the offered line has [locked], so the real assertion could fail)" ;;
        *) fail "SELFTEST tankpaneltoggle: expected a [locked] label, the tank offered '$tank_panel_line'" ;;
    esac
else
    case "$tank_panel_line" in
        *"[locked]"*) fail "the closed tank panel's lock press locked the tank: '$tank_panel_line'" ;;
        *) ;;
    esac
fi
# A toggle press reveals the widgets, and the same press then locks.
open_block_menu 20 100 8
toggle_settings
ctl screenshot "$SHOTS/tank-panel-open-$SELFTEST.png" >/dev/null \
    || fail "cannot write the open tank settings frame"
click_freq_button lock 215 166
close_menu
tank_panel_line=$(info 20 100 8)
echo "  the revealed lock press left: $tank_panel_line"
case "$tank_panel_line" in
    *"[locked]"*) ;;
    *) fail "the revealed lock press left no [locked] label: '$tank_panel_line'" ;;
esac
# A fresh open starts closed again, and a press on the hidden lock must not unlock.
open_block_menu 20 100 8
ctl screenshot "$SHOTS/tank-panel-again-$SELFTEST.png" >/dev/null \
    || fail "cannot write the closed-again tank settings frame"
click_freq_button lock 215 166
close_menu
tank_panel_line=$(info 20 100 8)
echo "  after reopening closed, the second lock press left: $tank_panel_line"
case "$tank_panel_line" in
    *"[locked]"*) ;;
    *) fail "a press on the hidden lock widget unlocked the tank: '$tank_panel_line'" ;;
esac
# Leave the tank unlocked for the button legs below.
open_freq_screen 20 100 8
click_freq_button lock 215 166
close_menu

open_freq_screen 20 100 8
ctl screenshot "$SHOTS/tank-buttons.png" >/dev/null || fail "cannot write the tank buttons frame"
click_freq_button lock 215 166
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
open_freq_screen 20 100 8
click_freq_button lock 215 166
close_menu
unlock_line=$(info 20 100 8)
echo "  after the second lock click: $unlock_line"
case "$unlock_line" in
    *"[locked]"*) fail "the second lock click did not unlock: '$unlock_line'" ;;
esac
# Opening the menu blanked hotbar.8, so the bucket is handed over again.
ctl command "item replace entity @s hotbar.8 with minecraft:water_bucket 1" >/dev/null
ctl wait 3
stand 20 100 8
use_on minecraft:water_bucket 20 100 8
expect_tank 20 100 8 "public / 3 (2000 / 16000 mB of minecraft:water)"
echo "  the unlocked tank took the bucket the locked one refused"

echo "== the tank screen's eject and owner buttons toggle their state =="
open_freq_screen 20 100 8
click_freq_button eject 215 195
close_menu
eject_line=$(info 20 100 8)
echo "  after the eject click: $eject_line"
case "$eject_line" in
    *"[auto-eject on]"*) ;;
    *) fail "the eject click left no [auto-eject on] label: '$eject_line'" ;;
esac
open_freq_screen 20 100 8
click_freq_button eject 215 195
close_menu
eject_line=$(info 20 100 8)
echo "  after the second eject click: $eject_line"
case "$eject_line" in
    *"[auto-eject on]"*) fail "the second eject click did not turn it off: '$eject_line'" ;;
esac
open_freq_screen 20 100 8
click_freq_button owner 215 67
close_menu
owner_line=$(info 20 100 8)
owner=$(sed -nE 's/^DimStorage tank: ([^ ]*) .*/\1/p' <<<"$owner_line")
echo "  after the owner click: $owner_line"
[ -n "$owner" ] && [ "$owner" != public ] \
    || fail "the owner click left the frequency public: '$owner_line'"
open_freq_screen 20 100 8
click_freq_button owner 215 67
close_menu
owner_line=$(info 20 100 8)
echo "  after the second owner click: $owner_line"
case "$owner_line" in
    "DimStorage tank: public / 3 "*) ;;
    *) fail "the second owner click did not return the frequency to public: '$owner_line'" ;;
esac

echo "== the tank screen's frequency field retunes through the change button =="
# Upstream's FrequencyText + ChangeButton, the last piece of FrequencyScreen: the
# field shows the tank's channel, an edit is applied by Change, and a frequency is
# a key -- a retune shows the other channel's own fluid, it does not move it (the
# chest's slice-11 ruling). Channel 7 holds 1000 mB (the eject leg's differential
# pair, asserted at 1013), so a tank retuned to it has the 1000 mB this leg edits.
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
ctl command "execute in minecraft:overworld run setblock 16 100 12 $TANK" >/dev/null
ctl wait 6
stand 16 100 12
say "dimstorage channel 16 100 12 7"
ctl wait 10
expect_tank 16 100 12 "public / 7 (1000 / 16000 mB of minecraft:water)"
open_freq_screen 16 100 12
ctl screenshot "$SHOTS/tank-freq-field.png" >/dev/null || fail "cannot write the frequency field frame"
# The field's centre is (183 + 32, 98 + 7): clear its shown channel with the
# field's own backspace key, type 9, then press Change at (183 + 32, 117 + 10).
click_freq_button field 215 105
ctl key backspace tap >/dev/null || fail "cannot clear the frequency field"
ctl wait 2
ctl type 9 >/dev/null || fail "cannot type into the frequency field"
ctl wait 2
click_freq_button change 215 127
close_menu
ctl wait 10
expect_tank 16 100 12 "public / 9 (0 / 16000 mB, empty)"
echo "  the change moved the tank to channel 9 (its own, empty)"
ctl wait 40
ctl save >/dev/null
grep -qE '^t public,7 minecraft:water 1000( |$)' "$TANKS" \
    || fail "channel 7 lost its 1000 mB after the retune: $(grep 'public,7' "$TANKS" || echo '(no line)')"
grep -qE '^t public,9 ' "$TANKS" && fail "channel 9 took fluid: $(grep 'public,9' "$TANKS" | head -3)"
echo "  channel 7 kept its 1000 mB and channel 9 stayed empty: a retune shows a channel, it does not move one"
open_freq_screen 16 100 12
click_freq_button field 215 105
ctl key backspace tap >/dev/null || fail "cannot clear the frequency field again"
ctl wait 2
ctl type 7 >/dev/null || fail "cannot type the channel back"
ctl wait 2
click_freq_button change 215 127
close_menu
ctl wait 10
if [ "$SELFTEST" = tankfreqfield ]; then
    echo "(selftest: must fail) the retuned tank is asserted to still read channel 9"
    expect_tank 16 100 12 "public / 9"
fi
expect_tank 16 100 12 "public / 7 (1000 / 16000 mB of minecraft:water)"
echo "  the change back found channel 7's 1000 mB"

echo "== the chest screen's frequency buttons: the lock toggles, the owner and change move the frequency =="
# Slice 31: upstream's FrequencyScreen widgets on ScreenDimChest. The chest's menu
# is the stock 9x6 MOD_MENUS entry, so the pin dispatches screen_click/menu_button
# to its block entity; its data slots are the block entity's data (sent when
# non-empty), carrying the lock, the channel and the owner to the widgets. Fresh
# z=68 row.
ctl command "execute in minecraft:overworld run fill -1 99 68 12 99 71 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 68 12 102 71 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 68 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 68
say "dimstorage channel 0 100 68 80"
ctl wait 8
expect_info 0 100 68 "public / 80"
# Two lock presses in one open screen: the first locks, the second unlocks.
open_freq_screen 0 100 68
ctl screenshot "$SHOTS/chest-buttons.png" >/dev/null || fail "cannot write the chest buttons frame"
click_freq_button lock 215 166
click_freq_button lock 215 166
close_menu
chest_lock_line=$(info 0 100 68)
echo "  after two lock clicks: $chest_lock_line"
case "$chest_lock_line" in
    *"[locked]"*) fail "the second lock click did not unlock: '$chest_lock_line'" ;;
esac
# One press locks: the menu is then refused with its message and opens no screen.
open_freq_screen 0 100 68
click_freq_button lock 215 166
close_menu
chest_lock_line=$(info 0 100 68)
echo "  after one lock click: $chest_lock_line"
case "$chest_lock_line" in
    *"[locked]"*) ;;
    *) fail "the lock click left no [locked] label: '$chest_lock_line'" ;;
esac
ctl interact 0 100 68
if ctl wait-for screen container --timeout 6 >/dev/null 2>&1; then
    chest_opened=container
else
    chest_opened=refused
fi
chest_screen=$(ctl state | jq -r '.screen // ""')
chest_told=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the locked chest's menu: $chest_opened (screen '$chest_screen'), the player was told: $(grep -m1 'locked' <<<"$chest_told" || echo '(nothing)')"
grep -q 'chest is locked' <<<"$chest_told" || fail "the player was not told the chest is locked: $chest_told"
[ "$chest_opened" = refused ] || fail "the locked chest opened its menu"
if [ "$SELFTEST" = chestlockbutton ]; then
    echo "(selftest: must fail) the locked chest is asserted to have opened its menu"
    [ "$chest_opened" = container ] \
        || fail "SELFTEST chestlockbutton: the locked chest is asserted to open; the offered screen was '$chest_screen'"
fi
ctl close >/dev/null 2>&1 || true
ctl wait 4
say "dimstorage lock 0 100 68"
ctl wait 8
chest_unlock_line=$(info 0 100 68)
echo "  after the unlock command: $chest_unlock_line"
case "$chest_unlock_line" in
    *"[locked]"*) fail "the lock command did not unlock the chest: '$chest_unlock_line'" ;;
esac
# The owner button moves the frequency off public and back; the change button
# retunes through the field.
open_freq_screen 0 100 68
click_freq_button owner 215 67
close_menu
chest_owner_line=$(info 0 100 68)
chest_owner=$(sed -nE 's/^DimStorage: ([^ ]*) \/.*/\1/p' <<<"$chest_owner_line")
echo "  after the owner click: $chest_owner_line"
[ -n "$chest_owner" ] && [ "$chest_owner" != public ] \
    || fail "the owner click left the frequency public: '$chest_owner_line'"
open_freq_screen 0 100 68
click_freq_button owner 215 67
close_menu
chest_owner_line=$(info 0 100 68)
echo "  after the second owner click: $chest_owner_line"
case "$chest_owner_line" in
    "DimStorage: public / 80 "*) ;;
    *) fail "the second owner click did not return the frequency to public: '$chest_owner_line'" ;;
esac
open_freq_screen 0 100 68
click_freq_button field 215 105
ctl key backspace tap >/dev/null || fail "cannot clear the chest's frequency field"
ctl wait 2
ctl key backspace tap >/dev/null || fail "cannot clear the chest's frequency field again"
ctl wait 2
ctl type 81 >/dev/null || fail "cannot type into the chest's frequency field"
ctl wait 2
click_freq_button change 215 127
close_menu
ctl wait 10
expect_info 0 100 68 "public / 81"
echo "  the chest's field and change button retuned it to 81"
# A fresh open after the toggles takes a deposit.
ctl command "item replace entity @s hotbar.0 with minecraft:emerald 2" >/dev/null
ctl wait 4
ctl select minecraft:emerald >/dev/null
ctl wait 3
open_freq_screen 0 100 68
ctl click-slot 0 >/dev/null || fail "cannot pick up the emerald stack for the chest screen"
ctl wait 2
ctl click-slot 300 >/dev/null || fail "cannot deposit into the chest screen's menu"
ctl wait 4
close_menu
ctl wait 10
has 0 100 68 minecraft:emerald 2
echo "  the chest screen's menu still takes a deposit after the button round trip"

echo "== the chest screen's settings toggle hides and reveals the frequency widgets =="
# Slice 32: upstream's PanelScreen 20 x 20 toggle at the panel's right edge
# (getButtonX() = leftPos + imageWidth, getButtonY() = topPos + 16). The panel
# starts CLOSED (DimChestMenu.isOpen is false at both open sites), so the widgets
# are hidden until a press reveals them, and a press where a hidden widget would
# be must do nothing. Fresh z=72 row. The lock is read through /dimstorage info:
# a menu button writes the block entity's live NBT, which `data get block` does
# not show (only the command path's merge_data reaches the saved view).
ctl command "execute in minecraft:overworld run fill -1 99 72 12 99 75 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill -1 100 72 12 102 75 minecraft:air" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run setblock 0 100 72 $BLOCK" >/dev/null
ctl wait 6
stand 0 100 72
say "dimstorage channel 0 100 72 82"
ctl wait 8
expect_info 0 100 72 "public / 82"
# Closed at the first open: the widgets are hidden, so their presses do nothing.
open_block_menu 0 100 72
ctl screenshot "$SHOTS/chest-panel-closed-$SELFTEST.png" >/dev/null \
    || fail "cannot write the closed settings panel frame"
click_freq_button lock 215 166
close_menu
panel_line=$(info 0 100 72)
echo "  a lock press on the closed panel left: $panel_line"
if [ "$SELFTEST" = chestpaneltoggle ]; then
    echo "(selftest: must fail) the closed chest panel's lock press is asserted to have locked the chest"
    case "$panel_line" in
        *"[locked]"*) echo "  (selftest: the offered line has [locked], so the real assertion could fail)" ;;
        *) fail "SELFTEST chestpaneltoggle: expected a [locked] label, the chest offered '$panel_line'" ;;
    esac
else
    case "$panel_line" in
        *"[locked]"*) fail "the closed chest panel's lock press locked the chest: '$panel_line'" ;;
        *) ;;
    esac
fi
# A toggle press reveals the widgets, and the same press then locks.
open_block_menu 0 100 72
toggle_settings
ctl screenshot "$SHOTS/chest-panel-open-$SELFTEST.png" >/dev/null \
    || fail "cannot write the open settings panel frame"
click_freq_button lock 215 166
ctl screenshot "$SHOTS/chest-panel-pressed-$SELFTEST.png" >/dev/null \
    || fail "cannot write the pressed settings panel frame"
close_menu
panel_line=$(info 0 100 72)
echo "  the revealed lock press left: $panel_line"
case "$panel_line" in
    *"[locked]"*) ;;
    *) fail "the revealed lock press left no [locked] label: '$panel_line'" ;;
esac
say "dimstorage lock 0 100 72"
ctl wait 8
# A toggle opens the widgets, a press locks, a second toggle hides them, and
# the press on the hidden lock must not unlock the chest.
open_block_menu 0 100 72
toggle_settings
click_freq_button lock 215 166
toggle_settings
ctl screenshot "$SHOTS/chest-panel-again-$SELFTEST.png" >/dev/null \
    || fail "cannot write the closed-again settings panel frame"
echo "  the screen after the second toggle: $(ctl state | jq -r '.screen // ""')"
click_freq_button lock 215 166
close_menu
panel_line=$(info 0 100 72)
echo "  after hiding the widgets again, the second lock press left: $panel_line"
case "$panel_line" in
    *"[locked]"*) ;;
    *) fail "a press on the hidden lock widget unlocked the chest or never locked it: '$panel_line'" ;;
esac
say "dimstorage lock 0 100 72"
ctl wait 8

echo "== the tank's fluid renderer draws the channel's level =="
# Upstream's DimTankRenderer draws the channel's fluid inside the tank's shell,
# rising with the amount (its box 0.2..0.8 wide, from the floor at 0.1 by 0.85 of
# the share). The frame is the world from a fixed stand two blocks north of a
# fresh tank, aimed at its north face, with a stone backdrop so nothing behind
# the tank can read as water; the counter reads only the frame's central 60x60
# box, which is inside the block's screen bounds at that stand (see
# tools/shot_pixels.py), so the hotbar's water bucket icon can never reach it.
ctl command "execute in minecraft:overworld run fill 9 96 26 15 104 26 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run setblock 12 100 24 $TANK" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run tp @s 12.5 100 21.5" >/dev/null
ctl wait 4
say "dimstorage channel 12 100 24 31"
ctl wait 8
expect_render_tank "public / 31 (0 / 16000 mB, empty)"
ctl look-at-block 12 100 24 north >/dev/null || fail "cannot aim at the tank's north face"
ctl wait 6
echo "  camera: $(ctl state | jq -c '{pos:.player.position,yaw,pitch}')"
ctl command "item replace entity @s hotbar.0 with minecraft:water_bucket 1" >/dev/null \
    || fail "cannot hand the player a water bucket"
ctl wait 3
ctl select minecraft:water_bucket >/dev/null \
    || fail "the hotbar holds no water bucket to select"
ctl wait 4
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
render_shot() { # render_shot NAME
    ctl screenshot "$SHOTS/tank-render-$1.png" >/dev/null \
        || fail "cannot write the tank render frame $1"
    echo "  frame: $SHOTS/tank-render-$1.png"
}
render_px() { python3 "$PORT/tools/shot_pixels.py" "$SHOTS/tank-render-$1.png" "$2"; }
render_shot empty
echo "  region: $(python3 "$PORT/tools/shot_pixels.py" "$SHOTS/tank-render-empty.png" region)"
empty=$(render_px empty water)
empty_again=$(render_px empty water)
hud=$(render_px empty water-hotbar)
echo "  empty tank: water pixels=$empty (counted again: $empty_again), water bucket in the hotbar=$hud"
[ "$empty" = "$empty_again" ] \
    || fail "the pixel counter is not deterministic on one frame ($empty vs $empty_again)"
[ "$hud" -gt 0 ] \
    || fail "the held water bucket's HUD icon is not water-tinted ($hud), so the region's exclusion cannot be shown"
[ "$empty" -eq 0 ] || fail "an empty tank shows $empty water pixels in its interior region"
# Half, then full, through the block's own compound (the shape a capability
# transfer leaves): the tick commits it to the channel and re-sends the client
# copy, so the drawn level follows the parsed one. The client copy's arrival is
# not tick-exact on a loaded hosted runner (run 51230387439 counted 0 on both
# frames although the server readout was already 8000/16000), so each level is
# re-captured a bounded number of times; the assertions after the loop still
# require the pixels, so a renderer that never draws still fails.
for step in 8000:half 16000:full; do
    amount=${step%%:*}
    name=${step##*:}
    ctl command "execute in minecraft:overworld run data merge block 12 100 24 {fluids:[{Fluid:\"minecraft:water\",Amount:$amount}]}" >/dev/null
    expect_render_tank "public / 31 ($amount / 16000 mB of minecraft:water)"
    for attempt in 1 2 3 4 5 6; do
        ctl wait 20
        render_shot "$name"
        px=$(render_px "$name" water)
        echo "  $name attempt $attempt: water pixels=$px"
        if [ "$px" -gt 0 ]; then break; fi
    done
done
half=$(render_px half water)
full=$(render_px full water)
full_again=$(render_px full water)
echo "  water pixels: empty=$empty 8000=$half 16000=$full (counted again: $full_again), tops: 8000=$(render_px half top) 16000=$(render_px full top)"
[ "$full" = "$full_again" ] \
    || fail "the pixel counter is not deterministic on the full frame ($full vs $full_again)"
[ "$full" -gt 0 ] || fail "a 16,000 mB tank drew no fluid pixels in its interior region"
[ "$half" -gt 0 ] || fail "an 8,000 mB tank drew no fluid pixels in its interior region"
[ "$full" -ge $((10 * empty)) ] || fail "the full count $full is not ten times the empty $empty"
# Drain to 0 through the same compound path; the region must read empty again
# (the same bounded re-capture: the frame may still show the old level until
# the client copy arrives).
ctl command "execute in minecraft:overworld run data merge block 12 100 24 {fluids:[{Fluid:\"minecraft:empty\",Amount:0}]}" >/dev/null
expect_render_tank "public / 31 (0 / 16000 mB, empty)"
for attempt in 1 2 3 4 5 6; do
    ctl wait 20
    render_shot drained
    drained=$(render_px drained water)
    echo "  drained attempt $attempt: water pixels=$drained"
    if [ "$drained" -eq 0 ]; then break; fi
done
[ "$drained" -eq 0 ] || fail "a drained tank still shows $drained water pixels"
if [ "$SELFTEST" = tankrenderer ]; then
    # Deliberately wrong: the full tank drew fluid, so "no fluid" must fail.
    echo "(selftest: must fail) the full tank is asserted to draw no fluid"
    [ "$full" -eq 0 ] \
        || fail "SELFTEST tankrenderer: the full tank drew $full fluid pixels; the flipped assertion ('no fluid') fails, so the real one can fail"
fi

echo "== the chest's renderer draws it and the lid turns on open =="
# Slice 35: upstream's DimChestRenderer in the world. The block's opaque cube
# model used to hide it, so the port's chest is the renderer's model. The view
# from a fixed stand proves the chest is drawn (neutral-grey pixels that differ
# from the empty cell), that the closed pair is stable, and that the lid's band
# grows when the chest opens. Upstream slides its movable flap under the fixed
# top plates (measured: no frame can see that), so the port turns the same flap
# about its back hinge (notes.md, Upstream defects fixed). The hand is emptied
# first and stays empty: it is part of every frame.
ctl command "execute in minecraft:overworld run fill 8 99 74 16 99 78 minecraft:stone" >/dev/null
ctl command "execute in minecraft:overworld run fill 8 100 74 16 102 78 minecraft:air" >/dev/null
# Red wool under and around the chest: its ambient occlusion darkens stone into
# the same neutral grey as the chest, which the colour mask would count; red
# stays red when it is shaded.
ctl command "execute in minecraft:overworld run fill 9 99 74 15 99 78 minecraft:red_wool" >/dev/null
ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
ctl command "gamerule advance_time false" >/dev/null
ctl command "time set noon" >/dev/null
cmd_feedback=$(ctl command "gamerule send_command_feedback" | jq -r '.chat[]?' | grep -m1 -oE 'send_command_feedback is currently: (true|false)' | grep -oE '(true|false)$' || true)
cmd_feedback=${cmd_feedback:-true}
ctl command "gamerule send_command_feedback false" >/dev/null
ctl wait 8
ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
ctl select 9 >/dev/null
ctl wait 3
# The stand and the aim are fixed for every frame of one view: yaw 0 looks south
# at the chest, pitch 10 down to it (the aim cannot be a look-at while the cell
# is empty).
ctl command "execute in minecraft:overworld run tp @s 12.5 100 73.5 0 10" >/dev/null
ctl wait 3
# The chat's text is neutral grey too; wait for it to fade before any frame.
ctl wait 220
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
chest_shot() { # chest_shot NAME
    ctl command "execute in minecraft:overworld run kill @e[type=!player]" >/dev/null
    ctl wait 2
    ctl screenshot "$SHOTS/chest-render-$1.png" >/dev/null \
        || fail "cannot write the chest render frame $1"
    echo "  frame: $SHOTS/chest-render-$1.png"
}
chest_shot empty
ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=north]" >/dev/null
ctl wait 10
chest_shot closed
open_block_menu 12 100 76
open_state=$(block_state_of 12 100 76)
echo "  the chest state with its menu open: $open_state (recorded gap: the pin drives no mod-block opener state)"
close_menu
ctl wait 20
ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
ctl select 9 >/dev/null
ctl command "execute in minecraft:overworld run tp @s 12.5 100 73.5 0 10" >/dev/null
ctl wait 3
ctl wait 220
ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=north,open=true]" >/dev/null
ctl wait 20
open_state=$(block_state_of 12 100 76)
echo "  the chest state set open: $open_state"
case "$open_state" in
    *open=true*) ;;
    *) fail "the chest did not take open=true: '$open_state'" ;;
esac
chest_shot open
ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=north,open=false]" >/dev/null
ctl wait 20
closed_state=$(block_state_of 12 100 76)
echo "  the chest state set closed: $closed_state"
case "$closed_state" in
    *open=false*) ;;
    *) fail "the chest did not take open=false: '$closed_state'" ;;
esac
chest_shot closed2
ctl command "execute in minecraft:overworld run setblock 12 100 76 minecraft:chest" >/dev/null
ctl wait 10
chest_shot vanilla
ctl command "gamerule send_command_feedback $cmd_feedback" >/dev/null
ctl command "gamerule advance_time true" >/dev/null
PX() { python3 "$PORT/tools/shot_pixels.py" "$@"; }
chest_empty="$SHOTS/chest-render-empty.png"
chest_box=$(PX "$SHOTS/chest-render-closed.png" chest-bbox "$chest_empty")
[ -n "$chest_box" ] || fail "the closed chest drew no neutral pixels, so there is no band to count"
read -r bx0 by0 bx1 by1 <<<"$chest_box"
echo "  chest box: $chest_box"
lid_box="$bx0 $by0 $bx1 $((by0 + (by1 - by0) / 4))"
body_box="$bx0 $((by0 + (by1 - by0) / 2)) $bx1 $by1"
count() { PX "$SHOTS/chest-render-$1.png" chest "$chest_empty" $2; }
lid_closed=$(count closed "$lid_box")
lid_open=$(count open "$lid_box")
lid_closed2=$(count closed2 "$lid_box")
body_closed=$(count closed "$body_box")
body_open=$(count open "$body_box")
body_closed2=$(count closed2 "$body_box")
vanilla_lid=$(count vanilla "$lid_box")
echo "  lid band ($lid_box): closed=$lid_closed open=$lid_open closed-again=$lid_closed2 vanilla=$vanilla_lid"
echo "  body band ($body_box): closed=$body_closed open=$body_open closed-again=$body_closed2"
[ "$lid_closed2" = "$lid_closed" ] \
    || fail "the closed pair's lid is not stable: $lid_closed vs $lid_closed2"
[ "$body_closed2" = "$body_closed" ] \
    || fail "the closed pair's body is not stable: $body_closed vs $body_closed2"
[ "$lid_closed" -gt 0 ] || fail "the closed chest drew no lid pixels"
[ "$body_closed" -gt 0 ] || fail "the closed chest drew no body pixels"
front_tolerance=4
[ $((body_open - body_closed)) -le "$front_tolerance" ] && [ $((body_closed - body_open)) -le "$front_tolerance" ] \
    || fail "the front view's body changed with the lid ($body_closed -> $body_open)"
# The vanilla chest is the differential: its wood-brown pixels are its own
# drawing, and the dimstorage model (neutral grey) has none -- while the vanilla
# chest, in the same band, must have some (otherwise the band is not its).
brown() { PX "$SHOTS/chest-render-$1.png" brown "$chest_empty" $2; }
brown_dim=$(brown closed "$lid_box")
brown_vanilla=$(brown vanilla "$lid_box")
echo "  lid band wood-brown: dimstorage=$brown_dim vanilla=$brown_vanilla"
[ "$brown_dim" -eq 0 ] \
    || fail "the dimstorage chest carried $brown_dim wood-brown pixels, so the mask is not its own"
[ "$brown_vanilla" -gt 0 ] \
    || fail "the vanilla chest carried no wood-brown pixels in the band, so the differential proves nothing"
margin=20
if [ "$SELFTEST" = chestrenderer ]; then
    # Deliberately wrong: the lid turns up, so its band draws more.
    echo "(selftest: must fail) the open chest is asserted to have drawn no more lid pixels than the closed one"
    [ "$lid_open" -le $((lid_closed + margin)) ] \
        || fail "SELFTEST chestrenderer: expected no more lid pixels open than closed, the chest offered lid closed=$lid_closed open=$lid_open (body closed=$body_closed open=$body_open)"
fi
[ "$lid_open" -gt $((lid_closed + margin)) ] \
    || fail "the opened lid drew $lid_open lid pixels, not more than the closed $lid_closed by $margin"
echo "  the chest drew in the front view ($lid_closed lid + $body_closed body), the vanilla chest carried none, and the lid drew $lid_open when open (from $lid_closed)"

echo "== the chest's indicator follows the lock and the owner =="
# Slice 36: the indicator was unit-proved only (slice 35's coverage row). The
# lamp is the 2 x 1 x 1 box on the chest's top front: green public, blue owned,
# red locked (the lock wins). Each frame is counted by colour inside the chest's
# own box; the vanilla chest at the same cell is the differential. The count is
# the chest's top band (the lamp sits on the lid's front top; the red wool floor
# below the chest is out of it), the clock is frozen and the chat fades before
# every frame, so the shading and the neutral text are the same in all of them.
# Command feedback stays on: the mod's command replies are its own chat lines.
ctl command "gamerule advance_time false" >/dev/null
ctl command "time set noon" >/dev/null
ctl wait 5
ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=north]" >/dev/null
ctl wait 6
say "dimstorage channel 12 100 76 77"
ctl wait 8
indicator_shot() { # indicator_shot NAME
    ctl wait 220 # the chat's neutral text fades out of the band
    ctl screenshot "$SHOTS/chest-indicator-$1.png" >/dev/null \
        || fail "cannot write the chest indicator frame $1"
    echo "  frame: $SHOTS/chest-indicator-$1.png"
}
indicator_shot green
say "dimstorage lock 12 100 76"
ctl wait 8
lock_reply=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'DimStorage lock' <<<"$lock_reply" || echo '(nothing)')"
grep -q 'DimStorage lock: on' <<<"$lock_reply" \
    || fail "the lock command did not answer 'DimStorage lock: on': $lock_reply"
indicator_shot red
say "dimstorage lock 12 100 76"
ctl wait 8
unlock_reply=$(ctl messages 8 | jq -r '.chat[]?')
grep -q 'DimStorage lock: off' <<<"$unlock_reply" \
    || fail "the unlock command did not answer 'DimStorage lock: off': $unlock_reply"
indicator_shot green2
say "dimstorage own 12 100 76"
ctl wait 8
own_reply=$(ctl messages 8 | jq -r '.chat[]?')
echo "  the player was told: $(grep -m1 'DimStorage frequency' <<<"$own_reply" || echo '(nothing)')"
grep -q 'DimStorage frequency' <<<"$own_reply" \
    || fail "the own command answered nothing about the frequency: $own_reply"
indicator_shot blue
ctl command "execute in minecraft:overworld run setblock 12 100 76 minecraft:chest" >/dev/null
ctl wait 6
indicator_shot vanilla
ctl command "gamerule advance_time true" >/dev/null
lamps() { PX "$SHOTS/chest-indicator-$1.png" lamps "$chest_empty" $lid_box; }
read -r green_green green_blue green_red <<<"$(lamps green)"
read -r red_green red_blue red_red <<<"$(lamps red)"
read -r green2_green green2_blue green2_red <<<"$(lamps green2)"
read -r blue_green blue_blue blue_red <<<"$(lamps blue)"
read -r vanilla_green vanilla_blue vanilla_red <<<"$(lamps vanilla)"
echo "  lamp pixels (green blue red) in the lid band $lid_box:"
echo "    public:   $green_green $green_blue $green_red"
echo "    locked:   $red_green $red_blue $red_red"
echo "    unlocked: $green2_green $green2_blue $green2_red"
echo "    owned:    $blue_green $blue_blue $blue_red"
echo "    vanilla:  $vanilla_green $vanilla_blue $vanilla_red"
for frame in green red green2 blue; do
    echo "    $frame lamp box: $(PX "$SHOTS/chest-indicator-$frame.png" lamps-bbox "$chest_empty" $lid_box | tr '\n' ';')"
done
if [ "$SELFTEST" = chestindicator ]; then
    # Deliberately wrong: the locked chest draws its red lamp, not none.
    echo "(selftest: must fail) the locked chest is asserted to draw no red lamp"
    [ "$red_red" -eq 0 ] \
        || fail "SELFTEST chestindicator: expected no red lamp pixels on the locked chest, the chest offered green=$red_green blue=$red_blue red=$red_red"
fi
[ "$green_green" -gt 0 ] \
    || fail "the public chest drew no green lamp (offered green=$green_green blue=$green_blue red=$green_red)"
[ "$green_red" -eq 0 ] && [ "$green_blue" -eq 0 ] \
    || fail "the public chest drew a non-green lamp (offered green=$green_green blue=$green_blue red=$green_red)"
[ "$red_red" -gt 0 ] \
    || fail "the locked chest drew no red lamp (offered green=$red_green blue=$red_blue red=$red_red)"
[ "$red_green" -eq 0 ] \
    || fail "the locked chest kept its green lamp (offered green=$red_green blue=$red_blue red=$red_red)"
[ "$green2_green" -gt 0 ] && [ "$green2_red" -eq 0 ] \
    || fail "the unlocked chest did not return to green (offered green=$green2_green blue=$green2_blue red=$green2_red)"
[ "$blue_blue" -gt 0 ] \
    || fail "the owned chest drew no blue lamp (offered green=$blue_green blue=$blue_blue red=$blue_red)"
[ "$blue_red" -eq 0 ] && [ "$blue_green" -eq 0 ] \
    || fail "the owned chest kept another lamp (offered green=$blue_green blue=$blue_blue red=$blue_red)"
# 26.4.1's vanilla `minecraft:chest` is a red gift box with a yellow ribbon, so
# its lid is lamp-coloured all over. The differential is therefore the red lamp's
# own box: the mod's locked chest keeps every red lamp pixel inside that box,
# while the vanilla chest has red pixels outside it.
red_box=$(PX "$SHOTS/chest-indicator-red.png" lamps-bbox "$chest_empty" $lid_box | awk '$1 == "red" { print $2, $3, $4, $5 }')
[ -n "$red_box" ] || fail "the locked chest had no red lamp box to compare"
read -r mod_out_green mod_out_blue mod_out_red <<<"$(PX "$SHOTS/chest-indicator-red.png" lamps-outside "$chest_empty" $lid_box $red_box)"
read -r vanilla_out_green vanilla_out_blue vanilla_out_red <<<"$(PX "$SHOTS/chest-indicator-vanilla.png" lamps-outside "$chest_empty" $lid_box $red_box)"
echo "  lamp pixels outside the red lamp box $red_box: mod locked=$mod_out_green $mod_out_blue $mod_out_red; vanilla chest=$vanilla_out_green $vanilla_out_blue $vanilla_out_red"
[ "$mod_out_red" -eq 0 ] \
    || fail "the locked chest's red spread outside its lamp box ($mod_out_red pixels)"
[ "$vanilla_out_red" -gt 0 ] \
    || fail "the 26.4.1 vanilla gift chest offered no red outside the lamp box, so the differential is inert"
body() { PX "$SHOTS/chest-indicator-$1.png" chest "$chest_empty" $body_box; }
body_green=$(body green)
body_red=$(body red)
body_blue=$(body blue)
echo "  body band neutral pixels: public=$body_green locked=$body_red owned=$body_blue"
[ "$body_green" = "$body_red" ] && [ "$body_red" = "$body_blue" ] \
    || fail "the chest's body changed with its lamp: $body_green -> $body_red -> $body_blue"
echo "  the indicator drew green public ($green_green), red locked ($red_red), green unlocked ($green2_green) and blue owned ($blue_blue); the vanilla chest drew none"

echo "== the chest turns with the block's facing =="
# Slice 37: slice 35's coverage row left "appearance from the block's facing" at its
# unit test only. The same chest is placed at one cell four times, one facing each,
# from one fixed stand, and every frame is counted in the same bands as the legs
# above: the green lamp's box must sit on opposite sides of the chest box for east
# and west (and for north and south) while the chest's own box stays put. The lamp
# is on the chest's latch side, which faces the stand when facing=south, so it is
# drawn from every horizontal side and is nearer (larger) from the latch side: the
# first hosted run of this leg (50765790765, 2026-12-21) measured the south frame
# at 190 green against north's 106 and failed the brief's "front away carries no
# lamp" premise -- the renderer was right, the premise was not. Command feedback
# goes off for the frames (the setblock replies are neutral chat text that would
# pollute the band) and comes back after.
feedback=$(ctl command "gamerule send_command_feedback" | jq -r '.chat[]?' | grep -m1 -oE '(true|false)$' || true)
ctl command "gamerule send_command_feedback false" >/dev/null
ctl command "gamerule advance_time false" >/dev/null
ctl command "time set noon" >/dev/null
ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
ctl select 9 >/dev/null
ctl command "execute in minecraft:overworld run tp @s 12.5 100 73.5 0 10" >/dev/null
ctl wait 3
ctl wait 220
facing_shot() { # facing_shot FACING
    local dir=$1 state
    ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=$dir]" >/dev/null
    ctl wait 10
    state=$(block_state_of 12 100 76)
    case "$state" in
        *facing=$dir*) ;;
        *) fail "the chest did not take facing=$dir: '$state'" ;;
    esac
    ctl screenshot "$SHOTS/chest-facing-$dir.png" >/dev/null \
        || fail "cannot write the chest facing frame $dir"
    echo "  frame: $SHOTS/chest-facing-$dir.png ($state)"
}
for dir in north east south west; do facing_shot "$dir"; done
ctl command "gamerule advance_time true" >/dev/null
ctl command "gamerule send_command_feedback ${feedback:-true}" >/dev/null
facing_lamp() { PX "$SHOTS/chest-facing-$1.png" lamps "$chest_empty" $lid_box; }
facing_lamp_box() { # facing_lamp_box FACING -> "x0 y0 x1 y1" of the green lamp, if any
    PX "$SHOTS/chest-facing-$1.png" lamps-bbox "$chest_empty" $lid_box \
        | awk '$1 == "green" { print $2, $3, $4, $5 }'
}
# The side of the chest's own box the lamp's centre sits on: left or right on screen.
lamp_side() { # lamp_side LAMP_BOX CHEST_BOX
    local lx0 ly0 lx1 ly1 cx0 cy0 cx1 cy1
    read -r lx0 ly0 lx1 ly1 <<<"$1"
    read -r cx0 cy0 cx1 cy1 <<<"$2"
    if [ $(( (lx0 + lx1) / 2 )) -lt $(( (cx0 + cx1) / 2 )) ]; then echo left; else echo right; fi
}
read -r north_green north_blue north_red <<<"$(facing_lamp north)"
read -r east_green east_blue east_red <<<"$(facing_lamp east)"
read -r south_green south_blue south_red <<<"$(facing_lamp south)"
read -r west_green west_blue west_red <<<"$(facing_lamp west)"
north_box=$(PX "$SHOTS/chest-facing-north.png" chest-bbox "$chest_empty")
east_box=$(PX "$SHOTS/chest-facing-east.png" chest-bbox "$chest_empty")
south_box=$(PX "$SHOTS/chest-facing-south.png" chest-bbox "$chest_empty")
west_box=$(PX "$SHOTS/chest-facing-west.png" chest-bbox "$chest_empty")
[ -n "$north_box" ] && [ -n "$east_box" ] && [ -n "$south_box" ] && [ -n "$west_box" ] \
    || fail "a facing frame drew no neutral chest pixels: north '$north_box' east '$east_box' south '$south_box' west '$west_box'"
north_lamp=$(facing_lamp_box north)
east_lamp=$(facing_lamp_box east)
south_lamp=$(facing_lamp_box south)
west_lamp=$(facing_lamp_box west)
echo "  chest box: north '$north_box' east '$east_box' south '$south_box' west '$west_box'"
echo "  green lamp box: north '$north_lamp' east '$east_lamp' south '$south_lamp' west '$west_lamp'"
[ -n "$north_lamp" ] || fail "the north-facing chest drew no green lamp (north green=$north_green)"
[ -n "$east_lamp" ] || fail "the east-facing chest drew no green lamp (east green=$east_green)"
[ -n "$west_lamp" ] || fail "the west-facing chest drew no green lamp (west green=$west_green)"
east_side=$(lamp_side "$east_lamp" "$east_box")
west_side=$(lamp_side "$west_lamp" "$west_box")
echo "  the lamp's side of the chest box: east=$east_side west=$west_side"
if [ "$SELFTEST" = chestfacing ]; then
    # Deliberately wrong: a turn moves the lamp to the other side, so "same side" must fail.
    echo "(selftest: must fail) the east and west chests are asserted to put their lamp on the same side"
    [ "$east_side" = "$west_side" ] \
        || fail "SELFTEST chestfacing: expected the lamp on the same side of the chest box for east and west, the chest offered east lamp box '$east_lamp' ($east_side) and west lamp box '$west_lamp' ($west_side)"
fi
[ "$east_side" != "$west_side" ] \
    || fail "the chest's turn did not move its lamp to the other side: east lamp box '$east_lamp' ($east_side), west lamp box '$west_lamp' ($west_side)"
[ "$north_green" -gt 0 ] \
    || fail "the north-facing chest drew no green lamp (offered green=$north_green blue=$north_blue red=$north_red)"
# The lamp is on the latch side, so every horizontal facing draws it; the half turn
# is proven by the lamp's side swapping, not by it disappearing (see the leg's
# comment and the red run 50765790765: the south frame drew 190 green).
[ -n "$south_lamp" ] || fail "the south-facing chest drew no green lamp (south green=$south_green)"
north_side=$(lamp_side "$north_lamp" "$north_box")
south_side=$(lamp_side "$south_lamp" "$south_box")
echo "  the lamp's side of the chest box: north=$north_side south=$south_side"
[ "$north_side" != "$south_side" ] \
    || fail "the chest's half turn did not move its lamp to the other side: north lamp box '$north_lamp' ($north_side), south lamp box '$south_lamp' ($south_side)"
stable_box() { # stable_box DIR BOX: within a few pixels of the north frame's box
    local dir=$1 x0 y0 x1 y1 dx0 dx1 nx0 ny0 nx1 ny1
    read -r x0 y0 x1 y1 <<<"$2"
    read -r nx0 ny0 nx1 ny1 <<<"$north_box"
    dx0=$((x0 - nx0)); dx1=$((x1 - nx1))
    [ "${dx0#-}" -le 4 ] && [ "${dx1#-}" -le 4 ] \
        || fail "the $dir-facing chest's box moved with the turn: '$2' vs north '$north_box'"
    echo "  the $dir-facing chest's box '$2' stayed within ${dx0#-}/${dx1#-} px of north '$north_box'"
}
stable_box east "$east_box"
stable_box south "$south_box"
stable_box west "$west_box"
echo "  the chest turned: its lamp swapped sides east<->west and north<->south while its box stayed put (north is the differential: $north_green green, south $south_green, east $east_green, west $west_green)"

echo "== a vertical facing draws the chest as south does =="
# Slice 38: slice 35's deviation "the pin's vertical facings have no horizontal
# turn" and its unit rule (`chest_y_rot` maps up/down to 0, south's angle) had no
# in-game assertion, and slice 37 proved only the four horizontal facings. The
# same chest is placed at the same cell facing=south|up|down from the same stand
# and each frame is compared with the south frame inside the chest box: a
# vertical facing has no horizontal turn, so its frame must be pixel-identical
# to south's, while the north frame (a half turn) differs -- the differential.
# Command feedback goes off for the frames and comes back after, as above.
vf_feedback=$(ctl command "gamerule send_command_feedback" | jq -r '.chat[]?' | grep -m1 -oE '(true|false)$' || true)
ctl command "gamerule send_command_feedback false" >/dev/null
ctl command "gamerule advance_time false" >/dev/null
ctl command "time set noon" >/dev/null
ctl command "item replace entity @s hotbar.8 with minecraft:air" >/dev/null
ctl select 9 >/dev/null
ctl command "execute in minecraft:overworld run tp @s 12.5 100 73.5 0 10" >/dev/null
ctl wait 3
ctl wait 220
vfacing_shot() { # vfacing_shot FACING
    local dir=$1 state
    ctl command "execute in minecraft:overworld run setblock 12 100 76 $BLOCK[facing=$dir]" >/dev/null
    ctl wait 10
    state=$(block_state_of 12 100 76)
    case "$state" in
        *facing=$dir*) ;;
        *) fail "the chest did not take facing=$dir: '$state'" ;;
    esac
    ctl screenshot "$SHOTS/chest-vfacing-$dir.png" >/dev/null \
        || fail "cannot write the chest vertical facing frame $dir"
    echo "  frame: $SHOTS/chest-vfacing-$dir.png ($state)"
}
for dir in south up down north; do vfacing_shot "$dir"; done
ctl command "gamerule advance_time true" >/dev/null
ctl command "gamerule send_command_feedback ${vf_feedback:-true}" >/dev/null
vfacing_box() { PX "$SHOTS/chest-vfacing-$1.png" chest-bbox "$chest_empty"; }
vfacing_lamp() { PX "$SHOTS/chest-vfacing-$1.png" lamps "$chest_empty" $lid_box; }
vfacing_lamp_box() { # vfacing_lamp_box FACING -> "x0 y0 x1 y1" of the green lamp, if any
    PX "$SHOTS/chest-vfacing-$1.png" lamps-bbox "$chest_empty" $lid_box \
        | awk '$1 == "green" { print $2, $3, $4, $5 }'
}
vfacing_diff() { # vfacing_diff A B -> differing pixels between the two frames in the chest box
    PX "$SHOTS/chest-vfacing-$1.png" diff "$SHOTS/chest-vfacing-$2.png" $bx0 $by0 $bx1 $by1
}
read -r vs_green vs_blue vs_red <<<"$(vfacing_lamp south)"
read -r vu_green vu_blue vu_red <<<"$(vfacing_lamp up)"
read -r vd_green vd_blue vd_red <<<"$(vfacing_lamp down)"
south_vbox=$(vfacing_box south)
up_vbox=$(vfacing_box up)
down_vbox=$(vfacing_box down)
south_vlamp=$(vfacing_lamp_box south)
up_vlamp=$(vfacing_lamp_box up)
down_vlamp=$(vfacing_lamp_box down)
north_vlamp=$(vfacing_lamp_box north)
echo "  chest box: south '$south_vbox' up '$up_vbox' down '$down_vbox'"
echo "  green lamp box: south '$south_vlamp' up '$up_vlamp' down '$down_vlamp'"
[ -n "$south_vlamp" ] || fail "the south-facing chest drew no green lamp (south green=$vs_green)"
[ -n "$up_vlamp" ] || fail "the up-facing chest drew no green lamp (up green=$vu_green)"
[ -n "$down_vlamp" ] || fail "the down-facing chest drew no green lamp (down green=$vd_green)"
if [ "$SELFTEST" = chestfacingv ]; then
    # Deliberately wrong: up has no horizontal turn, so it cannot draw the
    # half-turned north frame.
    echo "(selftest: must fail) the up-facing chest is asserted to draw the north-facing frame"
    up_north=$(vfacing_diff up north)
    [ "$up_north" -eq 0 ] \
        || fail "SELFTEST chestfacingv: expected the up-facing chest to draw the north frame, the chest offered up lamp box '$up_vlamp' and north lamp box '$north_vlamp' ($up_north differing pixels)"
fi
[ "$up_vbox" = "$south_vbox" ] \
    || fail "the up-facing chest's box '$up_vbox' is not the south frame's '$south_vbox'"
[ "$down_vbox" = "$south_vbox" ] \
    || fail "the down-facing chest's box '$down_vbox' is not the south frame's '$south_vbox'"
[ "$up_vlamp" = "$south_vlamp" ] \
    || fail "the up-facing chest's lamp box '$up_vlamp' is not the south frame's '$south_vlamp'"
[ "$down_vlamp" = "$south_vlamp" ] \
    || fail "the down-facing chest's lamp box '$down_vlamp' is not the south frame's '$south_vlamp'"
[ "$vu_green $vu_blue $vu_red" = "$vs_green $vs_blue $vs_red" ] \
    || fail "the up-facing chest drew lamp pixels $vu_green/$vu_blue/$vu_red, not south's $vs_green/$vs_blue/$vs_red"
[ "$vd_green $vd_blue $vd_red" = "$vs_green $vs_blue $vs_red" ] \
    || fail "the down-facing chest drew lamp pixels $vd_green/$vd_blue/$vd_red, not south's $vs_green/$vs_blue/$vs_red"
up_diff=$(vfacing_diff up south)
down_diff=$(vfacing_diff down south)
north_diff=$(vfacing_diff north south)
echo "  differing pixels against the south frame in the chest box: up=$up_diff down=$down_diff north=$north_diff"
[ "$up_diff" -eq 0 ] || fail "the up-facing chest differs from the south frame by $up_diff pixels"
[ "$down_diff" -eq 0 ] || fail "the down-facing chest differs from the south frame by $down_diff pixels"
[ "$north_diff" -gt 0 ] \
    || fail "the north frame is identical to south ($north_diff differing pixels), so the vertical identity proves nothing"
echo "  the vertical facings drew the south frame (up $up_diff, down $down_diff differing pixels) while north differed by $north_diff"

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
    || fail "the block did not open a menu (screen=$(ctl state | jq -r '.screen // ""'))"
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

echo "PASS: the tank recipe crafted and placed, same-channel tanks shared one fluid while another channel held its own, an empty bucket drained the channel, a channel capped at 16000 mB and refused the 17th bucket before anything moved, a frozen-clock drain through one tank was committed at access and a removed stale sibling could not restore it across a relaunch (the channel read exactly 15000 mB in its own compound and in the store), a broken tank dropped into a hopper with its fluid intact, same-frequency chests shared 54 slots, a vanilla barrel never shared, both stores survived a relaunch, and at the store's 4096-channel cap a bucket into a new channel was refused before the fluid moved (the tank empty, the bucket still full, the player told why) while the same click on a known channel landed at 16000 mB and created no channel, and at the chest store's 4096-channel cap a put into a new channel was refused before the hand moved (the player told why) while the same put on a known channel landed, a menu deposit on a refused channel stayed in its own chest unshared and unwiped, and the chest store created no channel, and the chest recipe tree crafted end to end (dim_wall x4 twice, dim_core, solid_dim_core around the crafted core, dimensional_chest around both) with every grid emptied, an End chest on public/1 showed the Overworld's 8 diamonds while an End public/2 chest stayed empty, a 3000 mB tank drove its comparator wire to power 3 while an empty tank read 0, and a broken public/2 chest dropped its item carrying dimstorage:frequency so the placed-back copy read public/2 with its emeralds while a plain chest placed on public/1, and auto-eject moved 3000 mB from a source tank to its neighbour in bounded ticks while an eject-off pair did not move, and an owned chest kept its owner through a retune (its channel-1 emeralds read back after the round trip) while a public chest on the same channel number stayed separate, and a broken tank dropped its frequency so the placed-back copy read its channel with the water while a plain tank placed on public/1, and a tank owned by another player refused the bucket (its channel unchanged, the player told why) while the player's own tank took exactly one bucket, and a chest owned by another player refused a put and a take (the player told why, its store unchanged) while the player's own chest on the same channel number took both, and a foreign-owned frequency refused the info readout for a chest and a tank (the player told why, no readout printed) while the owner's own chest printed it, and a foreign-owned chest refused a survival break (its block and 2 emeralds intact) while creative broke the same chest and the owner's own chest broke with its frequency on the drop, and the tablet menu's click kinds moved exactly their counts (right-click split 4 of 8 to the cursor, right-click back placed one, shift-click quick-moved the rest to the inventory and shift-click back returned it, and a left-click swap traded a carried stack with a diamond slot and back) leaving the channel whole at 8 emeralds and 1 diamond, and /dimstorage list named the allow list while removeAll emptied it (the emptied list then collected nothing and a held add restarted the collection), and /dimtablet answered the same command family as /dimstorage (its list printed the header and the cobblestone line, removeAll emptied the config file, and add put the held stack back, with the dimstorage root as the control), and an empty bucket on a waterlogged tank took the state's water first (the hand a water bucket, the property cleared, the channel unchanged) while the same click on a non-waterlogged tank drained the channel, and the tank screen's frequency field took an edit through its change button (the tank retuned away and back, channel 7's 1000 mB read again while the old channel stayed empty), and another player's chest refused its menu (the player told why, no container screen) while the owner's chest opened and took a deposit, and a locked chest refused its menu (the player told why, no container screen) while the same chest after unlocking opened its 54 slots and took a deposit, and the chest screen's own lock button toggled its lock both ways (two presses left it unlocked), a single press then refused its menu with the message, and its owner and change widgets moved the frequency (off public and back, then a field edit retuned it to 81) with a fresh open still taking a deposit, and the chest screen's settings toggle revealed and hid its frequency widgets (a press on the hidden lock never locked the chest, the revealed one did, and a hidden press after locking never unlocked it), and the tank's in-world renderer drew its channel's level (no water pixels on an empty tank, fluid at both half and full, none again after draining), with a water bucket in the hotbar proving the counted region never reaches the HUD"

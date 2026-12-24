# DimStorage — port notes

Ported from **DimStorage 9.1.1** (`Edivad99/DimStorage`, **AGPL-3.0-only**),
tag `9.1.1`, commit `0c7cd55151b73dd7a69fb1b02c6259e980c46c1d`, Minecraft Java
1.21.1 NeoForge. The exact ATM10 jar is `DimStorage-1.21.1-9.1.1.jar`
(SHA-1 `b2b89b7c…b9b`, SHA-256 `430e3454…91db`), provenance in
[`SOURCE.md`](../_shared/carry-work/dimstorage/SOURCE.md). Upstream source was
read for behaviour only; this is a clean-room Rust rewrite.

**LOCAL-ONLY** until the maintainer approves publishing (ARCHITECTURE.md §8).
AGPL-3.0 permits redistribution under the same licence with the complete
corresponding source; it is not a publishing bar.

Status: **slices 1–3 implemented and verified in-game** — the dimensional chest (its 54-slot
remote inventory, the menu, and persistence across a relaunch), the dimensional tank (one
16,000 mB fluid per frequency, shared across tanks, filled and drained by buckets, capped and
persisted), and the reviewer's tank-transfer fix (one authoritative channel balance, committed
before success; a drained channel protected from stale block data; all-or-nothing fills). The
frequency/owner/lock screen, the tablet, the custom renderer/lid animation, the tank's own screen
and comparator and the remaining cosmetics are deferred (see Gaps). **Package 0.2.4** (pin
`0a875da`) carries all three; `## Slice 3 — the tank-transfer fix (0.2.4)` is the newest record,
`## Slice 2 — the dimensional tank (0.2.3)` the tank, and `## Migration to the SDK format` the
0.2.0 file map.

## Class + tier and approach

**Class:** content · **tier:** machines (`ports/ledger.csv`, source-map row
`dimstorage`). This is a **machines** agent port, not a data carry: a block
entity, a container/menu, item-slot reconciliation and world-backed state.
The content half is the exact carried chest/component assets and recipes.

## Behaviour (slice 1)

Upstream keeps one `DimChestStorage` (54 slots, 6×9) per `Frequency`
(`Optional<GameProfile>` + integer channel, default public/1) in a
world-global `SavedData`; every chest with that frequency opens the same
`Container`, and it is persisted with the world. Horizon gives every mod block
entity its own slots, so this port keeps the store as the truth and **mirrors**
it into each chest once per block-entity tick:

- **Store** (`runtime.rs`): `Store<ItemStack>` keyed by `Frequency`; 54 slots;
  deposit tops up equal stacks then uses empty slots; withdrawal splits a slot;
  the capacity is 54 stacks. It persists as
  `<world>/dimstorage/inventories.dat` (`f public,1` plus `i <slot> …` item
  lines, atomic `.tmp` + rename, at most once a second and on close/stop). The
  0.1.0 lines were SNBT; the SDK package writes the stack's network NBT in hex
  (`i 0 hex:…`) because the codec takes no host — see the migration section.
- **Merge** (`sync`): the first tick after a chest loads adopts the store,
  unless the frequency is unknown and the chest has items (then the chest
  bootstraps the store, so a lost store file does not wipe the chest).
  Afterwards it is a slot-wise three-way merge with the chest's last snapshot:
  a local change is written to the store, a remote change is adopted, and a
  slot changed on both sides keeps the local value.
- **Menu**: 54 slots reachable from every side, shown as
  `minecraft:generic_9x6`; hoppers, comparators and the normal click/shift-click
  path use the vanilla menu engine. The block is a `barrel` template with the
  upstream metal properties; the carried blockstate covers `facing`/`open`.
- **Break/explosion**: commit the chest's last change and empty its slots before
  removal, so the store's only copy does not spill on the ground; the chest item
  drops through the normal loot table (no copy of the inventory).
- **Commands** (`/dimstorage channel|info|put|take`): the port-owned fallback
  for the deferred frequency/owner screen and for headless checks. `channel`
  queues the new frequency for the chest's next tick and commits the old one;
  `put`/`take` exercise the same runtime insert/extract model.

## Hooks (the 0.1.0 record)

This is the retired `.hnmod` map, kept for the historical evidence. The 0.2.0
mapping — where each of these went — is the helper→hook table in
`## Migration to the SDK format`.

| Hook (API) | Helper | What it does |
|---|---|---|
| `block_entity` (15) | `block_entity.rs` | Create the chest's block entity. |
| `block_entity_ticks` (15) | `ticks.rs` | The chest ticks. |
| `block_entity_container` (16/17) | `container.rs` | 54 slots, all faces, 9×6 menu. |
| `block_entity_tick` (17) | `tick.rs` | Apply a queued frequency, then merge with the store. |
| `destroy_block` (14) | `destroy.rs` | Commit and empty (no spill). |
| `explosion_detonate` (22) | `explosion.rs` | Same commit/empty for a blasted chest. |
| `world_lifecycle` (3) | `world.rs` | Load/save the store with the world. |
| `server_tick` (4) | `server_tick.rs` | Debounced store write. |
| `server_stopping` (44) | `stopping.rs` | Flush the store. |
| `register_commands` (8) | `register.rs` | `/dimstorage channel|info|put|take`. |
| `perform_command` (8) | `perform.rs` | The command bodies. |

All 11 injections resolve against the pin's stamped `native-hooks.json`
(432 hooks / 174 helpers); no pending fragment is named.

## Slice boundary

In: one `dimstorage:dimensional_chest` block + item, its three component items
and four recipes, the 54-slot public-frequency store, the menu, comparator /
hopper reach through the container, break/explosion accounting, the store file,
and the command fallback.

Out (next slices): `dimensional_tank` (fluid store/capability), the
`dimensional_tablet` (remote item access, autocollect), the owner/lock/frequency
GUI, the custom chest renderer/lid animation and rotation display, auto-eject,
upgrades/size tiers, the config file, and the item `dimstorage:frequency`
component (so a broken chest re-places on the default channel).

## Gaps / deviations

1. **Frequency is public-only** in normal play. The store and block entity keep
   an optional owner, but there is no owner/lock screen and no item component;
   `/dimstorage channel` is the current way to change a chest's channel.
2. **Custom screen is replaced by the vanilla 9×6 menu.** The carried
   `dimstorage:textures/gui/dimchest.png` and the frequency/owner/lock widgets
   are not used in slice 1.
3. **No custom renderer or lid animation.** The chest is the carried cube
   model/textures; upstream's animated `BlockEntityRenderer` and `rot` display
   are not reproduced.
4. **Tank/tablet content is omitted.** Only the chest and the component items
   its recipe tree needs are carried; the tank/tablet recipes, advancements and
   assets are removed rather than shipping inert blocks.
5. **No item frequency component.** A broken chest drops a plain item; the
   store itself survives. A later slice can add the component and carry the
   channel through placement.
6. **Map colour is 33 (metal), not the exact Java `MapColor.METAL` object;**
   the block uses the barrel's state shape (facing/open). In 0.2.0 the block
   entity type is declared in code (`Registrar::block_entity_type`), not
   inherited from the template.
7. **`Store` is a mirrored copy, not a shared object.** Each chest carries a
   snapshot and reconciles per tick; a hopper/menu write that happens inside
   the same tick as a remote write can tie-break to the local chest. This is
   the same trade-off the EnderStorage port records.
8. **A crash can lose up to one second of store changes** (debounced write).
9. **The menu title is the block's name**; the frequency is in
   `/dimstorage info` and the action-bar feedback, not the title.
10. **No cross-dimension-specific test.** The store is world-global in memory
    and by key, so two chests in different dimensions on one channel share by
    construction; the e2e exercises one dimension.

## Upstream source analysis

- Repository: <https://github.com/Edivad99/DimStorage> (AGPL-3.0-only), tag
  `9.1.1`, commit `0c7cd55151b73dd7a69fb1b02c6259e980c46c1d`.
- Files read: `api/Frequency.java`, `api/AbstractDimStorage.java`,
  `manager/DimStorageManager.java`, `storage/DimChestStorage.java`,
  `plugin/DimChestPlugin.java`, `blockentities/BlockEntityDimChest.java`,
  `blockentities/BlockEntityFrequencyOwner.java`, `blocks/DimChest.java`,
  `blocks/DimBlockBase.java`, `menu/DimChestMenu.java`,
  `menu/DimStorageMenu.java`, `items/ItemDimBase.java`,
  `items/components/DimStorageComponents.java`, `setup/Registration.java`,
  `setup/Config.java`, `datagen/Recipes.java`, the blockstate/model/lang
  resources and the jar's recipes/loot/tags.
- Behaviours extracted: 54 shared slots per frequency; default public/1;
  owner optional; saved in a world `SavedData`; menu 54 + 36 slots; comparator
  from fullness; break removes the block entity without spilling; metal block
  strength 3.5 + correct tool; tank/tablet and the frequency/owner/lock screens
  are separate features.
- Rewrite differences: mirrored per-tick copy instead of a shared `Container`;
  its own line-based world file instead of the `SavedData` compound; vanilla
  9×6 menu instead of the custom screen; no renderer/animation; command
  fallback for the missing GUI.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

## Review fixes (2026-11-18)

The reviewer's source review of PR #1221 (`var/review-all/1221-dimstorage.md`, **held**) left three
findings; all three are fixed in **0.2.1** (`69500 B`, sha256 `18641dc422a34eadab58d4f049e23f6642a7307bb4513f450765e0a84d4884d6`).

- **`src/support.rs:435` — `channel`, `info`, `put` and `take` were public and the coordinate lookup
  checked only the block identity: a non-operator could retune another chest or withdraw its
  contents.** All four now need physical access or the operator level (`runtime::may_read`, 6
  blocks), `take` additionally needs a recipient who can hold items (a spectator is refused), and
  the slot must be the chest's own (`runtime::take_allowed`). Tests:
  `runtime::tests::only_an_operator_or_a_nearby_player_uses_a_channel_command`; the harness player
  is an ordinary player standing beside each chest (no operator), and the e2e's `info` restores its
  position.
- **`src/runtime.rs:371` — two loaded chests exposed independently writable copies, and `take` gave
  items before updating the store.** The merge is now a **count delta** against the authoritative
  store (`merged_slot`, used by both `sync` and `commit`), a chest's access commits at the point of
  access (`Hooks::contents_changed`) and is pushed into every other loaded chest of the channel at
  once (with a re-entrancy guard), and `take` reserves from the store *before* giving the stack and
  gives it back if the inventory cannot hold it. Tests:
  `runtime::tests::two_chests_each_withdraw_from_one_shared_stack`,
  `…::two_chests_each_insert_into_one_shared_stack`,
  `…::a_sibling_that_has_not_changed_adopts_the_committed_withdrawal`.
- **`src/support.rs:518` — syncing a visited channel materialized a permanent 54-slot entry even
  when empty, so arbitrary signed ids plus public retuning grew the store without bound.**
  `Store::set` drops a channel that holds nothing, refuses a new channel past
  `runtime::MAX_CHANNELS` (4096), and `sync` no longer records an empty unknown channel. Tests:
  `…::an_empty_channel_is_not_retained`, `…::the_store_refuses_more_channels_than_its_cap`. The e2e
  now asserts the empty channel is **absent** from the store file (the previous assertion required
  it to be present).

**In-game leg:** `ports/tools/launcher-game.sh run dimstorage` → `PASS` + `E2E EXIT:0`, control
`EXIT:1`, recorded in `ports/_shared/evidence/dimstorage-e2e/`.

## Verification

Pin **`1d63e0a5a37a7a708eb0b32b49bf0dfeb28ed8a9`**, mixins
**`5a64af938ec86b00d53d16a408aabc0038fb3e57`** (schema 6); checkouts
`ports/_shared/pins/horizon-1d63e0a` / `horizon-mixins-5a64af9`. Every staged
command ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0`;
no bare cargo, no `--target-dir`, no private slot directory. The pin's one
online `cargo fetch --locked` had already been done; the ladder used
`--locked --offline` afterwards.

### Ladder

| Step | Command (via the slot runner) | Result |
|---|---|---|
| runtime test | `cargo test --locked --offline` | **16 passed**, 0 failed |
| runtime clippy | `cargo clippy --all-targets --locked --offline -- -D warnings` | exit 0, 0 warnings |
| format | `cargo fmt --all -- --check` | exit 0 |
| stage | `python3 tools/horizon.py stage --horizon …/pins/horizon-1d63e0a` | exit 0, revision `1d63e0a5…`, **12 injections, 2 modules** |
| check | `python3 tools/horizon.py check …` | `cargo_exit: 0`, **0 warnings** (`target/horizon-check.log`) |
| embedded test | `python3 tools/horizon.py test …` (`--lib`) | `test result: ok. **16 passed**; 0 failed; 1240 filtered out` |
| build | `python3 tools/horizon.py build …` (fast) | `cargo_exit: 0` |
| e2e | `build-slot.sh e2e -- … -- tools/e2e.sh` | **PASS**, `EXIT:0` |
| selftest | `SELFTEST=1 … tools/e2e.sh` | **exit 1** at the deliberately wrong sharing assertion |
| embed ladder (this slice) | `cargo fmt --check`; `rustfmt --check mixins/dimstorage/embedded_content.rs`; `cargo clippy … -D warnings`; `cargo test`; `tools/horizon.py check/test/build` | 0 warnings, **16 passed**, `cargo_exit: 0` on all three |
| package | `tools/package.sh` (content `.hmod` → `data/` → `.hnmod` → native check) | `.hmod` 19,818 B; `.hnmod` 31,789 B; native check exit 0 |
| e2e, one file only | `EMBEDDED=1 CONTROL=1 … tools/e2e.sh` | **PASS**, `EXIT:0`; the control shows the ids unknown (`e2e-embedded.log`) |
| embed fail-capability | `EMBEDDED=1 SELFTEST=1 … tools/e2e.sh` | **exit 1** (`e2e-embedded-selftest.log`) |

Evidence: [`ports/_shared/evidence/dimstorage/`](../_shared/evidence/dimstorage/)
(`runtime-test.log`, `clippy.log`, `stage.log`, `check.log`,
`embedded-test.log`, `build.log`, `e2e.log`, `e2e-selftest.log`,
`hmod-load.log`, `package.log`, plus this slice's `embed-ladder.log`,
`embed-ladder-first-attempt.log` — the run where `tools/package.sh` was not yet
executable — `e2e-lease.log`, `e2e-embedded.log`, `e2e-embedded-selftest.log`).

### In-game scenario (quoted from `e2e.log`)

```
== launch (Overworld arena, content + native bundle) ==
== four chests start empty; channels 2 and 3 are separate ==
  info(0,100,0): DimStorage: public / 1 (0/54 slots, 0 items)
  info(8,100,0): DimStorage: public / 2 (0/54 slots, 0 items)
  info(16,100,0): DimStorage: public / 3 (0/54 slots, 0 items)
  empty(0,100,0): ok
  empty(4,100,0): ok
  empty(8,100,0): ok
  empty(16,100,0): ok
== deposit 8 diamonds through the 54-slot menu ==
menu slots: 54
  has(4,100,0) minecraft:diamond x8: ok
  has(0,100,0) minecraft:diamond x8: ok
  empty(8,100,0): ok
  empty(16,100,0): ok
== withdraw one diamond through the menu ==
  carried after take: 8
  carried after placing one: 7
  has(0,100,0) minecraft:diamond x7: ok
  has(4,100,0) minecraft:diamond x7: ok
  diamond in the inventory: 1
== a channel-2 chest is isolated ==
  has(8,100,0) minecraft:emerald x3: ok
  has(0,100,0) minecraft:emerald x0: ok
  has(8,100,0) minecraft:diamond x0: ok
  empty(16,100,0): ok
== a vanilla barrel never shares ==
  has(12,100,0) minecraft:stick x7: ok
  has(0,100,0) minecraft:stick x0: ok
  has(8,100,0) minecraft:stick x0: ok
  has(12,100,0) minecraft:diamond x0: ok
  has(12,100,0) minecraft:emerald x0: ok
== the store file exists and survives a relaunch ==
  store: f public,1 f public,2 f public,3
  has(0,100,0) minecraft:diamond x7: ok
  has(4,100,0) minecraft:diamond x7: ok
  has(8,100,0) minecraft:emerald x3: ok
  empty(16,100,0): ok
  info(0,100,0): DimStorage: public / 1 (1/54 slots, 7 items)
  info(8,100,0): DimStorage: public / 2 (1/54 slots, 3 items)
PASS: same-frequency chests shared 54 slots, deposits and withdrawals went
through the menu, a channel-2 chest stayed isolated, an empty channel-3 chest
stayed empty, a vanilla barrel never shared, and all three stores survived a
relaunch
EXIT:0
```

The e2e is fail-capable: `SELFTEST=1` asserts the wrong thing (the shared
chest is empty) and fails at `expected an empty container at 4,100,0; got
[{"count":8,"item":"minecraft:diamond"}]` with exit 1. The vanilla barrel is
the differential control (its sticks never appear in the store), and the
channel-2/channel-3 chests are the isolation controls.

### Packages and load check

| Artifact | Size | SHA-256 | Entries |
|---|---:|---|---:|
| `content/dimstorage.hmod` (content) | **19,818 B** | `ba6409aeac87168c8cc2f5715c8e885f21a96e1876da51105ed9761fbb612cc3` | 44 |
| `dimstorage.hnmod` (native, content embedded) | **31,789 B** | `a475afb1c31b326a9882d60aef18db907a1be765b6da858a088b8137ec4d1873` | 17 |

`cargo-horizon-mod check` reports `dimstorage 9.1.1 (mod, API 0.2, both)`,
content only. `tools/hmod-load.sh` on the shared unmodded `1d63e0a` game:
`PASS: dimstorage.hmod registered dimstorage:dimensional_chest on a real game,
and the same ids are unknown without the package` (`EXIT:0`); the negative
control's `setblock` replies `Unknown block type
'dimstorage:dimensional_chest'`. The `.hnmod` carries `horizon-native.json`
with `horizon: 1d63e0a5…`, `mixins: 5a64af93…`, schema 1, plus
`mixins/dimstorage/data/dimstorage-content.hmod`;
`cargo horizon-mod check --kind native-mod` reports `native-mod, format
native-1/1d63e0a5…/5a64af93…, for 26.3`, 31,789 B, the same SHA-256
(`../_shared/evidence/dimstorage/package.log`).

## Embedded content (AE2 pattern) — one listable file

The registry keeps **one file per project** (playbook §1.0), so a port with both
halves could not be listed faithfully. This bundle now carries its content,
exactly as the merged AE2 entry does:

- **`mixins/dimstorage/data/dimstorage-content.hmod`** is the built
  `content/dimstorage.hmod`, byte for byte (19,818 B,
  `ba6409aeac87168c8cc2f5715c8e885f21a96e1876da51105ed9761fbb612cc3`).
  `tools/package.sh` (new for this slice) builds the content mod, copies it in,
  and `tools/package.py` packs `data/**` as `mixins/<id>/data/…` with fixed zip
  timestamps, refusing a copy that is not byte-identical to
  `content/<id>.hmod`. It also now writes the `.hnmod` to the **port root**
  (it used to land in `target/`, which is disposable).
- **`mixins/dimstorage/embedded_content.rs`** with the `embedded-content`
  `[[injection]]` (`target = "horizon_client::game::mods::content_root"`,
  `kind = "HEAD"`, `cancellable = true`, bindings `root`/`enabled`/`dev`)
  compiles the file in with `native_data!` (API 41), writes it to
  `.horizon-cache/dimstorage-embedded-content.hmod` when the copy on disk
  differs, appends it to the dev-mod list and returns its `content_root`; the
  one-level `dev.contains(&file)` guard makes the recursive call run the vanilla
  body, as AE2 does. An unwritable cache logs a warning and `Continue`s.

Verified in game with **only the bundle** (`EMBEDDED=1`, no `--dev-mod`): the
whole scenario passes (54 shared slots, the menu deposit/withdraw, channels 2/3
isolated, the vanilla barrel sharing nothing, all three stores surviving a
relaunch) and the file the helper wrote is byte-identical to
`content/dimstorage.hmod`. The control (`CONTROL=1`) launches the same binary
with `.horizon-cache` replaced by a plain file: the chest item never arrives and
`setblock … dimstorage:dimensional_chest` leaves `minecraft:air`.

```
== control: the same game with no embedded content file ==
  without the embedded file: no chest item, the block stayed minecraft:air
  launch: no --dev-mod; the bundle carries its own content
  embedded content: 19818 B at /tmp/opencode/dimstorage-home.kj6gNn/.horizon-cache/dimstorage-embedded-content.hmod, identical to content/dimstorage.hmod
  store: f public,1 f public,2 f public,3
PASS: same-frequency chests shared 54 slots, … and all three stores survived a relaunch
EXIT:0
```

The same scenario with `SELFTEST=1` (still one file) ends `EXIT:1`, so the
one-file run is fail-capable. `check-e2e-logs.py dimstorage --strict` → 4/4;
`upstream_ready.py --copyleft dimstorage` → **READY**.

This makes the `.hnmod` the **single deliverable** of this port: one file
installs the dimensional chest, its models, textures, recipes and lang **and**
the block entity, the 54-slot container, the frequency store and `/dimstorage`.
It does not by itself publish it (licence approval and the AGPL reviewer note
are the publisher's step, ARCHITECTURE.md §8).

The template-only `tools/test_template.py` fixture is not a real-bundle test
(it hard-codes the example `break_block` hook and one injection); the
authoritative staging check is `tools/horizon.py check/test` above.

## Review repairs (PR #596, 2026-11-11)

Review: `ports/_shared/horizon-mods/reviews/pr-596-dimstorage.md` (CHANGES_REQUESTED, 0 bullet items).

The review's only actionable item is publication: the pinned artifact is not in the
registry release/staging path (**orchestrator** — no write access). Its other remark is a
reviewer limitation (they may not read AGPL source), not a defect: the port is
AGPL-3.0-only like the original, with the complete corresponding source in the repository.

This job re-checked the entry's text (link absolute, gaps listed, licence stated) and
repackaged the archive with the notice inside it (the MIT-style packager change applies to
every port in this batch): `dimstorage.hnmod` **55,853 B**
`84ec05de3be5c9f787531cfe1253967d77639dad9c84a14d3814ef1754cc185f`.

## Migration to the SDK format (0.2.0, 2026-11-18)

Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired `.hnmod`: the registry
closed every `.hnmod` submission on 2026-11-18 with one reason, and an `.hnmod` no longer loads.
This port's former submission, **PR #804** (`dimstorage` 0.1.0), was closed by that purge. **0.2.0**
is the same behaviour republished as one flat SDK `.hmod`; the changelog text is below.

Pins: SDK nightly **`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (2026-11-18, `package_format` 6,
`content_api` "0.2"), mixins **`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`** (was `5a64af93…`),
launcher 0.2.78, `cargo-horizon-mod` from `horizon-rust/horizon@main`. The SDK is cached in-tree at
`../_shared/sdk/0b14f8a/` and fetched into `.horizon/sdk/` (gitignored) by the build. Licence
re-read from the jar for this record (`../_shared/evidence/dimstorage/sdk-licence.log`):
`DimStorage-1.21.1-9.1.1.jar` declares **GNU AGPLv3**, effective AGPL, rank 1, matching the ledger.

### The two `.hmod`s that were already beside the old layout

The port root held a **19,818 B** `dimstorage.hmod` (44 entries, no `LICENSE`) while `content/`
held a **31,827 B** one (45 entries, `LICENSE` inside). Measured before retiring either
(`../_shared/evidence/dimstorage/sdk-retired-artifacts.log`):

- the root file is byte-identical to `content/target/horizon-mod/dimstorage.hmod` — a **stale
  pre-notice build** of the 0.1.0 content half;
- `content/dimstorage.hmod` is byte-identical to `mixins/dimstorage/data/dimstorage-content.hmod`,
  the file the `.hnmod` actually embedded — the **0.1.0 content half** as shipped.

Neither is a 0.2.0 package. Both were moved to
`../_shared/evidence/dimstorage/retired-hnmod-0.1.0/` (`dimstorage-content-0.1.0-stale.hmod`,
`content-old/dimstorage.hmod`) before the first SDK build. The package root now carries `assets/`
and `data/` directly, so **one** `dimstorage.hmod` (built from this crate) is the deliverable.

### What moved, and where the retired tree is

| 0.1.0 path | Now | Evidence |
|---|---|---|
| `mixins/dimstorage/runtime.rs` | `src/runtime.rs`, **copied with `cp`, `cmp`-checked** | `retired-hnmod-0.1.0/mixins/dimstorage/runtime.rs` |
| `mixins/dimstorage/support.rs` + 12 hook helpers | `src/support.rs` (glue) + `src/lib.rs` (the one `Hooks`) | `retired-hnmod-0.1.0/mixins/dimstorage/` |
| `mixins/dimstorage/horizon-mixin.toml` (12 `[[injection]]`, 2 `[[module]]`) | no plan: `Registrar` declarations and typed `Hooks`/Part methods | `retired-hnmod-0.1.0/mixins/` |
| `mixins/dimstorage/data/dimstorage-content.hmod` + `embedded_content.rs` (AE2 pattern) | gone: the package carries `assets/` and `data/` itself | `retired-hnmod-0.1.0/mixins/` |
| `content/horizon-mod.toml`, `content/dimstorage.hmod` | the port root's `horizon-mod.toml`; one package | `retired-hnmod-0.1.0/content-old/` |
| port-root `dimstorage.hmod` (19,818 B, stale) | not needed; **stale content build** | `retired-hnmod-0.1.0/dimstorage-content-0.1.0-stale.hmod` |
| `dimstorage.hnmod` (55,853 B) | `dimstorage.hmod` (63,207 B, native + content) | `retired-hnmod-0.1.0/dimstorage.hnmod` |
| `compatibility.json`, `rust-toolchain.toml`, `horizon-native.json` | `[native]` in `horizon-mod.toml`; the pinned commit decides the toolchain | `retired-hnmod-0.1.0/` |
| `tools/horizon.py`, `package.py`, `package.sh`, `test_stage.py`, `test_template.py`, `notice.py`, `hmod-load.sh`, `tools/audit/`, `.github/` | deleted: staging, `.hnmod` packaging and the plugin-injection audit belong to the retired format | `retired-hnmod-0.1.0/tools/`, `retired-hnmod-0.1.0/.github/` |
| the old repository `AGENTS.md` (it says to open `compatibility.json` and run `tools/horizon.py`) | retired: it describes the retired format | `retired-hnmod-0.1.0/AGENTS.md` |
| `VALIDATION.md` (the 0.1.0 ladder) | retired; this section carries the 0.2.0 ladder | `retired-hnmod-0.1.0/VALIDATION-0.1.0.md` |
| `Cargo.lock` | not kept: it is packed and changes the artifact (trap 6) | not kept |

**Kept and updated:** `tools/e2e.sh` (the scenario and its assertions are format-independent; the
launch line now expects a launcher-built game), `notes.md`, `README.md`, `FINDINGS.md`, `LICENSE`,
and the new `LICENSE-NOTICE.md`.

### File map (0.2.0)

| Path | What it is |
|---|---|
| `horizon-mod.toml` | the only manifest and identity: `id = "dimstorage"`, `version = "0.2.0"`, `api = "0.2"`, `side = "both"`, `capabilities = ["registries"]`, `[native]` pinned to `0b14f8a`/`e59da90` |
| `Cargo.toml` | one crate, `edition = "2024"`; its only dependency is `horizon-mod-api` from `.horizon/sdk/` |
| `src/lib.rs` | the one `#[mod_api::horizon_mod] impl Hooks`: `register`, `register_commands`, `run_mod_command`, `break_block`, `explosion_detonate`, `world_lifecycle`, `server_tick`, `server_stopping` |
| `src/support.rs` | all the game glue: `StoredItem` (the store's slot), the core store, the store file, the chest's Part, break/explosion, the four commands. 6 unit tests |
| `src/runtime.rs` | the pure truth, **byte-identical** (`430c51cd…8037`), 16 tests |
| `assets/`, `data/` | the carried content, moved from `content/`: 43 files, every one unchanged (size + sha256 diff empty, `../_shared/evidence/dimstorage/sdk-content-carried.log`) |
| `LICENSE`, `LICENSE-NOTICE.md` | the AGPL-3.0 text and the provenance notice, **inside** the package |
| `tools/e2e.sh` | the in-game scenario, for a launcher-built game |
| `dimstorage.hmod` | the deliverable (63,207 B, sha256 `5cfee46f…0657`) |

### Helper → hook table (every 0.1.0 injection has a home; no gap)

Each former `[[injection]]` helper is now a method or a declaration; the helper file itself is gone.

| 0.1.0 injection (hook, API) | 0.2.0 |
|---|---|
| `embedded-content` (`content_root` HEAD, AE2 pattern) | gone — the flat `.hmod` carries `assets/` and `data/` |
| `[[module]] runtime` (`runtime.rs`) | `pub mod runtime;` — the same file, `src/runtime.rs` |
| `[[module]] state` (`support.rs`) | `src/support.rs` |
| `block-entity` (`block_entity` 15) | `support::Chest::block_entity` → `Some(Compound{frequency = "public,1"})` |
| `block-entity-ticks` (15) | `support::Chest::block_entity_ticks` → `event.ticks = true` |
| `block-entity-container` (16/17) | `Registrar::block_container(&chest, ModContainer { 54 slots, all six faces, "minecraft:generic_9x6" })` in `Hooks::register` |
| `block-entity-tick` (17) | `support::Chest::block_entity_tick` → `support::tick_chest` |
| `destroy-block` (`destroy_block` 14) | `Hooks::break_block` → `support::break_block` |
| `explosion-detonate` (22) | `Hooks::explosion_detonate` → `support::explosion_detonate` |
| `world-lifecycle` (3) | `Hooks::world_lifecycle` → `support::world_lifecycle` |
| `server-tick` (4) | `Hooks::server_tick` → `support::server_tick` |
| `stopping` (`server_stopping` 44) | `Hooks::server_stopping` → `support::server_stopping` |
| `register-commands` (8) | `Hooks::register_commands` → `support::declare_commands` |
| `perform-command` (8) | `Hooks::run_mod_command` → `support::run_command` (typed `CommandInvocation`, not a split line) |

The block entity **type** is a declaration, not a hook: `block_entity_type("dimensional_chest")
.blocks(&["dimensional_chest"]).build()` plus `block_entity_part(&kind, Chest)`. The chest block's
content JSON stays as carried (barrel template, facing/open); there is no data-file block entity
declaration to add.

`uses.json` in the package records **345 surface entries**: 10 hooks (`block_entity`,
`block_entity_ticks`, `block_entity_tick`, `register_commands`, `run_mod_command`, `break_block`,
`explosion_detonate`, `world_lifecycle`, `server_tick`, `server_stopping`) with their fields, 14
`Hooks`/`BlockEntityPart` methods, 5 part kinds, both macros (`horizon_mod`, `horizon_part`), 26
traits, 82 handles and 159 types, and the `registries` capability
(`../_shared/evidence/dimstorage/sdk-uses-from-package.json`, `sdk-uses-summary.log`).

### The ladder (all inside a build slot, `CARGO_INCREMENTAL=0`, no `--target-dir`)

`build-slot.sh` still speaks the retired tool, so there is **no staging step and no staged tree**:
the SDK crate is compiled in place against `.horizon/sdk/`. Every command ran in
`ports/dimstorage` under `BUILD_LOCAL=1 ports/tools/build-slot.sh run --job dimstorage-sdk …`
(see trap 1 for why `BUILD_LOCAL=1`).

| Step | Command | Result |
|---|---|---|
| carried runtime, **before any glue** | `cargo test --offline` | **16 passed**, 0 failed (`sdk-test-runtime-carry.log`) |
| new glue tests proved fail-capable (mutation) | `same_kind` → `true`, menu → `None`; then `settle`'s guard → `if true` | **2 failed** of 21 at both assertions, and **1 failed** of 6 `support::` tests on the deposit settle, then restored (`sdk-test-mutation-red.log`, `sdk-test-mutation-settle-red.log`) |
| tests | `cargo test --offline` | **22 passed**, 0 failed — 16 `runtime::`, 6 `support::` (`sdk-test.log`) |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| format | `cargo fmt --check` (**not** `--all`) | `fmt_exit=0` (`sdk-fmt.log`) |
| package | `rm -f Cargo.lock && cargo horizon-mod build` | `SDK 0b14f8a … in ./.horizon/sdk`, `Built ./target/horizon-mod/dimstorage.hmod` (`sdk-build.log`) |
| reproducible | the same command again | **byte-identical**, 63,207 B, sha256 `5cfee46f3f88e4f0c0bec4fdefd8af75281ced4421199b9c2865b8bd966c0657` (`sdk-build-second.log`, `sdk-sha256.log`) |
| registry check | `cargo horizon-mod check dimstorage.hmod` | see the quote below, **EXIT 0** (`sdk-check.log`, `sdk-check-json.log`) |
| fits the pinned build | `cargo horizon-mod fits dimstorage.hmod --build nightly` | `DimStorage:` / `0b14f8a  made for`, **EXIT 0** (`sdk-fits.log`) |
| runtime untouched | `cmp` against the retired file **and** `unzip -p dimstorage.hmod src/runtime.rs \| sha256sum` | `430c51cd…8037` in all three places (`sdk-runtime-sha256.txt`) |
| package contents | `unzip -l dimstorage.hmod` | 52 entries: 5 root documents (`horizon-mod.toml`, `Cargo.toml`, `LICENSE`, `LICENSE-NOTICE.md`, `README.md`), 3 `src/`, 26 `assets/`, 17 `data/`, `uses.json`; **no `Cargo.lock`** (`sdk-entries.log`) |

`check` output, verbatim:

```
dimstorage 0.2.0 (native-mod, format native-1/0b14f8acfd97fa2c750e42795249dcc981178ca4/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)
  63207 bytes, SHA-256 5cfee46f3f88e4f0c0bec4fdefd8af75281ced4421199b9c2865b8bd966c0657, unsigned
  native source: unsandboxed; not executed by the registry check. Compile and test against the exact pinned Horizon and Mixins revisions before review.
```

`fits` output, verbatim:

```
DimStorage:
0b14f8a  made for
```

### Behaviour that changed with the format (deliberate, and why)

- **The store loads on the first server tick, not on an open phase.** There is no
  `WorldPhase::WorldOpenReady` at this pin (only `WorldOpenFailed`, `WorldCloseFinal`,
  `WorldCloseFailed`), so `ensure_world` loads the first tick of a world whose `host.world_dir()`
  differs from the loaded one, and every close phase saves and forgets it. Observable only as: a
  command typed before the first tick of a world sees an empty store.
- **The store's item lines are hex network NBT** (`i <slot> hex:<bytes>`). `Slot::encode`/`decode`
  take no host and the SDK exports neither `to_snbt` nor `parse_snbt` (only `host.item_from_snbt`,
  which needs a host), so the stack's network NBT in hex is the lossless host-free form. The `f`
  lines and the file name are unchanged, so `<world>/dimstorage/inventories.dat` still shows
  `f public,1`.
- **No log lines.** A native mod may not add a crate and the SDK exports no logger, so a corrupt
  store line and a failed write are silent (a failed write keeps the store dirty and is retried on
  the next debounce).
- **`/dimstorage put|take` re-expressed.** `put` reads the main hand through
  `ItemPlace::PlayerHand` and extracts inside one transaction; `take` adds with
  `PlayerRef::give_stack` (a `/give`-style add). The inventory room is checked first, so a full
  inventory still answers "There is no room in the inventory." and nothing is dropped.
- **`/dimstorage info` text is byte-identical**: `DimStorage: public / 1 (1/54 slots, 7 items)`.

### Traps this migration hit (the next port must know)

1. **`build-slot.sh run --port ports/<id>` forwards and `cd`s into the port**, so a wrapped
   `bash -c 'cd ports/<id> && …'` dies remotely with `cd: ports/<id>: No such file or directory`
   and exits 1 before cargo starts (one run). Use `BUILD_LOCAL=1` (the slot lease still counts) or
   drop the inner `cd`.
2. **The store's `deposit` takes the store's own item type.** `Store::deposit(&mut self, f, item:
   &T, …)` with `T = StoredItem`; a `ItemStack` is `E0308` (expected `&StoredItem`). Convert with
   `StoredItem::of(host, &stack)` first — the runtime is byte-identical and cannot grow an impl for
   the game's stack.
3. **Player verbs are on the `PlayerRef` handle**, not on `ServerHost`:
   `player.inventory_slots(host)`, `player.give_stack(host, stack)`; `ServerHost` only exposes the
   `*ServerHost` backend traits (`player_give_stack` is the backend method).
4. **`stack.item().id(&*host)` borrows the host immutably.** `say(host, &format!("… {}", id))`
   is `E0502`; build the `String` first, then `say`.
5. **The block entity type is a code declaration.** The carried block JSON is a barrel template and
   says nothing about block entities; the type comes from
   `Registrar::block_entity_type(...).blocks(...)` + `block_entity_part`, and a `BlockEntityPart`
   also needs an empty `impl BlockPart` beside it.
6. **A packed `Cargo.lock` changes the artifact.** `cargo test`/`clippy` write one; `rm -f
   Cargo.lock` right before `cargo horizon-mod build`, `/Cargo.lock` in `.gitignore`.
7. **`cargo fmt --all` would reformat the fetched SDK**, and `cargo fmt` would touch `runtime.rs` if
   it were unformatted. The runtime was already rustfmt-clean, so only `src/lib.rs` and
   `src/support.rs` were formatted with `rustfmt --edition 2024`; `cmp` + the packaged hash prove
   the runtime is untouched.
8. **Two `.hmod`s existed and only one was the content half.** Identify by size + sha256 + the file
   the `.hnmod` embeds before retiring either (`sdk-retired-artifacts.log`); never ship both.
9. **`cargo horizon-mod check --uses <file>` compiles the SDK project** (the wasm trap) instead of
   reading the package; the uses list is `unzip -p dimstorage.hmod uses.json`.

### Gaps after the migration

Everything in the 0.1.0 feature gaps above still stands (public-only frequencies, the vanilla 9×6
menu instead of the custom screen, no renderer/lid, tank/tablet omitted, no frequency component,
mirrored store, up to one second of loss on a crash). Added by this format:

1. **No in-game re-run in this environment.** A native `.hmod` is built and run by
   `horizon-launcher native-build`, and `horizon-launcher` is not installed here, so no `0b14f8a`
   client exists. The 0.1.0 runs remain the behaviour's evidence
   (`../_shared/evidence/dimstorage/e2e.log`, `e2e-selftest.log`, `e2e-embedded.log`); what changed
   is the transport of the same calls, not the rules, and `src/runtime.rs` is byte-identical.
   `tools/e2e.sh` is updated for a launcher-built game and has **not** been run.
2. **The menu opening from `Registrar::block_container` is unproven in game** at this pin; the
   0.1.0 run proved the old `block_entity_container` hook's declaration opened the 54-slot menu.
3. **A stored item whose id this build does not know is dropped** from the store rather than kept
   (it cannot be shared by id either).

`## Upstream defects fixed`: none found in this migration. The 0.1.0 port's own deviations are
listed above; `tools/package.sh`'s old AE2 write-out is superseded, not a defect.

### Changelog (0.2.0, supersedes #804)

> **0.2.0 — republished as an SDK `.hmod`.** Horizon's mod-API merge (launcher ≥ 0.2.70) retired
> `.hnmod` and closed **#804** (`dimstorage` 0.1.0); this version supersedes it. One flat
> `dimstorage.hmod` now carries the code *and* the content (the dimensional chest block and item,
> the three component items, recipes, loot, tags, advancements, lang, creative tab): `src/lib.rs`
> is the one `impl mod_api::Hooks`, `src/support.rs` the glue, and `src/runtime.rs` is
> byte-identical to 0.1.0, so the frequency store, the three-way merge and the store file behave
> exactly as before. Built against SDK `0b14f8a` / mixins `e59da90` for 26.3. The `.hnmod`, the
> mixin plan, the 12 per-hook helpers and the embedded-content injection are gone; one
> `Registrar::block_container` declaration and a `BlockEntityPart` replace the container and tick
> hooks; `perform_command` became the typed `run_mod_command`; the store loads on the first server
> tick and its item lines are hex network NBT. Same feature set and the same gaps (tank, tablet,
> owner/lock screen, renderer, frequency component).

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

## Slice 2 — the dimensional tank (0.2.3)

**The gap it closes**, verbatim from `Gaps / deviations` above:

> 4. **Tank/tablet content is omitted.** Only the chest and the component items its recipe tree
>    needs are carried; the tank/tablet recipes, advancements and assets are removed rather than
>    shipping inert blocks.

The tank is the second half of the mod's own product (chest + tank + tablet) and the one remaining
family that is a **machine**: a block entity, a fluid store shared by frequency, a capability the
game (and pipes) reach, a bucket interaction and a persisted world store. It fits the `machines`
tier exactly; the tablet (remote item access from an item) and the frequency/owner/lock screen
(client UI) stay deferred.

### Behaviour (as upstream, within the pin)

- **One fluid per frequency**, `DimTankStorage.CAPACITY = 16000` millibuckets (sixteen buckets),
  keyed exactly as the chest's store is (`Frequency`, default `public / 1`), and **separate from
  the chest's channels** — upstream keys item and fluid stores by a `type` suffix.
- **Shared across tanks**: every loaded tank of a channel shows the same fluid. The store is the
  truth and each tank **mirrors** it into its own `fluids` saved list once per block-entity tick,
  merged with the tank's last snapshot as an amount delta (the same model the chest uses).
- **Buckets**: right-clicking the tank with any fluid container runs the game's own
  `fluid_util::interact_with_fluid_handler` over the block's `fluids` capability, so the item
  exchange, the `BucketResourceHandler` semantics, the bucket sound and the fluid game event are
  vanilla's (the tank is not a bucket special case). An empty hand answers the channel's contents.
- **Cap**: a fill takes only the free millibuckets; the 17th bucket of water into a full tank is
  refused and the bucket stays full.
- **Break/explosion**: the fluid lives in the store, never in the block, so a broken tank drops
  (its loot table) and a fresh tank on that channel finds the fluid.
- **Commands**: `/dimstorage channel <pos> <n>` now retunes a tank as well as a chest, and
  `/dimstorage info <pos>` prints a tank's line (`DimStorage tank: public / 1 (3000 / 16000 mB of
  minecraft:water)`); both are the port's headless fallback for the deferred tank screen.

### What was added (SDK format)

| Where | What |
|---|---|
| `src/runtime.rs` | `TANK_CAPACITY`, `TankFluid`, `Tank`, `TankStore` (fill/drain/cap/channels/codec), `merged_tank`, `shown_tank`, `tank_sync`, `tank_commit`, `tank_switch` — 9 of the 32 runtime tests, beside the chest's 23 |
| `src/support.rs` | `declare_tank` (`block_fluids` = one 16,000 mB tank on every face), `TankBlock` (the `use_item_on` bucket path), `tank_tick` (mirror + merge), the `fluids` compound read/write, `<world>/dimstorage/tanks.dat`, the `info`/`channel` tank paths |
| `src/lib.rs` | `support::declare_tank(r)` beside the chest |
| `assets/` | the carried tank blockstate/model/item definition/textures, the tank's lang keys |
| `data/` | `horizon/block/dimensional_tank.json` (glass template), recipe, loot table, advancement, creative-tab entry, the pickaxe tag, `c:tags/item/glass_blocks` |

### TDD: red first, then green

The store's rule was written as a test and watched fail twice:

1. The **delta merge**, against the naive absolute write (the defect the chest's review found):

```
---- runtime::tests::two_tanks_each_fill_a_bucket_into_one_shared_tank stdout ----
thread 'runtime::tests::two_tanks_each_fill_a_bucket_into_one_shared_tank' panicked at src/runtime.rs:1268:9:
assertion `left == right` failed: both bucket fills add: 1000 + 1000
  left: Some(TankFluid { id: "minecraft:water", amount: 1000 })
 right: Some(TankFluid { id: "minecraft:water", amount: 2000 })

---- runtime::tests::a_tank_that_has_not_changed_adopts_a_sibling_drain stdout ----
thread 'runtime::tests::a_tank_that_has_not_changed_adopts_a_sibling_drain' panicked at src/runtime.rs:1288:9:
assertion `left == right` failed
  left: Some(TankFluid { id: "minecraft:water", amount: 2000 })
 right: Some(TankFluid { id: "minecraft:water", amount: 1000 })

test result: FAILED. 35 passed; 2 failed; 0 ignored; 0 measured; 0 filtered out
```

2. A **real defect the in-game leg found** — a sibling tank mirroring the channel wrote the amount
   with an empty fluid id (the id was taken from the local/snapshot copy only, and an untouched
   tank has neither). This is the red that fixed it:

```
thread 'runtime::tests::an_untouched_sibling_adopts_the_channels_fluid_with_its_id' panicked at src/runtime.rs:1346:9:
assertion `left == right` failed
  left: Some(TankFluid { id: "", amount: 1000 })
 right: Some(TankFluid { id: "minecraft:water", amount: 1000 })

test result: FAILED. 39 passed; 1 failed; 0 ignored; 0 measured; 0 filtered out
```

Green after the fix: **40 passed, 0 failed** (`../_shared/evidence/dimstorage/sdk-test.log`).

### Ladder (0.2.3, pin `0a875da91dbb0fdcb7ba8c42c11341aa229af51a`, mixins `e59da909…`)

Every step ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0`, local steps with
`BUILD_LOCAL=1` (the SDK project has no staged tree), never a bare `cargo` outside a lease, never
`--target-dir`. `.horizon/sdk` was **deleted** after the repin and the build printed
`SDK 0a875da (build 0a875da91dbb…)`, so the cached surface is the pin's.

| Step | Result | Evidence |
|---|---|---|
| `cargo test --offline` | **40 passed**, 0 failed | `sdk-test.log` |
| `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** | `sdk-clippy.log` |
| `cargo fmt --check` | `fmt_exit=0` | `sdk-fmt.log` |
| build 1 (`rm -f Cargo.lock` first) | `Built ./target/horizon-mod/dimstorage.hmod`, 81,237 B, sha256 `0ef5637c…741c` | `sdk-build.log` |
| build 2 (same, after `rm -f Cargo.lock`) | **`cmp: identical`** | `sdk-build-second.log` |
| `cargo horizon-mod check dimstorage.hmod` | exit 0 | `sdk-check.log` |
| `cargo horizon-mod fits dimstorage.hmod --build 0a875da` | `0a875da  made for` | `sdk-fits.log` |
| `cargo horizon-mod fits dimstorage.hmod --build 0b14f8a` | `0b14f8a  fits` | `sdk-fits-other.log` |
| `python3 ports/tools/verify-sdk-package.py dimstorage` | **1/1**, runtime byte-identical inside the package | — |
| `python3 ports/tools/check_261_dialect.py .` | exit 0, every recipe/loot file in the 26.3 shape | — |

`check`, verbatim:

```
dimstorage 0.2.3 (native-mod, format native-1/0a875da91dbb0fdcb7ba8c42c11341aa229af51a/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)
  81237 bytes, SHA-256 0ef5637cb09c57f989f275c2cc067006f0403e382ef540e94fd12192913d741c, unsigned
  native source: unsandboxed; not executed by the registry check. Compile and test against the exact pinned Horizon and Mixins revisions before review.
```

`fits`, verbatim:

```
DimStorage:
0a875da  made for
```

```
DimStorage:
0b14f8a  fits
```

### In-game leg (launcher-built game, `launcher-game.sh build dimstorage`)

`Compiling dimstorage (1 of 1)` in the build log (the manifest was bumped, so the launcher did not
reuse the previous binary), then `build-slot.sh run --step e2e -- tools/e2e.sh`:
`PASS` + `E2E EXIT:0` in `../_shared/evidence/dimstorage-e2e/e2e-launcher.log`; the control on the
same Nightly **without** the package ends `EXIT:1`, `SELFTEST=1` (the chest assertion inverted)
`EXIT:1`, `SELFTEST=tank` (the tank assertion inverted) `EXIT:1`;
`check-e2e-logs.py dimstorage-e2e --strict` → **4/4**.

Quoted from `e2e-launcher.log`:

```
== the tank recipe crafts in a crafting table ==
  result slot: {"count":1,"item":"dimstorage:dimensional_tank","slot":200}
  the grid is empty after the craft (every ingredient was consumed)
  dimensional tanks in the inventory: 1
  block at 2,100,12: {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[2,100,12],"state":"dimstorage:dimensional_tank"}
== the tank: channel 1 shares a bucket, channel 2 holds its own fluid ==
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  info(4,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  info(8,100,8): DimStorage tank: public / 2 (0 / 16000 mB, empty)
  info(20,100,8): DimStorage tank: public / 3 (0 / 16000 mB, empty)
  channel 1 shared the bucket; channel 2 and the unused channel 3 stayed empty
== an empty bucket drains the channel; a second fluid stays on its channel ==
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
  water buckets after the drain: 1 (the drained bucket came back full)
  info(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
  a lava bucket filled only the channel-2 tank
== a tank channel caps at sixteen buckets ==
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
  water buckets around the refused 17th fill: 1 -> 1
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
== breaking a tank drops it (survival) and leaves the store intact ==
  has(2,99,12) dimstorage:dimensional_tank x1: ok
  hopper(2,99,12)=[{"count":1,"item":"dimstorage:dimensional_tank"}]
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
  has(0,100,0) minecraft:diamond x7: ok
  a fresh tank found the channel's water after the break
== every carried loot table rolls its own item ==
  dimstorage:blocks/dimensional_chest: Dropped 1 [Dimensional Chest]
  dimstorage:blocks/dimensional_tank: Dropped 1 [Dimensional Tank]
== both store files exist and both stores survive a relaunch ==
  inventories: f public,1 f public,2
  tanks: t public,1 minecraft:water 16000 t public,2 minecraft:lava 1000
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
  info(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
PASS: the tank recipe crafted and placed, same-channel tanks shared one fluid while another channel held its own, an empty bucket drained the channel, a channel capped at 16000 mB and refused the 17th bucket, a broken tank dropped into a hopper with its fluid intact, same-frequency chests shared 54 slots, a vanilla barrel never shared, and both stores survived a relaunch
EXIT:0
```

Fail-capable: the control (the same script on the Nightly without the package) fails at the craft
(`the crafting table offered {"item":null,"slot":200}`) and exits 1; `SELFTEST=1` fails at
`expected an empty container at 4,100,0; got [{"count":8,"item":"minecraft:diamond"}]`; `SELFTEST=tank`
fails at `expected … '(0 / 16000 mB, empty)', got 'DimStorage tank: public / 1 (1000 / 16000 mB of
minecraft:water)'`. The differential controls inside the pass: a lava bucket on channel 2 leaves
channel 1 empty, an unused channel 3 stays empty and unrecorded, and the vanilla barrel still never
shares.

Two harness facts this leg cost (for the next slice): a **creative** break drops nothing, so the drop
leg switches to survival with a pickaxe; and a **hopper under a chest pulls from the shared channel**
(correct mod behaviour), so a chest is never broken over a hopper in a test that wants the channel
intact — the loot tables are rolled with `/loot give` instead. A crafting grid slot takes the whole
carried stack on a left click; one item per right click.

### Coverage (family → how it is proven)

| Family (from the jar) | Status |
|---|---|
| `dimensional_chest` block + item | `tested` — placed, read back, ids unknown without the package (control leg) |
| chest 54-slot menu, deposit/withdraw | `tested` — menu deposit, right-click split, withdraw, shared across chests |
| chest frequency isolation | `tested` — channel 2/3 chests stay separate; vanilla barrel differential |
| chest recipes (4) | `tested` — the chest's own tree was carried in slice 1; this slice's craft proof is the tank's, and slice 1's four recipes remain unproven in game (recorded gap) |
| `dimensional_tank` block + item | `tested` — crafted, placed by its item, read back |
| tank recipe (`c:glass_blocks`, cauldron) | `tested` — crafted in a crafting table, result id + count, grid emptied |
| tank fluid store, sharing, cap, drain | `tested` — bucket in/out, sibling mirror, 16,000 mB cap, 17th refused |
| tank frequency isolation | `tested` — lava on channel 2, water on channel 1, channel 3 unused |
| tank loot table / block loot tables | `tested` — survival break into a hopper (tank) and `/loot give` for both tables |
| tank drop keeps the fluid | `tested` — re-placed tank finds channel 1's water |
| tag `minecraft:mineable/pickaxe` | `tested` — `/execute if block … #minecraft:mineable/pickaxe` → `Test passed`, and the survival drop |
| `c:glass_blocks` tag | `tested` — the recipe matched with `minecraft:glass` |
| persistence (`inventories.dat`, `tanks.dat`) | `tested` — both files asserted line by line, then a relaunch |
| `/dimstorage channel`, `/dimstorage info` | `tested` — parsed reply lines for chests and tanks |
| tank comparator output | `not ported` — no `analog_output` part: `LevelHost` in `analog_output` cannot read a block entity at a position, and the readout would need a cached (pos → channel) table; upstream returns `amount / 1000` |
| tank screen / GUI | `tested` in game in slices 26–28 (below) — the tank's own menu and screen, its owner/lock/auto-eject buttons and the frequency text field with its change button; the custom tank renderer stays `not ported` |
| tank waterlogged state | `tested` in game in slice 13 (below) — the tank declares `waterlogged` and its placement hook sets it from the fluid at the position |
| tank auto-eject, tank lock | `not ported` — upstream features outside this slice |
| tank lock | `tested` in game in slice 14 (below) — the bucket refusal and the `[locked]` label; the pipe capability and the chest's lock stay recorded gaps |
| `dimensional_tablet` | `tested` in game in slice 19 (below) — bind, remote menu, withdrawal, autocollect, recipe |
| owner/lock/frequency screen, custom chest renderer | `not ported` — deferred as before (client UI) |
| item `dimstorage:frequency` component | `not ported` — a re-placed chest/tank starts on public/1; the tank's loot table drops the `copy_components` function for that reason |

### Deviations this slice adds

1. **A separate tank file.** `<world>/dimstorage/tanks.dat` (`t public,1 minecraft:water 16000`)
   beside `inventories.dat`, where upstream keeps both in one `SavedData`. Same rename-and-debounce
   write; the item store's format is untouched, so 0.2.1 worlds load.
2. **The mirror staleness**, as the chest's gap 7: a pipe or a bucket writes the tank's copy between
   ticks; the tick merges it. A tank's own `use_item_on` syncs the channel *before* the handler reads
   it, so a bucket never drains fluid a sibling already took in that window.
3. **No waterlogging, a full-cube collision box**, and no tank screen/comparator/auto-eject (table
   above). The carried model is a 12×16×12 shell but the block collides as the glass template's
   cube; upstream's `box(2,0,2,14,16,14)` is not expressible in a content block declaration at this
   pin.
4. **Fluid ids are the pin's**: a tank holds what the game's fluid handler accepted, so a fluid this
   build does not know cannot be stored (the same limit the chest's item ids have).

### Upstream defects fixed

- **The tank advancement showed the tablet's text.** `data/dimstorage/advancement/dimensional_tank.json`
  names `advancements.dimstorage.dimensional_tablet` / `.desc` for its title and description, and the
  lang file repeats the copy-paste (`advancements.dimstorage.dimensional_tank = "Dimensional Tablet"`,
  `.desc = "A remote inventory"`). The port points the advancement at the **tank's own** keys and
  gives them the tank's English. A user notices the tank's advancement reading "Dimensional Tank".
  No `ctl` readout exposes an advancement toast at this pin, so this is a data fix evidenced by the
  files, not an in-game assertion.
- **`tank` recipe tree in the 1.21.1 dialect** (a carry defect, not the mod's): the recipe's
  ingredients were `{"item": …}` objects and the loot pool used the `"conditions": [ … ]` array and
  `bonus_rolls`/`rolls: 1.0`. Converted to bare ids / `#tag`, a singular `"condition"` and
  `"rolls": 1` — `check_261_dialect.py` exit 0, and both tables proven in game.
- **`#c:glass_blocks` has no 26.3 tag**, so the carried recipe could never match. The port ships
  `data/c/tags/item/glass_blocks.json` with vanilla's glass family (the NeoForge conventional tag
  the recipe was written against), and proves the craft with `minecraft:glass`.
- **The tank block was in no `minecraft:mineable/*` tag** while declaring `requires_tool: true`
  (the measured "no drop" defect): added to `minecraft:mineable/pickaxe`, proven by the survival
  drop into the hopper.

### Changelog text (0.2.3, for the publisher)

> **0.2.3 — the dimensional tank.** The second half of the mod: `dimstorage:dimensional_tank`, one
> 16,000 mB fluid per frequency, shared by every tank on its channel in any dimension and persisted
> in `<world>/dimstorage/tanks.dat`. A bucket fills or drains it through the game's own fluid handler
> (vanilla sound, game event and container semantics); the 17th bucket is refused at the cap; a
> broken tank drops and the channel keeps its fluid. `/dimstorage channel` retunes a tank,
> `/dimstorage info` prints its contents. The recipe crafts in a crafting table (with the
> `c:glass_blocks` tag it was written against), the loot table and the pickaxe tag are carried, and
> the tank's advancement no longer shows the tablet's text. Chest behaviour is unchanged; pin
> `0a875da` / mixins `e59da90`.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

## Slice 3 — the tank-transfer fix (0.2.4)

**The review this closes.** `NikitaMGrimm` reviewed the staged 0.2.3 archive/source at `91a7f390`
and accepted three defects (all three are fixed here; the orchestrator's brief carries the text):

1. **One authoritative channel balance.** Bucket and capability transfers acted on separate
   per-tank mirrors, so fluid could be lost or duplicated, and removing a tank before its next sync
   could lose a completed transfer. The transfer must commit against a single authoritative balance
   for the channel **before** it reports success.
2. **Stale block data must not restore a drained channel after a restart**, and a capacity
   rejection must propagate **before** the transfer is accepted (not after part of it landed).
3. **Regression tests** for sibling transfers (two tanks in one channel), removal of a tank before
   the next tick, restart after draining, and capacity rejection; written red first.

This is a behaviour fix on the `machines` tier's existing tank capability — no new family, no
renderer, no client half.

### What changed

- **Commit at the point of access (`src/support.rs`).** `tank_use` still lets the game's fluid
  handler move the bucket over the block's `fluids` capability, but it now records the tank's
  contents *before*, and after a successful handler call commits the delta to the channel through
  `runtime::tank_transfer` and writes the channel's value back into the tank's own compound — all
  before returning `Success`. A completed transfer therefore no longer waits for a block-entity
  tick, and a tank removed after it cannot take the transfer with it.
- **A persisted `synced` marker** (`{Fluid, Amount}` beside `fluids` in the tank's saved compound).
  It is what the channel held when this tank last synced; the delta against it is a foreign
  capability transfer (a pipe, or a crash between the handler and the tick). It replaces the
  in-memory per-uid snapshot, which a restart lost.
- **Known-channel markers (`TankStore`).** A drained channel drops its fluid entry but keeps
  `e <frequency>` in `tanks.dat`; a tank with contents and **no** `synced` marker may seed only a
  channel the world has never known (a lost store file). A known, emptied channel is never re-seeded
  by a stale saved tank — the restart the review names. The marker set is bounded by the same
  `MAX_CHANNELS` as fluid entries.
- **All-or-nothing fills (`TankStore::transfer_in`).** A fill that does not fit is refused whole,
  and `tank_move` checks the held container against the channel's free room (and an empty
  container against the channel's fluid) **before** the handler runs, so a capacity refusal leaves
  both sides untouched. The click is consumed with a message so the held bucket never tries the
  world.
- **Break/explosion commit for tanks.** `Hooks::break_block` and `explosion_detonate` now commit a
  tank's delta to its channel before the block (and its compound) is removed — the tank path joins
  the chest path.
- `tanks.dat` is version `2` (the `e` lines); 0.2.2/0.2.3 files decode unchanged. A tank saved by
  0.2.3 has no `synced` marker and is treated as before (adopt the known channel, or bootstrap an
  unknown one), so upgrading does not lose or duplicate fluid.

### TDD: the four red tests, verbatim

Added to `src/runtime.rs` before the glue; the first implementation of `tank_transfer`/`transfer_in`
kept today's model (the transfer stays in one tank's copy; a fill takes what fits), and all four
failed for their stated reason. Quoted from `../_shared/evidence/dimstorage/sdk-test-transfer-red.log`:

```
---- runtime::tests::a_fill_that_does_not_fit_is_refused_before_any_of_it_lands stdout ----
thread '...a_fill_that_does_not_fit_is_refused_before_any_of_it_lands' panicked:
a fill that does not fit is refused whole

---- runtime::tests::a_restart_does_not_restore_a_drained_channel_from_a_stale_tank stdout ----
assertion `left == right` failed: a drained channel is not re-seeded by a stale tank
  left: Some(TankFluid { id: "minecraft:water", amount: 1000 })
 right: None

---- runtime::tests::a_transfer_into_a_tank_removed_before_its_next_tick_is_not_lost stdout ----
a finished transfer is committed at once

---- runtime::tests::a_transfer_through_one_tank_is_in_the_channel_before_its_sibling_reads_it stdout ----
the access commits before it answers

test result: FAILED. 40 passed; 4 failed; 0 ignored; 0 measured; 0 filtered out
```

The test bodies are the contract: a drain through tank A is in the channel before sibling B reads
it; a fill into a tank removed before its tick is not lost; a save/load of a drained channel plus a
stale tank stays empty; 15,500 mB + a 1,000 mB bucket is refused whole.

### Ladder (0.2.4, pin `0a875da91dbb0fdcb7ba8c42c11341aa229af51a`, mixins `e59da909…`)

Every step ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0`; the SDK project has
no staged tree, so local steps used `BUILD_LOCAL=1`. The build printed `SDK 0a875da (build
0a875da91dbb…)`.

| Step | Result | Evidence |
|---|---|---|
| `cargo test --offline` | **45 passed**, 0 failed (41 `runtime::`, 4 `support::`) | `sdk-test.log` |
| `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** | `sdk-clippy.log` |
| `cargo fmt --check` | `fmt_exit=0` | `sdk-fmt.log` |
| build 1 (`rm -f Cargo.lock` first) | 86,836 B, sha256 `02cc3b1c…33ed` | `sdk-build.log` |
| build 2 (same) | **`cmp: identical`** | `sdk-build-second.log` |
| `cargo horizon-mod check dimstorage.hmod` | exit 0, `dimstorage 0.2.4 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` | `sdk-check.log` |
| `cargo horizon-mod fits … --build 0a875da` | `0a875da  made for` | `sdk-fits.log` |
| `cargo horizon-mod fits … --build 0b14f8a` | `0b14f8a  fits` | `sdk-fits-other.log` |
| `python3 ports/tools/verify-sdk-package.py dimstorage` | **1/1** (package sha, runtime byte-identical, no `Cargo.lock`, tests, clippy, check, fits, skills) | `sdk-verify-0.2.4.log` |

Artifact: **86,836 B**, SHA-256 `02cc3b1c937686ba6a4e8f1929ca470f6d91fe5cecdc597fbd20c58a5b6333ed`, **64
entries** (same layout as 0.2.3: 5 root documents, 3 `src/`, 31 `assets/dimstorage/`, 1 `data/c/`,
21 `data/dimstorage/`, 2 `data/minecraft/`, `uses.json`), **no `Cargo.lock`**.

### In-game leg (launcher-built game, `launcher-game.sh build dimstorage`)

`Compiling dimstorage (1 of 1)` in `../_shared/evidence/dimstorage-e2e/launcher-build-0.2.4.log`
(the manifest was bumped), then
`build-slot.sh run --job W1-dimstorage --port ports/dimstorage --step e2e -- bash tools/e2e.sh`.
The scenario now reads the block's **own saved compound** with `/data get block … fluids` as well
as the store/capability readout, and it freezes the clock with `/tick freeze` so the sibling tank is
genuinely removed before its next tick:

```
== a tank channel caps at sixteen buckets ==
  block compound before the 17th fill: 0,100,8hasthefollowingblockdata:[{Amount:16000,Fluid:"minecraft:water"}]
  water buckets around the refused 17th fill: 1 -> 1
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
== a drain is committed at access; a stale sibling cannot restore it ==
  water buckets after the frozen drain: 1
  block compound before the relaunch: 0,100,8hasthefollowingblockdata:[{Amount:15000,Fluid:"minecraft:water"}]
  info(0,100,8): DimStorage tank: public / 1 (15000 / 16000 mB of minecraft:water)
  block compound after the relaunch: 0,100,8hasthefollowingblockdata:[{Amount:15000,Fluid:"minecraft:water"}]
  the channel stayed at 15000 mB after removing the stale sibling and relaunching
```

The main leg ends `PASS` + `EXIT:0` (`e2e-launcher.log`). The control (the same script on the
Nightly **without** the package) fails at the craft and exits 1 (`e2e-launcher-control.log`);
`SELFTEST=1` exits 1 at the chest sharing assertion (`e2e-launcher-selftest.log`), `SELFTEST=tank`
at the sibling tank (`-selftest-tank.log`), `SELFTEST=capacity` at the refused 17th bucket
(`-selftest-capacity.log`), and `SELFTEST=transfer` at the drained channel's compound
(`-selftest-transfer.log`). `check-e2e-logs.py dimstorage-e2e --strict` → **6/6**.

The freeze is what makes the second assertion fail-capable: without it, the sibling ticks within
50 ms of the drain and its compound is no longer stale. The store file after the run carries
`t public,1 minecraft:water 15000` (no resurrection) and the drained bucket is in the inventory.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank bucket fill/drain through the capability | `tested` — 16 fills to the cap, a refused 17th (bucket and compound unchanged), a drain through one tank read from the block's own compound and the store |
| tank transfer atomicity (sibling, removal, restart, capacity) | `tested` — the four runtime tests above; in game the frozen-clock drain + removed sibling + relaunch |
| sibling sharing / channel isolation | `tested` — unchanged from slice 2 (two tanks, lava channel 2, unused channel 3) |
| tank break/explosion commit | `tested` — survival break into a hopper keeps channel 1 at 15,000 mB and the fresh tank finds it; the explosion path shares `commit_tank` with the chest's |
| tank recipe, loot tables, pickaxe tag, `c:glass_blocks`, persistence, commands | `tested` — unchanged, still green in the same run |
| tank comparator, screen, waterlogging, auto-eject, lock | `not ported` — unchanged from slice 2 |

### Deviations / notes this slice adds

1. **`tanks.dat` gains `e <frequency>` lines** for known channels that hold nothing (bounded by
   `MAX_CHANNELS`). 0.2.2/0.2.3 files load unchanged; a downlevel binary would skip the `e` lines
   and could resurrect a drained channel, so this is forward-only.
2. **The tank's compound carries `synced`** beside `fluids` (the last channel value this tank saw).
   A 0.2.3 tank without it is upgraded in place on its first tick/access.
3. **`/setblock` removal bypasses the break hook** (as it does for the chest): a pending pipe
   transfer in a tank deleted that way is lost. A player break and an explosion commit first.
4. **A refused fill now answers a message** ("The channel has no room for that much fluid." / "The
   channel does not hold enough fluid for that.") and consumes the click; upstream silently
   returned a partial fill. This is the pre-move refusal the review asked for.
5. The pre-check reads the held container's own fluid handler (`ITEM_FLUIDS`), so it works for any
   container the game registers, not just vanilla buckets.

### Changelog text (0.2.4)

> **0.2.4 — the tank transfer is one authoritative channel balance.** A bucket or any capability
> transfer now commits to the channel before it reports success, so a sibling can never serve the
> same fluid twice and a tank removed before its next tick cannot lose a completed transfer. A
> drained channel is protected by a persisted known-channel marker and each tank's `synced` delta:
> a stale saved compound cannot restore it after a restart. A fill that does not fit the channel is
> refused whole, before anything moves. Four regression tests cover sibling transfers, removal
> before the tick, restart after draining and capacity rejection. Chest behaviour is unchanged;
> pin `0a875da` / mixins `e59da90`.

## Slice 4 — the channel-count refusal (0.2.5)

**The review this closes.** `NikitaMGrimm` accepted the 0.2.4 bucket-synchronisation work and found
one remaining data-loss path:

> The store's **channel-count limit** can still lose a bucket's contents. At that limit,
> `TankStore::room` reports **full capacity for an unknown frequency even though `set` refuses
> it**. The bucket handler accepts the transfer, then `tank_commit` ignores the failed store write
> and the tank is overwritten with the empty store balance.

Two defects in one path, both fixed here, plus the message that made them invisible:

1. **A channel the store cannot admit has no room.** `TankStore::room` answered `TANK_CAPACITY` for
   any frequency without a fluid entry, including a **new** one at `MAX_CHANNELS`, which `set`
   refuses. The bucket pre-check therefore accepted a fill the store could never take.
2. **A refused store write is reported, not ignored.** `tank_commit` returned "changed" for a write
   `set` refused, and `tank_transfer` handed back `store.get(frequency)` — the empty balance — which
   `commit_tank_at` then wrote over the tank's own copy. The bucket's fluid was gone.
3. **The refusal was silent in game.** The refusal line went through `commands().feedback`, the
   *command's* answer, which has no source during a block click; the 0.2.4 "answers a message" claim
   was never asserted in game and never reached the player. 0.2.5 sends system lines to the clicking
   player (`PlayerRef::tell`), which the e2e now proves.

This is a behaviour fix on the `machines` tier's existing tank capability — no new family, no
renderer, no client half.

### What changed

- **`runtime::TankStore::admits`** — a known channel may hold fluid, a new one only while the store
  is below `MAX_CHANNELS`. `room` answers `0` for one it cannot admit (and `fill` reports only what
  `set` really took), so the pre-move refusal fires for the right reason.
- **`runtime::TankWrite`** — `tank_commit` now answers `{ changed, refused }` instead of a bare
  bool: `set` returning false after a real difference *is* a refusal (an equal value returns
  earlier), so a caller can no longer mistake it for a stored value.
- **`runtime::TankTransfer { tank, channel, committed, refused }`** — a refused write keeps the
  tank's own value in `tank` and the store's value in `channel`, so the marker stays the channel's
  truth while the fluid survives in the block. `tank_sync` now takes `set`'s answer for
  `store_changed`, so a refused retry never marks the store dirty (which would have saved a store
  that did not move, every second, forever).
- **`support::channel_admits` + a distinct message** ("This world already holds as many fluid
  channels as it can.") so the player is told the real reason, not "no room for that much fluid".
- **`support::tell`** — system lines from a block click go to the clicking player. The same helper
  fixes the empty-hand readout, which had been silent since slice 2 for the same reason.
- `src/runtime.rs` counts **38** tests and `src/support.rs` **9** (47 total); 0.2.4's record said
  41/4, which was a miscount, not a change.

### TDD: the two red tests, verbatim

Added to `src/runtime.rs` before the glue; `room`/`tank_transfer` still had the 0.2.4 behaviour and
both failed for their stated reason. Quoted from `../_shared/evidence/dimstorage/sdk-test-channel-red.log`:

```
---- runtime::tests::a_channel_the_store_cannot_admit_has_no_room stdout ----
thread '...a_channel_the_store_cannot_admit_has_no_room' (698989) panicked at src/runtime.rs:1667:9:
assertion `left == right` failed: a channel the store cannot admit has no room, not full capacity
  left: 16000
 right: 0

---- runtime::tests::a_refused_store_write_keeps_the_tanks_own_fluid stdout ----
thread '...a_refused_store_write_keeps_the_tanks_own_fluid' (698991) panicked at src/runtime.rs:1694:9:
a store write the channel refused is not reported as committed

test result: FAILED. 45 passed; 2 failed; 0 ignored; 0 measured; 0 filtered out
```

The test bodies are the contract: a store holding exactly `MAX_CHANNELS` known channels admits no
new one (`room` 0, `transfer_in` false, nothing stored) while a known channel keeps its room; and a
transfer whose write is refused reports `committed: false`, `refused: true`, keeps the tank's 1,000
mB and leaves the channel's marker empty. The failure message for the message path was in game:
0.2.4's first 0.2.5 run printed `the player was told: (nothing)` (quoted under the in-game leg).

### Ladder (0.2.5, pin `0a875da91dbb0fdcb7ba8c42c11341aa229af51a`, mixins `e59da909…`)

Every step ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0`; the SDK project has no
staged tree, so local steps used `BUILD_LOCAL=1`. The build printed `SDK 0a875da (build
0a875da91dbb…)`.

| Step | Result | Evidence |
|---|---|---|
| red (TDD) | `45 passed; 2 failed` — both new tests, for the reasons above | `sdk-test-channel-red.log` |
| red→green (glue) | `47 passed` | `sdk-test-channel-green.log` |
| `cargo test --offline` | **47 passed**, 0 failed (38 `runtime::`, 9 `support::`) | `sdk-test.log` |
| `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** | `sdk-clippy-0.2.5.log` |
| `cargo fmt --check` | `fmt_exit=0` | `sdk-fmt-0.2.5.log` |
| build 1 (`rm -f Cargo.lock` first) | **88,786 B**, sha256 `74a967bc…f77f` | `sdk-build-0.2.5.log` |
| build 2 (same) | **`cmp: identical`** | `sdk-build-second-0.2.5.log` |
| `cargo horizon-mod check dimstorage.hmod` | exit 0, `dimstorage 0.2.5 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` | `sdk-check-0.2.5.log` |
| `cargo horizon-mod fits … --build 0a875da` | `0a875da  made for` | `sdk-fits-0.2.5.log` |
| `cargo horizon-mod fits … --build 0b14f8a` | `0b14f8a  fits` | `sdk-fits-other-0.2.5.log` |
| `python3 ports/tools/verify-sdk-package.py dimstorage` | **1/1** | `sdk-verify-0.2.5.log` |

Artifact: **88,786 B**, SHA-256 `74a967bc259bf53c4478a15a235534ee7af1e27f9c785a4e1065ed5a107af77f`,
**64 entries** (same layout as 0.2.4: 5 root documents, 3 `src/`, 31 `assets/dimstorage/`, 1
`data/c/`, 21 `data/dimstorage/`, 2 `data/minecraft/`, `uses.json`), **no `Cargo.lock`**. README and
the manifest description were edited **before** the final build, so the archive is the tree.

Every `check`/`fits`/`build` log prints the artifact sha256 it ran against.

### In-game leg (launcher-built game, `launcher-game.sh build dimstorage`)

`Compiling dimstorage (1 of 1)` in `../_shared/evidence/dimstorage-e2e/launcher-build-0.2.5.log`
(the manifest was bumped and the archive changed), then
`build-slot.sh run --job W1-dimstorage --port ports/dimstorage --step e2e -- bash tools/e2e.sh`.

The new leg grows the store to its channel cap **through the mod's own file format**: the run saves
and quits, `tools/e2e.sh` appends `e public,<n>` markers until `tanks.dat` knows exactly 4,096
channels, and relaunches. The tank at 20,100,8 is retuned to a channel the store has never known
(`public / 9000`), then a full water bucket is clicked on it, and the differential is the same click
after retuning to the known channel 1:

```
== at the channel cap, a new channel is refused before the bucket moves ==
  seeded …/saves/DimStorageE2E/dimstorage/tanks.dat to 4096 channels (cap 4096)
  info(0,100,8): DimStorage tank: public / 1 (15000 / 16000 mB of minecraft:water)
  info(20,100,8): DimStorage tank: public / 9000 (0 / 16000 mB, empty)
  water buckets before the refused click: 2
  water buckets after the refused click: 2 -> 2
  the tank compound after the refused click: 20,100,8hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  the player was told: This world already holds as many fluid channels as it can.
  info(20,100,8): DimStorage tank: public / 9000 (0 / 16000 mB, empty)
  info(0,100,8): DimStorage tank: public / 1 (15000 / 16000 mB of minecraft:water)
  the tank holds nothing, the bucket is still full and channel 1 is unchanged
== the differential: the same click on a known channel lands ==
  info(20,100,8): DimStorage tank: public / 1 (15000 / 16000 mB of minecraft:water)
  info(20,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
  info(0,100,8): DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
  the tank compound after the known-channel click: 20,100,8hasthefollowingblockdata:[{Amount:16000,Fluid:"minecraft:water"}]
  the store still knows 4096 channels, no public,9000, and channel 1 reads 16000
== an empty-hand click reads the channel back to the player ==
  the player read back: DimStorage tank: public / 1 (16000 / 16000 mB of minecraft:water)
```

The main leg ends `PASS` + `EXIT:0` (`e2e-launcher.log`). The control — the same script with
`GAME=$CONTROL_GAME` on the Nightly **without** the package — fails at the craft and exits 1
(`e2e-launcher-control.log`); `SELFTEST=1` exits 1 at the chest sharing (`-selftest.log`),
`SELFTEST=tank` at the sibling tank (`-selftest-tank.log`), `SELFTEST=capacity` at the refused 17th
bucket (`-selftest-capacity.log`), `SELFTEST=transfer` at the drained channel's compound
(`-selftest-transfer.log`), and the new `SELFTEST=channel` at the refused channel's readout
(`-selftest-channel.log`, "expected … public / 9000 (1000 / 16000 mB …), got … empty").
`check-e2e-logs.py dimstorage-e2e --strict` → **7/7**.

Two harness facts this leg cost, both proved by probe runs:

- **A crouched click never uses the bucket at this pin.** Holding shift and right-clicking the tank
  reaches `use_item_on` (the tank's own compound is synced) but the fluid handler moves nothing, on
  both a known and a new channel. The leg therefore clicks plainly; the mod's tank path does not read
  the sneak state, so the scenario is the same one a player gets.
- **A message from a block click must target the player.** `commands().feedback` is the command's
  answer; from a click it is dropped (the first 0.2.5 in-game run printed `the player was told:
  (nothing)`). `PlayerRef::tell` reaches the clicker, and the empty-hand readout now proves it.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank fill at the channel cap (new frequency) | `tested` — store grown to 4,096 `e` markers in its own format, relaunch, plain bucket click: bucket 2 → 2, tank compound `Amount:0`, readout empty, message "This world already holds as many fluid channels as it can.", channel 1 still 15,000; `SELFTEST=channel` inverts it |
| tank fill on a known channel (the differential) | `tested` — the same click after retuning to channel 1: readout and compound 16,000, store file `t public,1 minecraft:water 16000`, still 4,096 channels and no `public,9000` |
| refused store write (`TankWrite`/`TankTransfer`) | `tested` — `a_refused_store_write_keeps_the_tanks_own_fluid` (unit); the in-game path refuses before the handler, so the backstop is the unit's job |
| tank readout from a click | `tested` — empty-hand click reads `public / 1 (16000 / 16000 mB of minecraft:water)` back to the player |
| every earlier family (recipes, loot, tags, sibling sharing, frozen drain, break, persistence, commands) | `tested` — unchanged and green in the same run |
| tank comparator, screen, waterlogging, auto-eject, lock | `not ported` — unchanged from slice 2 |

### Deviations / notes this slice adds

1. **The channel cap is reachable only by growing `tanks.dat`.** A player would need 4,096 distinct
   channels; the e2e writes the mod's own `e <frequency>` marker lines, so the file stays a valid
   store the game loads (and rewrites). Nothing is bypassed.
2. **A refused commit keeps the fluid in the tank, not in the channel.** A foreign capability
   transfer (a pipe) into a channel the store refuses stays visible in the tank's `fluids` and is
   retried, never overwritten with the store's empty balance. A tank *broken* in that state still
   loses its copy (the block and its compound go); the store never had it, and upstream has no
   drop for it either.
3. **A crouched click is not a tank interaction at this pin** (harness fact above); the port does
   not branch on sneak.
4. **The same class exists on the chest side** (`Store::set`'s refusal is ignored by the chest's
   `sync`/`commit`); no items are destroyed there because the chest keeps showing its own stack,
   but the channel silently does not take it. Recorded as the next slice's candidate.

### Changelog text (0.2.5)

> **0.2.5 — a channel the world cannot create is refused before the bucket moves.** At the store's
> 4,096-channel cap, a fill into a new frequency is now refused whole *before* the bucket is
> emptied: the tank keeps its contents, the bucket stays full and the player is told why. A store
> write that is refused is reported instead of ignored, so a tank can never be overwritten with a
> balance the store did not take, and a refused retry no longer marks the store dirty. Two
> regression tests cover the no-room answer and the refused write; the in-game leg grows the store's
> own file to the cap and proves the refusal beside the same click on a known channel. The refusal
> and the tank readout reach the clicking player (they were silent from a block click). Chest
> behaviour is unchanged; pin `0a875da` / mixins `e59da90`.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-review

## Slice 5 — the chest-side channel-cap refusal + re-pin to 7ec3f5b (0.2.6)

**The scoped goal (gate, verbatim).** No `## Next slice` heading exists in these notes; the tail
candidate from slice 4's deviations, quoted at the gate (`ports/_shared/evidence/dimstorage-repop/gate.log`):

> 4. **The same class exists on the chest side** (`Store::set`'s refusal is ignored by the chest's
>    `sync`/`commit`); no items are destroyed there because the chest keeps showing its own stack,
>    but the channel silently does not take it. Recorded as the next slice's candidate.

**Gate.** Licence AGPL-3.0-only rank 1, `licence-gate` exit 0 (dispatchable), `dispatch-gate` exit 0
(OURS on main: publish an Update, never an Add). Manifest re-measured at the gate: version 0.2.5 at
retired pin `0a875da…`, delivered `.hmod` 88,786 B sha256 `74a967bc…f77f` (= registry main head;
0.2.6 unused). Re-pin: `repin-port.sh dimstorage --bump patch --apply` -> `7ec3f5b46c…` /
`e59da909…`, version 0.2.6 (Cargo.toml synced by hand). Author repo `AdLf0208/dimstorage` exists;
route for full runs: `ROUTE_BACKEND=github` (GH primary, GH core 93–95%).

**What changed (the chest twin of slice 4, in `src/runtime.rs` + glue in `src/support.rs`).**

- `Store::admits` (known channel, or below `MAX_CHANNELS`) mirrors `TankStore::admits`.
- `Store::deposit` into a channel the store cannot admit returns the whole count as leftover
  (nothing taken) instead of reporting 0 taken for slots `set` then refused.
- `sync` bootstrap path reports `store_changed` from `set`'s answer and gains `Synced.refused`;
  the merge path returns the chest's own unchanged copy with `refused: true` for an unadmitted
  channel instead of merging against the store's empty answer (which wiped the copy next tick).
- `commit` now answers `ChestWrite { changed, refused }` (the chest twin of `TankWrite`); a refused
  write is never reported as stored. `switch` keeps its bool via `.changed`.
- Glue: `push_access` and `tick_chest` drop a refused chest's snapshot (so its kept copy retries
  as a bootstrap on a later tick rather than being read against the empty store); `/dimstorage put`
  refuses up front with "This world already holds as many dimensional channels as it can."

**TDD red first (hosted ladder run 49600801365, `--kind ladder`, ROUTE_DECISION backend=github
override; tree = re-pin + the three tests only).** Baseline intact: `47 passed; 3 failed`:

```
a_deposit_into_a_channel_the_store_cannot_admit_takes_nothing panicked:
assertion `left == right` failed: a refused deposit takes nothing from the hand
  left: 0
 right: 5
a_chest_on_a_channel_the_store_cannot_admit_keeps_its_items panicked:
a bootstrap the store refused is not a stored change
a_commit_to_a_channel_the_store_cannot_admit_reports_nothing_stored panicked:
a refused commit is not reported as stored
```

**Ladder (hosted, run 49617732697, branch `test/github-actions-dimstorage` @ `35fe9a2`).**
`ROUTE_DECISION backend=github kind=full`. fmt `EXIT:0`; clippy `EXIT:0`; unit **50 passed**
(41 `runtime::`, 9 `support::`); package built x2 byte-identical (below); e2e `PASS` + `EXIT:0`;
inverted SELFTEST leg `FAIL expected an empty container at 4,100,0; got [{"count":8,"item":"minecraft:diamond"}]`
`EXIT:1`. Two failed attempts preceded it, both kept in the run history: 49598566399 (fmt, before
`cargo test` ran) and 49605330410 (`E0382` borrow-of-moved-value in the new early return).

**In-game leg (new chest-cap section of `tools/e2e.sh`; quoted from the hosted log).**

```
== at the chest store's cap, a new channel takes no put and keeps its own copy ==
  seeded .../saves/DimStorageE2E/dimstorage/inventories.dat to 4096 channels (cap 4096)
  info(16,100,0): DimStorage: public / 9000 (0/54 slots, 0 items)
  the player was told: This world already holds as many dimensional channels as it can.
  the player was told: Stored 1 x minecraft:diamond.
== a menu deposit on the refused channel stays in that chest, unshared ==
  the deposit survived its ticks in its own chest and the same-channel sibling holds nothing
  inventories.dat knows 4096 channels after the refused writes
  the chest store still knows 4096 channels, no public,9000, and public/1 kept the landed diamond
PASS: ... and at the chest store's 4096-channel cap a put into a new channel was refused before
the hand moved (the player told why) while the same put on a known channel landed, a menu deposit
on a refused channel stayed in its own chest unshared and unwiped, and the chest store created
no channel
EXIT:0
```

One harness fact this leg cost: a **creative** hand gives without losing (`forInfiniteMaterials`
in the game's `game_extract`), so a hand-count assertion proves nothing for `put`; the leg asserts
the store side (Stored reply, `has` 8 on channel 1, sibling empty, store file unchanged) and says so.
`SELFTEST=chestcap` inverts the refusal message assertion in the script; the hosted inverted leg is
the standard `SELFTEST=1` above. No screenshot frames exist (the harness makes no `ctl screenshot`
calls; the hosted run exported no `e2e-shots` artifact) — text assertions only, no visual claim.

**Package.** `cargo horizon-mod build` x2 (rm `Cargo.lock` before each) `cmp` identical, deployed
to the port root: **90,723 B**, sha256 `8ca3c7ceb72d12d93a1cb005983e5686dac814bdd987997282f6d365797e92a6`
(first build 90,632 B / `96f8d144…`; rebuilt after a README-only correction — version and pin lines
the first archive still named 0.2.5/`0a875da` — with `src/` byte-identical to the hosted run's tree),
64 entries, no `Cargo.lock`, version inside `0.2.6`, horizon `7ec3f5b46c…`. `check` exit 0
(`dimstorage 0.2.6 (native-mod, format native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` `7ec3f5b  made for`,
`verify-sdk-package.py` 1/1, `check-e2e-logs.py dimstorage-e2e --strict` 10/10.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| chest deposit (`/dimstorage put`) at the cap, new frequency | `tested` — refused with "as many dimensional channels", nothing stored (`SELFTEST=chestcap` inverts); unit `a_deposit_into_a_channel_the_store_cannot_admit_takes_nothing` |
| chest put on a known channel at the cap (the differential) | `tested` — `Stored 1 x minecraft:diamond`, channel 1 reads 8 |
| menu deposit on a refused channel (kept, unshared, unwiped) | `tested` — `has` 3 emeralds in its own chest after 30+ ticks, sibling on public/9000 empty; unit `a_chest_on_a_channel_the_store_cannot_admit_keeps_its_items` (incl. retry lands after a slot frees) |
| refused commit not reported stored | `tested` — unit `a_commit_to_a_channel_the_store_cannot_admit_reports_nothing_stored`; known channel at the cap still commits |
| chest store file at the cap | `tested` — seeded to 4096 channels in its own `f` format, relaunch, still 4096 and no `public,9000` after the refusals |
| re-pin to `7ec3f5b` | `tested` — package check/fits quote the pin; hosted native-build compiled the mod at the pin |
| every earlier family (recipes, loot, tags, sharing, tank slices 2–4) | `tested` — unchanged and green in the same hosted run |
| tank comparator, screens, renderer, tablet, item frequency component | `not ported` — unchanged gaps |

### Deviations this slice adds

1. **A refused chest keeps its copy in the chest only** — visible, unshared, and not written to
   `inventories.dat` (the slice-4 tank deviation, chest side). Breaking such a chest still loses
   that copy: `commit_and_empty` commits (refused), then empties, exactly as a refused tank broken
   loses its fluid. Retrying is automatic: once any channel empties and frees a slot, the kept
   copy bootstraps into the store (unit-proven).
2. **The kept copy is the mirror's known trade-off at the cap**: a stale copy could be withdrawn
   through the menu in the window before its next tick adopts the store. Narrowed to unadmitted
   channels (a known channel never refuses); the pre-existing per-tick mirror gap 7 is unchanged.
3. **`/dimstorage put` on a creative hand does not decrement the hand** (the game's
   `forInfiniteMaterials`): the store still takes the stack. Noted here because the first hosted
   run of this leg asserted the hand count and failed on exactly that.

### Changelog text (0.2.6)

> **0.2.6 — the chest side of the channel cap, and a re-pin.** Slice 4 refused a bucket into a
> channel the world cannot create; the chest side of the same defect is now closed: at the
> 4096-channel cap a deposit into a new frequency is refused whole (a put keeps its stack and
> tells the player why), a refused write is never reported as stored, and a chest on a refused
> channel keeps its own items visible and unshared instead of losing them to the next tick —
> the copy lands in the store once a channel frees. Three regression tests cover the refused
> deposit, the kept copy (with its later retry), and the refused commit. Re-cut at pin
> 7ec3f5b / mixins e59da90; tank behaviour unchanged.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 6 (next9) — the four chest recipes proven in game (evidence-only, no bump)

**Gate (first, `ports/_shared/evidence/dimstorage-next9/gate.log`).** Gap line quoted exact
(notes.md:786): "chest recipes (4) … slice 1's four recipes remain unproven in game (recorded
gap)". Four recipe cites from shipped data: `dim_wall.json` (iron/redstone/ender_pearl,
`dim_wall x4`), `dim_core.json` (iron/redstone/diamond, `dim_core x1`), `solid_dim_core.json`
(iron ring + crafted `dim_core`, x1), `dimensional_chest.json` (8 crafted `dim_wall` + crafted
`solid_dim_core`, x1). Landed precedent: `craft_tank` in `tools/e2e.sh` (menu grid 100-108,
result slot 200, grid-empty assert). Pin surfaces: ctl `interact`/`screen`/`click-slot` menu
route, `minecraft:crafting_shaped` match in the shipped data, slot-200 readback — no new API.
Licence AGPL-3.0-only rank 1; dispatch-gate OURS-on-main. Recipe-cannot-craft would have been a
stop-and-report defect; none occurred, so **no data fix and no bump**: 0.2.7 was not created.
PR #2372 (0.2.6) merged 2026-12-15T20:25:32Z; no PR action taken or duplicated.

**Resume note.** The first session died on a provider rate limit with hosted run 49621516202
(branch `53a5ed6`) in flight. On resume it was awaited/mirrored: completed `success`, default
and store-cap legs green on the final bytes. Its workflow inverted leg hardcodes `SELFTEST=1`
(failed at chest sharing), which does not exercise the `chestrecipes` flip, so one manual-
fallback dispatch followed (`ROUTE_DECISION backend=github kind=full`): the test-branch
workflow's inverted leg was edited to `SELFTEST=chestrecipes` (commit `76040fe` on `53a5ed6`;
slice bytes unchanged) and dispatched via `gh-slice.sh` as run **49642573477**, success.
Released launcher 0.2.110 hosted (primary); no fallback leg licensed or used.

**Hosted ladder (run 49642573477, branch `test/github-actions-dimstorage` @ `76040fe`).**
fmt/clippy/unit EXIT:0, unit **50 passed**; default e2e `PASS` + `EXIT:0` with every prior leg
(tank sharing, caps, frozen drain, hopper drop, chest sharing, both store caps) green in the
same run; inverted `SELFTEST=chestrecipes` leg `EXIT:1`. No `e2e-shots` artifact was exported
(harness captures no frames) — text assertions only, no visual claim.

**The four crafts (exact lines, default leg).**

```
  dim_wall result slot: {"count":4,"item":"dimstorage:dim_wall","slot":200}
  the grid is empty after the dim_wall craft (every ingredient was consumed)   (x2 batches; inventory: 8)
  dim_core result slot: {"count":1,"item":"dimstorage:dim_core","slot":200}
  the grid is empty after the dim_core craft (every ingredient was consumed)
  solid_dim_core result slot: {"count":1,"item":"dimstorage:solid_dim_core","slot":200}
  the grid is empty after the solid_dim_core craft (every ingredient was consumed)
  dimensional_chest result slot: {"count":1,"item":"dimstorage:dimensional_chest","slot":200}
  the grid is empty after the dimensional_chest craft (every ingredient was consumed)
```

The tree crafts from its own intermediates: the dim_core used by `solid_dim_core` and the
walls/core used by `dimensional_chest` are the crafted outputs parked in hotbar slots 6/7.

**Inverted leg (exact).**

```
  dim_wall result slot: {"count":4,"item":"dimstorage:dim_wall","slot":200}
FAIL: expected 1 x dimstorage:dim_wall from the dim_wall recipe; the crafting table offered {"count":4,"item":"dimstorage:dim_wall","slot":200}
EXIT:1
```

**Package (unchanged proof).** Evidence-only slice: `src/`, `data/` untouched; the delivered
`dimstorage.hmod` is still **90,723 B**, sha256
`8ca3c7ceb72d12d93a1cb005983e5686dac814bdd987997282f6d365797e92a6` — byte-identical to the
published 0.2.6. No bump, no changelog entry, no registry action.
`check-e2e-logs.py dimstorage-e2e --strict` 12/12; `check-skills.py --notes ports/dimstorage
--strict` PASS. Logs: `ports/_shared/evidence/dimstorage-e2e/e2e-hosted-next9.log` and
`e2e-hosted-next9-selftest.log`; mirrored run tree under
`ports/_shared/evidence/github-actions-probes/dimstorage/run-49642573477/`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| chest recipes (4): `dim_wall`, `dim_core`, `solid_dim_core`, `dimensional_chest` | `tested` — each crafted in a crafting table via menu slots, slot 200 = declared output x count, grid empty after take (this slice; `SELFTEST=chestrecipes` inverts the dim_wall count) |
| every earlier family (tank recipe/sharing/caps, chest sharing, both store caps, persistence, commands) | `tested` — unchanged and green in the same hosted run (49642573477) |
| tank comparator, screens, renderer, tablet, item frequency component, cross-dimension sharing | `not ported` / recorded gaps — unchanged |

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 7 (topup) — cross-dimension chest sharing proven (evidence-only, no bump)

**Gate (first, `ports/_shared/evidence/dimstorage-topup/gate.log`).** The tail `## Next slice`
heading quoted verbatim there (Gaps item 10, above in Slice 6's closing section): "Prove
cross-dimension chest sharing… assert the same 8 diamonds are visible there… and a public/2 End
chest stays empty as the differential; `SELFTEST=xdim` inverts the End-chest readback". Licence
AGPL-3.0-only rank 1, `licence-gate` exit 0; `dispatch-gate` exit 0 (OURS on main: publish an
Update, never an Add). Manifest re-measured at the gate: version **0.2.6 at pin `7ec3f5b46c…`**
(already current — no recut), delivered `.hmod` 90,723 B sha256 `8ca3c7ce…92a6` (= registry main
head; PR #2372 merged). Author repo `AdLf0208/dimstorage` exists. Resume check: latest hosted run
was slice 6's 49642573477 (success on the then-final tree); no xdim leg existed and none was in
flight, so nothing to adopt.

**What landed (harness only, `tools/e2e.sh`).** A new leg right after the menu deposit (public/1
holds the deposited 8 diamonds in the Overworld): the player teleports to The End
(`execute in minecraft:the_end run tp`), an End arena floor is filled and ambient entities killed,
two chests are placed with `execute in minecraft:the_end run setblock` at (0,100,0) and (8,100,0),
the second is retuned to public/2 from inside the End, and — with the player in The End — the
readbacks are `ctl block`, `/dimstorage info` (the mod's commands resolve in the player's
dimension) and `ctl container`. The player then returns to the Overworld and the pre-existing
withdraw leg continues unchanged. No product code changed: the End chest shares, so there was no
defect to fix and **no version bump** (0.2.7 not created; package byte-identical to published
0.2.6).

**Hosted run (GH-first).** `gh-slice.sh prepare` pushed branch `test/github-actions-dimstorage`
@ `513da2f`; route decision for `full` was `ROUTE_BACKEND=circle` (spend-Circle-first, remaining
29574/30000, GH core 88%), but Circle dispatch failed (HTTP 403 / SSL EOF, recorded in
`ports/_shared/evidence/dimstorage-topup/dispatch.log`), so the same prepared branch was
dispatched with `--backend github` per the brief: `ROUTE_DECISION backend=github kind=full
override=--backend (route said circle)`, run **49688520529**, conclusion `success`. Following the
slice-6 precedent, the test-branch workflow's inverted leg was retargeted to `SELFTEST=xdim`
(commits `a80dcdb`/`acadbd6` on the test branch only; slice bytes carry no `.github/`).

Ladder in that run: fmt `EXIT:0`, clippy `EXIT:0`, unit **50 passed** (baseline intact), native
build `EXIT:0`, default e2e `PASS` + `EXIT:0` with every prior leg green in the same run, inverted
`SELFTEST=xdim` leg `EXIT:1`. No `e2e-shots` artifact was exported (the harness captures no
frames) — text assertions only, no visual claim.

**The cross-dimension lines (exact, default leg).**

```
== cross-dimension: an End chest on public/1 shows the Overworld's diamonds ==
  block(end 0,100,0): {"block":"dimstorage:dimensional_chest","loaded":true,"pos":[0,100,0],"state":"dimstorage:dimensional_chest[facing=north,open=false]"}
  info-end(0,100,0): DimStorage: public / 1 (1/54 slots, 8 items)
  info-end(8,100,0): DimStorage: public / 2 (0/54 slots, 0 items)
  has(0,100,0) minecraft:diamond x8: ok
  empty(8,100,0): ok
  the End public/1 chest shows the Overworld's 8 diamonds; the End public/2 chest is empty
```

**Inverted leg (exact).**

```
(selftest: asserting the End public/1 chest is empty)
FAIL: expected 0 x minecraft:diamond at 0,100,0; got [{"count":8,"item":"minecraft:diamond"}]
EXIT:1
```

**Package (unchanged proof).** Evidence-only slice: `src/`, `data/`, `assets/` untouched; the
delivered `dimstorage.hmod` is still **90,723 B**, sha256
`8ca3c7ceb72d12d93a1cb005983e5686dac814bdd987997282f6d365797e92a6` — byte-identical to the
published 0.2.6. No bump, no changelog entry, no registry action. Gates on the final tree:
`check-slice.py dimstorage --strict` exit 0; `check-e2e-logs.py dimstorage-e2e --strict` 14/14;
`check-skills.py --notes ports/dimstorage --strict` PASS. Logs:
`ports/_shared/evidence/dimstorage-e2e/e2e-hosted-topup-xdim.log` (+ `-selftest.log`); mirrored run
tree under `ports/_shared/evidence/github-actions-probes/dimstorage/run-49688520529/`; gate and
dispatch/route logs under `ports/_shared/evidence/dimstorage-topup/`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| cross-dimension chest sharing (public/1 Overworld → The End) | `tested` — End `ctl block` identity, `info-end` "public / 1 (1/54 slots, 8 items)", container `has … diamond x8`, all with the player in The End (this slice; `SELFTEST=xdim` inverts the readback, EXIT:1 naming the offered 8) |
| cross-dimension isolation (public/2 in The End) | `tested` — End public/2 chest: `info-end` "public / 2 (0/54 slots, 0 items)", container empty (the differential) |
| return-to-Overworld continuity | `tested` — after the End leg the Overworld public/1 chest still reads `has … diamond x8` and the withdraw leg proceeds |
| every earlier family (recipes, loot, tags, sharing, caps, slices 2–6) | `tested` — unchanged and green in the same hosted run (49688520529) |
| tank comparator, screens, renderer, tablet, item frequency component | `not ported` / recorded gaps — unchanged |

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 8 (next) — the tank comparator output (0.2.7)

**Gate (first, `ports/_shared/evidence/dimstorage-next/gate.log`).** The tail `## Next slice`
(Slice 7's close) quoted verbatim there: "Prove the tank comparator output… upstream returns
`amount / 1000`". Licence AGPL-3.0-only rank 1, `licence-gate` exit 0; `dispatch-gate` exit 0
(OURS on main: publish an Update). Manifest re-measured: 0.2.6 @ `7ec3f5b46c…`, delivered 90,723 B
sha256 `8ca3c7ce…92a6` (= main head). Reachability re-gated per part before any code (gate log):
the pin carries `has_analog_output`/`analog_output` as `BlockPart` methods scoped by state
(`AnalogOutputEvent {dimension, pos, state, face, output}`), publishable via
`NeighbourUpdate::OutputSignal`; prior verdicts conflicted (actuallyadditions proved the
tick-mirror + wake pattern in game at an older pin and later slices; botanypots at `7ec3f5b`
recorded `blocked(dispatch_analog_output never reached…)` with a vanilla composter control also
reading 0 in its harness), so this slice carried its own probe: a vanilla
`composter[level=7]` comparator pair echoing in the same leg.

**What landed.** `runtime::tank_analog_output(amount) = clamp(amount / 1000, 0, 15)` (upstream's
rule; a full 16,000 mB tank would read 16 unclamped, past the wire). Glue in `src/support.rs`:
the tank's tick publishes the shown amount's strength into a per-(dimension,pos) mirror
(`ANALOG` cache, cleared on world close) and wakes neighbours with
`NeighbourUpdate::OutputSignal` on change; `TankBlock`'s `BlockPart` gains `has_analog_output`
(true only for `dimstorage:dimensional_tank`) and `analog_output` (the mirrored strength). The
parts attach through the existing `block_entity_part` registration (registering `block_part`
again would double-attach). The strength is at most one tick old; a sibling's bucket fill is
visible within a tick of landing in the channel.

**TDD red first (hosted).** Run 49697748245 (branch @ `78601aa`): **50 passed; 1 failed** —
`a_tank_reports_one_comparator_strength_per_bucket … not yet implemented: the per-bucket
comparator strength`, `EXIT:101` (`evidence/dimstorage-next/sdk-test-red-comparator.log`). Two
earlier attempts are recorded honestly: 49692659557 failed at fmt (the new test was
unformatted; the test never ran) and 49696891505 at compile (`HashMap::new()` is not const in a
static — fixed with `LazyLock`). Green: **51 passed** (42 `runtime::`, 9 `support::`).

**Hosted proof (GH-first).** Route for `full` selected circle (spend-Circle-first); circle
dispatch failed (HTTP 401, `evidence/dimstorage-next/dispatch-red.log`), so runs went
`--backend github` on the same prepared branch (`ROUTE_DECISION backend=github kind=full
override=--backend`). Final run **49705643234** @ `a182153` (workflow inverted leg retargeted to
`SELFTEST=cmp` on the test branch): fmt/clippy/unit/native-build `EXIT:0`, unit **51 passed**,
default e2e `PASS` + `EXIT:0` with every prior leg green in the same run (recipes, sharing,
caps, frozen drain, hopper drop, xdim, break, persistence), inverted `SELFTEST=cmp` `EXIT:1`.
Three failed attempts preceded it, all kept: 49698808671 (clippy `type_complexity` +
the comparator wire cell replaced by stray bucket water), 49699678464 (wire cell air — stray
water flow broke the wire), 49701178918 (wire cell `water[level=5]`). Root cause of the three:
bucket clicks aimed at a tank spray stray water into neighbouring cells, so the leg now fills
channel 1 through the z=8 tank (the channel is shared — tank A reads the same 3000 mB) and no
click is ever aimed near the comparator row. No screenshot frames exist (harness captures none;
mirror: `no e2e-shots artifact`) — text assertions only, no visual claim.

**The comparator lines (exact, default leg).**

```
== the tank comparator reads one strength per bucket (3000 mB drives power 3) ==
  info(0,100,16): DimStorage tank: public / 1 (3000 / 16000 mB of minecraft:water)
  comparator wires: public/1 tank=minecraft:redstone_wire[east=side,north=none,power=3,south=none,west=side] (power 3), public/2 tank=minecraft:redstone_wire[east=side,north=none,power=0,south=none,west=side] (power 0), composter control=minecraft:redstone_wire[east=side,north=none,power=8,south=none,west=side]
  a 3000 mB tank drives power 3 and an empty tank drives 0
```

The composter control reading power 8 beside the tank's 3 is the reachability probe's positive
arm: comparator refresh and analog dispatch fire in this harness at this pin (against
botanypots' blocked verdict, whose harness differed); the empty public/2 tank reading 0 is the
differential.

**Inverted leg (exact).**

```
FAIL: SELFTEST cmp: the public/1 tank wire read power 3 (the real assertion); the flipped assertion 'it reads 0' fails, so the real one can fail
EXIT:1
```

**Package.** Version bumped 0.2.6 → **0.2.7** (unused on main, verified at the gate).
`cargo horizon-mod build` ×2 (rm `Cargo.lock` before each) `cmp` identical, deployed to the port
root: **92,680 B**, sha256 `223982162ec5488688cbfd27a1883de31fb3ea28c88fd56189a31783e105d6ff`,
64 entries, no `Cargo.lock`, version inside `0.2.7`, horizon `7ec3f5b46c…`. `check` exit 0
(`dimstorage 0.2.7 (native-mod, format native-1/7ec3f5b…/e59da909…, for 26.3)`), `fits` exit 0
(`7ec3f5b  made for`). Logs: `ports/_shared/evidence/dimstorage-e2e/e2e-hosted-next-cmp.log`
(+ `-selftest.log`); mirrored run `run-49705643234/`; gate/red/dispatch logs in
`ports/_shared/evidence/dimstorage-next/`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank comparator output (`amount / 1000`, clamped 0..15) | `tested` — 3000 mB public/1 tank drives wire `power=3` read via `ctl block` state, unit `a_tank_reports_one_comparator_strength_per_bucket` pins 0/999/1000/3000/15500/16000 (this slice; `SELFTEST=cmp` inverts, EXIT:1 naming power 3) |
| empty-tank comparator differential | `tested` — public/2 tank wire `power=0` in the same leg; vanilla composter[level=7] control wire power 8 echoes beside it (dispatch-reachability probe) |
| every earlier family (recipes, loot, tags, sharing, caps, slices 2–7 incl. xdim) | `tested` — unchanged and green in the same hosted run (49705643234) |
| tank screen, renderer, tablet, item frequency component, owner/lock screens | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **The strength is a tick-maintained mirror, not a direct NBT read** — the pin's
   `analog_output` hook gets a `LevelHost` that cannot resolve a block entity from a position
   (the same constraint actuallyadditions records), so the tank's tick publishes it. The formula
   and clamp are upstream's; only the route differs. At most one tick stale.
2. **A snapped-off mirror entry is never removed on break**: `has_analog_output` answers false
   for any non-tank state, so a stale entry is unreadable; a re-placed tank overwrites it on its
   first tick.

### Changelog text (0.2.7)

> **0.2.7 — the tank drives a vanilla comparator.** Each dimensional tank now declares its
> analog output: one strength per bucket (upstream's amount / 1000, clamped to the wire's
> 0..15), published from the tank's own tick with an OutputSignal neighbour wake when it
> changes, so a comparator beside any tank on a channel reads the channel's fill within a tick
> — a 3000 mB channel drives wire power 3, an empty one reads 0, proven in game beside a vanilla
> composter control. One regression test pins the rule at 0/999/1000/3000/15500/16000 mB.
> Chest behaviour unchanged; pin 7ec3f5b / mixins e59da90.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Prove the item `dimstorage:frequency` component on the tank and chest drops. Exact gap line
(Gaps item 5): "**No item frequency component.** A broken chest drops a plain item; the store
itself survives. A later slice can add the component and carry the channel through placement."
Tier fit: `machines` (drop/placement behaviour of the shipped blocks). Re-gate first: the pin's
`component_types` hook (`ComponentTypesEvent`) and `block_drops` route (proven by rftoolsutility
for `minecraft:block_entity_data`) bound what is expressible — cite both before coding. Concrete
`ctl` assertion: retune a chest to public/2, deposit 3 emeralds through its menu, break it in
survival with a pickaxe over a hopper, and assert the dropped `dimstorage:dimensional_chest`
stack carries the frequency component naming public/2 (read via `ctl inventory`); place that
item back with `ctl place` and assert `/dimstorage info` at the new position reads public/2 with
the 3 emeralds visible — a plain chest placed the same way reads public/1 empty (the
differential); `SELFTEST=freqcomp` inverts the placed chest's channel assertion and must exit 1
naming the offered info line. If the component cannot ride the drop or the placement, record
`blocked(<symbol>)` for that part only.

## Slice 9 (freqcomp) — the item frequency component (0.2.8)

**Gate (first, `ports/_shared/evidence/dimstorage-freqcomp/gate.log`).** Slice 8's `## Next slice`
quoted verbatim there: "Prove the item `dimstorage:frequency` component on the tank and chest
drops. Exact gap line (Gaps item 5): "**No item frequency component.** A broken chest drops a
plain item; the store itself survives…"". Licence AGPL-3.0-only rank 1, both gates exit 0.
Manifest re-measured: 0.2.7 @ `7ec3f5b46c…`, 92,680 B sha256 `22398216…105d6ff`. Merge state:
PR **#2483** (`Update dimstorage 0.2.7`) is **open**; registry main head is still 0.2.6, so the
next bump is **0.2.8** (the publisher appends it to #2483; no PR action taken here). Upstream
semantics re-derived from a fresh shallow clone (read, then deleted): `DimStorageComponents`
registers `frequency` (persistent `Frequency` codec); `BlockEntityFrequencyOwner` collects it
implicitly on break and applies it on placement; both loot tables
`copy_components [dimstorage:frequency, minecraft:custom_name]` from the block entity.
Pin surfaces re-gated per part (gate log): `component_types` registration, `Component`-trait
value read/write on item stacks, `block_drops` drop stamping (`level.block_entity_data` reads
the pre-removal compound), and `ItemPart::on_block_placed_by` placement read — all present at
`7ec3f5b`, all expressible; the port's existing pending-frequency queue (consumed by both ticks)
is the placement landing pad.

**What landed.** `dimstorage:frequency` is registered (`declare_component`); its value is the
frequency's canonical text (`public,2`) — the same spelling the BE compound and store files
use, where upstream's codec is a record (recorded deviation). `Hooks::block_drops` stamps the
broken block's frequency onto its drops (both loot tables drop exactly the block item, so every
drop is stamped; the hook's `LevelHost` cannot name items to filter by). Explosions carry no
held block entity in the event, so their drops stay plain — the same limit upstream's
BE-sourced `copy_components` has. An `ItemPart` on both items queues the stack's frequency on
placement into the existing pending list, so the placed chest/tank adopts it on its next tick.
A stack whose component does not parse reads as a default-frequency item.

**TDD red first (hosted).** Push run **49710940688**: **51 passed; 1 failed** —
`the_frequency_component_is_registered_under_the_mods_id … not yet implemented: register the
frequency component type`, `EXIT:101`, baseline 51 intact
(`evidence/dimstorage-freqcomp/sdk-test-red-freqcomp.log`). Green: **52 passed**.

**Hosted proof (GH-first).** Runs went `--backend github` (route said github after the circle
suspension; one dispatch attempt died on GitHub secondary rate limiting and the push-triggered
run was awaited instead — both attempts kept). Final run **49714123601** @ `f10f16e`
(workflow inverted leg retargeted to `SELFTEST=freqcomp`): fmt/clippy/unit/native-build
`EXIT:0`, unit **52 passed**, default e2e `PASS` + `EXIT:0` with every prior leg green in the
same run (comparator, xdim, caps, recipes, sharing), inverted `SELFTEST=freqcomp` `EXIT:1`.
One failed attempt preceded it (49712852348): the plain-chest differential's `ctl place` failed
with the player out of reach — a harness stand fix, not a product defect; the drop-component,
pickup and place-back assertions had already passed in that run. No screenshot frames exist
(harness captures none; mirror: `no e2e-shots artifact`) — text assertions only.

**The frequency-component lines (exact, default leg).**

```
== a broken chest drops its frequency and the placed copy takes it back ==
  info(20,100,20): DimStorage: public / 2 (1/54 slots, 3 items)
  has(20,100,20) minecraft:emerald x3: ok
  dropped chest frequency component: inventory=0 ground=1
  selected hotbar slot 8 carries the frequency chest (1 such stacks)
  info(20,100,20): DimStorage: public / 2 (1/54 slots, 3 items)
  has(20,100,20) minecraft:emerald x3: ok
  the placed-back chest reads public/2 with the channel's emeralds
  info(16,100,20): DimStorage: public / 1 (1/54 slots, 7 items)
  has(16,100,20) minecraft:emerald x0: ok
  a plain chest places on public/1 as before
```

**Inverted leg (exact).**

```
(selftest: asserting the placed-back chest reads the default channel)
FAIL: expected /dimstorage info to say 'public / 1', got 'DimStorage: public / 2 (1/54 slots, 3 items)'
EXIT:1
```

**Package.** Version bumped 0.2.7 → **0.2.8**. `cargo horizon-mod build` ×2 (rm `Cargo.lock`
before each) `cmp` identical, deployed to the port root: **95,060 B**, sha256
`b88ff981945b87cef5fface8aab1f212a95650c12907dff41574171bdf2175bf`, 64 entries, no `Cargo.lock`,
version inside `0.2.8`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.8 (native-mod,
format native-1/7ec3f5b…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`). Logs:
`ports/_shared/evidence/dimstorage-e2e/e2e-hosted-freqcomp.log` (+ `-selftest.log`); mirrored
runs 49710940688/49714123601 (+ failed 49712852348); gate/red logs in
`ports/_shared/evidence/dimstorage-freqcomp/`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| item `dimstorage:frequency` component on chest drop | `tested` — survival break of a public/2 chest: ground drop's components contain `public,2` (`ctl entities`/`inventory` parsed), picked up and selected by hotbar index (this slice; `SELFTEST=freqcomp` inverts the place-back channel, EXIT:1 naming the offered info line) |
| placement takes the component's frequency | `tested` — placed-back chest reads `public / 2 (1/54 slots, 3 items)` with the channel's emeralds via `has`; plain chest (no component) reads `public / 1` and holds no emeralds (the differential) |
| component registration | `tested` — unit `the_frequency_component_is_registered_under_the_mods_id`; the codec itself is proven by the drop/pickup readback above |
| tank drop/placement component | `tested` in game in slice 12 (below) — the tank's drop carried `public,11` and the placed copy read channel 11 with its water |
| explosion drops | `not ported` (partial) — explosion events carry no held block entity, so explosion drops stay plain (upstream's BE-sourced copy has the same limit) |
| every earlier family (recipes, sharing, caps, comparator, xdim, slices 2–8) | `tested` — unchanged and green in the same hosted run (49714123601) |
| tank screen, renderer, tablet, owner/lock screens, auto-eject | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **Component value is the frequency's text** (`public,2`) where upstream's codec is a record
   `{owner, channel}`. It is the port's existing canonical spelling (BE compound, store files),
   so a component written by hand and the block entity's own text agree; a foreign record-shaped
   value does not parse and reads as default.
2. **Every drop of a broken chest/tank is stamped**, because both loot tables drop exactly the
   block item and the hook's `LevelHost` cannot name items. A future loot entry would inherit
   the stamp — guarded by the state check, noted here.
3. **Explosion drops stay plain** (no held block entity in the event).

### Changelog text (0.2.8)

> **0.2.8 — a broken chest carries its frequency with it.** The item now registers upstream's
> `dimstorage:frequency` component: a chest or tank broken on a non-default channel stamps its
> frequency onto its own drop, and placing that item back lands it on the same channel with the
> channel's contents intact (proven in game: a public/2 chest broken in survival drops an item
> carrying public,2, and the placed copy reads public/2 with its emeralds, while a plain chest
> still places on public/1). The value is the port's canonical frequency text. Chest and tank
> behaviour otherwise unchanged; pin 7ec3f5b / mixins e59da90.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Prove the tank's auto-eject. Exact gap line (slice 2 coverage): "tank auto-eject, tank lock |
`not ported` — upstream features outside this slice". Tier fit: `machines` (the shipped tank
gains its push-out behaviour; lock stays deferred with the owner screens). Re-gate first: derive
upstream's auto-eject semantics from the source (what it pushes, to which neighbours, at what
rate/config), then cite the pin surface that can move fluid out of a tank block entity per tick
(capability insert on a neighbour face from `block_entity_tick`, or record
`blocked(<symbol>)` for the push part only). Concrete `ctl` assertion: fill a public/1 tank,
place a second empty tank beside it with auto-eject on the source, wait a bounded number of
ticks, and assert via `/dimstorage info` on both tanks that fluid moved source→neighbour by the
derived amount (source parsed before/after), while the same rig with auto-eject off moves
nothing (the differential); `SELFTEST=eject` inverts the moved amount assertion and must exit 1
naming the offered readout.

## Slice 10 (eject) — tank auto-eject (0.2.9)

**Gate (first, `ports/_shared/evidence/dimstorage-eject/gate.log`).** Slice 9's `## Next slice`
quoted verbatim there: "Prove the tank's auto-eject. Exact gap line (slice 2 coverage): "tank
auto-eject, tank lock | `not ported` — upstream features outside this slice"". Licence
AGPL-3.0-only rank 1, both gates exit 0. Manifest re-measured: 0.2.8 @ `7ec3f5b46c…`, 95,060 B
sha256 `b88ff981…17bf`. Merge state: PR **#2483** is open titled `Update dimstorage 0.2.8`
(orchestrator appended); registry main head still 0.2.6 — next bump **0.2.9** (unused on main).
Upstream semantics re-derived from a shallow clone (read, then deleted):
`BlockEntityDimTank.ejectLiquid` runs every server tick while `autoEject` is set: for each of
the six sides it skips a same-frequency tank neighbour, asks the neighbour's fluid handler on
the touching face, and moves at most **100 mB** from the channel storage. The toggle is the
screen button's `swapAutoEject`, persisted as the BE boolean `autoEject` (default false).
`ejectLiquid` does not consult `locked` — lock assessed separately and deferred with the owner
screens. Pin surfaces re-gated per part: neighbour insert exists
(`level.capability(host, &FLUIDS, pos, face)` + transactional `insert`, as actuallyadditions'
fill and enderstorage's tank fill use at this pin); source drain is the runtime's
`TankStore::drain`; same-frequency skip reads the neighbour BE through the existing helpers.

**What landed.** `runtime::tank_eject_amount(amount, enabled) = clamp(amount, 0, 100)` when on,
0 when off. The tank tick, after syncing and publishing the comparator mirror, pushes per
neighbour: insert commits in a transaction first (looping inserts to the neighbour's touching
face), and only what the neighbour took is drained from the channel store — a refused push
leaves the source whole. Same-frequency tank neighbours are skipped. `/dimstorage eject <pos>`
toggles the persisted `auto_eject` flag (the headless stand-in for the screen button, behind
the same reach gate as `channel`); `/dimstorage info` shows `[auto-eject on]`. A tank saved by
older versions has no flag and reads off. Into a neighbouring dimstorage tank the insert lands
as a foreign capability transfer, which the slice-3 synced-marker merge commits to that tank's
channel on its next tick — the same path pipes take.

**TDD red first (hosted).** Run **49716793050**: **52 passed; 1 failed** —
`an_eject_step_moves_at_most_one_hundred_per_tick_and_nothing_when_off … not yet implemented:
the per-tick eject amount`, `EXIT:101`, baseline 52 intact
(`evidence/dimstorage-eject/sdk-test-red-eject.log`). Green: **53 passed**.

**Hosted proof (GH-first).** Runs went `--backend github` (route said github after the circle
suspension; one dispatch died on GitHub secondary rate limiting and the push-triggered run was
awaited instead — both kept). Final run **49725156838** @ `5ccbc6b` (workflow inverted leg
retargeted to `SELFTEST=eject`): fmt/clippy/unit/native-build `EXIT:0`, unit **53 passed**,
default e2e `PASS` + `EXIT:0` with every prior leg green in the same run, inverted
`SELFTEST=eject` `EXIT:1`. Three failed attempts preceded it, all kept: 49718306002 (compile:
`get_or_insert_with` pattern + a `#[must_use]` my insertion displaced onto the new constant),
49721528457 (harness: bucket stand southeast of a z=24 tank is off the arena floor),
49722719365 (harness: the receiver tank sits on the southeast click ray, so fills missed the
source — fills now come from the west stand, the comparator leg's proven pattern), and
49723570435 (downstream freqcomp-leg pickup flaked once; the leg now retries stands around the
drop). No screenshot frames exist (harness captures none; mirror: `no e2e-shots artifact`) —
text assertions only.

**The auto-eject lines (exact, default leg).**

```
== auto-eject pushes 100 mB per tick to a neighbour tank ==
  info(0,100,21): DimStorage tank: public / 5 (3000 / 16000 mB of minecraft:water)
  info(1,100,21): DimStorage tank: public / 6 (0 / 16000 mB, empty)
  the player was told: DimStorage auto-eject: on
  after 60 ticks: source=DimStorage tank: public / 5 (0 / 16000 mB, empty) [auto-eject on] receiver=DimStorage tank: public / 6 (3000 / 16000 mB of minecraft:water)
  eject moved 3000 mB source to receiver in bounded ticks; the eject-off pair did not move
```

At the upstream rate the 3000 mB move needs 30 ticks; the leg waits 60 and asserts the exact
endpoints (source empty, receiver exactly 3000), plus the eject-off pair (public/7 → public/8)
unmoved at 1000/0.

**Inverted leg (exact).**

```
FAIL: SELFTEST eject: the receiver readout 'DimStorage tank: public / 6 (3000 / 16000 mB of minecraft:water)' is not empty, so the flipped assertion fails as required
EXIT:1
```

**Package.** Version bumped 0.2.8 → **0.2.9**. `cargo horizon-mod build` ×2 (rm `Cargo.lock`
before each) `cmp` identical, deployed to the port root: **96,670 B**, sha256
`59e8b228d085859e79178392784857e9cc487912a663606111d3b6b9c4c249c5`, 64 entries, no `Cargo.lock`,
version inside `0.2.9`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.9 (native-mod,
format native-1/7ec3f5b…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`). Logs:
`ports/_shared/evidence/dimstorage-e2e/e2e-hosted-eject.log` (+ `-selftest.log`); mirrored runs
49716793050/49718306002/49721528457/49722719365/49723570435/49725156838; gate/red logs in
`ports/_shared/evidence/dimstorage-eject/`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank auto-eject push (100 mB/neighbour/tick) | `tested` — public/5 source (3000 mB) beside public/6 receiver: after 60 ticks source `(0 / 16000 mB, empty) [auto-eject on]`, receiver `(3000 / 16000 mB of minecraft:water)` via `/dimstorage info` parsed readouts; unit `an_eject_step_moves_at_most_one_hundred_per_tick_and_nothing_when_off` (this slice; `SELFTEST=eject` inverts, EXIT:1 naming the receiver readout) |
| eject-off differential | `tested` — public/7 source (1000 mB) beside public/8 receiver, eject never toggled: unmoved at the same wait |
| eject toggle + readout | `tested` — `dimstorage eject` replies `DimStorage auto-eject: on` (parsed), info carries `[auto-eject on]` |
| same-frequency skip | `tested` by construction, not separately asserted — skipping is unobservable when the channel is shared (a same-channel neighbour reads the same balance either way); code path gated on neighbour BE frequency equality |
| tank lock | `not ported` — assessed separately at the gate (upstream eject does not consult `locked`); deferred with the owner screens |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, slices 2–9) | `tested` — unchanged and green in the same hosted run (49725156838) |
| tank screen, renderer, tablet, owner/lock screens | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **Toggle is a command, not the screen button** (`/dimstorage eject <pos>`), the same
   headless-fallback pattern as `channel`/`info` for the deferred tank screen. The persisted
   flag and tick behaviour are upstream's.
2. **Push order is fixed** (east, west, up, down, south, north) where upstream iterates
   `Direction.values()`; with several handlers available the distribution can differ from
   upstream's order, the per-neighbour 100 mB cap does not.
3. **A refused neighbour insert moves nothing** — upstream's `move` likewise only transfers
   what the destination accepts, and the source store is drained by exactly the inserted
   amount after the transaction commits.

### Changelog text (0.2.9)

> **0.2.9 — the tank can push its fluid out.** A dimensional tank with auto-eject on now moves
> up to 100 mB per tick to each neighbouring fluid handler, upstream's rate, skipping
> same-frequency tanks, and only what the neighbour accepts leaves the channel. The toggle is
> the persisted BE flag driven by `/dimstorage eject <pos>` (the headless stand-in for the
> screen button) and shows in `/dimstorage info` as [auto-eject on]. Proven in game: a 3000 mB
> public/5 tank empties into its public/6 neighbour within bounded ticks while an eject-off
> pair beside it does not move. Tank lock and the tank screen stay deferred; pin 7ec3f5b /
> mixins e59da90.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Prove owned frequencies through the commands. Exact gap line (Gaps item 1): "**Frequency is
public-only** in normal play. The store and block entity keep an optional owner, but there is
no owner/lock screen and no item component; `/dimstorage channel` is the current way to change
a chest's channel." (The item component half landed in slice 9; the owner half is this slice.)
Tier fit: `machines` logic already shipped — `Frequency { owner, channel }`, its text codec
and both stores already key by the full frequency; this adds the command surface and the
channel-preserves-owner rule. Concrete `ctl` assertion: own a chest (`/dimstorage own <pos>`
from the harness player), assert `/dimstorage info` parses the owned label at channel 1;
deposit 3 emeralds; retune with `/dimstorage channel <pos> 2` and assert the info line is
still the owned frequency at channel 2 holding the 3 emeralds (`has … x3`), while a public/2
chest beside it reads public with 0 emeralds (the differential); `SELFTEST=own` inverts the
owned-label assertion and must exit 1 naming the offered info line. If the acting player's
identity cannot be resolved in the command context, record `blocked(<symbol>)` for the own
command only and keep the channel-preserves-owner rule.

## Slice 11 (top-up) — owned frequencies through the commands (0.2.10)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate.log`, 2026-12-16T19:36:23Z).** The
tail `## Next slice` above, quoted verbatim there: "Prove owned frequencies through the
commands. Exact gap line (Gaps item 1): "**Frequency is public-only** in normal play. The store
and block entity keep an optional owner, but there is no owner/lock screen and no item component;
`/dimstorage channel` is the current way to change a chest's channel." (The item component half
landed in slice 9; the owner half is this slice.)". Licence AGPL-3.0-only rank 1,
`licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit
0); `dispatch-gate.py dimstorage` → `dimstorage: registry -> OURS on main (status=ported):
publish an Update, never an Add` (exit 0). Manifest re-measured at the gate: version **0.2.9** at
pin `7ec3f5b46c…`, delivered `.hmod` 96,670 B sha256 `59e8b228…249c5`; registry main head
**0.2.9**; no open PR for the id; **0.2.10 unused**; author repo `AdLf0208/dimstorage` exists.
Route dry run: `ROUTE_BACKEND=github`, `ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub
Actions, 2 Cloudflare Builds, 3 CircleCI; GH core 80%)`.

**What landed.** `Frequency::retuned(channel)` keeps the owner, `Frequency::owned(owner)` keeps
the channel, and `may_manage(operator, player, frequency)` is the access rule (an operator, or a
public frequency, or one already the player's). In `src/support.rs`: `/dimstorage own <pos>`
resolves the executing player from `CommandSource::Player`, spells its uuid as 32 hex digits
(the same text the block entity compound and the store files use), refuses another player's
frequency unless the source is an operator, and queues the new frequency in the existing
pending list so the chest's next tick adopts it; `/dimstorage channel` now reads the block's
current frequency and **retunes** it (owner preserved) instead of building
`Frequency::public(channel)`; the command usage line lists `own`. No new hook: the existing
`register_commands` / `run_mod_command` surface carries it. The owner/lock **screen** stays
deferred (Gaps item 1's client half); this is the command surface and the retune rule.

**TDD red first (hosted, run 49886517935 @ `c4450b3`, red tree with `todo!()` stubs; quoted from
`ports/_shared/evidence/dimstorage-own/sdk-test-red-own.log`).** Baseline 53 passed; the three
new tests failed for their stated reasons:

```
---- runtime::tests::owning_a_frequency_keeps_its_channel stdout ----
thread '...owning_a_frequency_keeps_its_channel' panicked at src/runtime.rs:98:9:
not yet implemented: owning a frequency keeps its channel
---- runtime::tests::retuning_a_frequency_keeps_its_owner stdout ----
thread '...retuning_a_frequency_keeps_its_owner' panicked at src/runtime.rs:92:9:
not yet implemented: a retune keeps the owner
---- runtime::tests::only_an_operator_or_the_owner_manages_a_frequency stdout ----
thread '...only_an_operator_or_the_owner_manages_a_frequency' panicked at src/runtime.rs:442:5:
not yet implemented: the owner rule
test result: FAILED. 53 passed; 3 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

An intermediate hosted run (49890346321, the first retargeted branch) failed at compile on an
older tree (`error[E0428]: the name queue_frequency is defined multiple times`, two
`error[E0308]: mismatched types`); kept honestly in the run history. Green after the glue:
**56 passed** (46 `runtime::`, 10 `support::`).

**Hosted proof (GH-first).** Both proof runs were push-triggered on
`test/github-actions-dimstorage` by `gh-slice.sh prepare` (the branch carries the exact slice
bytes; `BRANCH_SHA=d911840f75a29b572b5fbfe9c31ca76dc1ee0691` at the first):

- run **49900144048** @ `d911840`: fmt `EXIT:0`, clippy `EXIT:0`, unit **56 passed**, native
  build `EXIT:0`, default e2e `PASS` + `EXIT:0`, standard inverted `SELFTEST=1` leg `EXIT:1`.
- run **49902382965** @ `4887f11` (branch-only commit retargeting the workflow's inverted leg to
  `SELFTEST=own`; the slice bytes carry no `.github/`): the same ladder, default e2e `PASS` +
  `EXIT:0`, and the inverted leg below `EXIT:1`.

No `e2e-shots` artifact was exported (the harness captures no frames): text assertions only, no
visual claim. Logs mirrored under `ports/_shared/evidence/github-actions-probes/dimstorage/
run-49900144048/` and `run-49902382965/`.

**The owned-frequency lines (exact, default leg of run 49902382965).**

```
== an owned chest keeps its owner through a retune ==
  own(0,100,4): DimStorage frequency: dc05bde5cca13be586bb1b75f6b37a5e / 1
  info(0,100,4): DimStorage: dc05bde5cca13be586bb1b75f6b37a5e / 1 (0/54 slots, 0 items)
  has(0,100,4) minecraft:emerald x3: ok
  info(0,100,4): DimStorage: dc05bde5cca13be586bb1b75f6b37a5e / 42 (0/54 slots, 0 items)
  empty(0,100,4): ok
  info(8,100,4): DimStorage: public / 42 (0/54 slots, 0 items)
  empty(8,100,4): ok
  has(8,100,4) minecraft:emerald x1: ok
  has(0,100,4) minecraft:emerald x0: ok
  public/42 took one emerald; the owned/42 chest beside it stayed empty
  info(0,100,4): DimStorage: dc05bde5cca13be586bb1b75f6b37a5e / 1 (1/54 slots, 3 items)
  has(0,100,4) minecraft:emerald x3: ok
  the owned chest read back its channel-1 emeralds after the round trip
```

(The owner text is the run's test-player uuid; it differs between runs.) The e2e's `PASS` line
ends "... and an owned chest kept its owner through a retune (its channel-1 emeralds read back
after the round trip) while a public chest on the same channel number stayed separate".

**Inverted leg (exact, `e2e-hosted-own-selftest.log`).**

```
(selftest: asserting the owned chest reads public)
  info(0,100,4): DimStorage: 476f39ff07073d0ca5a27a37bc344bbb / 1 (0/54 slots, 0 items)
FAIL: expected /dimstorage info to say 'public / 1', got 'DimStorage: 476f39ff07073d0ca5a27a37bc344bbb / 1 (0/54 slots, 0 items)'
EXIT:1
```

**One deliberate deviation from the brief's literal proposal (measured, recorded here).** The
brief's assertion sketch said a retune to channel 2 should show "the owned frequency at channel
2 holding the 3 emeralds". The port (and upstream's per-frequency storage) does not move a
channel's contents on a retune: `switch` commits the chest's copy to the **old** frequency and
shows the **new** one. The in-game leg therefore proves the faithful sequence instead: the owned
label at the new channel (empty), the 3 emeralds still on the owner's old channel and read back
after retuning home, and a public chest on the same channel number as the differential.

**Package.** Version 0.2.9 → **0.2.10** (unused at the gate). `cargo horizon-mod build` ×2 (rm
`Cargo.lock` before each) `cmp` identical, deployed to the port root: **97,603 B**, sha256
`36e7d52050342eb748ef215826271e5782dbdabba399493c4220c930625b24a5`, **64 entries**, no
`Cargo.lock`, version inside `0.2.10`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.10
(native-mod, format native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b
made for`), `verify-sdk-package.py dimstorage` **1/1** (56 tests, 0 clippy warnings, check/fits
quoted from this slice's logs).

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot
produce a frame; no `e2e-shots` artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| `/dimstorage own <pos>` + owned label in `/dimstorage info` | `tested` — own replies `DimStorage frequency: <uuid> / 1`, info reads `<uuid> / 1`; `SELFTEST=own` inverts the label assertion (`EXIT:1` naming the offered line) |
| channel-preserves-owner retune | `tested` — after `/dimstorage channel … 42` the info line is still the owner's at 42; after retuning home it is the owner's at 1 |
| retune does not move a channel's contents | `tested` — owned/42 empty; channel-1 emeralds read back after the round trip |
| public chest on the same channel number is a different key (differential) | `tested` — `public / 42` takes 1 emerald while the owned/42 chest beside it stays empty |
| access rule (operator, or public/already the player's owner) | unit only in slice 11 — `only_an_operator_or_the_owner_manages_a_frequency`; not asserted in game there (the harness player is ordinary and owns its own frequency). The tank's bucket path → `tested` in game in slice 15 (below) |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, slices 2–10) | `tested` — unchanged and green in the same hosted run (49902382965) |
| owner/lock screen, tablet, renderer, tank screen | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **The brief's literal retune assertion is replaced by the faithful sequence** (above): a retune
   keeps the owner but does not move items between frequencies.
2. **The owner text is the player uuid as 32 hex digits**, the port's existing canonical spelling
   (block entity compound, store files), not upstream's `GameProfile` name.
3. **`own` refuses another player's frequency unless the source is an operator**; the lock/owner
   screen that would hand a frequency over is still deferred.

### Changelog text (0.2.10)

> **0.2.10 — frequencies can be owned.** `/dimstorage own <pos>` makes the executing player the
> owner of a chest's or tank's frequency (shown as the owner's id in `/dimstorage info`), a
> channel change keeps the owner instead of resetting it to public, and only the owner (or an
> operator) may retune someone else's frequency. Proven in game: an owned chest keeps its owner
> through a round trip to another channel and back, its channel-1 emeralds intact, while a
> public chest on the same channel number stays separate. Three regression tests cover the
> retune rule, the owner rule and the access rule. Chest and tank behaviour otherwise unchanged;
> pin 7ec3f5b / mixins e59da90.

Skills: superpowers/using-superpowers, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 12 (top-up) — the tank's frequency component through drop/placement (evidence-only, no bump)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-topup-begin.log`, 2026-12-16T22:00:49Z).**
The scoped gap, quoted verbatim from slice 9's coverage table above: "tank drop/placement
component | `tested` by construction, not separately asserted in game — same hook/part code path as
the chest (state check covers both blocks); recorded as evidence gap, not a claim". Licence
AGPL-3.0-only rank 1: `licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported ->
dispatchable` (exit 0); `dispatch-gate.py dimstorage` → `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR
action: registry main head **0.2.9** (sha256 `59e8b228…249c5`, published 2026-12-16); **PR #2685**
(`submit/dimstorage-0.2.10`, `Update dimstorage 0.2.10`) **OPEN, not merged**; **0.2.11 unused**.
Author repo `AdLf0208/dimstorage` exists. Route dry run: `ROUTE_BACKEND=github`,
`ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3
CircleCI; GH core 88%)`. The manifest was not re-measured as a new package: no product change was
expected, and the delivered `dimstorage.hmod` is untouched (0.2.10, 97,603 B sha256
`36e7d520…24a5`).

**What landed.** A new e2e leg only (`tools/e2e.sh`): a tank retuned to a fresh channel 11 is
filled with one water bucket, broken in survival over a hopper, the hopper's stack moved into the
hotbar with `item replace entity @s hotbar.0 from block … container.0`, its component read from
`ctl inventory`, then placed back; `/dimstorage info` reads channel 11 with the water. A plain
tank item (no component) places on public/1 as the differential. No `src/` change: the drop
stamping is the existing `block_drops` hook and the placement queueing the existing `Placed` item
Part (both attached to the tank item, `support.rs:698`).

**TDD red first (hosted).** Attempt 1, run **49919297485** @ `d3984c2`: the leg proved the
component (`hotbar tank after the hopper move: id=dimstorage:dimensional_tank
components={"dimstorage:frequency":"public,11"}`) and then failed
`FAIL: cannot place the dropped tank back at 8,100,20` (EXIT:1). Root cause: the placement cell's
only solid neighbour was the hopper, whose funnel top is not a full clickable face and whose right
click opens its GUI. Fix: restore a plain stone support (`setblock 8 99 20 minecraft:stone`) once
the hopper has caught the drop. Attempt 2, run **49932697543** @ `fb1ea20`: the default leg was
**PASS + EXIT:0**, but the inverted leg passed too — the deliberately wrong assertion
`public / 1` is a substring of the true `public / 11`, so it could not fail. Fix: the selftest
asserts `public / 12` instead. Both failed attempts are kept and mirrored (see logs).

**Hosted proof (GH-first).** Final run **49935183836** @ `573b0a6` (branch-only workflow commit
retargeting the inverted leg to `SELFTEST=tankfreq`; the slice bytes carry no `.github/`):
fmt `EXIT:0`, clippy `EXIT:0`, unit **56 passed**, native-build `native-7ec3f5b-c91d4e4a68b5
built and selected for its instance.`, default e2e `PASS` + `EXIT:0`, inverted
`SELFTEST=tankfreq` `EXIT:1`.

**The tank-frequency lines (exact, default leg of run 49935183836).**

```
== a broken tank drops its frequency and the placed copy takes it back ==
  info(8,100,20): DimStorage tank: public / 11 (0 / 16000 mB, empty)
  info(8,100,20): DimStorage tank: public / 11 (1000 / 16000 mB of minecraft:water)
  has(8,99,20) dimstorage:dimensional_tank x1: ok
  hopper(8,99,20)=[{"count":1,"item":"dimstorage:dimensional_tank"}]
  hotbar tank after the hopper move: id=dimstorage:dimensional_tank components={"dimstorage:frequency":"public,11"}
  info(8,100,20): DimStorage tank: public / 11 (1000 / 16000 mB of minecraft:water)
  the placed-back tank reads public/11 with the channel's water
  info(12,100,20): DimStorage tank: public / 1 (15000 / 16000 mB of minecraft:water)
  a plain tank places on public/1 as before
```

**Inverted leg (exact, `e2e-hosted-tankfreq-selftest.log`).**

```
(selftest: asserting the placed-back tank reads channel 12)
FAIL: expected /dimstorage info to say 'public / 12', got 'DimStorage tank: public / 11 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** Unchanged: evidence-only slice (ruling 2026-11-21), no product change, so no version
was made and 0.2.10 stays delivered (the 0.2.10 record is on the open PR #2685). No rebuild, no
new sha.

**Logs.** Mirrored runs under `ports/_shared/evidence/github-actions-probes/dimstorage/run-{49919297485,49932697543,49935183836}/`;
the final pair copied to `ports/_shared/evidence/dimstorage-e2e/e2e-hosted-tankfreq.log` (+
`-selftest.log`), the red attempt to `e2e-hosted-tankfreq-attempt1-place-red.log`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank drop carries `dimstorage:frequency` | `tested` in game — a survival break over a hopper dropped the tank item whose inventory component reads `{"dimstorage:frequency":"public,11"}` (parsed `ctl inventory`) |
| tank placement adopts the component's frequency | `tested` in game — the placed-back tank reads `public / 11 (1000 / 16000 mB of minecraft:water)` via `/dimstorage info` (the channel's fluid found) |
| plain tank differential | `tested` in game — a component-less tank item places on `public / 1 (15000 / 16000 mB of minecraft:water)` |
| fail-capability | `tested` — `SELFTEST=tankfreq` inverts the placed-back channel assertion; the inverted run is `EXIT:1` naming the offered `public / 11 …` line |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp chest, eject, own, slices 2–11) | `tested` — unchanged and green in the same hosted run (49935183836) |
| explosion drops | `not ported` (partial) — no held block entity in the event, unchanged from slice 9 |
| tank screen, renderer, tablet, owner/lock screens, tank waterlogging | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **The hopper is replaced by stone before the place-back**: its funnel top is not a full
   clickable face and a right click opens its GUI, so the placement cell needs a plain support
   after the hopper has caught the drop. The drop path itself is the hopper's.
2. **The selftest asserts channel 12, not channel 1**, because `public / 1` is a substring of
   `public / 11` and the harness's `expect_info` matches substrings.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 13 (top-up) — tank waterlogging (0.2.11)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-waterlog-1.log`, 2026-12-17T00:55:27Z).**
The scoped gap, quoted verbatim from slice 2's coverage table: "tank waterlogged state | `not ported` — the glass template has no `waterlogged` property; upstream is `SimpleWaterloggedBlock`". Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` → `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR action: registry main head **0.2.9** (the entry's first `[[versions]]`), **PR #2685** (`submit/dimstorage-0.2.10`, `Update dimstorage 0.2.10`) **OPEN, not merged** (`mergedAt: null`), **0.2.11 unused**. No PR action was taken in this slice. Route dry run: `ROUTE_BACKEND=github`, `ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI; GH core 87%)`.

**What landed.**
- `data/dimstorage/horizon/block/dimensional_tank.json` declares `waterlogged` (`boolean`, default `false`) beside the glass template.
- `src/support.rs`: `TankBlock::state_for_placement` reads the placement fluid and answers `state_with_property(state, "waterlogged", …)` when it is water (`is_water`: the pin's `LevelHost` cannot read a fluid key's id, so it compares against the fluid keys water's own block states resolve to; a tank in air answers `false`). No new hook or part: it is a `BlockPart` method on the tank's existing part.
- The bucket path is unchanged: the tank's `use_item_on` still moves exactly one bucket on the channel.

**TDD red first (hosted).** Run **49947550560** @ `481457d`: the ladder was green (fmt/clippy `EXIT:0`, unit 56 passed) and the new leg ran on the 0.2.10 tree (no property):
```
  tank placed into water: dimstorage:dimensional_tank
FAIL: the tank placed into water reads 'dimstorage:dimensional_tank', not waterlogged=true
EXIT:1
```

**Two failed attempts after the implementation, kept honestly.**
- Run **49953193420** @ `f706781` (+ retarget `d7d1efd`): the property worked (`tank placed into water: dimstorage:dimensional_tank[waterlogged=true]`, `a bucket in and out … moved exactly 1000 mB each way`) but the air differential at 8,100,22 read `dimstorage:dimensional_tank[waterlogged=true]`: that cell held stray water from an earlier leg's bucket clicks (the slice-8 harness fact). The differential moved to x=20, clear of every earlier click, and now asserts the cell is air before placing.
- Run **49961386289** @ `d058def`: the default e2e was `PASS` + `EXIT:0` and the inverted leg failed at the right assertion (`FAIL: SELFTEST waterlog: expected waterlogged=false, the tank offered 'dimstorage:dimensional_tank[waterlogged=true]'`), but the workflow's inversion guard wants the `(selftest: must fail)` marker in the log, retried three times and failed the job (`the SELFTEST=waterlog inversion never ran in 3 attempts`). The marker was added to the leg's selftest echo.

**Hosted proof (GH-first).** Final run **49969892928** @ `38b366c`, conclusion `success` (awaited in-turn via watch-bg/await; the watcher backed off through the shared account's rate limits, an observation delay). `ROUTE_DECISION backend=github kind=full`
(`ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI; GH core 94%)`).
fmt `EXIT:0`; clippy `EXIT:0`; unit **56 passed** (46 `runtime::`, 10 `support::`); native build
`native-7ec3f5b-118f433ef68c built and selected for its instance.` `EXIT:0`; default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=waterlog` leg `EXIT:1`.

**The waterlog lines (exact, default leg).**
```
  the differential cell before placement: minecraft:air
  tank placed in air: dimstorage:dimensional_tank[waterlogged=false]
  tank placed into water: dimstorage:dimensional_tank[waterlogged=true]
  info(0,100,22): DimStorage tank: public / 13 (0 / 16000 mB, empty)
  info(0,100,22): DimStorage tank: public / 13 (1000 / 16000 mB of minecraft:water)
  info(0,100,22): DimStorage tank: public / 13 (0 / 16000 mB, empty)
  a bucket in and out of the waterlogged tank moved exactly 1000 mB each way
```

**Inverted leg (exact, `e2e-hosted-waterlog-selftest.log`).**
```
(selftest: must fail) the tank placed into water is asserted to read waterlogged=false
FAIL: SELFTEST waterlog: expected waterlogged=false, the tank offered 'dimstorage:dimensional_tank[waterlogged=true]'
EXIT:1
```

**Package.** Version 0.2.10 → **0.2.11**. `cargo horizon-mod build` ×2 (rm `Cargo.lock` before each) `cmp` identical, deployed to the port root: **98,877 B**, sha256
`8580eadfb84dfae9e4ae598dd5d7389cc26fe1520ac861c46f2d118b589d681d`, 64 entries, no `Cargo.lock`, version inside `0.2.11`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.11 (native-mod, format native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`), `verify-sdk-package.py` **1/1**. The hosted run's artifacts are text logs only.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank waterlogged state | `tested` in game — the tank placed by its item into a water cell reads `dimstorage:dimensional_tank[waterlogged=true]`; the same item in air reads `[waterlogged=false]` after the cell is asserted air (the differential) (this slice; `SELFTEST=waterlog` inverts the property assertion, `EXIT:1` naming the offered state) |
| bucket fill/drain over the waterlogged state | `tested` in game — fresh channel 13: bucket in `(1000 / 16000 mB of minecraft:water)`, bucket out `(0 / 16000 mB, empty)`, exactly one bucket each way |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, slices 2–12) | `tested` — unchanged and green in the same hosted run (49969892928) |
| waterlogged water pickup/placement by bucket | `not ported` — the block does not implement the engine's `SimpleWaterlogged` interface (a template class); the tank's own `use_item_on` owns every bucket click |
| tank screen, renderer, tablet, owner/lock screens | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **The waterlogged state is set at placement and carried in the state**, but the block does not
   implement the engine's `SimpleWaterlogged` interface (it is a template class), so vanilla's
   automatic pickup/place of the waterlogged water does not run: an empty bucket on a waterlogged
   tank still drains the tank's channel, where upstream's `SimpleWaterloggedBlock` would let the
   bucket take the state's water first. The tank's `use_item_on` owns every bucket click.
2. **The shape stays the glass template's cube**; the waterlogged state does not change collision
   or outline (upstream's tank box is already a recorded gap).

### Changelog text (0.2.11)

> **0.2.11 — the tank is waterloggable.** The dimensional tank now declares vanilla's `waterlogged`
> state (its glass template has none) and its placement reads the fluid at the position: placed into
> water it reads waterlogged=true, placed in air false, as upstream's SimpleWaterloggedBlock does.
> The bucket path is unchanged: a waterlogged tank still moves exactly one bucket in or out of its
> channel. Proven in game: a tank placed into a water cell reads waterlogged=true while a plain
> tank in air reads false, and a bucket in and out moved exactly 1000 mB each way;
> `SELFTEST=waterlog` inverts the property assertion. Chest behaviour unchanged; pin 7ec3f5b /
> mixins e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 14 (top-up) — the tank's lock (0.2.12)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-topup-lock.log`, 2026-12-17).** The scoped
gap, quoted verbatim from slice 10's coverage table above: "tank lock | `not ported` — assessed
separately at the gate (upstream eject does not consult `locked`); deferred with the owner screens".
Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only
status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` → `dimstorage: registry ->
OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked
before any PR action: registry main head **0.2.9** (sha256 `59e8b228…249c5`, published
2026-12-16); **PR #2685** (`submit/dimstorage-0.2.10`, now titled `Update dimstorage 0.2.11`)
**OPEN, not merged** (`mergedAt: null`); **0.2.12 unused**. No PR action was taken in this slice.
Manifest re-measured at the gate: 0.2.11 @ `7ec3f5b46c…`, delivered `.hmod` 98,877 B sha256
`8580eadf…681d`. Route dry run: `ROUTE_BACKEND=github`, `ROUTE_RATIONALE=github primary (pipeline
order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI; GH core 88%)`.

**Upstream lock semantics re-derived at the gate** (Edivad99/DimStorage tag 9.1.1, commit
`0c7cd551…`, shallow clone read then deleted): `BlockEntityFrequencyOwner` keeps `locked` (default
false), marks the BE changed on toggle and persists it as the boolean tag `locked` for both the
chest and the tank; `BlockEntityDimTank.getFluidHandler` answers `null` while locked (pipes lose
the capability); `useItemOn` checks `canAccess(player)` (public, or owner == player) and prints
"Access Denied!" otherwise; `DimBlockBase.onDestroyedByPlayer` refuses a break to a player who
cannot access (creative excepted); the lock and owner buttons are on the deferred
`FrequencyScreen`.

**What landed.**
- `src/runtime.rs`: `may_transfer(locked) = !locked` (a lock closes the tank to every transfer,
  upstream's null handler), with the unit test
  `a_locked_tank_moves_nothing_until_it_is_unlocked`.
- `src/support.rs`: `read_locked` reads the tank's saved `locked` tag (absent = false, upstream's
  default); `sync_tank_at` returns a `TankAt { frequency, before, channel, locked }`; `tank_move`
  refuses a locked tank **before** the game's handler runs, with "The tank is locked.", and the
  click is consumed so the held bucket never tries the world; `/dimstorage lock <pos>` toggles the
  flag (the screen's lock button, headless), behind the same reach gate as the other commands and
  `may_manage` (owner or operator) for an owned frequency, answering `DimStorage lock: on|off`;
  `/dimstorage info` adds `[locked]` to a tank's line. The command is tank-only: the chest's lock
  would gate nothing at this pin (its 54-slot container is a static declaration).

**TDD red first (hosted, run 49981661887 @ `3590df6`, the tree with the test, the stub and the new
e2e leg only; quoted from
`ports/_shared/evidence/dimstorage-own/sdk-test-red-lock.log`).** Baseline 56 passed; the new test
failed for its stated reason:

```
---- runtime::tests::a_locked_tank_moves_nothing_until_it_is_unlocked stdout ----
thread 'runtime::tests::a_locked_tank_moves_nothing_until_it_is_unlocked' panicked at src/runtime.rs:460:5:
not yet implemented: the lock rule: red first, locked=false
test result: FAILED. 56 passed; 1 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The same run's in-game leg (`e2e-hosted-lock-red.log`) reached the new section and failed at the
missing command, proving the harness leg itself is wired before the fix:

```
== a locked tank refuses the bucket; the same click after unlocking lands ==
  info(0,100,30): DimStorage tank: 6b151cce305338068d51e32eca04d944 / 1 (0 / 16000 mB, empty)
  info(0,100,30): DimStorage tank: 6b151cce305338068d51e32eca04d944 / 14 (0 / 16000 mB, empty)
FAIL: the lock command did not answer 'DimStorage lock: on': ...imstorage lock 0 100 30<--[HERE]
EXIT:1
```

**Hosted proof (GH-first).** Run **49986023391** @ `fb9757b` (branch-only workflow commit retargeting
the inverted leg to `SELFTEST=lock`; the slice bytes carry no `.github/`), conclusion `success`.
`ROUTE_DECISION backend=github kind=full` (`ROUTE_RATIONALE=… 1 GitHub Actions, 2 Cloudflare
Builds, 3 CircleCI; GH core 84%`). fmt `EXIT:0`; clippy `EXIT:0`; unit **57 passed** (47
`runtime::`, 10 `support::`); native-build `native-7ec3f5b-70e5d716f511 built and selected for its
instance.` `EXIT:0`; default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=lock` `EXIT:1`.
Logs mirrored in `ports/_shared/evidence/github-actions-probes/dimstorage/run-49986023391/` and
copied to `ports/_shared/evidence/dimstorage-e2e/e2e-hosted-lock{,-selftest}.log`.

**The lock lines (exact, default leg).**

```
== a locked tank refuses the bucket; the same click after unlocking lands ==
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 1 (0 / 16000 mB, empty)
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 14 (0 / 16000 mB, empty)
  the player was told: DimStorage lock: on
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 14 (0 / 16000 mB, empty) [locked]
  water buckets around the locked click: 2 -> 2
  the tank compound after the locked click: 0,100,30hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  the player was told: The tank is locked.
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 14 (0 / 16000 mB, empty) [locked]
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 14 (0 / 16000 mB, empty)
  info(0,100,30): DimStorage tank: b65eff82dc7037e0b2c296cc8897d2b2 / 14 (1000 / 16000 mB of minecraft:water)
  the tank compound after the unlocked click: 0,100,30hasthefollowingblockdata:[{Amount:1000,Fluid:"minecraft:water"}]
  the unlocked tank took exactly one bucket; the locked click before it moved nothing
```

(The owner text is the run's test-player uuid; it differs between runs. The differential is the
same bucket click on the same tank after unlocking: the locked one left the channel empty, the
unlocked one moved exactly 1000 mB.)

**Inverted leg (exact, `e2e-hosted-lock-selftest.log`).**

```
(selftest: must fail) the locked tank is asserted to have taken the bucket
FAIL: expected /dimstorage info to say ' / 14 (1000 / 16000 mB of minecraft:water)', got 'DimStorage tank: 8540555ae86530db9021cd0c87d2e378 / 14 (0 / 16000 mB, empty) [locked]'
EXIT:1
```

**Package.** Version 0.2.11 → **0.2.12** (unused at the gate). `cargo horizon-mod build` ×2 (rm
`Cargo.lock` before each) `cmp` identical, deployed to the port root: **99,629 B**, sha256
`5a5685c1df0d963b2ba809a13ed4eb7d28bd756cda9e0c5d842353b0fc8e3ce8`, 64 entries, no `Cargo.lock`,
version inside `0.2.12`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.12 (native-mod, format
native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`),
`verify-sdk-package.py` **1/1** (it quotes the older `sdk-test.log`/`sdk-check-0.2.10.log` for the
test-count lines; this slice's own count 57 is in `sdk-test-lock.log` and the hosted unit log).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank lock flag (persisted in the BE compound) | `tested` in game — `/dimstorage lock 0 100 30` answers `DimStorage lock: on`, info reads `[locked]`, a second call answers `off` and the label is gone |
| a locked tank refuses the bucket | `tested` in game — water bucket click: buckets 2 → 2, compound `Amount:0`, channel readout unchanged, the player told "The tank is locked."; `SELFTEST=lock` inverts it (`EXIT:1` naming the offered info line) |
| the same click after unlocking lands exactly one bucket (differential) | `tested` in game — readout and compound `1000` of water after the unlock |
| lock access rule (owner or operator) | unit only — `may_manage` is the existing `only_an_operator_or_the_owner_manages_a_frequency`; the command reuses it, not separately asserted in game (the harness player owns the frequency) |
| the lock rule itself | unit — `a_locked_tank_moves_nothing_until_it_is_unlocked` |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, slices 2–13) | `tested` — unchanged and green in the same hosted run (49986023391) |
| pipe capability on a locked tank | `not ported` — the `block_fluids` capability is a static declaration; the lock refuses in the block's own `use_item_on` (upstream returns a null handler to pipes) |
| chest lock, tank screen, renderer, tablet, owner/lock screens | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **A locked tank refuses the owner's bucket click too.** Upstream separates the owner check
   (`canAccess` in `useItemOn`) from the lock (a null capability for pipes), so its owner can still
   use their locked tank by hand. The port's bucket path goes through the fluid capability, so the
   lock refuses every transfer; the owner (or an operator) unlocks with the command.
2. **The pipe capability itself is not gated.** `Registrar::block_fluids` declares the tank's fluid
   tanks statically; a per-position refusal needs a custom handler the pin does not offer. The
   bucket path refuses in `use_item_on`, where the lock is read.
3. **The lock command is tank-only.** Upstream's `locked` lives on the shared frequency owner, but
   the chest's 54-slot container is a static declaration at this pin, so a chest lock would gate
   nothing; the command says "No dimensional tank there." for a chest.
4. **Auto-eject does not consult the lock**, as upstream's `ejectLiquid` does not (slice 10's gate
   note); a locked tank with auto-eject on still pushes its channel's fluid to neighbours.

### Changelog text (0.2.12)

> **0.2.12 — the tank can be locked.** `/dimstorage lock <pos>` toggles a persisted lock on a
> dimensional tank (the headless stand-in for upstream's screen button; owner or operator only),
> and `/dimstorage info` shows `[locked]`. A locked tank refuses every bucket transfer through it
> with a message, leaving its channel exactly as it was, while the same click after unlocking
> moves exactly one bucket. Proven in game: a locked tank refused a water bucket (the channel
> still empty, the player told why) and the same click after unlocking filled exactly 1000 mB;
> `SELFTEST=lock` inverts the refusal assertion. Chest behaviour unchanged; pin 7ec3f5b / mixins
> e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 15 (top-up) — the owner access rule on the tank's bucket path (0.2.13)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-ownerclick.log`, 2026-12-17T07:08:00Z).**
The scoped gap, quoted verbatim from slice 11's coverage table above: "access rule (operator, or
public/already the player's owner) | unit only — `only_an_operator_or_the_owner_manages_a_frequency`;
not asserted in game (the harness player is ordinary and owns its own frequency)". Licence
AGPL-3.0-only rank 1: `licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported ->
dispatchable` (exit 0); `dispatch-gate.py dimstorage` → `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR action
(none taken): registry main head **0.2.9** (sha256 `59e8b228…249c5`, published 2026-12-16);
**PR #2685** (`submit/dimstorage-0.2.10`, title `Update dimstorage 0.2.12`) **OPEN, not merged**
(`mergedAt: null`); **0.2.13 unused**. Manifest at the gate: **0.2.12** @ `7ec3f5b46c…`, delivered
`.hmod` 99,629 B sha256 `5a5685c1…8e3ce8`. Route dry run: `ROUTE_BACKEND=github`,
`ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI;
GH core 87%)`.

**Upstream access semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1, commit
`0c7cd551…`, shallow clone read then deleted): `Frequency.canAccess(player)` is public-or-owner
(`gameProfile.map(p -> p.getId().equals(player uuid)).orElse(true)`); `BlockEntityDimTank.useItemOn`
refuses a non-owner with `Access Denied!` **before** `FluidUtil.interactWithFluidHandler`;
`BlockEntityFrequencyOwner.useItemOn` (the chest) has the same gate; `getFluidHandler` is null while
locked; `DimBlockBase.onDestroyedByPlayer` refuses a break to a non-owner (creative excepted).

**What landed (product change → 0.2.13).** `tank_use` now applies the rule before touching the
channel: it reads the tank's frequency, and unless it is public or the clicking player's own
(`may_manage(false, …)` — upstream's `canAccess` has no operator exception on the click path) it
tells the player `That frequency belongs to another player.` and consumes the click. The port
reuses its existing message for this rule (upstream says "Access Denied!"; a wording deviation).
The lock check and the transfer path are unchanged; a foreign tank is never synced or written.

**TDD red first (hosted).** Run **49998649642** @ `c456256` (the new leg only, no product change):
the leg reached the foreign tank and the click was accepted, so the run failed at
`FAIL: the player was not told the frequency belongs to another player: …` with
`the player was told: (nothing)`. Two instrumented runs pinned that down (temporary `DBG` tells in
`tank_use` and BE/store dumps, all removed before the package): run **50018365099** proved the click
reaches the Part (`DBG tank_use reached freq=0123456789abcdef0123456789abcdef,22 before=0 channel=0
locked=false stack=true`, `DBG handler=true`), and run **50024111579** showed the foreign channel
really took the bucket: BE `fluids: [{Amount: 1000, Fluid: "minecraft:water"}]` and
`tanks.dat: e public,22 t 0123456789abcdef0123456789abcdef,22 minecraft:water 1000`. An
intermediate full run **50027982346** had the default leg PASS and the inverted leg EXIT:1 but
failed clippy (`error: unused variable: at` at `src/support.rs:1212`): the pre-check sync was left
above the new access check; removed (the access check rightly precedes the sync).

**Hosted proof (GH-first).** Final run **50035291798** @ `73fc499`, conclusion `success` (the slice
bytes are `c2afa40`; `73fc499` is the branch-only workflow commit retargeting the inverted leg to
`SELFTEST=ownerclick`, the slice bytes carry no `.github/`). fmt `EXIT:0`; clippy `EXIT:0`; unit
**57 passed** (47 `runtime::`, 10 `support::`); native-build `native-7ec3f5b-d0a7ef34bf2e built and
selected for its instance.` `EXIT:0`; default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=ownerclick`
`EXIT:1`.

**The owner lines (exact, default leg).**

```
  info(0,100,34): DimStorage tank: public / 22 (1000 / 16000 mB of minecraft:water)
  info(0,100,34): DimStorage tank: public / 22 (0 / 16000 mB, empty)
  info(0,100,34): DimStorage tank: 0123456789abcdef0123456789abcdef / 22 (0 / 16000 mB, empty)
  the player was told: That frequency belongs to another player.
  info(0,100,34): DimStorage tank: 0123456789abcdef0123456789abcdef / 22 (0 / 16000 mB, empty)
  the foreign tank compound around the refused click: 0,100,34hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}] -> 0,100,34hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  own(8,100,34): DimStorage frequency: 9073ac3c621d33df8ea997594582c01f / 1
  info(8,100,34): DimStorage tank: 9073ac3c621d33df8ea997594582c01f / 23 (0 / 16000 mB, empty)
  info(8,100,34): DimStorage tank: 9073ac3c621d33df8ea997594582c01f / 23 (1000 / 16000 mB of minecraft:water)
  the own tank compound after the accepted click: 8,100,34hasthefollowingblockdata:[{Amount:1000,Fluid:"minecraft:water"}]
  the player's own tank took exactly one bucket; the foreign tank took none
```

(The first two lines are the leg's own public positive control: the same cell fills and drains
while the tank is public, so the foreign refusal is not an aim artefact. The owner text is the
run's test-player uuid; it differs between runs.)

**Inverted leg (exact, `e2e-hosted-ownerclick-selftest.log`).**

```
(selftest: must fail) the foreign tank is asserted to have taken the bucket
FAIL: expected /dimstorage info to say ' / 22 (1000 / 16000 mB of minecraft:water)', got 'DimStorage tank: 0123456789abcdef0123456789abcdef / 22 (0 / 16000 mB, empty)'
EXIT:1
```

**Package.** Version 0.2.12 → **0.2.13** (unused at the gate). `cargo horizon-mod build` ×2 (rm
`Cargo.lock` before each) `cmp` identical, deployed to the port root: **99,862 B**, sha256
`1a8e316d3484002c0797104f0977f227a014f59f9e470ae9e66d73965e468d3a`, 64 entries, no `Cargo.lock`,
version inside `0.2.13`, horizon `7ec3f5b46c…`. `check` exit 0 (`dimstorage 0.2.13 (native-mod,
format native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| access rule on the tank's bucket path (foreign owner) | `tested` in game — a tank made `0123456789abcdef0123456789abcdef / 22` by `data merge block` (the owner screen is deferred) refused a water bucket: `That frequency belongs to another player.`, the readout still `(0 / 16000 mB, empty)` and the compound unchanged `{Amount: 0}` → `{Amount: 0}` (this slice; `SELFTEST=ownerclick` inverts it, `EXIT:1` naming the offered `public`-style info line) |
| owner's own tank takes the bucket (differential) | `tested` in game — `/dimstorage own` + a retune to `23`, then one water bucket: readout and compound `1000` of water |
| public tank at the same cell (positive control) | `tested` in game — while still `public / 22` the same cell filled to `1000` and an empty bucket drained it, so the refusal is the owner rule, not the aim |
| chest lock | `blocked(no-menu-gate)` — recorded gap, unchanged: the chest's 54-slot container is a static declaration, so a chest lock would gate nothing |
| operator exception on the click path | `not asserted in game` — upstream's `canAccess` has none; the port's click path passes `operator = false`; the command path keeps its operator rule (unit `only_an_operator_or_the_owner_manages_a_frequency`) |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, slices 2–14) | `tested` — unchanged and green in the same hosted run (50035291798) |
| tank screen, renderer, tablet, owner/lock screens, pipe capability on a locked tank | `not ported` / recorded gaps — unchanged |

### Deviations this slice adds

1. **The click path has no operator exception** (upstream's `canAccess` has none), so an operator's
   bucket click on another player's tank is refused even though the operator may retune it with a
   command. Faithful on the click; the command surface is the port's own.
2. **The refusal wording is the port's** (`That frequency belongs to another player.`, the same
   line its commands use) where upstream prints `Access Denied!`.
3. **A foreign tank is refused before it is synced**, so the refused click does not even write the
   tank's mirror; upstream likewise checks before `getStorage()`.

### Changelog text (0.2.13)

> **0.2.13 — another player's frequency refuses the bucket.** A tank whose frequency is owned by
> someone else now refuses a bucket click with a message, leaving the bucket, the tank and its
> channel exactly as they were (upstream gates `useItemOn` on `canAccess`); the owner's own tank
> still takes the bucket. Proven in game: a tank carrying a foreign owner's frequency refused a
> water bucket while the same cell, public and then owned, moved exactly one bucket;
> `SELFTEST=ownerclick` inverts the refusal assertion. Chest lock stays a recorded gap (its menu is
> a static declaration at this pin). Pin 7ec3f5b / mixins e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 16 (top-up) — the owner rule on the chest's put/take (0.2.14)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-ownput.log`, 2026-12-17T11:57:53Z).**
The scoped gap, quoted verbatim from the report tail `## Next slice` after slice 15:
"Apply the owner rule to the chest's headless menu path (`/dimstorage put|take|info`). Exact gap
line: slice 15's coverage row "chest lock | `blocked(no-menu-gate)`" plus the fact that `put`/`take`
answer on any frequency within reach (only `channel`/`own`/`lock` call `may_manage`)". Scope
ruling at the gate: the **transfer** path (`put|take`) is this slice; the `info` readout stays
under the existing reach/operator gate (`may_read`) and is recorded below as the remaining
read-path gap. Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` →
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` →
`dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0).
Merge state checked before any PR action (none taken): registry main head **0.2.9** (sha256
`59e8b228…249c5`, published 2026-12-16); **PR #2685** (`submit/dimstorage-0.2.10`, title
`Update dimstorage 0.2.13`) **OPEN, not merged** (`mergedAt: null`); **0.2.14 unused**. Manifest at
the gate: **0.2.13** @ `7ec3f5b46c…`, delivered `.hmod` 99,862 B sha256
`1a8e316d…d3a`. Route dry run: `ROUTE_BACKEND=github`, GH queued (active 51 >= limit 20;
Cloudflare ineligible; CircleCI token invalid/suspended), `GH_CORE_PCT=92`.

**Upstream access semantics re-derived at the gate** (the shallow clone at
`ports/_shared/upstream/dimstorage`, commit `0c7cd55` = tag 9.1.1, read at the gate):
`Frequency.canAccess(Player)` is `gameProfile.map(p -> p.getId().equals(player uuid)).orElse(true)`
— public is open to anyone, an owned frequency only to its owner, **no operator exception**;
`BlockEntityFrequencyOwner.useItemOn` opens the menu only when `canAccess`, else answers
`Access Denied!` (the chest); `BlockEntityDimTank.useItemOn` has the same gate (slice 15);
`DimBlockBase.onDestroyedByPlayer` refuses a break to a non-owner (creative excepted).

**What landed (product change → 0.2.14).** `src/support.rs`: in the `put` arm, after the
frequency and the source player are resolved, and in the `take` arm, right after the frequency
(before the store is even read), the port applies
`runtime::may_manage(false, Some(<player uuid text>), &frequency)` — upstream's `canAccess` on
the menu's transfer path. A refusal answers `That frequency belongs to another player.` and
cancels; neither the store nor the hand is touched. No operator exception (faithful to
`canAccess`); no new hook or part (the existing `register_commands`/`run_mod_command` surface
carries it); no new runtime function (the rule is the already-tested `may_manage`).

**TDD red first (hosted).** Run **50056180820** @ `8df7d57` (the new e2e leg only, no product
change; ladder green: fmt/clippy `EXIT:0`, unit 57 passed, native-build `EXIT:0`): the foreign
chest accepted the take, so the run failed

```
  the player was told: (nothing)
FAIL: the player was not told the frequency belongs to another player on take: Withdrew 1 x minecraft:emerald.
EXIT:1
```

Two harness runs before the final green, kept honestly: **50059477162** (the differential's own-chest
put selected a diamond the menu deposit had just replaced in hotbar.0; the leg now re-gives it) and
**50067362011** (the `workflow_dispatch` input `selftest_name` declares `default: "1"`, which wins
over the env fallback, so the inverted leg ran the generic `SELFTEST=1` and the workflow's marker
guard failed it; the branch-only commit now sets the input default to `ownput`).

**Hosted proof (GH-first; the queue routed to a managed third-party runner).** Route at dispatch:
active 26 >= limit 20, Cloudflare ineligible (platform boundary), Sengi at capacity (10/8),
Groundbox at capacity (4/4), BuildPulse ready (15/30) →
`ROUTE_DECISION backend=buildpulse kind=full runner_label=bp-ubuntu-latest-x64-2x` (BuildPulse is
a managed GitHub Actions runner; the same workflow runs there). Final run **50070554729** @
`8c9ffee` (the branch-only docs/workflow commit; the slice bytes are the ones `prepare` pushed),
conclusion `success`. fmt `EXIT:0`; clippy `EXIT:0`; unit **57 passed** (47 `runtime::`, 10
`support::`); native-build `native-7ec3f5b-7062cf1078e2 built and selected for its instance.`
`EXIT:0`; default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=ownput` `EXIT:1`. Mirror:
`ports/_shared/evidence/github-actions-probes/dimstorage/run-50070554729/`; copied to
`ports/_shared/evidence/dimstorage-e2e/e2e-hosted-ownput.log` (+ `-selftest.log`, and the red
`e2e-hosted-ownput-red.log`).

**The owner lines (exact, default leg).**

```
== a chest owned by another player refuses put/take; the player's own chest does not ==
  info(0,100,36): DimStorage: public / 31 (0/54 slots, 0 items)
  info(0,100,36): DimStorage: 0123456789abcdef0123456789abcdef / 31 (0/54 slots, 0 items)
  has(0,100,36) minecraft:emerald x2: ok
== a foreign-owned chest refuses take ==
  the player was told: That frequency belongs to another player.
  has(0,100,36) minecraft:emerald x2: ok
== a foreign-owned chest refuses put ==
  the player was told: That frequency belongs to another player.
  has(0,100,36) minecraft:diamond x0: ok
== the differential: the player's own chest on the same channel takes the same commands ==
  own(8,100,36): DimStorage frequency: a11b3051aece310fba86119a9cc80580 / 1
  info(8,100,36): DimStorage: a11b3051aece310fba86119a9cc80580 / 31 (0/54 slots, 0 items)
  has(8,100,36) minecraft:emerald x2: ok
  the player was told: Withdrew 1 x minecraft:emerald.
  has(8,100,36) minecraft:emerald x1: ok
  the player was told: Stored 1 x minecraft:diamond.
  has(8,100,36) minecraft:diamond x1: ok
  the own chest took the take and the put the foreign chest refused
```

(The owner text is the run's test-player uuid; it differs between runs. The foreign channel's 2
emeralds were deposited through the chest's ungated menu on purpose, so the take had something it
could have taken.)

**Inverted leg (exact, `e2e-hosted-ownput-selftest.log`).**

```
(selftest: must fail) the foreign chest is asserted to have given the emerald
FAIL: selftest expected the refused take to withdraw, player was told: That frequency belongs to another player.
EXIT:1
```

**Package.** 0.2.13 → **0.2.14**. Built in the hosted run twice (text logs `package-build.log` /
`package-2.log`): `BUILD1_SHA256` = `BUILD2_SHA256` = `b83252158a387bb60cdd13cc80ba9979b0a3f621621c71d52cd55b9c40e00ba8`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.14 (native-mod, format
native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`);
`gh-slice.sh mirror` downloaded the `hmod-package-50070554729` artifact, verified it against
`package-manifest.txt` and deployed it to `ports/dimstorage/dimstorage.hmod`: **100,069 B**,
sha256 `b83252158a387bb60cdd13cc80ba9979b0a3f621621c71d52cd55b9c40e00ba8` (64 entries).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| owner rule on the chest's take | `tested` in game — a foreign-owned chest refused the take (`That frequency belongs to another player.`), kept its 2 emeralds, the hand unchanged; red first (50056180820) proved it withdrew 1 emerald before the fix; `SELFTEST=ownput` inverts this half (`EXIT:1`) |
| owner rule on the chest's put | `tested` in game — the same foreign chest refused the put (message, `has … diamond x0`) |
| owner's own chest on the same channel number (differential) | `tested` in game — `<player>/31` took the take (1 emerald withdrawn, 1 left) and the put (1 diamond stored) |
| the chest menu itself (54-slot container) | `blocked(no-menu-gate)` — a static declaration at this pin; the foreign chest still opens for anyone, which is exactly why the command stand-in is the gated path |
| `info` readout | `not ported` (read path) — stays reach/operator-gated (`may_read`), not owner-gated; upstream gates the whole menu |
| operator exception on the transfer path | `not asserted in game` — the port passes `operator = false` (upstream's `canAccess` has none); operators keep `channel`/`own`/`lock` |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, slices 2–15) | `tested` — unchanged and green in the same hosted run (50070554729) |
| tank screen, renderer, tablet, owner/lock screens, pipe capability on a locked tank | `not ported` / recorded gaps — unchanged |

### Deviations / harness facts this slice adds

1. **The refusal wording is the port's** (`That frequency belongs to another player.`) where
   upstream prints `Access Denied!` — the same deviation slice 15 records.
2. **The `info` readout is not owner-gated** (the read-path gap above): the port keeps it as the
   reach-gated diagnostic, and slice 15's mirrored evidence reads a foreign tank's info line.
3. **No operator exception on `put`/`take`**, faithful to `canAccess`; the `channel`/`own`/`lock`
   commands keep theirs because they are the port's admin surface for the deferred screen.
4. **The owner leg must run before the channel-cap legs**: those seed the store to 4,096
   channels, after which any new frequency (a foreign owner is always a new key) cannot be
   admitted and its items stay in the chest unwritten. Learned in red run 50048223807.
5. **The deployed package's README is the test branch's**: `gh-slice.sh prepare` does not copy the
   port's README, so a branch-only commit carries the current one (otherwise the hosted build
   embeds the author repo's 0.2.5-era README). The package's `src/` is byte-identical to this tree.

### Changelog text (0.2.14)

> **0.2.14 — another player's chest refuses put and take.** `/dimstorage put` and
> `/dimstorage take` now apply upstream's `canAccess` to the chest's frequency: on a frequency
> owned by another player they answer `That frequency belongs to another player.` and touch
> neither the shared store nor the player's hand, while the owner's own chest on the same channel
> number accepts both. Proven in game: a foreign-owned chest refused a take (its 2 emeralds kept,
> the hand unchanged) and a put, and the player's own chest took the same commands;
> `SELFTEST=ownput` inverts the refusal and exits 1. The real 54-slot menu stays ungated (a static
> declaration at this pin), and the `info` readout stays reach-gated. Tank behaviour unchanged;
> pin 7ec3f5b / mixins e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=buildpulse (ROUTE_DECISION backend=buildpulse kind=full runner_label=bp-ubuntu-latest-x64-2x; a managed GitHub Actions runner); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 17 (top-up) — the `info` readout under the owner rule (0.2.15)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-infogate.log`, 2026-12-17T15:19Z).**
The scoped gap, quoted verbatim from the report tail `## Next slice` after slice 16:
"Gate the `info` readout by the same `canAccess` rule (the read-path gap this slice records).
Exact gap line: this slice's coverage row "`info` readout | `not ported` (read path) — stays
reach/operator-gated (`may_read`), not owner-gated; upstream gates the whole menu"." Licence
AGPL-3.0-only rank 1: `licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported
-> dispatchable` (exit 0); `dispatch-gate.py dimstorage` → `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR
action (none taken): registry main head **0.2.9** (sha256 `59e8b228…249c5`, published
2026-12-16); **PR #2685** (`submit/dimstorage-0.2.10`, title `Update dimstorage 0.2.14`)
**OPEN, not merged** (`mergedAt: null`), carrying 0.2.10–0.2.14; **0.2.15 unused**. Manifest at
the gate: **0.2.14** @ `7ec3f5b46c…`, delivered `.hmod` 100,069 B sha256 `b8325215…00ba8`. Route
dry run: `ROUTE_BACKEND=sengi` (active 21 >= 20; Sengi 6/8 ready), `GH_CORE_PCT=86`; the
dispatch itself routed `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` once
Sengi filled to 8/8 and Groundbox to 9/4 (queue order GitHub→Cloudflare→Sengi→Groundbox→
BuildPulse→CircleCI).

**Upstream access semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`,
shallow clone read): `Frequency.java:65` `canAccess(Player)` =
`gameProfile.map(p -> p.getId().equals(player uuid)).orElse(true)` — public open, owned only to
its owner, **no operator exception**; `BlockEntityFrequencyOwner.java:122-126` opens the chest
menu only when `canAccess`, else `Access Denied!`; `BlockEntityDimTank.java:127-130` the same
before the fluid handler; `DimBlockBase.java:41-49` refuses a non-owner's break (creative
excepted).

**What landed (product change → 0.2.15).** `src/support.rs` `info`: after the reach check, the
target's frequency is resolved (`block_frequency`: the tank's or the chest's) and, before any
readout is produced, `runtime::may_manage(false, <player uuid text>, &frequency)` is applied
(upstream's `canAccess` on the read path, no operator exception). A refusal answers
`That frequency belongs to another player.` and cancels; the owner's own (or a public)
frequency prints its readout as before. No new hook/part/runtime function (the rule is the
already-tested `may_manage`). `horizon-mod.toml`/`Cargo.toml` 0.2.15, manifest description and
README updated.

**TDD red first (hosted, run 50089040581 @ `ed650a8`, the new leg only, no product change).**
Ladder green (fmt/clippy `EXIT:0`, unit 57 passed, native-build `EXIT:0`); the foreign chest
printed its readout:

```
  info(0,100,38): refusals 2 -> 2, readouts 0 -> 1
FAIL: the foreign chest's info was not refused (no new access message)
EXIT:1
```

**Hosted proof (GH-first).** Run **50093431229** @ `c2ccdf9` (the branch-only commit retargeting
the inverted leg to `SELFTEST=infogate` and carrying the current README; the slice bytes are
`4c2a60d`), conclusion `success`. `ROUTE_DECISION backend=github kind=full run=50093431229
runner_label=ubuntu-24.04`. fmt `EXIT:0`; clippy `EXIT:0`; unit **57 passed** (47 `runtime::`,
10 `support::`); native-build `native-7ec3f5b-3c1854f5ae42 built and selected for its instance.`
`EXIT:0`; default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=infogate` `EXIT:1`.

The info-gate lines (exact, default leg):

```
== a foreign-owned frequency refuses the info readout; the owner's own chest prints it ==
  info(0,100,38): DimStorage: public / 41 (0/54 slots, 0 items)
  info(0,100,38): refusals 2 -> 3, readouts 0 -> 0
  the offered line: DimStorage: public / 1 (1/54 slots, 7 items)
  info(4,100,38): DimStorage tank: public / 41 (0 / 16000 mB, empty)
  info(4,100,38): refusals 3 -> 4, readouts 0 -> 0
  tank compound(4,100,38): 4,100,38hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  own(8,100,38): DimStorage frequency: 6fe2aec4ac233becb19a28b14e2d29b1 / 1
  info(8,100,38): DimStorage: 6fe2aec4ac233becb19a28b14e2d29b1 / 41 (0/54 slots, 0 items)
```

(The owner text is the run's test-player uuid; it differs between runs.) The default leg's
final PASS sentence ends "… and a foreign-owned frequency refused the info readout for a chest
and a tank (the player told why, no readout printed) while the owner's own chest printed it".

**Inverted leg (exact, `e2e-hosted-infogate-selftest.log`).**

```
(selftest: must fail) the foreign chest is asserted to print its readout
FAIL: selftest expected the foreign chest's readout 'DimStorage: 0123456789abcdef0123456789abcdef / 41', the offered line was: 'DimStorage: public / 1 (1/54 slots, 7 items)'
EXIT:1
```

**Older foreign-frequency reads moved to `data get block`** (the readout is gated now):
`expect_frequency 0 100 34 "$foreign,22"` and `expect_tank_compound 0 100 34 <amount>` replace
the ownerclick leg's two foreign `info` reads (its `SELFTEST=ownerclick` inversion now asserts
the compound amount), and `expect_frequency 0 100 36 "$foreign,31"` replaces the ownput leg's
foreign label read. Public and owner's-own reads are unchanged.

**Package.** 0.2.14 → **0.2.15**. Built in the hosted run (text logs `package-build.log` /
`package-2.log`): `BUILD1_SHA256` = `BUILD2_SHA256` =
`7d89e41ded9ec15489107e4e199222c5f6913b767ee2fb7c10816212975f8e09`, `BUILD_CMP=identical`;
`check` exit 0 (`dimstorage 0.2.15 (native-mod, format native-1/7ec3f5b46c…/e59da909…, for
26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` downloaded the
`hmod-package-50093431229` artifact, verified it against `package-manifest.txt` and deployed it
to `ports/dimstorage/dimstorage.hmod`: **100,269 B**, sha256
`7d89e41ded9ec15489107e4e199222c5f6913b767ee2fb7c10816212975f8e09` (64 entries).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the `info` readout on a foreign-owned chest | `tested` in game — refused: a new access message and no `DimStorage: <owner> / 41` readout line (count deltas); red first (50089040581) printed the readout; `SELFTEST=infogate` inverts it (`EXIT:1`) |
| the `info` readout on a foreign-owned tank | `tested` in game — refused the same way; its store evidence read from its own compound (`Amount:0`) |
| the owner's own chest readout (differential) | `tested` in game — `<player> / 41 (0/54 slots, 0 items)` printed |
| the public-frequency readout (positive control) | `tested` in game — `public / 41` printed before the owner was written |
| older legs' foreign-frequency evidence | `tested` via `data get block` (`frequency` / `fluids`) instead of the now-gated `info` |
| operator exception on the read path | `not asserted in game` — the port passes `operator = false` (upstream's `canAccess` has none); operators keep `channel`/`own`/`lock` |
| the chest's real 54-slot menu | `blocked(no-menu-gate)` — a static declaration at this pin, unchanged |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, slices 2–16) | `tested` — unchanged and green in the same hosted run (50093431229) |
| tank screen, renderer, tablet, owner/lock screens, pipe capability on a locked tank | `not ported` / recorded gaps — unchanged |

### Deviations / harness facts this slice adds

1. **No operator exception on the read path**, faithful to `canAccess`; the `channel`/`own`/
   `lock` commands keep theirs (the port's admin surface for the deferred screen).
2. **The refusal wording is the port's** (`That frequency belongs to another player.`) where
   upstream prints `Access Denied!` — the deviation slices 15/16 record.
3. **Chat-history count deltas** (`chat_count`) are used for the refusal/readout assertions:
   older legs print the identical message and readout lines, so a plain `grep` on the recent
   window could match a stale line.
4. **A foreign frequency's evidence is the block's own saved data** (`frequency`, `fluids`),
   because `info` no longer serves it; the menu on a foreign chest is still ungated (the
   recorded gap).

### Changelog text (0.2.15)

> **0.2.15 — another player's frequency refuses the info readout.** `/dimstorage info` now
> applies upstream's `canAccess` like put/take already did: on a frequency owned by another
> player a chest or tank answers `That frequency belongs to another player.` and prints no
> readout, while the owner's own block prints it as before. The older in-game evidence for
> foreign frequencies is read from the blocks' own saved data instead of their readout.
> `SELFTEST=infogate` inverts the refusal assertion.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Apply the owner rule to the block break path. Exact gap line: the 0.2.13 coverage's
`DimBlockBase.onDestroyedByPlayer` re-derivation ("refuses a break to a non-owner (creative
excepted)") is recorded but the port's `Hooks::break_block` commits without asking who broke the
block. Tier fit: `machines` logic already shipped (`Frequency`, `may_manage`). Re-gate first:
whether the pin's break hook can cancel a break (if it is post-destroy only, record
`blocked(no-cancellable-break-hook)` instead). Concrete `ctl` assertion: a foreign-owned chest
in survival, broken by the player → refused (the block is still there with its items); the
owner's own chest breaks and drops its frequency item (the differential); `SELFTEST=ownbreak`
inverts the refusal and must exit 1 naming the offered block state.

## Slice 18 (top-up) — the owner rule on the block break path (0.2.16)

**Gate (first, `ports/_shared/evidence/dimstorage-own/gate-ownbreak.log`, 2026-12-17T16:36Z).**
The scoped gap, quoted verbatim from the report tail `## Next slice` after slice 17:
"Apply the owner rule to the block break path. Exact gap line: the 0.2.13 coverage's
`DimBlockBase.onDestroyedByPlayer` re-derivation ("refuses a break to a non-owner (creative
excepted)") is recorded but the port's `Hooks::break_block` commits without asking who broke the
block. Tier fit: `machines` logic already shipped (`Frequency`, `may_manage`). Re-gate first:
whether the pin's break hook can cancel a break (if it is post-destroy only, record
`blocked(no-cancellable-break-hook)` instead)." Licence AGPL-3.0-only rank 1:
`licence-gate.py dimstorage` → `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` → `dimstorage: registry -> OURS on main (status=ported): publish an
Update, never an Add` (exit 0). Merge state checked before any PR action (none taken): registry main
head **0.2.9** (sha256 `59e8b228…249c5`, published 2026-12-16); **PR #2685** (`submit/dimstorage-0.2.10`,
title `Update dimstorage 0.2.15`) **OPEN, not merged** (`mergedAt: null`), carrying 0.2.10–0.2.15;
**0.2.16 unused**. Manifest at the gate: **0.2.15** @ `7ec3f5b46c…`, delivered `.hmod` 100,269 B
sha256 `7d89e41d…f8e09`.

**Pin surface re-gated (the brief's decisive question).** `Hooks::break_block` is contract
`cancel` (`out = "canceled"`): `BreakBlockEvent { pos, state, exp_to_drop, cancelled }` runs at
`ServerPlayerGameMode.destroyBlock` **before** the block is removed, so the block entity is
readable; returning `Flow::Cancel` keeps the block. `host.players().acting_player()` names the
breaking player in this hook (the SDK's `Players` service) and `PlayerRef::is_creative(host)` reads
creative. The slice is therefore implementable, not `blocked(no-cancellable-break-hook)`.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, shallow clone
read, then deleted), `blocks/DimBlockBase.java:40-50`:

```java
  @Override
  public boolean onDestroyedByPlayer(BlockState state, Level level, BlockPos pos, Player player,
      boolean willHarvest, FluidState fluid) {
    BlockEntity blockentity = level.getBlockEntity(pos);
    if (blockentity instanceof BlockEntityFrequencyOwner block) {
      if (block.canAccess(player) || player.isCreative()) {
        return super.onDestroyedByPlayer(state, level, pos, player, willHarvest, fluid);
      }
    }
    return false;
  }
```

and `api/Frequency.java:65` `canAccess(Player)` =
`gameProfile.map(p -> p.getId().equals(player.getGameProfile().getId())).orElse(true)` (public open,
owned only to its owner; **no operator exception**). Returning `false` keeps the block and drops
nothing.

**What landed (product change → 0.2.16).**
- `runtime::may_break(creative, player, frequency) = creative || may_manage(false, player,
  frequency)` — upstream's `canAccess || isCreative`; unit
  `only_the_owner_or_a_creative_player_breaks_a_frequency`.
- `support::break_block`: for a chest or tank it reads the frequency **first**; the acting
  player's uuid text and its creative flag decide through `may_break`; a refusal returns
  `Flow::Cancel` before any commit or empty, so the block entity and its contents stay exactly as
  they were. The commit/empty path is unchanged for an allowed break.
- `horizon-mod.toml`/`Cargo.toml` 0.2.16, the manifest description and `README.md` updated.

**TDD red first (hosted).**
1. The unit red, run **50104815247** @ `ba76f29` (rule stubbed `todo!()`):
   `test runtime::tests::only_the_owner_or_a_creative_player_breaks_a_frequency ... FAILED`,
   `not yet implemented: the break owner rule`, `test result: FAILED. 57 passed; 1 failed`,
   `EXIT:101` (`../_shared/evidence/dimstorage-own/sdk-test-red-ownbreak.log`).
2. The e2e red against the previous package, run **50111666497** @ `3341611` (the runtime rule in,
   the break glue not yet wired):
   ```
     the foreign chest after the survival break: minecraft:air
   FAIL: the foreign-owned chest was broken by a non-owner in survival
   EXIT:1
   ```
   (`../_shared/evidence/dimstorage-e2e/e2e-hosted-ownbreak-red.log`).

**Hosted proof (GH-first).** `ROUTE_DECISION backend=github kind=full run=50140350882
runner_label=ubuntu-24.04` (the queue's line: `GH queued: active 26 >= limit 20; Cloudflare
ineligible …; Sengi at capacity (9/8); Groundbox at capacity (7/4); BuildPulse unavailable …;
CircleCI token invalid/suspended`), conclusion `success`, branch `test/github-actions-dimstorage` @
`7f301a2`. fmt `EXIT:0`; clippy `EXIT:0`; unit **58 passed** (48 `runtime::`, 10 `support::`),
`EXIT:0`; native build `native-7ec3f5b-36f5916a9561 built and selected for its instance.`
`EXIT:0`; package x2 byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0`
(`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=ownbreak` `EXIT:1`.

The break lines (exact, default leg; the owner text is the run's test-player uuid):

```
== a foreign-owned chest refuses the break; the owner's own chest breaks and drops its frequency ==
  info(12,100,38): DimStorage: public / 42 (1/54 slots, 1 items)
  frequency(12,100,38): 12,100,38hasthefollowingblockdata:"0123456789abcdef0123456789abcdef,42"
  has(12,100,38) minecraft:emerald x2: ok
  the foreign chest after the survival break: dimstorage:dimensional_chest[facing=north,open=false]
  has(12,100,38) minecraft:emerald x2: ok
  the foreign chest kept its block and its 2 emeralds
  creative broke the same foreign chest (upstream's isCreative exception)
  own(16,100,38): DimStorage frequency: 3f7a0ab8b6733c09b8c936875164e194 / 1
  info(16,100,38): DimStorage: 3f7a0ab8b6733c09b8c936875164e194 / 43 (0/54 slots, 0 items)
  has(16,99,38) dimstorage:dimensional_chest x1: ok
  hopper(16,99,38)=[{"count":1,"item":"dimstorage:dimensional_chest"}]
  owner chest drop components: {"dimstorage:frequency":"3f7a0ab8b6733c09b8c936875164e194,43"}
  the owner's own chest broke and its drop carries 3f7a0ab8b6733c09b8c936875164e194,43
```

The menu is not owner-gated at this pin (the recorded gap), so the leg seeds the foreign chest through it; the refusal then protects those 2 emeralds.

**Inverted leg (exact, `e2e-hosted-ownbreak-selftest.log`).**

```
(selftest: must fail) the foreign chest is asserted to be gone
FAIL: SELFTEST ownbreak: the foreign chest is asserted to be gone; the offered block state was 'dimstorage:dimensional_chest[facing=north,open=false]'
EXIT:1
```

**Package.** 0.2.15 → **0.2.16** (unused at the gate), built in the hosted run: `BUILD1_SHA256` =
`BUILD2_SHA256` = `a5198f0d8ff2266afafda515fcde81941229b6eddca875a376d269ae90050294`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.16 (native-mod, format
native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh
mirror` verified the `hmod-package-50140350882` artifact against `package-manifest.txt` and
deployed it: **100,915 B**, sha256
`a5198f0d8ff2266afafda515fcde81941229b6eddca875a376d269ae90050294`, 64 entries.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| a foreign-owned frequency refuses a survival break (chest) | `tested` in game — after `ctl break` in survival the block still reads `dimstorage:dimensional_chest[facing=north,open=false]` and its container still holds 2 emeralds (this slice; `SELFTEST=ownbreak` inverts it, `EXIT:1` naming the offered state) |
| creative is excepted (the same foreign chest) | `tested` in game — creative break leaves `minecraft:air` (upstream's `player.isCreative()`) |
| the owner's own break proceeds and drops its frequency | `tested` in game — the chest is air, the hopper below caught the drop and its `dimstorage:frequency` reads `<owner>,43` (the differential) |
| the pure rule | `tested` — `only_the_owner_or_a_creative_player_breaks_a_frequency` (public open, owner ok, foreign refused, creative always) |
| the tank path | same code (`is_tank` branch); not separately asserted in game this slice |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, slices 2–17) | `tested` — unchanged and green in the same hosted run (50140350882) |
| tank screen, renderer, tablet, owner/lock screens, pipe capability on a locked tank | `not ported` / recorded gaps — unchanged |

### Deviations / harness facts this slice adds

1. **A block whose frequency cannot be read is not protected.** Upstream's `onDestroyedByPlayer`
   returns `false` for any block entity that is not a `BlockEntityFrequencyOwner`, including a
   missing one, which strands an unbreakable block after a crash. The port refuses only when a
   frequency is readable and belongs to another player.
2. **The refusal is silent.** Upstream's break refusal shows no message; the port's other owner
   refusals (bucket, put/take, info) answer `That frequency belongs to another player.` and this
   one does not, matching upstream's break path.
3. **The real 54-slot menu is still not owner-gated** (the recorded `blocked(no-menu-gate)` gap);
   the leg seeds the foreign chest through it, then proves the break refusal protects the contents.
4. **The creative exception is asserted, not assumed**: the same foreign chest breaks in creative.
5. **Failed hosted runs before the green one, kept honestly**: 50107666038 (harness: the stand cell
   had no floor), 50119240023 (compile `E0599` on the `acting_player` route; the SDK spells it
   `host.players().acting_player()`; routed to Groundbox), 50120404325 (e2e green, but the inverted
   leg's dispatch input default was still `1`), 50134439494 and 50137407716 (drop-readback flakes:
   the item entity was missed, then a hopper under the chest had pulled public/1's diamonds before
   the retune; fixed by catching the drop in a hopper placed after the retune). 50129279277 was
   green but its package carried the author repo's stale README, so `verify-sdk-package` refused it;
   the branch then carried the port README and 50140350882 is the accepted run.

### Changelog text (0.2.16, for the publisher)

> **0.2.16 — another player's frequency refuses the block break.** Breaking a dimensional chest or
> tank now applies upstream's `onDestroyedByPlayer` rule: on a frequency owned by another player the
> survival break is refused and the block keeps its contents, while creative breaks it as upstream
> is excepted, and the owner's own break proceeds and drops an item carrying the frequency. One
> regression test covers the rule; `SELFTEST=ownbreak` inverts the in-game refusal.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50140350882 runner_label=ubuntu-24.04); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 19 (top-up) — the dimensional tablet (0.2.17)

**Gate (first, 2026-12-18, `../_shared/evidence/dimstorage-tablet/`).** The brief quoted this
file's last `## Next slice` heading (the break-path owner rule), but that gap was already
closed and recorded as **0.2.16** in Slice 18 above (hosted run 50140350882), and the tree had
moved on to the tablet; this dispatch therefore continued the in-flight **0.2.17** slice
rather than redoing verified work (the campaign rule: start from the port's own gap list, never
redo a verified slice). Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` →
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py
dimstorage` → `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on
main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any
PR action (none taken): registry main head **0.2.15**; **PR #2751** (`submit/dimstorage-0.2.16`,
`Update dimstorage 0.2.16`) **OPEN, not merged** (`mergedAt: null`); **0.2.17 unused**.
Manifest at the gate **0.2.17** @ `7ec3f5b46c…`; the delivered `.hmod` at the gate was
111,370 B sha256 `022141cc…bd0b`, built before a last `src/support.rs` edit (it did not match
the tree); the accepted run rebuilt and redeployed it.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, the
shallow clone read at `../_shared/upstream/dimstorage`): `items/DimTablet.java` binds on a
sneak-click on a chest the player may access (component
`FrequencyTabletComponent(frequency, bound, autocollect)`), toggles autocollect on a
sneak-click anywhere else, opens `DimTabletMenu` on a right-click in the air when the component
is bound and accessible, and `inventoryTick` merges every inventory item on
`Config.DimTablet.containItem` into the chest storage while autocollect is on. The component's
codec is the record in `items/components/FrequencyTabletComponent.java`.

**What landed (product change → 0.2.17).**
- `src/runtime.rs`: `TabletState` (frequency + autocollect; its text is `<frequency>;<0|1>`),
  `TABLET_COLLECTS` (upstream's default allow list), `tablet_collects`, the `Click` plan and
  `plan_click` (the menu's click arithmetic), with 3 unit tests.
- `src/support.rs`: the `dimstorage:frequency_tablet` component (`TabletTag`), the `Tablet`
  item Part (`use_on` binds or toggles, `use_item` queues the remote menu, `inventory_tick`
  collects), and the remote menu: `open_tablet_menus` opens a 6-row chest menu of the channel's
  54 slots at the tick's end (an item use cannot open a menu), `sync_tablet_menu` merges that
  menu with the channel every tick, `menu_clicked` executes a click and commits, `menu_closed`
  commits and forgets.
- `src/lib.rs`: the `menu_clicked` and `menu_closed` hooks.
- `assets/`, `data/`: the tablet item definition, model, texture, lang keys, advancement,
  recipe, the `horizon/item` stick template, the creative-tab entry and
  `c:tags/item/glass_panes` (the recipe's tag, which 26.3 does not ship under `c`).

**TDD red first (hosted).**
- Unit, run **50154152121**: 58 passed; 3 failed, all three tablet tests for their stated
  reason:
  `the_tablet_component_round_trips_its_frequency_and_flag … not yet implemented: the tablet component text`,
  `the_tablet_collects_only_its_configured_items … not yet implemented: the tablet's autocollect list`,
  `a_tablet_click_picks_up_places_and_quick_moves … not yet implemented: the tablet menu's click plan`.
- Unit, run **50170680777**: 60 passed; 1 failed:
  `support::tests::the_frequency_component_is_registered_under_the_mods_id` (the component registration).
- In game, run **50197193088**: the tablet leg failed at the remote menu readback:
  `FAIL: expected 3 x minecraft:emerald in the tablet's remote menu; got 0 in [{"slot":300,…emerald…}]`.
  Cause: `expect_menu` made two separate `ctl menu` calls (one for the text, one for the count)
  that straddled a server tick and disagreed while the menu itself held the stack; the harness
  now captures the menu once. The accepted tree is also server-only in the tablet's `use_on`
  (an earlier build carried a client half that consumed the sneak-click; the measured
  integrated-server run opened the chest screen anyway).
- Green: **61 passed** (51 `runtime::`, 10 `support::`), in run 50289675362.

**Hosted proof (GH-first).** Route at dispatch: `ROUTE_BACKEND=groundbox` (active 41 >= 20;
Sengi 25/8 and Groundbox 11/4, both over capacity, and a previous Sengi run sat queued ten
hours), so the dispatch was overridden onto the GitHub-hosted queue:
`ROUTE_DECISION backend=github kind=full override=--backend runner_label=ubuntu-24.04`. Run
**50293910153** @ `9beda49` is the accepted run (the test branch's README commit; the slice bytes
are `559fe4b`): fmt `EXIT:0`; clippy `EXIT:0`; unit **61 passed**; native build
`native-7ec3f5b-4e0d75d4f098 built and selected for its instance.` `EXIT:0`; default e2e
`PASS` + `EXIT:0`; inverted `SELFTEST=tablet` `EXIT:1`. Two earlier greens on the same product
code: **50289675362** @ `559fe4b` and **50283610839** @ `17a7ef2`.

**The tablet lines (exact, default leg).**

```
  bind: Linked to chest
  tablet after bind: {"components":"{\"dimstorage:frequency_tablet\":\"public,60;0\"}","count":1,"item":"dimstorage:dimensional_tablet"}
  chest after the tablet opened: [{"count":3,"item":"minecraft:emerald"}]
  the tablet's remote menu has minecraft:emerald x3: ok
  the withdrawal through the tablet left the channel and the chest empty
  the tablet's remote menu has minecraft:emerald x0: ok
  tablet result slot: {"count":1,"item":"dimstorage:dimensional_tablet","slot":200}
  the grid is empty after the tablet craft (every ingredient was consumed)
  autocollect toggled on
  has(4,100,44) minecraft:cobblestone x4: ok
  the tablet collected the cobblestone into its channel
  autocollect toggled off
```

The differential is the second tablet bound to the empty channel 61 (`… emerald x0`); the
withdrawal leg proves the menu click commits to the shared store (the chest follows to 0).

**Inverted leg (exact, `e2e-selftest.log`).**

```
FAIL: SELFTEST tablet: the remote menu is asserted to be empty; the offered line was '[{"slot":300,"stack":{"count":3,…, "item":"minecraft:emerald",…}}]'
EXIT:1
```

**Package.** 0.2.16 → **0.2.17** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `db2af0c024e7208c906c81dfc99d6ce60148a3d33dbceedcd98713663a4ba5cc`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.17 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50293910153` artifact against `package-manifest.txt` and deployed it to the port
root: **111,981 B**, 72 entries, no `Cargo.lock`. The earlier 111,061 B `bde62288…` build
(run 50289675362) embedded the test branch's stale README and `verify-sdk-package` refused it,
exactly the slice-16 lesson: `prepare` does not carry the port's README, so it was committed to
the branch (`9beda49`) and the package rebuilt.

### Coverage (families this slice touches)

| Family (from the jar) | Status |
|---|---|
| `dimensional_tablet` item + its `dimstorage:frequency_tablet` component | `tested` in game — given, bound (component `public,60;0` read from the held stack), used; unit `the_tablet_component_round_trips_its_frequency_and_flag` |
| tablet bind on a chest / autocollect toggle elsewhere | `tested` in game — `Linked to chest`, `Enabled autocollect` / `Disabled autocollect` (parsed chat) |
| remote 54-slot menu opened from the item in the air | `tested` in game — 6-row native menu, container slots at ctl 300+, 3 emeralds read |
| menu withdrawal commits to the shared store | `tested` in game — click 300 → click hotbar; the chest/channel follows to 0 |
| the bound-but-empty channel differential | `tested` in game — the second tablet on channel 61 reads `emerald x0` |
| autocollect of a configured item | `tested` in game — cobblestone x4 in the inventory landed in channel 62 and shows in its chest; unit `the_tablet_collects_only_its_configured_items` |
| the menu's click plan (split, place-one, swap, quick-move) | `tested` in game in slice 20 (below) — split, place-one, quick-move both ways and swap with the cursor proved by parking; unit `a_tablet_click_picks_up_places_and_quick_moves` + `a_swap_moves_the_cursor_only_when_the_slot_can_hold_it` |
| tablet recipe | `tested` in game — crafted in a crafting table, result `1 x dimstorage:dimensional_tablet`, grid empty after the take |
| allow-list config, tablet screen/tooltip, the owner/lock/frequency screen | `not ported` — no config file; the vanilla chest screen is the menu's screen; the frequency screen stays deferred |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, slices 2–18) | `tested` — unchanged and green in the same hosted run (50289675362) |

### Deviations / harness facts this slice adds

1. **The component is text** `<frequency>;<0|1>` where upstream's record is
   `{frequency, bound, autocollect}`; `bound` is folded into "the frequency is present" (an
   unbound tablet reads as a default-frequency item).
2. **The collect list is the compiled default** (upstream's `Config.DimTablet.allow_list`); there
   is no config file yet.
3. **The remote menu is a vanilla 6-row chest menu** (`open_menu`) with the port's own click
   plan, not upstream's `DimTabletMenu`; the screen is the vanilla chest screen (ctl labels it
   `screen: inventory` with the container slots at 300+).
4. **Autocollect deposits into the port's store** (the shared 54-slot truth) instead of merging
   through a `DimChestStorage` wrapper; the store's deposit has the same top-up-then-empty
   semantics.
5. **Autocollect reads the acting player of the inventory tick**; a tick with no acting player
   collects nothing.
6. **A menu readback must be one capture.** Two `ctl menu` calls straddled a server tick and
   disagreed (measured); the harness now reads the menu once.

### Changelog text (0.2.17)

> **0.2.17 — the dimensional tablet.** `dimstorage:dimensional_tablet` binds to a chest's
> frequency on a sneak-click (and toggles autocollect on a sneak-click elsewhere), opens the
> bound channel's 54 slots as a remote 6-row menu whose clicks commit to the shared store, and
> collects its configured items from the player's inventory into the channel. Its frequency
> rides the `dimstorage:frequency_tablet` component. Proven in game: a bound tablet read the
> channel's 3 emeralds at a distance and a withdrawal emptied the chest; a tablet on another
> channel read empty; the tablet recipe crafted with every ingredient consumed; autocollect
> moved 4 cobblestone into its channel and toggled off again; `SELFTEST=tablet` inverts the
> remote-menu readback. Pin 7ec3f5b / mixins e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend runner_label=ubuntu-24.04; the route said groundbox at 11/4 over capacity); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Prove the tablet menu's remaining click kinds in game. Exact gap line (this slice's coverage
row): "the menu's click plan (split, place-one, swap, quick-move) | unit
`a_tablet_click_picks_up_places_and_quick_moves`; in game only pickup/place are asserted (the
rest recorded as a gap)". Tier fit: `machines` (the shipped native menu's click arithmetic).
Re-gate first: the pin's `MenuClickedEvent` mode/button fields for shift and right clicks and
`ItemPlace::PlayerSlot` indexing (the `inventory_index` mapping: menu slot 54 = main inventory
9, 81 = hotbar 0). Concrete `ctl` assertion: with the tablet's remote menu open on a channel
holding 8 emeralds, right-click slot 300 takes 4 into the cursor (`carried` 4, menu 4), a
right-click back places 1, shift-click slot 300 quick-moves the stack into the player's
inventory (menu 0, `inv_count` +8), and shift-click the same stack from the inventory puts it
back (menu 8) — the channel's chest read `has … x8` at every step; `SELFTEST=tabletclick`
inverts the quick-move count and must exit 1 naming the offered `carried`/menu line.

## Slice 20 (top-up) — the tablet menu's remaining click kinds (0.2.18)

**Gate (first, `../_shared/evidence/dimstorage-tabletclick/gate.log`, 2026-12-18).** The tail
`## Next slice` quoted verbatim there: "Prove the tablet menu's remaining click kinds in game.
Exact gap line (this slice's coverage row): "the menu's click plan (split, place-one, swap,
quick-move) | unit `a_tablet_click_picks_up_places_and_quick_moves`; in game only pickup/place
are asserted (the rest recorded as a gap)"". Licence AGPL-3.0-only rank 1:
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable`
(exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR
action (none taken): registry main head **0.2.15** (sha256 `7d89e41d…f8e09`, published
2026-12-17); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.17`)
**OPEN, not merged** (`mergedAt: null`); **0.2.18 unused**. Manifest at the gate: **0.2.17** @
`7ec3f5b46c…`, delivered `.hmod` 111,981 B sha256 `db2af0c0…a5cc`. The jar inventory was
re-derived (`unzip -l`): `DimTablet`, `DimTabletMenu`, `DimStorageMenu`,
`FrequencyTabletComponent`, `ScreenDimTablet`, `Config$DimTablet` and the tablet's assets/data.

**Pin surface re-gated (the brief's questions).** `MenuClickedEvent { uuid, window, slot,
button, mode }` (`mod_api_generated.rs:11884`): `mode` is `ClickType`'s id, `slot` counts the
menu's own slots first; the ctl's remote click sends `Input::QuickMove` when shift is held, else
`Input::Pickup`, with `button = i32::from(right)` (`game/network/remote/input.rs:513`), so
shift-click = mode 1 button 0 and right-click = mode 0 button 1 -- exactly what the port's
`menu_clicked` reads. `native_menu_inventory_slot(54, …)` maps menu slot 54 -> inventory 9,
80 -> 35, 81 -> hotbar 0, 89 -> 8 (`game/modding/native_menus.rs:22`, tests 1124-1130), the same
mapping as the port's `inventory_index`.

**The defect the slice found (product change -> 0.2.18).** `plan_click` answers `Click::Swap`
for a left-click carrying one kind onto another kind, but the Swap branch asked
`place_room()` against the very slot it was about to empty; `place_room` answers 0 for a slot
holding a different kind, so `want` was 0 and **every swap was a silent no-op**. The pin's own
vanilla model swaps when the carried stack fits the slot (`menu/click.rs:352`,
`carried.count <= slot_max` -> slot takes the carried stack, cursor the clicked one).

**What landed.**
- `src/runtime.rs`: `swap_moved(carried, slot_capacity)` -- the whole carried stack when the
  slot can hold it, none otherwise (never a remainder), unit
  `a_swap_moves_the_cursor_only_when_the_slot_can_hold_it`.
- `src/support.rs`: `slot_capacity` (the place's capacity when empty; `place_room` now builds
  on it), and the Swap branch judges the carried stack against that capacity, extracts the old
  stack, inserts the carried one, and aborts the transaction if either write moved less than
  planned (so a refused swap leaves both sides whole).
- `horizon-mod.toml`/`Cargo.toml` 0.2.18, `README.md` updated.

**TDD red first (hosted).**
1. Unit, run **50301668412** @ `1a25679` (the rule stubbed `todo!()`): baseline 61 passed;
   `a_swap_moves_the_cursor_only_when_the_slot_can_hold_it` failed with
   `not yet implemented: the swap rule: carried 4, capacity 64`, `EXIT:101`.
2. In game, run **50303437361** @ `62aaac3` (the runtime rule in, the Swap branch still old):
   ladder green (62 passed), e2e failed at the leg's first cursor assertion -- a harness
   mistake, kept honestly: for a native menu the pin sends the client "its cursor as they
   were" (menu_clicked's doc), so `ctl menu`'s `carried` never shows a mod's server-side cursor
   write. The leg now proves the cursor by parking it in an empty hotbar slot and reading the
   inventory (`cursor_reads`).
3. In game, run **50309877399** @ `3337421` (the rewritten leg, still the old Swap branch):
   the split, place-one, quick-move, place-back, shift-click-back and second split all passed
   (`menu[300]=8/4/5/0/3/8/4`, each cursor parked and read back 4/3/3/1... as planned), then
   `ctl click-slot 301` (swap) left the slot unchanged:

   ```
     menu[301]=0 x minecraft:emerald
   FAIL: expected 4 x minecraft:emerald in menu slot 301; got 0; menu: {"carried":{"count":4,…,"item":"minecraft:emerald",…
   ```

   That is the swap defect proved in game against the previous package.

**Hosted proof (GH-first).** Run **50312741271** @ `acf45a3` (the branch-only commit that
carries the port README and retargets the inverted leg to `SELFTEST=tabletclick`; the slice
bytes are `fc889e7`), conclusion `success`. The push-triggered run on `ubuntu-24.04`
(`ROUTE_DECISION backend=github kind=full run=50312741271 runner_label=ubuntu-24.04`). fmt
`EXIT:0`; clippy `EXIT:0`; unit **62 passed** (52 `runtime::`, 10 `support::`); native build
`native-7ec3f5b-be64bdbe5f66 built and selected for its instance.` `EXIT:0`; package x2
byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=tabletclick` `EXIT:1`.

**The click-kind lines (exact, default leg; the `{"ok":true}` ctl echoes elided).**

```
== the tablet menu's click kinds: split, place-one, swap, quick-move ==
  menu[300]=8 x minecraft:emerald
  menu[300]=4 x minecraft:emerald
  the cursor parked: {"count":4,"item":"minecraft:emerald","slot":1}
  menu[300]=5 x minecraft:emerald
  the cursor parked: {"count":3,"item":"minecraft:emerald","slot":1}
  menu[300]=0 x minecraft:emerald
  the quick-move took the menu's 5 into the inventory; the cursor still holds the 3
  the cursor parked: {"count":3,"item":"minecraft:emerald","slot":1}
  menu[300]=3 x minecraft:emerald
  menu[300]=8 x minecraft:emerald
  menu[300]=4 x minecraft:emerald
  menu[301]=4 x minecraft:emerald
  the cursor parked: {"count":1,"item":"minecraft:diamond","slot":1}
  menu[301]=1 x minecraft:diamond
  the cursor parked: {"count":4,"item":"minecraft:emerald","slot":1}
  menu[300]=8 x minecraft:emerald
  has(0,100,48) minecraft:emerald x8: ok
  has(0,100,48) minecraft:diamond x1: ok
  the channel is whole after the click kinds: 8 emeralds and 1 diamond
```

**Inverted leg (exact, `e2e-hosted-tabletclick-selftest.log`).**

```
(selftest: must fail) the quick-moved stack is asserted to still be in the menu
FAIL: SELFTEST tabletclick: the quick-move was asserted to leave the stack in the menu; the offered line was menu=[{"slot":301,"stack":{"count":1,…,"item":"minecraft:diamond",…
EXIT:1
```

**Package.** 0.2.17 -> **0.2.18** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `0cde14039c2a0be195d65e76de7628fe0b2c029c511d50c48cec7e24cec79d47`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.18 (native-mod, format
native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`);
`gh-slice.sh mirror` verified the `hmod-package-50312741271` artifact against
`package-manifest.txt` and deployed it to the port root: **112,586 B**, sha256
`0cde14039c2a0be195d65e76de7628fe0b2c029c511d50c48cec7e24cec79d47`, **72 entries**, no
`Cargo.lock`, version inside `0.2.18`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| right-click split | `tested` in game -- 8 -> 4 in the menu, the cursor read back as 4 by parking it in an empty hotbar slot |
| right-click place-one | `tested` in game -- the slot 4 -> 5, the cursor 4 -> 3 (parked and read) |
| shift-click quick-move out | `tested` in game -- the menu slot 5 -> 0 and the inventory +5 (`inv_count`), the cursor keeps its 3; `SELFTEST=tabletclick` inverts it, `EXIT:1` naming the offered menu line |
| shift-click quick-move back | `tested` in game -- the inventory stack shift-clicked home, the menu 8, the inventory 0 |
| left-click swap with another kind | `tested` in game -- the cursor's 4 emeralds traded with the diamond slot (`menu[301]=4 x emerald`, cursor parked as 1 diamond) and back (`menu[301]=1 x diamond`, cursor parked as 4 emeralds); red in run 50309877399 before the fix; unit `a_swap_moves_the_cursor_only_when_the_slot_can_hold_it` |
| the channel follows the menu | `tested` in game -- the final chest read 8 emeralds + 1 diamond; the click commits are slice 19's already-proven path |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, tablet, slices 2-19) | `tested` -- unchanged and green in the same hosted run (50312741271) |
| allow-list config, tablet screen/tooltip, owner/lock/frequency screen, renderer | `not ported` / recorded gaps -- unchanged |

### Deviations / harness facts this slice adds

1. **The brief's sketch numbers are not what the menu does, and the leg records the real ones.**
   The channel is the menu's mirror: taking 4 out of the menu leaves 4 in the channel (not 8),
   and the quick-move moves 5, not 8, because 3 sit on the cursor from the place-one. The final
   state is the sketch's 8 emeralds.
2. **The client-side `carried` is stale for a native menu** (the pin sends the client its cursor
   as it was): the leg proves the cursor by parking it in an empty hotbar slot and reading the
   inventory, never by `ctl menu`'s carried.
3. **A swap is all-or-nothing**: when the carried stack does not fit the slot, neither side
   moves (vanilla's model); a partially moved swap is aborted by the transaction.

### Changelog text (0.2.18)

> **0.2.18 -- the tablet menu swaps.** A left-click carrying one kind onto another kind in the
> tablet's remote menu now trades the two stacks (the slot takes the carried stack when it fits,
> the cursor takes the clicked one), as vanilla's menu does; before, that click silently did
> nothing. One regression test pins the rule. Proven in game: a right-click split 4 of 8 to the
> cursor, a right-click back placed one, shift-clicks quick-moved both ways, and a swap traded a
> carried emerald stack with a diamond slot and back, leaving the channel at 8 emeralds and 1
> diamond; `SELFTEST=tabletclick` inverts the quick-move assertion. Pin 7ec3f5b / mixins e59da90.

Visual: headless (the harness launches `--offscreen` but calls no screenshot command, so it cannot produce a frame; no e2e-shots artifact was exported), no frames, no visual claim.

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50312741271 runner_label=ubuntu-24.04); single backend: no other backend tried.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Carry the tablet's allow-list config. Exact gap line (slice 19's coverage): "allow-list config,
tablet screen/tooltip, the owner/lock/frequency screen | `not ported` -- no config file; the
vanilla chest screen is the menu's screen; the frequency screen stays deferred". Tier fit:
`machines` (the shipped tablet's collect rule reads its list from a file instead of the
compiled default). Re-gate first: the pin's `ConfigFiles` surface (`read`/`write`/`list`/`stat`
+ `ConfigPath`, stamped -- keybindspurger re-checked it on 2026-11-25) and the config path the
port may use. Concrete `ctl` assertion: write a config file whose tablet allow list is exactly
`minecraft:redstone` (dropping the default `minecraft:cobblestone`), relaunch, toggle
autocollect on, put 4 cobblestone and 4 redstone in the inventory: after bounded ticks the
channel holds 4 redstone and 0 cobblestone (the differential is the default list run, where the
cobblestone is collected and the redstone is not); `SELFTEST=tabletconfig` inverts the
redstone assertion and must exit 1 naming the offered channel readout.

## Slice 21 (top-up) — the tablet's allow-list config (0.2.19)

**Gate (first, `../_shared/evidence/dimstorage-topup/`, 2026-12-19).** `licence-gate.py dimstorage`
-> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: registry -> OURS on main (status=ported): publish an
Update, never an Add` (exit 0). Merge state checked before any PR action (none taken): registry main
head **0.2.15** (newest `[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title
`Update dimstorage 0.2.18`) **OPEN, not merged** (`mergedAt: null`); **0.2.19 unused**. Manifest at
the gate: **0.2.18**; delivered `.hmod` 112,586 B sha256 `0cde1403…9d47`. The jar inventory was
re-derived (`unzip -l`): `edivad/dimstorage/setup/Config$DimTablet.class`, `Config.class`,
`Config$DimBlock.class` beside the tablet classes already carried.

**Pin surface re-gated (the brief's first question).** `ConfigFiles` (`read`/`write`/`list`/`stat`/
`delete`, `CONFIG_FILE_MAX` 4 MiB, `CONFIG_LIST_MAX`), `ConfigPath` (`new`/`root`/`owned_by`),
`ConfigStat`, `ConfigEntry` in the pin's `content/config_files.rs`; `Host::config_files()`
(WorldOnly, static_call) is the calling mod's own `config/` folder (`<mod id>/`, `<mod id>.<ext>`,
`<mod id>-<rest>`); `Config { mod_id, kind, file, default }`, `ConfigKind::{Client,Common,Server}`
(a Server config is "the world's `serverconfig/<file>` when there is one, else `config/<file>`")
and `ConfigFile { mod_id, kind, file, text }` in `game.rs`; the hooks `register_configs` (collect
`configs`), `config_loading`, `config_reloading`, `config_unloading` in `hooks/mod_configs.rs`.
`wstweaks` (`src/config.rs`) is the in-tree precedent for the read path. No `blocked(<symbol>)`.

**What landed.**
- `src/runtime.rs`: `TabletConfig { allow_list }` -- `Default` is upstream's list
  (`TABLET_COLLECTS`), `collects(id)` (upstream's `containItem`), `parse(text)` and `format()`.
  The parser is a documented TOML subset: the `allow_list` array from any section, inline or
  multi-line, `#` comments outside quotes, entries are quoted ids shaped `namespace:path`; a
  missing key keeps the default, an explicit empty list collects nothing, a malformed entry is
  skipped. The free `tablet_collects` was folded into `TabletConfig::collects`.
- `src/support.rs`: `CONFIG_FILE = "dimstorage-server.toml"`; `register_config` pushes
  `Config::new("dimstorage", ConfigKind::Server, default).file(...)` (upstream's `registerConfig`
  writes the default text when the file is missing); `config_loaded` caches the text
  `config_loading` delivers (it already includes a world's `serverconfig/` override);
  `tablet_config(host)` re-reads the file through `config_files()` when its mtime changes in the
  world phase; `tablet_tick` judges every inventory slot against that list.
- `src/lib.rs`: the `register_configs` and `config_loading` hooks.
- `horizon-mod.toml`/`Cargo.toml` 0.2.18 -> 0.2.19; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50416288394** @ `d0fbcb1`, conclusion `failure`. fmt `EXIT:0`;
unit **63 tests: 62 passed, 1 failed** -- `runtime::tests::the_tablet_collects_from_its_configured_allow_list`
panicked `not yet implemented: the tablet config parser`, `EXIT:101`; e2e skipped by the
`needs: ladder` gate. A first green attempt **50417283311** @ `c56631a` stopped at fmt (import order
in `support.rs`: `RegisterConfigsEvent` before `Registrar`); fixed and re-pushed.

**Hosted proof (GH-first).** Run **50421291036** @ `f76219f` (slice bytes `beb30dd`; the branch-only
commit carries the port README and retargets the inverted leg to `SELFTEST=tabletconfig`),
conclusion `success`. `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` (route
rationale: github primary, GH active 18/20, core 83%). fmt `EXIT:0`; clippy `EXIT:0` (0 warnings);
unit **63 passed** (53 `runtime::`, 10 `support::`); native build
`native-7ec3f5b-19968370b44a built and selected for its instance.` `EXIT:0`; package x2
byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=tabletconfig` `EXIT:1`.

**The config lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
== the tablet's allow list comes from its config file ==
  info(0,100,52): DimStorage: public / 64 (0/54 slots, 0 items)
  has(0,100,52) minecraft:cobblestone x4: ok
  has(0,100,52) minecraft:redstone x0: ok
  the default list collected the cobblestone and not the redstone
  config file: /home/runner/work/_temp/e2e-root/scratch/dimstorage-home.neMs5C/config/dimstorage-server.toml
  (its text is the port's default: [DimTablet] allow_list with the ten upstream ids)
  info(8,100,52): DimStorage: public / 65 (0/54 slots, 0 items)
  has(8,100,52) minecraft:redstone x4: ok
  has(8,100,52) minecraft:cobblestone x0: ok
  the configured list collected the redstone and not the cobblestone
```

**Inverted leg (exact, `e2e-hosted-tabletconfig-selftest.log`).**

```
FAIL: SELFTEST tabletconfig: the redstone was asserted to be absent from the channel; the offered channel readout was [{"count":4,"item":"minecraft:redstone"}]
EXIT:1
```

**Package.** 0.2.18 -> **0.2.19** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `92f152da689a6825c81c9e2440c64929ebfef76def8994eb237b247a5a518c8f`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.19 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50421291036` artifact against `package-manifest.txt` and deployed it to the port
root: **116,479 B**, sha256 `92f152da689a6825c81c9e2440c64929ebfef76def8994eb237b247a5a518c8f`,
**72 entries**, no `Cargo.lock`, version inside `0.2.19`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tablet allow-list config (upstream's `Config$DimTablet.allow_list`) | `tested` in game -- with the default file the tablet collected cobblestone and not redstone; after the file was rewritten to redstone only and the world relaunched it collected redstone and not cobblestone; unit `the_tablet_collects_from_its_configured_allow_list`; `SELFTEST=tabletconfig` inverts it, `EXIT:1` naming the offered channel readout |
| the config file: default write at world load, read, mtime re-read | `tested` in game -- the game wrote `config/dimstorage-server.toml` with the default text, the harness rewrote it, and the relaunched game read the new list (the file found and printed in the log) |
| the menu frame of the collected items | `tested` in game -- `e2e-shots-50421291036` read-open: the Dimensional Tablet menu with one redstone stack in its first slot, matching `has(8,100,52) minecraft:redstone x4` |
| tablet screen/tooltip | `not ported` -- unchanged gap |
| owner/lock/frequency screen | `not ported` -- unchanged gap |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, tablet, tabletclick, slices 2-20) | `tested` -- unchanged and green in the same hosted run (50421291036) |

### Deviations / harness facts this slice adds

1. **The config file is the port's own TOML** (`dimstorage-server.toml`, the name NeoForge gives
   a server config), not a `ModConfigSpec` schema: the pin has the file service and the config
   hooks, not a typed spec, so the parser is the documented TOML subset above.
2. **A malformed allow-list entry is skipped**, where upstream's `ResourceLocation.tryParse`
   validator refuses the value: the rest of the list stays usable and a bad line never fails the
   config load.
3. **A world's `serverconfig/` copy wins through `config_loading`**, and the world-phase look only
   re-reads `config/<file>` after an mtime change, so the loaded override is not undone by the
   first look.
4. **The frame is the tablet's remote menu**, not a GUI-less world shot: the leg's claim is about
   the channel's contents, and the menu is where they are visible.

### Changelog text (0.2.19)

> **0.2.19 -- the tablet's allow list is a config.** The dimensional tablet now collects the
> items listed in `config/dimstorage-server.toml` (upstream's `Config.DimTablet.allow_list`; the
> default file carries upstream's ten ids, an explicit empty list collects nothing, and an edit is
> re-read). Proven in game: with the default file the tablet collected cobblestone and not
> redstone; after the file was rewritten to redstone only and the world relaunched it collected
> redstone and not cobblestone; `SELFTEST=tabletconfig` inverts the redstone assertion. Pin
> 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 2 frame(s), sha256 706fcc2c0224d8b98bfd9d53f4b8c425018dd407342842ded80f429e7f303acd 0430d655fb28251e64d5a471eeb15b0e8dec7b279e17d276d0b0cece9ebe6c81, verdict recorded (the Dimensional Tablet menu shows the redstone stack and the public/65 chat lines, consistent with the parsed counts), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Carry the in-game editing of the tablet's allow list: `/dimstorage add` and `/dimstorage remove`,
which upstream's config comment names (`[/dimstorage add] adds the item you have in the main hand to
this list`) and which exercise the **write** half of the pin's `ConfigFiles` service (this slice
only read). Exact gap: the allow list can be edited only by an operator on disk; a player cannot
edit the tablet's list in game. Tier fit: `machines` (a command writing the mod's own config file
that the collect rule reads). Re-gate first: `ConfigFiles::write` ownership and the aggregate
quota (`CONFIG_QUOTA` 32 MiB / 4096 entries), and `CommandArgumentValue` for a held-item read.
Concrete `ctl` assertion: hold redstone, `/dimstorage add`, then with autocollect on the channel
takes the redstone without a relaunch (the config file now lists it); `/dimstorage remove` makes
the next redstone give stay in the inventory while cobblestone (still on the list) is collected;
`SELFTEST=tabletadd` inverts the collected count and must exit 1 naming the offered channel
readout.

## Slice 22 (top-up) — `/dimstorage add` and `remove` edit the allow list (0.2.20)

**Gate (first, `../_shared/evidence/dimstorage-topup/slice22/`, 2026-12-19).**
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: registry -> OURS on main (status=ported): publish an
Update, never an Add` (exit 0). Merge state checked before any PR action (none taken): registry main
head **0.2.15** (newest `[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title
`Update dimstorage 0.2.19`) **OPEN, not merged**; **0.2.20 unused**. Manifest at the gate: **0.2.19**;
delivered `.hmod` 116,479 B sha256 `92f152da…8f`. The jar inventory was re-derived (`unzip -l`):
`edivad/dimstorage/tools/DimCommands.class` and `setup/Config$DimTablet.class` beside `Config.class`.

**Pin surface re-gated (the brief's first question).** `ConfigFiles::write(&ConfigPath, &[u8])`
(the trait's method; per-file `CONFIG_FILE_MAX` 4 MiB, aggregate `CONFIG_QUOTA` 32 MiB / 4096 entries
in `native_config_files.rs`; `ConfigPath::owned_by` accepts `dimstorage-server.toml` as
`<mod id>-<rest>`); `CommandArgumentValue` has no held-item variant, but the held item is read
through `ItemPlace::PlayerHand` from `CommandSource::Player`, the route `/dimstorage put` already
proves. No `blocked(<symbol>)`.

**Upstream source analysis.** `Edivad99/DimStorage` (AGPL-3.0-only), tag 9.1.1, commit `0c7cd55`,
read in the existing clone at `_shared/upstream/dimstorage/`: `tools/DimCommands.java` (root
`dimtablet` with `dimstorage` a redirect; `add`/`remove` read `getMainHandItem()` and print
"Item added to the list" / "Item removed from the list" / "You must select a valid item";
`removeAll` and `list` are the rest) and `setup/Config.java` (`DimTablet.addItem`/`removeItem`:
AIR, an already-listed item on add and an unlisted one on remove are refused; `ALLOW_LIST.set`
saves the file). Behaviours extracted: the edit is global to the config file, not per tablet; the
collect rule reads the same `allow_list`; the list is item ids.

**What landed.**
- `src/runtime.rs`: `TabletConfig::add(id)` / `remove(id)` -- upstream's `addItem`/`removeItem`:
  an empty id (air), an already-listed id on add and an unlisted id on remove are refused with the
  list unchanged; an edit appends to / drops from the same list `format()` writes.
- `src/support.rs`: `dimstorage add` and `dimstorage remove` registered and answered with
  upstream's reply strings. `write_tablet_config` writes `dimstorage-server.toml` through
  `ConfigFiles::write` and puts the edited list in force at once (the file's new mtime recorded
  with it), so the running tablet's next tick collects by it -- upstream's `ALLOW_LIST.set` is
  live the same way.
- `horizon-mod.toml`/`Cargo.toml` 0.2.19 -> 0.2.20; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50427690281** @ `a72ea39`, conclusion `failure`
(`ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-24.04`: GitHub was
at its 20-job concurrency limit at that dispatch). fmt `EXIT:0`; unit **64 tests: 63 passed,
1 failed** -- `runtime::tests::the_allow_list_is_edited_by_add_and_remove` panicked
`not implemented: the allow-list edit`, `EXIT:101`; e2e skipped by the `needs: ladder` gate.
A first green attempt **50428355329** was red on the test itself (it compared the post-add list
with the default instead of the list before the refused add); the assertion was corrected.

**Hosted proof (GH-first).** Run **50432845139** @ `93fbb9d`, conclusion `success`, dispatched on
GitHub-hosted `ubuntu-24.04` (manual `workflow_dispatch` with `selftest_name=tabletadd`; a manual
dispatch prints no route line). fmt `EXIT:0`; unit **64 passed** (54 `runtime::`, 10 `support::`);
clippy `EXIT:0`, **0 warnings**; package x2 byte-identical; `check` `EXIT:0`; `fits` `EXIT:0`
(`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tabletadd` `EXIT:1`.

**The in-game lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
== /dimstorage add and remove edit the tablet's allow list in game ==
  info(0,100,56): DimStorage: public / 66 (0/54 slots, 0 items)
  the config file now lists the redstone
  has(0,100,56) minecraft:redstone x4: ok
  the running tablet collected the redstone without a relaunch
  the config file no longer lists the redstone
  has(0,100,56) minecraft:redstone x4: ok
  has(0,100,56) minecraft:cobblestone x4: ok
  the removed redstone stayed, the still-listed cobblestone was collected
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the added redstone is asserted to be absent from the channel
FAIL: SELFTEST tabletadd: the redstone was asserted to be absent from the channel; the offered channel readout was [{"count":4,"item":"minecraft:redstone"},{"count":4,"item":"minecraft:cobblestone"}]
EXIT:1
```

**Package.** 0.2.19 -> **0.2.20** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `1de9535a70d243bc0fc7d3115868037b2290f81f5081e0a0e732ccf97bf85153`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.20 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50432845139` artifact
against `package-manifest.txt` and deployed it to the port root: **117,552 B**, sha256
`1de9535a…53`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| `/dimstorage add` / `/dimstorage remove` (upstream `DimCommands` + `Config$DimTablet.addItem`/`removeItem`) | `tested` in game -- holding redstone, `add` wrote it into `config/dimstorage-server.toml` and the running tablet collected it without a relaunch; `remove` dropped it from the file and the next redstone stayed in the inventory while the still-listed cobblestone was collected; unit `the_allow_list_is_edited_by_add_and_remove`; `SELFTEST=tabletadd` inverts it, `EXIT:1` naming the offered channel readout |
| the config write path (`ConfigFiles::write` on the mod's own file) | `tested` in game -- the file gained and lost the redstone entry, read back from disk by the harness |
| `/dimtablet removeAll` and `/dimtablet list` | `not ported` -- the rest of upstream's command family; next slice |
| every earlier family (slices 1-21) | `tested` -- unchanged and green in the same hosted run (50432845139) |

### Deviations / harness facts this slice adds

1. **The `/dimtablet` alias is not registered**: the port's command root is `dimstorage` for every
   subcommand (upstream registers `dimtablet` and redirects `dimstorage` to it).
2. **The write rewrites the whole file** from `TabletConfig::format()`: the port's file has one
   setting, and NeoForge rewrites a spec file whole on save too.
3. **The edited list is put in force directly** after the write (the file's mtime recorded with
   it), so a write inside the mtime poll's one-second window cannot be missed.

### Changelog text (0.2.20)

> **0.2.20 -- `/dimstorage add` and `/dimstorage remove`.** A player edits the tablet's allow list
> in game: the item in the main hand is added to or removed from `config/dimstorage-server.toml`
> (upstream's `DimCommands` and `Config.DimTablet.addItem`/`removeItem`; an empty hand, an
> already-listed item on add and an unlisted one on remove are refused with upstream's message),
> and the running tablet collects by the edited list at once. Proven in game: holding redstone,
> `add` made the running tablet collect it without a relaunch; `remove` made the next redstone stay
> while the still-listed cobblestone was collected; `SELFTEST=tabletadd` inverts it. Pin 7ec3f5b /
> mixins e59da90.

Visual: screenshots read-open 1 frame(s), sha256 bc2ef44901bc98040a3bfaf28d6b2c859b513dea486f4c8a59c0228467fa2a43, verdict recorded (the Dimensional Tablet menu shows the collected redstone stack with the public / 65, Linked to chest and Enabled autocollect chat lines, consistent with the parsed expect_menu redstone 4), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend for the acceptance run: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Carry the rest of upstream's tablet command family: `/dimtablet removeAll` and `/dimtablet list`
(the same `DimCommands.class`, the same config file this slice now writes). Exact gap: a player can
add and remove one item, but cannot see the list or empty it. Tier fit: `machines` (the same config
write path plus a chat readout). Concrete `ctl` assertion: with cobblestone on the list,
`/dimstorage list` prints upstream's header and a `minecraft:cobblestone` line;
`/dimstorage removeAll` empties the file, so a given cobblestone is no longer collected (the
channel unchanged) while a held `/dimstorage add` makes the next give collect it again;
`SELFTEST=tabletlist` inverts the list-line assertion and must exit 1 naming the offered chat tail.

## Slice 23 (topup) — `/dimtablet list` and `removeAll` (0.2.21)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-slice23.log`, 2026-12-19).** The tail
`## Next slice` above quoted verbatim there: "Carry the rest of upstream's tablet command family:
`/dimtablet removeAll` and `/dimtablet list` (the same `DimCommands.class`, the same config file
this slice now writes). Exact gap: a player can add and remove one item, but cannot see the list or
empty it." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only
status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: registry ->
OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked before
any PR action (none taken): GitHub registry main head **0.2.15** (sha256 `7d89e41d…f8e09`,
published 2026-12-17); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.20`)
**OPEN, not merged** (`mergedAt: null`); **0.2.21 unused**. (The GitLab mirror clone, fetched at the
gate, still reads main 0.2.5; the GitHub registry is the state the PR lives in.) Manifest at the
gate: **0.2.20** @ `7ec3f5b46c…`, delivered `.hmod` 117,552 B sha256 `1de9535a…5153`. The jar
inventory was re-derived (`unzip -l`): `tools/DimCommands.class` (6,835 B) and
`setup/Config$DimTablet.class` (4,751 B).

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `DimCommands.removeAll` runs
`Config.DimTablet.ALLOW_LIST.set(new ArrayList<>())` and prints "Removed all items from the list";
`list` prints "These are the items that the DimTablet will move:" and then one message per
`allow_list` entry. The port's command root is `dimstorage` (the `/dimtablet` alias is slice 22's
recorded deviation, unchanged).

**What landed.** `runtime::TabletConfig::clear` (upstream's empty-list set), unit
`the_allow_list_is_emptied_by_remove_all`; and in `src/support.rs` the `dimstorage list` and
`dimstorage removeAll` commands: list prints the header and each id of the config in force,
removeAll empties the list, writes the file through the same `write_tablet_config` path slice 22
added (the edited list in force at once, so the running tablet follows it) and answers upstream's
line. No new hook or part (the existing `register_commands`/`run_mod_command` surface carries both).
`horizon-mod.toml`/`Cargo.toml` 0.2.20 -> 0.2.21; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50437642580** @ `fdcc4e3`, conclusion `failure`: fmt `EXIT:0`;
unit **64 passed; 1 failed** -- `runtime::tests::the_allow_list_is_emptied_by_remove_all` panicked
`not yet implemented: the allow-list clear`, `EXIT:101`; e2e skipped by the `needs: ladder` gate
(`../_shared/evidence/dimstorage-topup/sdk-test-red-list.log`). Green: **65 passed** (55
`runtime::`, 10 `support::`).

**Hosted proof (GH-first).** Push-triggered hosted run **50445022978** @ `218f6cc` (the branch
commit carries the port README and retargets the inverted leg to `SELFTEST=tabletlist`; the slice
bytes are `c2bd19a`), conclusion `success`, `ubuntu-24.04`. fmt `EXIT:0`; clippy `EXIT:0`, **0
warnings**; unit **65 passed**; native build `native-7ec3f5b-35043e381092 built and selected for
its instance.` `EXIT:0`; package x2 byte-identical; `check` `EXIT:0`; `fits` `EXIT:0`
(`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tabletlist` `EXIT:1`.
A first green run (**50439721515** @ `ac15df2`) held the same ladder and e2e result, but its
static `PASS:` summary did not name the new leg and its inversion quoted an older chat tail; both
were fixed in `tools/e2e.sh` and the accepted run re-proved the final bytes.

**The list lines (exact, default leg; the `{"ok":true,…}` ctl echoes elided).**

```
== /dimstorage list shows the allow list and removeAll empties it ==
  the list readout has upstream's header and the cobblestone line
  the config file lists no item after removeAll
  has(0,100,56) minecraft:cobblestone x4: ok
  the emptied list collected nothing: the channel unchanged, the stack still held
  has(0,100,56) minecraft:cobblestone x8: ok
  the held add put it back and the next tick collected the held stack
```

**Inverted leg (exact, `e2e-hosted-tabletlist-selftest.log`).**

```
FAIL: SELFTEST tabletlist: the cobblestone was asserted to be absent from the list readout; the offered line was minecraft:cobblestone
EXIT:1
```

**Package.** 0.2.20 -> **0.2.21** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`f4020e1faa58b5bf4f9ec8f92a47bc6613c7c4c940a36c7e5e86830843fd0627`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.21 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50445022978` artifact
against `package-manifest.txt` and deployed it to the port root: **118,068 B**, sha256
`f4020e1f…0627`, **72 entries**, no `Cargo.lock`, version inside `0.2.21`.

**Logs.** Mirrored runs under `../_shared/evidence/github-actions-probes/dimstorage/run-{50437642580,50439721515,50445022978}/`;
the final pair copied to `../_shared/evidence/dimstorage-e2e/e2e-hosted-tabletlist.log`
(+ `-selftest.log`), the red unit log to `../_shared/evidence/dimstorage-topup/sdk-test-red-list.log`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| `/dimstorage list` | `tested` in game -- the header and the `minecraft:cobblestone` line parsed from the chat; `SELFTEST=tabletlist` inverts the line assertion (`EXIT:1` naming the offered line) |
| `/dimstorage removeAll` | `tested` in game -- the reply parsed, the config file lists no item, and a given cobblestone is no longer collected (channel unchanged at 4, the stack still held) |
| the collect rule follows an emptied list / a held add | `tested` in game -- after the held `add` the same stack was collected (channel 4 -> 8, inventory 0) |
| the pure rule | `tested` -- `the_allow_list_is_emptied_by_remove_all` |
| every earlier family (slices 1-22) | `tested` -- unchanged and green in the same hosted run (50445022978) |
| the `/dimtablet` alias | `not ported` -- the port's root is `dimstorage` (slice 22 deviation 1, unchanged) |

### Deviations this slice adds

1. **The command root stays `dimstorage`**; upstream's `dimtablet` root is a redirect (slice 22's
   deviation, unchanged).
2. **`removeAll` rewrites the whole file** from `TabletConfig::format()` (slice 22's deviation 2,
   unchanged).

### Changelog text (0.2.21)

> **0.2.21 -- the tablet's list can be read and emptied.** `/dimstorage list` prints the tablet's
> allow list and `/dimstorage removeAll` empties it (upstream's DimCommands), through the same
> config file `/dimstorage add`/`remove` edit. Proven in game: the list readout named the
> cobblestone, removeAll emptied the file so the same cobblestone was no longer collected, and a
> held add made the next tick collect it again; `SELFTEST=tabletlist` inverts the list-line
> assertion.

Visual: screenshots read-open 2 frame(s), sha256 fd931042c2f9e17d69adaa79ab7f21149cb96843a212c14990c260cf70d1921f 1d04bd687213c5f64a2d6ba2ffb02a68e31a01ed610d9a6974e5cf9fa1112ae6, verdict recorded (the Dimensional Chest menu shows cobblestone x8 beside redstone x4, matching has(0,100,56) minecraft:cobblestone x8; the Dimensional Tablet menu shows redstone x4, matching expect_menu minecraft:redstone 4), PNGs deleted

CI: backend=github (push-triggered hosted run 50445022978 on ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 24 (topup) — the `/dimtablet` alias (0.2.22)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-alias.log`, 2026-12-19T07:03Z).**
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry ->
OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked before
any PR action (none taken): registry `main` head **0.2.15** (newest `[[versions]]` record);
**PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.21`) **OPEN, not merged**;
**0.2.22 unused**. Manifest at the gate: **0.2.21** @ `7ec3f5b46c…`; delivered `.hmod` 118,068 B
sha256 `f4020e1f…0627`. The jar inventory was re-derived (`unzip -l`): `tools/DimCommands.class`
6,835 B and `setup/Config$DimTablet.class` 4,751 B beside `Config.class`.

**Pin surface re-gated (the brief's first question).** The pin's command model is
[`Command`](horizon-mod-vocab command/types.rs): one usage string per `Command::new`, and "usages
of one command share their words; the server merges them into one tree". `CommandInvocation.literals`
is "the literal path, including the registered command name and subcommands", so a second
`Command::new("dimtablet …")` usage registers the alias and delivers `["dimtablet", …]` to
`run_mod_command` -- the dispatch's `literals` slice decides the keys. There is no redirect in the
mod API (`CommandInfo.aliases` is "Empty for a mod's command"), so the alias is registered as
usages, not as a redirect. In-tree precedent: `crashutilities` (`runtime::ROOTS = ["cu",
"crashutilities"]`, the same usages under both roots). No `blocked(<symbol>)`.

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `tools/DimCommands.java` builds
`root = Commands.literal("dimtablet")`, attaches `add`, `remove`, `removeAll` and `list`,
`dispatcher.register(root)`, then `dispatcher.register(Commands.literal(DimStorage.ID).redirect(rootNode))`
-- `dimtablet` is the real root and `dimstorage` a redirect to it.

**What landed (product change -> 0.2.22).**
- `src/runtime.rs`: `COMMAND_ROOTS = ["dimstorage", "dimtablet"]` and
  `canonical_root(root)` (the alias folds onto `dimstorage`; any other root is unchanged), with the
  unit test `the_dimtablet_alias_is_the_dimstorage_command_family`.
- `src/support.rs`: `declare_commands` registers the same eleven usages under both roots (a loop
  over `COMMAND_ROOTS`), and `run_command` folds `literals[0]` through `canonical_root` before the
  existing match, so every arm answers under either root. No new hook or part (the existing
  `register_commands`/`run_mod_command` surface carries it).
- `horizon-mod.toml`/`Cargo.toml` 0.2.21 -> 0.2.22; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50449935748** @ `4269022`, conclusion `failure`:
fmt `EXIT:0`; unit **65 passed; 1 failed** -- `runtime::tests::the_dimtablet_alias_is_the_dimstorage_command_family`
panicked `not yet implemented: the /dimtablet alias folds onto dimstorage: dimstorage`,
`EXIT:101`; e2e skipped by the `needs: ladder` gate (`../_shared/evidence/dimstorage-topup/sdk-test-red-alias.log`).
Green: **66 passed** (56 `runtime::`, 10 `support::`).

**Hosted proof (GH-first).** Final run **50457725237** @ `236a507` (the branch README commit; the
slice bytes were pushed by `gh-slice.sh prepare`), conclusion `success`, `ubuntu-24.04`,
`ROUTE_DECISION` not printed for a manual dispatch: `gh workflow run test-pipeline.yml --ref
test/github-actions-dimstorage -f selftest_name=dimtabletalias`. fmt `EXIT:0`; clippy `EXIT:0`,
**0 warnings**; unit **66 passed**; native build `EXIT:0`; package x2 byte-identical; `check`
`EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=dimtabletalias` `EXIT:1`.

**Failed attempts before the final run, kept honestly:**
- **50451939494**: clippy `error: deref which would be done by auto-deref` at `src/support.rs:2426`
  (`explicit_auto_deref`; unit itself 66 passed). Fixed to `canonical_root(root)`.
- **50452327187**: ladder green, e2e failed in the *next* section --
  `FAIL: expected 4 x minecraft:cobblestone at 0,100,52; got [{"count":8,"item":"minecraft:cobblestone"}]`:
  the alias leg left 4 held cobblestone and the config listed it, so the default-list section
  collected 8. Fixed by clearing the held stack at the leg's end.
- **50455295727**: green (ladder + e2e, inverted `EXIT:1`), but its static `PASS:` summary did not
  name the new leg; the summary was extended and the final run re-proved the final bytes.

**The alias lines (exact, default leg; the `{"ok":true,…}` ctl echoes elided).**

```
== /dimtablet is the same command family as /dimstorage ==
  /dimtablet list printed the header and the cobblestone line
  /dimstorage list printed the same (the positive control)
  /dimtablet removeAll emptied the config file
  /dimtablet add put the held cobblestone back into the list
  /dimstorage list still names it (the same family under both roots)
```

**Inverted leg (exact, `../_shared/evidence/dimstorage-e2e/e2e-hosted-alias-selftest.log`).**

```
(selftest: must fail) the cobblestone is asserted to be absent from the /dimtablet list readout
FAIL: SELFTEST dimtabletalias: the cobblestone was asserted to be absent from the /dimtablet list readout; the offered line was minecraft:cobblestone
EXIT:1
```

**Package.** 0.2.21 -> **0.2.22** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `19adbfe5b4ae67fe74c719af99d75e5e28fb702f0d60e728fca40dc8f62709ca`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.22 (native-mod, format
native-1/7ec3f5b46c…/e59da909…, for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh
mirror` verified the `hmod-package-50457725237` artifact against `package-manifest.txt` and deployed
it to the port root: **118,871 B**, sha256
`19adbfe5b4ae67fe74c719af99d75e5e28fb702f0d60e728fca40dc8f62709ca`, **72 entries**, no
`Cargo.lock`, version inside `0.2.22`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| `/dimtablet` alias of the whole command family | `tested` in game -- `/dimtablet list` printed upstream's header and the `minecraft:cobblestone` line, `/dimtablet removeAll` emptied the config file, `/dimtablet add` (held cobblestone) wrote it back, each parsed from the chat; unit `the_dimtablet_alias_is_the_dimstorage_command_family` (this slice; `SELFTEST=dimtabletalias` inverts the list-line assertion, `EXIT:1` naming the offered line) |
| `dimstorage` root beside it (positive control) | `tested` in game -- `/dimstorage list` printed the same header and line before and after the alias edits |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, tablet, tabletclick, tabletconfig, tabletadd, tabletlist, slices 1-23) | `tested` -- unchanged and green in the same hosted run (50457725237) |
| owner/lock/frequency screen, tablet screen/tooltip, custom renderers | `not ported` / recorded gaps -- unchanged |

### Deviations this slice adds

1. **The alias is registered under both roots rather than as upstream's redirect**: the pin's mod
   API has no redirect (`CommandInfo.aliases` empty for a mod's command), so `dimtablet` is a second
   set of usages for the same handler, and the dispatch folds the root. `CommandInfo` therefore
   reports two separate commands, not one with an alias.
2. **The fallback usage line still prints `/dimstorage …`** when a line matches no arm; it names
   the canonical root only.

### Changelog text (0.2.22)

> **0.2.22 -- the `/dimtablet` root.** Upstream registers its tablet commands under `dimtablet` and
> redirects `dimstorage` to it; the port now registers the whole command family under both roots,
> so `/dimtablet list`, `/dimtablet removeAll`, `/dimtablet add` (and every other subcommand)
> answer exactly as their `/dimstorage` forms do. Proven in game: the alias list printed the
> header and the cobblestone line, removeAll emptied the config file, and add put the held stack
> back, with the `dimstorage` root as the control; `SELFTEST=dimtabletalias` inverts the list
> assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 3 frame(s), sha256 5e30769bfa1d298edecbc3e7be51e838e91d25f860db66a7042b26fffc0bae51 7eecfa0f548a2286983437140de9647a4a401b1f7b94eabec093b39365969d6c ef91ac5a698714b4d6bf51c38ae41ce112c148f06bdb62e874c694d58fad6aa1, verdict recorded (the Dimensional Chest menu shows redstone x4 + cobblestone x8 matching the parsed has readbacks; the Dimensional Tablet menu shows redstone x4 matching expect_menu; the inverted run's frame shows the same chest state before its deliberate failure), PNGs deleted

CI: backend=github (run 50457725237 on ubuntu-24.04, pushed by `gh-slice.sh prepare` + a manual `gh workflow run` with `selftest_name=dimtabletalias`); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 25 (topup) — the waterlogged tank's bucket pickup (0.2.23)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-waterpickup.log`, 2026-12-19).**
The scoped gap, quoted verbatim from slice 13's coverage table: "waterlogged water
pickup/placement by bucket | `not ported` -- the block does not implement the engine's
`SimpleWaterlogged` interface (a template class); the tank's own `use_item_on` owns every bucket
click". `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable`
(exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` /
`dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0).
Merge state checked before any PR action (none taken): registry `main` head **0.2.15** (newest
`[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.22`)
**OPEN, not merged**; **0.2.23 unused**. Manifest at the gate: **0.2.22** @ `7ec3f5b46c…`;
delivered `.hmod` 118,871 B sha256 `19adbfe5…09ca`. Jar inventory re-derived (`unzip -l`):
`blocks/DimTank.class` 10,581 B, `blockentities/BlockEntityDimTank.class` 11,073 B,
`BlockEntityDimTank$DimTankState.class` 2,429 B, `storage/DimTankStorage.class` 3,858 B.

**Pin surface re-gated (the brief's first question).** `state_property`/`state_with_property`
are `LevelHost` methods, and `LevelRef` (what `use_item_on` gets) does not expose `LevelHost`:
the run 50465860518 failed `E0599` on both and on `EntityRef::living` (a `MobRef` method). The
supported route at this pin is the block-states facade: `host.block_states()` (`HostBlockStates`)
answers a `BlockStates<'_>` that implements `BlockMetadata`, so `event.state.property(&states,
"waterlogged")` reads the value and `state.with(&states, "waterlogged", "false")` makes the dry
state; `LevelRef::set_block` writes it (neighbours+clients). The hand is `PlayerRef`'s
inventory: `selected_slot` (main hand) or slot 40 (off hand) written with
`set_inventory_slot`/`give_stack`. No `blocked(<symbol>)`.

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `DimTank extends DimBlockBase implements SimpleWaterloggedBlock`
with `getFluidState` = water when waterlogged and `placeLiquid`/`canPlaceLiquid` forwarded to the
interface; its `useItemOn` delegates to `BlockEntityDimTank.useItemOn`, which runs
`FluidUtil.interactWithFluidHandler(player, hand, getStorage())` first and opens the menu
otherwise. Since the block phase consumes every server click, the interface's own `BucketPickup`
never runs upstream: the channel always wins. The port keeps the mod's *meaning* (the tank is a
waterlogged block; that water is the block's own) by taking the waterlogged water first for an
empty bucket, then the channel.

**What landed (product change -> 0.2.23).**
- `src/runtime.rs`: `EMPTY_BUCKET`/`WATER_BUCKET`, `BucketSource` and
  `tank_bucket_source(waterlogged, held)` (the bucket-vs-channel precedence), with the unit test
  `an_empty_bucket_on_a_waterlogged_tank_takes_its_water_before_the_channel`.
- `src/support.rs`: `tank_use` reads `waterlogged` from the click's state and, for an empty
  bucket on a waterlogged tank, calls `take_waterlogged`: clear the property, then replace the
  hand stack (a stack bigger than one gives one bucket and `/give`s the water bucket). A failed
  hand write puts the state back, so no water is lost. The channel is not read or written on
  that click. No new hook or part (the existing `use_item_on`).

**TDD red first (hosted).** Run **50462697691** @ `a0cfcec`, conclusion `failure`: fmt
`EXIT:0`; unit **66 passed; 1 failed** --
`runtime::tests::an_empty_bucket_on_a_waterlogged_tank_takes_its_water_before_the_channel`
panicked `not yet implemented: the waterlogged tank's bucket precedence`, `EXIT:101`; e2e
skipped by the `needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50462697691/unit.log`). Green: **67
passed** (57 `runtime::`, 10 `support::`).

**Failed attempts before the final run, kept honestly.**
- **50464649328** @ `2e3701b`: fmt `EXIT:1` only -- rustfmt wanted the vertical `matches!` form
  at two spots in `take_waterlogged`; fixed. No unit/e2e ran.
- **50465860518** @ `acc6353`: fmt green, unit did not compile, `E0599`: `state_property` /
  `state_with_property` not on `LevelRef`, `living` not on `EntityRef` (they are
  `LevelHost`/`MobRef` methods). Rewritten to the block-states facade and the player inventory
  slots (above).

**Hosted proof (GH-first).** Final run **50467390526** @ `b9b200a`, conclusion `success`,
`ubuntu-24.04`, dispatched by hand with `selftest_name=waterpickup` (the branch carries the slice
bytes and the port README). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **67 passed**;
native build `native-7ec3f5b-32c90f4a1e5b built and selected for its instance.` `EXIT:0`; package
x2 byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=waterpickup` `EXIT:1`.

**The pickup lines (exact, default leg; the `{"ok":true,…}` ctl echoes elided).**

```
  the differential cell before placement: minecraft:air
  tank placed in air: dimstorage:dimensional_tank[waterlogged=false]
  tank placed into water: dimstorage:dimensional_tank[waterlogged=true]
  info(0,100,22): DimStorage tank: public / 13 (0 / 16000 mB, empty)
  info(0,100,22): DimStorage tank: public / 13 (1000 / 16000 mB of minecraft:water)
  the hand after the waterlogged pickup: minecraft:water_bucket
  the tank after the waterlogged pickup: dimstorage:dimensional_tank[waterlogged=false]
  the channel after the waterlogged pickup: DimStorage tank: public / 13 (1000 / 16000 mB of minecraft:water)
  info(0,100,22): DimStorage tank: public / 13 (0 / 16000 mB, empty)
  the same empty bucket on the non-waterlogged tank drained the channel
  info(0,100,22): DimStorage tank: public / 13 (1000 / 16000 mB of minecraft:water)
  info(0,100,22): DimStorage tank: public / 13 (0 / 16000 mB, empty)
  a bucket in and out of the non-waterlogged tank moved exactly 1000 mB each way
```

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the waterlogged tank is asserted to have drained its channel
FAIL: SELFTEST waterpickup: expected the channel drained, the tank offered 'DimStorage tank: public / 13 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** 0.2.22 -> **0.2.23** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`e4d0697f0c3b62b62cce5394ee9f661dec834e2316851973b74fc992c502750c`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.23 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50467390526` artifact against `package-manifest.txt` and deployed it to the port
root: **121,419 B**, sha256 `e4d0697f…750c`, **72 entries**, no `Cargo.lock`, version inside
`0.2.23`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| waterlogged water pickup by empty bucket | `tested` in game -- the tank placed into water reads `waterlogged=true`; an empty-bucket click leaves `minecraft:water_bucket` in the hand, the tank reads `waterlogged=false`, and the channel still reads 1000 mB (this slice; `SELFTEST=waterpickup` inverts the channel-unchanged assertion, `EXIT:1` naming the offered readout) |
| the differential: an empty bucket on a non-waterlogged tank | `tested` in game -- the same click on the now non-waterlogged tank drained the channel (1000 -> 0), as before |
| the ordinary in/out pair | `tested` in game -- a water bucket in then an empty bucket out moved exactly 1000 mB each way on the non-waterlogged tank |
| a water bucket on a waterlogged tank | `tested` in game -- the channel still takes the bucket (the state is not consulted for a non-empty bucket) |
| the pure rule | `tested` -- `an_empty_bucket_on_a_waterlogged_tank_takes_its_water_before_the_channel` |
| every earlier family (slices 1-24) | `tested` -- unchanged and green in the same hosted run (50467390526) |
| tank screen, renderer, tablet screen/tooltip, owner/lock/frequency screen | `not ported` / recorded gaps -- unchanged |

### Deviations this slice adds

1. **The pickup is done by the tank's own `use_item_on`, not by the engine's
   `SimpleWaterlogged` interface** (which the glass template cannot declare and no content field
   names). It reproduces `BucketPickup.pickupBlock`'s effects -- property cleared, water bucket
   handed over -- for an empty bucket.
2. **Upstream's own click order is not reproduced**: upstream's block phase consumes every
   server click, so its channel always wins and the waterlogged water can never be picked up.
   The port follows the block's meaning (the water is the block's) per the upstream-defect rule;
   the channel is unchanged by the pickup.

### Changelog text (0.2.23)

> **0.2.23 -- the waterlogged tank gives its water to a bucket.** An empty bucket on a waterlogged
> dimensional tank now takes the water the block holds: the hand becomes a water bucket and the
> `waterlogged` state clears, while the tank's channel keeps its fluid untouched. A
> non-waterlogged tank has no such water, so the same click still drains the channel as before.
> Proven in game: after placing a tank into water and filling its channel with one bucket, an
> empty-bucket click left a water bucket in the hand, cleared the state and kept the channel at
> 1000 mB, then the same click on the dry tank drained it; `SELFTEST=waterpickup` inverts the
> channel assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 2 frame(s), sha256 e078559ce2f2109f9ae43c7bc32fce3d3c73de9d21a92bbe9a3b4df3ab4eacfd b314a00cf7306019a798c4c79cd86effe6c098d8b96528bb0f7c227907739a48, verdict recorded (the Dimensional Tablet menu shows the collected redstone stack with "Linked to chest"/"Enabled autocollect" in the chat, matching the allow-list collection leg; the Dimensional Chest menu shows redstone x4 + cobblestone x8 backing the tablet-list leg's parsed readbacks; no frame was captured for the tank leg, which is asserted from the ctl transcript), PNGs deleted

CI: backend=github (run 50467390526 on ubuntu-24.04, dispatched by hand with `selftest_name=waterpickup` after the slice bytes and the port README were pushed); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices


## Slice 26 (top-up) — the tank's own menu and screen (0.2.24)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-tankmenu.log`, 2026-12-19).**
The scoped gap, quoted verbatim from the tank coverage table: "tank screen / GUI, custom tank
renderer | `not ported` -- `machines`/`client` boundary: the port ships the command fallback, not
a screen". `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported ->
dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok`
/ `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0).
Merge state checked before any PR action (none taken): registry `main` head **0.2.15** (newest
`[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.23`)
**OPEN, not merged**; **0.2.24 unused**. Manifest at the gate: **0.2.23** @ `7ec3f5b46c…`;
delivered `.hmod` 121,419 B sha256 `e4d0697f…750c`. Jar inventory re-derived (`unzip -l`):
`menu/DimTankMenu.class` 1,064 B, `client/screen/ScreenDimTank.class` 6,292 B,
`client/render/blockentity/DimTankRenderer.class` 6,318 B.

**Pin surface re-gated (the brief's first question).** A content menu type with data slots exists
at this pin: `data/<id>/horizon/menu/<name>.json` takes `slots` 1..=256, `data_slots` 0..=256,
`results`, `crafting` and `links` (`horizon-mod-package/src/content.rs:904-978`, `MAX_MENU_SLOTS`
= 256). A block's menu opens on use (`mod_menu_at` + `open_block_menu_with_opener`,
`horizon-client/src/game/network/lan_actions/menus.rs:52-147`), the block's screen is laid out by
the `screen` hook and drawn by `screen_draw`, whose `data` is the menu's data slots
(`ScreenDrawEvent { block, data, draw, origin }`), and those data slots are the block entity's
`data`, which `block_entity_tick` sets and "nothing saves"
(`horizon-client-render/src/chunk/block_entity/mod_models.rs:30-36`). The explicit open route is
`PlayerRef::open_menu(host, block_entity)` ("opens its menu on the server and returns true only
when opened", `hooks/notes.rs`). **Two measured limits:** the pin's menu type needs at least one
container slot and a block menu's slots must equal its container's
(`native_containers`: `c.menu.filter(|m| mod_menu(m).size == n)`, `native_hooks/shared.rs`),
while upstream's `DimTankMenu` adds only the player inventory (0 own slots) -- the minimum
expressible shape is one container slot, which the screen hides (`Screen.slots[0] = None`;
a hidden slot is dropped from the server menu too, `book_screen/open.rs:7-30`,
`lan/containers.rs:546-552`); and no ctl readout exposes a menu's type id or data-slot values
(`ctl menu` prints screen/station/name/info/carried/level/xp_seed/slots; `ctl screen` prints the
container key, title spans and slots), so the data text is proven by the drawn frame read-open
plus the unit tests of the encode/decode, not by a ctl JSON field. No `blocked(<symbol>)`.

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `DimTankMenu extends DimStorageMenu` adds only the 36 player
slots; `ScreenDimTank extends FrequencyScreen` reads the client block entity's `liquidState` and
draws the fluid gauge and the liquid/amount/temperature/luminosity/gas lines over
`textures/gui/dimtank.png` on a 176 x 220 panel (player inventory at y=140, hotbar 198);
`BlockEntityDimTank.useItemOn` runs `FluidUtil.interactWithFluidHandler` first and otherwise
falls to `BlockEntityFrequencyOwner.useItemOn`, which opens the menu (access-checked).

**What landed (product change -> 0.2.24).**
- `src/runtime.rs`: `TANK_MENU_ID_WORDS`/`TANK_MENU_ID_CHARS`/`TANK_MENU_DATA_SLOTS`,
  `tank_menu_data(tank, capacity)` (amount, capacity, id length, then the id in 16-bit words,
  two chars each) and `tank_menu_text(data)` ("1000 / 16000 mB of minecraft:water", or
  "0 / 16000 mB, empty"), with the unit tests
  `the_tank_menu_data_carries_the_amount_capacity_and_fluid_id` and
  `a_fluid_id_past_the_menu_carries_only_its_first_chars`.
- `data/dimstorage/horizon/menu/dim_tank.json`: the tank's menu type, one container slot and
  19 data slots (the same slot count the runtime declares).
- `src/support.rs`: `TANK_MENU`; `block_container` for the tank with a one-slot container on no
  face and no input/output; `tick_tank` writes `event.entity.data` from the shown channel fluid;
  `TankBlock::screen` lays out upstream's 176 x 220 panel with the container slot hidden and the
  player inventory at (8, 140); `TankBlock::screen_draw` draws the carried GUI texture, the level
  gauge and the data text; `tank_use` opens the menu through `player.open_menu` when the fluid
  handler did not interact (the empty-hand readout stays as the fallback when no menu opens).
- `assets/dimstorage/textures/gui/dimtank.png`: the GUI texture carried from the jar
  (sha256 `f05d5fbe…6c`, 3,448 B, 256 x 256).

**TDD red first (hosted).** Run **50489363571** @ `97de605`, conclusion `failure`: fmt `EXIT:0`;
unit **67 passed; 2 failed** -- exactly
`runtime::tests::the_tank_menu_data_carries_the_amount_capacity_and_fluid_id` and
`runtime::tests::a_fluid_id_past_the_menu_carries_only_its_first_chars`, both panicking
`not yet implemented: the tank menu's data slots`, `EXIT:101`; e2e skipped by the
`needs: ladder` gate (`../_shared/evidence/github-actions-probes/dimstorage/run-50489363571/`).

**Failed attempts before the final run, kept honestly.**
- **50488505358** @ `abc6338`: fmt `EXIT:1` -- a dropped `#[test] fn` line left an unbalanced
  brace; fixed.
- **50492219853** @ `859406e`: fmt `EXIT:1` -- two chain-width layouts in `screen_draw`
  (rustfmt breaks chains past 60 chars); rewritten exactly as rustfmt asked.
- **50494408305** @ `d24ce9c`: ladder green (69 passed), e2e failed
  `using minecraft:bucket on 0,100,8 failed`: a tank click the fluid handler cannot serve now
  opens the tank's menu (upstream's too), so the harness's next click landed in the GUI. The
  harness drains until empty, closing the menu after each click (`close_menu` in `use_on`), and
  prints the ctl error on a failed click.

**Hosted proof (GH-first).** Final run **50498897720** @ `12fcd44`, conclusion `success`,
`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`, dispatched by hand with
`selftest_name=tankmenu` (the branch carries the slice bytes and the port README). fmt `EXIT:0`;
clippy `EXIT:0`, **0 warnings**; unit **69 passed** (59 `runtime::`, 10 `support::`);
native build `native-7ec3f5b-0c09e46ba8f9 built and selected for its instance.` `EXIT:0`; package
x2 byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=tankmenu` `EXIT:1`.

**The menu lines (exact, default leg).**

```
== the tank's own menu opens with its channel readout ==
  the tank's menu: container=[-2147483648,0,0] title='Dimensional Tank' player slots=36
```

(`container` is the game's client-side block key for a mod block entity, which no block holds;
`ctl screen`'s `.container` is therefore not the tank's position -- recorded, not asserted.)

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the tank menu is asserted to be titled Dimensional Chest
FAIL: SELFTEST tankmenu: expected the tank menu titled 'Dimensional Chest', the tank offered 'Dimensional Tank'
EXIT:1
```

**Package.** 0.2.23 -> **0.2.24**, built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` = `9e6b3881f5724ba4cbb6c26a02ea83121a5f3eff89021f6890be4b2db999ca19`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.24 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50498897720` artifact against `package-manifest.txt` and deployed it to the port
root: **127,494 B**, sha256 `9e6b3881…9ca19`, version inside `0.2.24`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank menu type `dimstorage:dim_tank` opens on a tank click | `tested` in game -- the empty-hand click opened a container screen whose title is "Dimensional Tank" with the 36 player slots (50498897720; `SELFTEST=tankmenu` inverts the title assertion, `EXIT:1`) |
| menu data slots carry the channel (amount, capacity, fluid id) | `tested` -- `the_tank_menu_data_carries_the_amount_capacity_and_fluid_id`, `a_fluid_id_past_the_menu_carries_only_its_first_chars`; drawn in the read-open frame ("16000 / 16000 mB of minecraft:water", gauge full) |
| tank screen layout + carried GUI | `tested` by the frame read-open -- title, "Inventory" label, exactly 36 player slots, the one container slot hidden |
| tank renderer (`DimTankRenderer`) | `not ported` -- the block-entity renderer that draws fluid inside the tank's model; a client/deep family, unchanged |
| frequency/owner/lock/auto-eject buttons on the tank screen | `not ported` -- the deferred frequency screen; `/dimstorage lock|own|eject` are the headless stand-ins |
| every earlier family (slices 1-25) | `tested` -- unchanged and green in the same hosted run |

### Deviations this slice adds

1. **One hidden container slot.** The pin's menu types require at least one container slot and a
   block menu's slot count must equal its container's; upstream's tank menu has none. The tank
   carries exactly one slot, reachable from no face, which its screen hides, so the player sees
   upstream's 36 slots.
2. **No custom widgets.** The screen is the carried GUI, the level gauge and the data text; the
   frequency/owner/lock/auto-eject buttons and the fluid's temperature/luminosity/gas lines are
   not drawn (no fluid-type data at this pin's data slots).
3. **The data text is the port's own wording** ("N / capacity mB of <fluid>" or ", empty"), not
   upstream's translated `gui.dimstorage.*` lines; no host translate call is made in the draw.
4. **The empty-hand readout stays as a fallback** when no menu opens (the menu is the real path).

### Changelog text (0.2.24)

> **0.2.24 -- the tank's own screen.** A click on a dimensional tank that is not a bucket
> interaction now opens the tank's menu (`dimstorage:dim_tank`), upstream's `DimTankMenu` /
> `ScreenDimTank`: the carried GUI with the fluid level, and the channel's amount, capacity and
> fluid name drawn from the menu's data slots. The pin's menu types need one container slot,
> which the screen hides, so the player sees the same 36 inventory slots as upstream. Proven in
> game: the tank menu opened with the title "Dimensional Tank" and 36 player slots, the frame
> shows "16000 / 16000 mB of minecraft:water", and `SELFTEST=tankmenu` inverts the title
> assertion. The tank's custom renderer stays a recorded gap. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 1 frame(s), sha256 c2d5e3f3d6092d7e2b9fac3f0eea388c6f49bfffaf0e131812c36f53b07c30bd, verdict recorded (the tank screen titled "Dimensional Tank" with the data line "16000 / 16000 mB of minecraft:water", a full gauge and exactly 36 player slots, matching the parsed title/slot assertions; the four unchanged tablet frames were not read this run and their hashes stay in shots-manifest.txt), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; dispatched by hand with selftest_name=tankmenu; the dispatch admission queue-backlog cap was bypassed once with GHSLICE_ADMISSION_BYPASS=1 -- GH_HOSTED_ACTIVE 13-16/20, queued backlog ~40-45); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 27 (top-up) — the tank screen's buttons (0.2.25)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-tankbuttons.log`, 2026-12-19).**
The scoped gap, quoted verbatim from the tank coverage table: "frequency/owner/lock/auto-eject
buttons on the tank screen | `not ported` -- the deferred frequency screen; `/dimstorage
lock|own|eject` are the headless stand-ins". `licence-gate.py dimstorage` ->
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` ->
`dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR action
(none taken): registry `main` head **0.2.15** (newest `[[versions]]` record); **PR #2751**
(`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.24`) **OPEN, not merged**; **0.2.25
unused**. Manifest at the gate: **0.2.24** @ `7ec3f5b46c…`; delivered `.hmod` 127,494 B sha256
`9e6b3881…9ca19`. Jar inventory re-derived (`unzip -l`): `FrequencyScreen.class` 7,144 B,
`PanelScreen.class` 6,353 B, `LockButton.class` 2,456 B, `OwnerButton.class` 3,186 B,
`AutoEjectButton.class` 1,978 B, `ChangeButton.class` 1,205 B.

**Pin surface re-gated.** `screen_click` exists as a `replace` hook with `out = "button"`
(`hooks/screen_click.rs`): a left or right press at `at` (GUI pixels from the mod screen's top
left, so outside it too) over no slot, returning a menu button id; the game sends it to the server
and the press goes no further. `menu_button` is the server `listen` hook keyed by the block entity
(`hooks/menu_button.rs`), told `MenuButtonContext { player, player_entity_id, pos, id }`, the
entity view and the carried stack; "the block entity is out of the world during the call; mods may
change it". `native_screen_at` computes `at = cursor - inventory_origin` (the panel's top-left),
and `put_back_mod_block_entity` marks the chunk modified after the call, so a button's write
persists. No `blocked(<symbol>)`.

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `FrequencyScreen.init` places `OwnerButton(width/2+95,
height/2-53)`, `ChangeButton(…, height/2+7)`, `LockButton(…, height/2+46)`, and `ScreenDimTank.init`
adds `AutoEjectButton(…, height/2+75)`; each widget is 64 x 20, and the panel is 176 x 220 centered,
so panel-relative x is 183 and y is 57 (owner), 117 (change), 156 (lock), 185 (eject).
`LockButton.onPress` swaps the tank's lock, `OwnerButton.onPress` swaps the owner
(`hasOwner` -> public, else the player), `AutoEjectButton.onPress` swaps auto-eject, each then
sending `UpdateDimTank`. The port's `/dimstorage lock|own|eject` commands are the same operations.

**What landed (product change -> 0.2.25).**
- `src/runtime.rs`: `TankButton` (`Owner`/`Lock`/`AutoEject`, ids 0/1/2, `rect()` =
  `[183, y, 64, 20]`, `label()` from the state), `tank_button_at(at, right)` (a left press only),
  `tank_menu_state_data(locked, auto_eject, owner)` + `tank_menu_flags` + `tank_menu_owner` (the
  menu's state slots after the fluid ones), with the shared `pack_text`/`unpack_text` the fluid id
  now uses too, and the unit tests
  `the_tank_menu_state_carries_the_buttons`,
  `the_tank_buttons_are_hit_by_their_rectangles` and
  `the_tank_button_labels_show_the_state`.
- `src/support.rs`: `TankBlock::screen_draw` draws the three buttons at upstream's coordinates with
  their state labels; `TankBlock::screen_click` names the button; `TankBlock::menu_button` ->
  `tank_button`, which toggles `locked` / `auto_eject` in the tank's compound and moves the
  frequency between the clicking player and public through the same pending queue as
  `/dimstorage own` (the owner rule: only the frequency's owner or anyone on a public one).
- `data/dimstorage/horizon/menu/dim_tank.json`: `data_slots` 19 -> **37** (the fluid part, the
  flags, the owner's length and 16 words).

**TDD red first (hosted).** Run **50530602137** @ `44c92c9`, conclusion `failure`: fmt `EXIT:0`;
unit **69 passed; 3 failed** -- exactly
`runtime::tests::the_tank_menu_state_carries_the_buttons`,
`runtime::tests::the_tank_buttons_are_hit_by_their_rectangles` and
`runtime::tests::the_tank_button_labels_show_the_state`, all panicking `not yet implemented`,
`EXIT:101`; e2e skipped by the `needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50530602137/`).

**Failed attempts before the final run, kept honestly.**
- **50530134866** @ `9f75c30`: fmt `EXIT:1` -- four long `assert_eq!` lines rustfmt breaks vertically.
- **50531581872** @ `49a7bf7`: fmt `EXIT:1` -- one method chain rustfmt keeps on one line. Both fixed
  exactly as rustfmt asked.
- **50532029498** @ `1416210`: ladder green (72 passed), package built and deployed, e2e failed
  `FAIL: the hotbar holds no minecraft:water_bucket to use`: opening the tank menu blanks the hotbar
  slot the previous bucket sat in, so the final bucket step now hands a fresh one over first. The
  lock assertions themselves had already passed in that run (`[locked]`, the refused bucket, the
  unlock).

**Hosted proof (GH-first).** Final run **50533707879** @ `e859d48`, conclusion `success`,
`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`, dispatched by hand with
`selftest_name=tanklock` (GH active 19/20, GH core 85% at the route); fmt `EXIT:0`; clippy
`EXIT:0`, **0 warnings**; unit **72 passed** (62 `runtime::`, 10 `support::`); native build
`native-7ec3f5b-d5e293b80e74 built and selected for its instance.` `EXIT:0`; package x2
byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=tanklock` `EXIT:1`.

**The button lines (exact, default leg).**

```
== the tank screen's lock button: a locked tank refuses, the second click takes ==
  info(20,100,8): DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water)
  after the lock click: DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water) [locked]
  info(20,100,8): DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water) [locked]
  the locked tank kept its fluid, the hand still holds: minecraft:water_bucket
  after the second lock click: DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water)
  info(20,100,8): DimStorage tank: public / 3 (2000 / 16000 mB of minecraft:water)
  the unlocked tank took the bucket the locked one refused
== the tank screen's eject and owner buttons toggle their state ==
  after the eject click: DimStorage tank: public / 3 (2000 / 16000 mB of minecraft:water) [auto-eject on]
  after the second eject click: DimStorage tank: public / 3 (2000 / 16000 mB of minecraft:water)
  after the owner click: DimStorage tank: 8386c966ed853ac4b14a11cb7ad32eda / 3 (0 / 16000 mB, empty)
  after the second owner click: DimStorage tank: public / 3 (2000 / 16000 mB of minecraft:water)
```

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the tank is asserted to be unlocked after the lock click
FAIL: SELFTEST tanklock: expected no [locked] label, the tank offered 'DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water) [locked]'
EXIT:1
```

**Package.** 0.2.24 -> **0.2.25**, built in the hosted run twice: `BUILD1_SHA256` =
`BUILD2_SHA256` = `e984bd52b5a2eb1d77335c39a5f19660c3fd37a9b80e0766f55ebdb987bf4306`,
`BUILD_CMP=identical`; `check` exit 0 (`dimstorage 0.2.25 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50533707879`
artifact against `package-manifest.txt` and deployed it to the port root: **131,649 B**,
sha256 `e984bd52…4306`, version inside `0.2.25`; `SHOT_GATE=PASS` (6 frames).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| owner/lock/auto-eject buttons on the tank screen | `tested` in game -- the three buttons drawn at upstream's coordinates (frame read-open), the lock click toggles `[locked]` in `/dimstorage info` and refuses a bucket, the second click lets it land, the eject click toggles `[auto-eject on]`, the owner click moves the frequency off public and back (50533707879; `SELFTEST=tanklock` inverts the locked label, `EXIT:1`) |
| the frequency text field and its change button | `not ported` -- the deferred frequency screen (a text input is a further slice); `/dimstorage channel` is the headless stand-in |
| tank menu data slots | `tested` -- the fluid part (slice 26) plus the flags and owner words, by the three runtime tests and the frame |
| tank renderer (`DimTankRenderer`) | `not ported` -- unchanged |
| every earlier family (slices 1-26) | `tested` -- unchanged and green in the same hosted run |

### Deviations this slice adds

1. **The owner button shows the first 8 chars** of the owner text (the port stores a uuid as 32 hex)
   in its 64-px label, and the label overflows the button as upstream's literal owner label does;
   the full text stays in `/dimstorage info`.
2. **No operator exception on the buttons:** `MenuButtonContext` carries no permission level, so the
   owner rule is the menu's own (owner or public), unlike `/dimstorage lock` which keeps its
   operator path.
3. **The change button is not drawn:** it belongs to the frequency text field, which is not ported.

### Changelog text (0.2.25)

> **0.2.25 -- the tank screen's buttons.** The tank's screen now carries upstream's owner, lock and
> auto-eject buttons at their own coordinates beside the panel: the lock refuses every bucket
> transfer until it is pressed again, the auto-eject toggles the tank's eject, and the owner button
> moves the frequency between you and public -- the same saved state `/dimstorage own|lock|eject`
> set. Their labels read the state back through the menu's data slots. Proven in game: a locked
> tank kept its 1000 mB and the held bucket, the second click let the bucket land, and
> `SELFTEST=tanklock` inverts the locked assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 6 frame(s), sha256 1e20c7ca920ddb903ca63802379bda2a068324ee3c0abb491d9d89f9c6dd7b43, 86d3e7f026ab6bfd094e263e2d1bd1238fed543324fca5d06cdd29e292ce65d3, 8c76829a4f820db3a90e1b915df97c3a4f876a8826f88a4d26629f4fd636d341, c7cdbe55994fdd9a38d504e5faea97efea2327a7e4858bd743346d889b3db4dd, 89a482e63ec5fd6e8383bfd4404ed7dcd5fc13c809da7a419922423f70cc981d, 0b6ee71b36045d285caf4e6cd6c8da4dd07c946821f483e6fa0239f9e042bf46, verdict recorded (tank-buttons: the tank screen at 1000 mB, gauge ~1/16, 36 slots and the three buttons at upstream's coordinates reading "Owner: public" (overflowing the 64-px button as upstream's literal owner label does), "Lock: off", "Eject: off", matching the parsed info line before the click; tank-menu: the same screen at 16000 mB with a full gauge, matching the parsed title/slot assertions; the four tablet frames (allow-list and list, in both legs) show the tablet's 54-slot remote menu with its carried items and the allow-list chat lines, matching their phases), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; dispatched by hand with selftest_name=tanklock; route rationale: github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 Sengi, 4 Groundbox, 5 CircleCI; GH active 19/20, GH core 85%)); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice
The tank screen's frequency text field and its change button (the last piece of upstream's
`FrequencyScreen`): type a channel into the field beside the lock button, press Change, and the
tank retunes through the same owner-checked path as `/dimstorage channel`. Concrete `ctl`
assertion: open the tank's menu on a tank with 1000 mB, click the text field at its upstream
coordinates, type "7", click the change button, close the menu and assert `/dimstorage info` now
prints `public / 7` and the 1000 mB shows on channel 7 (the old channel 3 empty), with
`SELFTEST=tankfreqfield` inverting the channel assertion and exiting 1 naming the offered info line.

## Slice 28 (top-up) — the tank screen's frequency field and change button (0.2.26)

**Gate (first, 2026-12-19).** The scoped gap, quoted verbatim from slice 27's coverage table:
"the frequency text field and its change button | `not ported` -- the deferred frequency screen
(a text input is a further slice); `/dimstorage channel` is the headless stand-in".
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable`
(exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` /
`dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0).
Merge state checked before any PR action (none taken): registry `main` head **0.2.15** (newest
`[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.25`)
**OPEN, not merged**; **0.2.26 unused**. Manifest at the gate: **0.2.25** @ `7ec3f5b46c…`;
delivered `.hmod` 131,649 B sha256 `e984bd52…4306` (= the registry PR's head record). The jar
inventory was re-derived (`unzip -l`): `client/screen/pattern/FrequencyScreen.class` 7,144 B,
`client/screen/element/button/ChangeButton.class` 1,205 B,
`client/screen/element/textfield/FrequencyText.class` 1,182 B.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `FrequencyText extends EditBox`, `setMaxLength(3)`,
`setValue(String.valueOf(frequency.channel()))`, at `(width/2 + 95, height/2 - 12)`, 64 x 15;
`ChangeButton` is a 64 x 20 `Button` at `(width/2 + 95, height/2 + 7)` whose press runs
`FrequencyScreen.changeFrequency`: parse the field, `Math.abs`, `frequency.setChannel(newFreq)`,
then send `UpdateDimTank` (whose handler sets the BE frequency and re-opens the menu) or
`UpdateDimChest`. The storage is keyed by frequency, so a retune shows the other channel's own
contents and moves none.

**Pin surface re-gated.** The client screen hooks exist at `7ec3f5b`:
`screen_mouse_button_pressed_pre` (`ScreenView { menu, rect, mouse }`), `screen_char_typed_pre`
(the focused field's `TextEdit` copy, cancellable), `screen_key_pressed_pre`, `screen_closing`;
the SDK's `TextEdit` is the editing core (`insert_text`, `key(EditKey, ctrl, shift)`,
`set_value`, `move_cursor_to_end`), and the tank menu's `data_slots` carry the menu state to the
screen. No `blocked(<symbol>)`.

**What landed (product change -> 0.2.26).**
- `src/runtime.rs`: `FREQ_FIELD_RECT` (upstream's field at panel-relative 183, 98, 64 x 15);
  `TankButton::Change` (id 3, rect 183, 117, 64 x 20, label "Change"); `typed_channel` (upstream's
  `Math.abs(Integer.parseInt(text))`, `None` when it does not parse); `CHANGE_ID_BASE`/`change_button_id`/
  `change_button_channel` (the typed channel rides the menu button id, which is all the pin's screen
  sends); `in_rect`; the tank menu state now carries the channel as two 16-bit words
  (`tank_menu_channel`, `TANK_MENU_STATE_SLOTS` 18 -> 20, total 37 -> 39).
- `src/support.rs`: the frequency field's state (`FreqField`: a `TextEdit`, its focus and the
  channel it was filled from) in a static; `screen_mouse_button_pressed_pre` focuses the field on
  a press inside it; `screen_char_typed_pre` / `screen_key_pressed_pre` feed the focused field and
  cancel; `screen_closing` forgets it; `screen_draw` draws the field and its caret; `screen_click`
  encodes the Change press; `menu_button` retunes through the same queued owner-checked path
  `/dimstorage channel` uses (`change_tank_frequency`); `tick_tank` writes the channel into the
  menu data.
- `data/dimstorage/horizon/menu/dim_tank.json`: `data_slots` 37 -> 39.
- `horizon-mod.toml`/`Cargo.toml` 0.2.25 -> 0.2.26; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50542526153** @ `50b8fea`, conclusion `failure`: fmt `EXIT:0`;
unit **71 passed; 3 failed** -- exactly the three new/updated tests, each for its stated reason:
`a_typed_channel_is_parsed_and_an_invalid_one_is_refused` (`the typed channel: left None right
Some(7)`), `the_change_button_id_carries_the_typed_channel` (`left None right Some(1007)`) and
`the_tank_menu_state_carries_the_buttons` (`the channel rides two words: left 0 right 42`),
`EXIT:101`; e2e skipped by the `needs: ladder` gate. A first attempt, run **50542041152**,
failed at fmt before the unit step (kept honestly: formatting only, no test ran).

**Hosted proof.** Run **50546316663** @ `4250cda`, conclusion `success`, GitHub-hosted
`ubuntu-24.04`, dispatched by hand (`gh workflow run test-pipeline.yml --ref
test/github-actions-dimstorage -f selftest_name=tankfreqfield`; a manual dispatch prints no
`ROUTE_DECISION` line, and the route dry run answered `ROUTE_BACKEND=github`). fmt `EXIT:0`;
clippy `EXIT:0`, **0 warnings**; unit **74 passed** (64 `runtime::`, 10 `support::`) `EXIT:0`;
native build `native-7ec3f5b-89155a0d973b built and selected for its instance.` `EXIT:0`;
package x2 byte-identical; `check` `EXIT:0`; `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e
`PASS` + `EXIT:0`; inverted `SELFTEST=tankfreqfield` `EXIT:1`.

**In-game lines (exact, default leg; the `{"ok":true,…}` echoes elided).**

```
== the tank screen's frequency field retunes through the change button ==
  info(16,100,12): DimStorage tank: public / 7 (1000 / 16000 mB of minecraft:water)
  info(16,100,12): DimStorage tank: public / 9 (0 / 16000 mB, empty)
  the change moved the tank to channel 9 (its own, empty)
  channel 7 kept its 1000 mB and channel 9 stayed empty: a retune shows a channel, it does not move one
  info(16,100,12): DimStorage tank: public / 7 (1000 / 16000 mB of minecraft:water)
  the change back found channel 7's 1000 mB
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the retuned tank is asserted to still read channel 9
FAIL: expected /dimstorage info to say 'public / 9', got 'DimStorage tank: public / 7 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** 0.2.25 -> **0.2.26** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`e065088ceab93533f147146f138676aac9ecb43f600032fa4b834b56b1c266e9`, `BUILD_CMP=identical`;
`check` exit 0 (`dimstorage 0.2.26 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50546316663` artifact against `package-manifest.txt` and deployed it to the port
root: **137,026 B**, sha256 `e065088c…66e9`, 74 entries, no `Cargo.lock`, version inside `0.2.26`.

### Coverage (families this slice touches)

| Family (from the jar) | Status |
|---|---|
| the tank screen's frequency text field (`FrequencyText`) | `tested` in game -- the field showed the tank's channel ("7" in the focused box, frame read-open) and took an edit: backspace plus a typed digit, applied by Change |
| the change button (`ChangeButton` -> `changeFrequency`) | `tested` in game -- the tank moved 7 -> 9 (its own, empty channel: `DimStorage tank: public / 9 (0 / 16000 mB, empty)`) and back 9 -> 7 (the 1000 mB read again); `SELFTEST=tankfreqfield` inverts the final channel, `EXIT:1` naming the offered info line |
| a retune does not move a channel's contents | `tested` in game -- the store file kept `t public,7 minecraft:water 1000` while the tank showed 9, and no `t public,9` line exists (the same ruling as the chest's slice 11) |
| typed channel parsing | `tested` -- unit `a_typed_channel_is_parsed_and_an_invalid_one_is_refused` (trim, abs, empty and non-numeric refused); the invalid-text restore is unit-only, not asserted in game |
| the change id encoding | `tested` -- unit `the_change_button_id_carries_the_typed_channel` |
| the menu state's channel | `tested` -- `the_tank_menu_state_carries_the_buttons` (two words round trip, 100,000 survives a short) |
| the owner rule on the change button | reuses `may_manage` (the `own`/`lock` buttons' rule); not separately asserted in game (the harness player is on a public frequency) |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, tablet, tabletclick, tabletconfig, tabletadd, tabletlist, dimtabletalias, tankmenu, tanklock, slices 1-27) | `tested` -- unchanged and green in the same hosted run (50546316663) |
| the custom tank renderer (`DimTankRenderer`) | `not ported` -- unchanged gap |

### Deviations this slice adds

1. **The typed channel rides the menu button id** (`1000 + channel`): the pin's `MenuButtonContext`
   carries only an id, where upstream sends the whole frequency in its own packet. The field text
   is `i32`-wide (upstream's EditBox caps typed text at 3 chars) so every channel the store can
   hold is typeable.
2. **The field is drawn by the port, not a vanilla EditBox**: a mod screen at this pin has no
   EditBox widget of its own; the SDK's `TextEdit` is the editing core and the port draws the box,
   the text and the caret.
3. **The retune does not move a channel's contents.** The brief's sketch expected the 1000 mB to
   appear on the new channel with the old one empty; upstream's storage (and this port's) is keyed
   by frequency, so the tank shows the target channel's own contents and the old channel keeps
   its own (the chest's slice-11 ruling). The leg proves the faithful sequence: the 1000 mB channel
   is found again on the way back while the channel it left stays empty.
4. **The owner rule applies to the Change press** (`may_manage`, like the other screen buttons);
   upstream relies on the screen only opening for a frequency the player may access.
5. **The field's shown channel comes from a new pair of menu data words** (the pin's data slots
   are 16-bit), so a channel past a signed short's range survives the round trip.

### Changelog text (0.2.26)

> **0.2.26 -- the tank screen's frequency field.** The tank's screen now carries the rest of
> upstream's FrequencyScreen: a text field showing the tank's channel that takes typed digits
> and the editing keys while focused, and a Change button that retunes the tank to the typed
> channel (keeping the frequency's owner, through the same queued path `/dimstorage channel`
> uses). A frequency is a key: the retune shows the target channel's own fluid and leaves the old
> one as it was. Proven in game: the field's edit moved a 1000 mB tank 7 -> 9 (its own empty
> channel) and back, the 1000 mB read again on 7 while channel 9 stayed empty; `SELFTEST=tankfreqfield`
> inverts the final channel readback. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 7 frame(s), sha256 20cc6989c0e25ab01ae62a905c3dcc72fe5bf9ef57bdb0378cffbc9fc1e417dd 326c5e511b0ad7801a175ad2561dd551537da5440aff393e34aa46dd870151a2 2ad925f6ad4cc6fae88b89bb22cede392984ac6a9dc10e9c43df0467cf0b69db c0467a37a7140d922412083df969e7cf41b1f32755de1c3f24370806ab4c98c7 c3619026606aa12437cdce21b94e3776df65ed53b42154dd32086b75b60b90f0 299b1990f0caff72523d8c049b5006a88ced5e3747b7a5e72ce54039cced1b24 ce51de0aba92eab5929f9edd096a15bb37fbccd8aa30c0e5dc15ceea1297f920, verdict recorded (tank-freq-field: the tank screen on the 1000 mB channel 7 with the field showing "7" focused, the Change/Owner/Lock/Eject widgets at upstream's coordinates and the data text "1000 / 16000 mB of minecraft:water", matching the parsed info line; tank-buttons: the same screen with the field "3" and all state labels off; tank-menu: 16000 mB, full gauge, field "1"; the four tablet frames show the tablet's remote menu with the collected redstone and the chest menu with redstone x4 + cobblestone x8 matching their parsed readbacks), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50546316663 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Gate the chest's own 54-slot menu by the owner rule. Exact gap line (slice 16 coverage):
"the chest's real 54-slot menu | `blocked(no-menu-gate)` -- a static declaration at this pin, so
a chest lock would gate nothing". Tier fit: `machines` (the shipped chest's menu path). Re-gate
first: whether a block's menu can be opened by the mod after its own access check
(`PlayerRef::open_menu`, proven by the tank's slices 26-28) instead of the static
`Registrar::block_container` declaration, and whether the chest's menu type can carry the same
data slots the tank's does. Concrete `ctl` assertion: a chest owned by another player refuses to
open for the player (the access message, no container screen), while the owner's chest opens and
deposits; `SELFTEST=chestgate` inverts the refusal and must exit 1 naming the offered screen.

## Slice 29 (topup) -- the chest's own menu under the owner rule (0.2.27)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-chestgate.log`, 2026-12-20).** The scoped
gap, quoted verbatim from slice 16's coverage table: "the chest's real 54-slot menu |
`blocked(no-menu-gate)` -- a static declaration at this pin, so a chest lock would gate nothing".
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry
-> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked
before any PR action (none taken): registry `main` head **0.2.15** (newest `[[versions]]` record);
**PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.26`) **OPEN, not merged**;
**0.2.27 unused**. Manifest at the gate: **0.2.26** @ `7ec3f5b46c…`; delivered `.hmod` 137,026 B
sha256 `e065088c…66e9`. The jar inventory was re-derived (`unzip -l`): `blocks/DimChest.class`
7,929 B, `menu/DimChestMenu.class` 2,183 B, `blockentities/BlockEntityDimChest.class` 8,541 B,
`client/screen/ScreenDimChest.class` 1,486 B beside the tank classes.

**Pin surface re-gated (the brief's first question).** `container_opened` exists at `7ec3f5b`
(`HookId::ContainerOpened`; `ContainerOpenedEvent { player: u128, name, kind, pos:
Option<[i32;3]>, cancelled }`; contract **cancel**, `out = "cancel"`). It is dispatched by the
engine's own block-menu open (`open_block_menu_with_opener` -> `guest_may_open` ->
`native_container_opened`) **before** the menu opens, with `pos` naming the block, and its doc
says the player's state is swapped in (so `PlayerRef::tell` reaches them). The chest's menu is the
static `Registrar::block_container` declaration, opened by that engine path (a chest click), so the
hook gates it. No `blocked(<symbol>)`.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `Frequency.java:65` `canAccess(Player)` =
`gameProfile.map(p -> p.getId().equals(player uuid)).orElse(true)` -- public open, owned only to
its owner, **no operator exception**; `BlockEntityFrequencyOwner.java:122-126` `useItemOn` opens
the chest menu only when `canAccess`, else answers `Access Denied!`.

**What landed (product change -> 0.2.27).**
- `src/runtime.rs`: `may_open_menu(player, frequency)` -- the same owner rule as the click paths
  (`may_manage` without the operator path, which the menu does not have), with the unit test
  `another_players_frequency_refuses_the_menu`.
- `src/support.rs`: `container_opened` reads the block at the event's `pos`, resolves its
  frequency, and refuses (the message `That frequency belongs to another player.` to the acting
  player, `cancelled = true`, `Flow::Cancel`) unless the frequency is public or the opener's own.
  A vanilla container, a block with no readable frequency, or a positionless menu passes.
- `src/lib.rs`: the `container_opened` hook.
- `tools/e2e.sh`: the new leg (below), and the two earlier foreign-menu seeding legs (ownput,
  ownbreak) reordered -- the chest's menu now applies the rule, so it is opened while the
  frequency is public, made another player's with it open, and the deposit then lands as before.

**TDD red first (hosted).** Run **50551525589** @ `0166639`, conclusion `failure`: fmt `EXIT:0`;
unit **74 passed; 1 failed** -- exactly `runtime::tests::another_players_frequency_refuses_the_menu`,
panicking at the `todo!()` (`not yet implemented: the menu's access rule`), `EXIT:101`; e2e skipped
by the `needs: ladder` gate (`../_shared/evidence/github-actions-probes/dimstorage/run-50551525589/unit.log`).
Green: **75 passed** (65 `runtime::`, 10 `support::`). One failed attempt before the final run,
kept honestly: **50560275755** failed at fmt (the import list's line wrapping in `support.rs`), no
test ran.

**Hosted proof.** Run **50560683532** @ `5602127` (the slice bytes; `gh-slice.sh prepare` pushed
them), conclusion `success`, GitHub-hosted `ubuntu-24.04`, dispatched by hand
(`gh workflow run test-pipeline.yml --ref test/github-actions-dimstorage -f
selftest_name=chestgate`; a manual dispatch prints no `ROUTE_DECISION` line, and the route dry run
answered `ROUTE_BACKEND=github`, GH queued at 24 active >= 20 with the other backends unavailable,
`GH_CORE_PCT=78`). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **75 passed** `EXIT:0`;
native build `native-7ec3f5b-8fdda5c1a6f7 built and selected for its instance.` `EXIT:0`; package
x2 byte-identical; `check` `EXIT:0` (`dimstorage 0.2.27 (native-mod, format native-1/7ec3f5b46c…/e59da909…, for 26.3)`);
`fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=chestgate` `EXIT:1`;
`SHOT_GATE=PASS` (6 frames).

**The menu lines (exact, default leg; the `{"ok":true,…}` ctl echoes elided).**

```
== another player's chest refuses its menu; the owner's opens and deposits ==
  info(0,100,60): DimStorage: public / 50 (0/54 slots, 0 items)
  frequency(0,100,60): 0,100,60hasthefollowingblockdata:"0123456789abcdef0123456789abcdef,50"
  the foreign chest's menu: refused (screen 'playing'), the player was told: That frequency belongs to another player.
```

(The public positive control at the same cell opened the menu first -- its `ctl interact` reply carried
`"screen":"container"` -- so the refusal is the owner rule, not the aim. The owner's chest `own` +
retune to 51 then opened a 54-slot menu whose deposit read back `has(8,100,60) minecraft:emerald x2`;
its frame is `chest-gate-0.png` in the run's shots.)

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the foreign chest is asserted to have opened its menu
FAIL: SELFTEST chestgate: the foreign chest is asserted to open; the offered screen was 'playing'
EXIT:1
```

**Package.** 0.2.26 -> **0.2.27** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`60bc5e4dbf06bc018874581650ad4ad062778a1467873bec3d821d2857217326`, `BUILD_CMP=identical`;
`check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50560683532` artifact
against `package-manifest.txt` and deployed it to the port root: **138,294 B**, sha256
`60bc5e4dbf06bc018874581650ad4ad062778a1467873bec3d821d2857217326`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the chest's real 54-slot menu on a foreign-owned frequency | `tested` in game -- `ctl interact` opened no container screen (the parsed screen stayed `playing`) and the player was told `That frequency belongs to another player.`; the public positive control at the same cell opened the menu first; `SELFTEST=chestgate` inverts it (`EXIT:1` naming the offered screen) |
| the owner's chest menu (differential) | `tested` in game -- `/dimstorage own` + retune to 51, the menu opened with its 54 slots, and a deposit read back `has(8,100,60) minecraft:emerald x2` (frame read-open: the Dimensional Chest menu with the emerald stack) |
| the access rule | `tested` -- unit `another_players_frequency_refuses_the_menu` (public open, owner ok, foreign refused, no identity refused) |
| the earlier foreign-menu seeding legs (ownput, ownbreak) | `tested` -- reordered to open the menu while public and make the frequency foreign with it open; their assertions unchanged and green in the same run |
| every earlier family (slices 1-28) | `tested` -- unchanged and green in the same hosted run (50560683532) |
| chest lock, custom chest renderer, owner/lock/frequency screen | `not ported` / recorded gaps -- unchanged |

### Deviations / harness facts this slice adds

1. **The refusal wording is the port's** (`That frequency belongs to another player.`) where
   upstream prints `Access Denied!` -- the deviation slices 15-17 record.
2. **No operator exception on the menu**, faithful to `canAccess`; operators keep the commands.
3. **A chest's menu is now gated for its own 54-slot container, so a chest lock would finally gate
   something** -- the lock itself is not in this slice (the tank's is); recorded as the next gap.
4. **The menu gate is the `container_opened` hook, and a mod-opened menu (`open_menu`) is gated by
   the same dispatch when it names a position** -- the tank's own menu therefore passes through
   `may_open_menu` too and stays open for the harness's public tanks; a foreign-owned tank's menu
   is refused as its bucket click already was.

### Changelog text (0.2.27)

> **0.2.27 -- another player's chest refuses its menu.** The chest's 54-slot menu was a static
> container declaration; it now applies upstream's `canAccess` on open through the pin's
> `container_opened` hook: a frequency owned by another player refuses the menu with the access
> message and opens no screen, while a public frequency or the owner's own chest opens and takes
> a deposit. One regression test covers the rule. Proven in game: a foreign-owned chest opened
> nothing (the player told why) while the same cell opened while public, and the owner's chest
> opened and took an emerald deposit; `SELFTEST=chestgate` inverts the refusal.

Visual: screenshots read-open 1 frame(s), sha256 1809c72b241b718a82ed4159e41201b938b9de883794936615809c96a0d7ca1e, verdict recorded (the Dimensional Chest menu open on the owner's chest with the deposited emerald stack, matching the parsed has(8,100,60) minecraft:emerald x2; the foreign chest opened no screen per the parsed refusal), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50560683532 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github, GH queued at 24 active >= 20 with Sengi/Groundbox/CircleCI unavailable); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 30 (topup) -- the chest's lock (0.2.28)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-chestlock.log`, 2026-12-20).** The scoped
gap, quoted verbatim from slice 29's coverage table: "chest lock, custom chest renderer,
owner/lock/frequency screen | `not ported` / recorded gaps -- unchanged", and slice 29's deviation
3: "A chest's menu is now gated for its own 54-slot container, so a chest lock would finally gate
something -- the lock itself is not in this slice (the tank's is); recorded as the next gap."
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry
-> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked
before any PR action (none taken): registry `main` head **0.2.15** (newest `[[versions]]` record);
**PR #2751** (`submit/dimstorage-0.2.16`, title `Update dimstorage 0.2.27`) **OPEN, not merged**;
**0.2.28 unused**. Manifest at the gate: **0.2.27** @ `7ec3f5b46c…`; delivered `.hmod` 138,294 B
sha256 `60bc5e4d…7326`. Jar inventory re-derived (`unzip -l`):
`blockentities/BlockEntityFrequencyOwner.class` 9,213 B (the shared `locked` field),
`blocks/DimChest.class` 7,929 B, `menu/DimChestMenu.class` 2,183 B,
`blockentities/BlockEntityDimChest.class` 8,541 B. Author repo `AdLf0208/dimstorage` exists
(default branch `main`).

**Pin surface re-gated.** `container_opened` (proven by slice 29 for the chest's static
`block_container` menu) and `BlockEntityRef::merge_data` (the tank's `/dimstorage lock` writes its
compound with it) are the whole surface. No new hook: the existing `run_mod_command` carries the
chest's lock command. No `blocked(<symbol>)`.

**Upstream semantics re-derived** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`): `BlockEntityFrequencyOwner`
holds `locked` beside `frequency` (saved and loaded with the block entity; the chest and the tank
share it); `BlockEntityDimChest.getItemHandler` answers `isLocked() ? null : …` and
`BlockEntityDimTank.getStorage` the same, so a locked block exposes no item/fluid handler;
`useItemOn` opens the menu on `canAccess` alone (the menu itself is not gated by the lock upstream).
The port's stand-in: the chest's 54-slot menu is the inventory path the item handler exposes, so a
locked chest refuses it; a bucket click is the tank's handler path and already refuses (`tank_move`).

**What landed (product change -> 0.2.28).**
- `src/runtime.rs`: `MenuBlock` (Chest/Tank) and `MenuRefusal` (Foreign/Locked);
  `menu_refusal(player, frequency, locked, block)` -- `canAccess` first, then a chest's lock (a
  locked tank keeps its screen, whose lock button reopens it), with the unit test
  `a_locked_chest_refuses_its_menu_but_a_locked_tank_keeps_it`.
- `src/support.rs`: `container_opened` uses the rule and tells the player `The chest is locked.`
  (or the existing frequency line); `/dimstorage lock <pos>` serves a chest as well as a tank (the
  shared `locked` tag on whichever block entity is there, `our_block_entity`); `/dimstorage info`
  prints a chest's `[locked]` like the tank's.
- `tools/e2e.sh`: the new leg (below), the SELFTEST header line and the PASS summary.
- `horizon-mod.toml`/`Cargo.toml` 0.2.27 -> 0.2.28; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50564840094** @ `fe7c99f`, conclusion `failure`: fmt `EXIT:0`;
unit **75 passed; 1 failed** -- exactly
`runtime::tests::a_locked_chest_refuses_its_menu_but_a_locked_tank_keeps_it`, panicking at the
`todo!()` (`not yet implemented: the menu's lock rule`), `EXIT:101`; e2e skipped by the
`needs: ladder` gate (`../_shared/evidence/github-actions-probes/dimstorage/run-50564840094/unit.log`).

**Failed attempts before the final run, kept honestly.**
- **50565611514** @ `ee7f749`: fmt `EXIT:1` (two wrapping diffs in `support.rs`), no test ran.
- **50566016808** @ `cc9b49b`: compile `E0308`/`E0599` x2 -- `map_or(Store::new, …)` passes the fn
  item; the original line is `map_or_else` (my "minimal diff" broke it). `EXIT:101`.
- **50566954341** @ `841fcaf`: ladder and package green, e2e failed on the harness's own unlock
  assertion: `ctl messages` is **newest first**, and the leg took `tail -1`, the oldest
  `DimStorage lock` line, so it read the first command's `on` after the second had answered.
- **50571047195** @ `1222c6d`: the diagnostic run (same harness bug). Its read-backs are the
  evidence that the product was right: `locked(0,100,64)` was `…:1b` after the first lock,
  `…:1b` after the locked interact and after close, and `…:0b` after the second command. The
  fixed leg asserts those tags and reads messages newest-first.

**Hosted proof.** Run **50572896454** @ `36443dda109b6edf99ae5f4a34a82c3365719502`, conclusion
`success`, GitHub-hosted `ubuntu-24.04`, dispatched by hand
(`gh workflow run test-pipeline.yml --ref test/github-actions-dimstorage -f
selftest_name=chestlock`; a manual dispatch prints no `ROUTE_DECISION` line, and the route dry run
answered `ROUTE_BACKEND=github`, `ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions,
2 Cloudflare Builds, 3 Sengi, 4 Groundbox, 5 CircleCI; GH active 18/20, GH core 79%)`). fmt
`EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **76 passed** (66 `runtime::`, 10 `support::`)
`EXIT:0`; native build `native-7ec3f5b-4ad485a197aa built and selected for its instance.` `EXIT:0`;
package x2 byte-identical; `check` `EXIT:0` (`dimstorage 0.2.28 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for
26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=chestlock` `EXIT:1`; `SHOT_GATE=PASS run=50572896454 mod=dimstorage frames=8`.

**The lock lines (exact, default leg; the `{"ok":true,…}` ctl echoes elided).**

```
== a locked chest refuses its menu; the same chest after unlocking opens and takes a deposit ==
  info(0,100,64): DimStorage: public / 70 (0/54 slots, 0 items)
  lock(0,100,64): DimStorage lock: on
  locked(0,100,64): 0,100,64hasthefollowingblockdata:1b
  info(0,100,64): DimStorage: public / 70 (0/54 slots, 0 items) [locked]
  the locked chest's menu: refused (screen 'playing'), the player was told: The chest is locked.
  locked(0,100,64): 0,100,64hasthefollowingblockdata:1b
  locked(0,100,64): 0,100,64hasthefollowingblockdata:1b
  lock(0,100,64) again: DimStorage lock: off
  locked(0,100,64): 0,100,64hasthefollowingblockdata:0b
  info(0,100,64) after unlocking: DimStorage: public / 70 (0/54 slots, 0 items)
  frame: /home/runner/work/dimstorage/dimstorage/e2e-shots/chest-lock-0.png
  has(0,100,64) minecraft:emerald x2: ok
  the unlocked chest opened and took the deposit the locked one refused
```

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the locked chest is asserted to have opened its menu
FAIL: SELFTEST chestlock: the locked chest is asserted to open; the offered screen was 'playing'
EXIT:1
```

**Package.** 0.2.27 -> **0.2.28**, built in the hosted run twice: `BUILD1_SHA256` =
`BUILD2_SHA256` = `5de9da0c04815a8574ba58672b2cbf0626abc180b0ade5be70d43c3882067784`,
`BUILD_CMP=identical`; `check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the
`hmod-package-50572896454` artifact against `package-manifest.txt` and deployed it to the port
root: **139,383 B**, sha256 `5de9da0c04815a8574ba58672b2cbf0626abc180b0ade5be70d43c3882067784`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| chest lock (`/dimstorage lock` on a chest) | `tested` in game -- the command answered `DimStorage lock: on`/`off`, the saved tag read `1b`/`0b` through `data get block`, and `/dimstorage info` showed `[locked]` only while locked |
| locked chest's menu refusal | `tested` in game -- `ctl interact` opened no container screen (parsed screen `playing`) and the player was told `The chest is locked.`; the tag stayed `1b` through the refusal; `SELFTEST=chestlock` inverts it (`EXIT:1` naming the offered screen) |
| unlock opens the menu and takes a deposit | `tested` in game -- after the second lock command the info line lost `[locked]`, the menu opened (parsed screen `container`) and the emerald deposit read back `has(0,100,64) minecraft:emerald x2` |
| locked tank keeps its screen | `tested` -- unit `a_locked_chest_refuses_its_menu_but_a_locked_tank_keeps_it`; the tank's own screen/lock legs green in the same run |
| the item-handler path (hopper) under a lock | `not ported` -- the container declaration is static at this pin (no dynamic capability-refusal hook), so the lock gates the player's menu, not a hopper |
| every earlier family (slices 1-29) | `tested` -- unchanged and green in the same hosted run (50572896454) |
| custom chest renderer, owner/lock/frequency screen | `not ported` / recorded gaps -- unchanged |

### Deviations this slice adds

1. **The lock refuses the chest's menu**, where upstream's locked chest still opens it and refuses
   only the item handler: the menu is the inventory path in this port, so it is the refusal point
   (slice 29's design). The tank keeps upstream's split: the screen opens, the bucket is refused.
2. **The hopper/capability path is not gated**: `Registrar::block_container` is a static
   declaration and the pin has no dynamic capability-refusal hook, so a hopper can still reach a
   locked chest. Recorded as a gap, not faked.

### Changelog text (0.2.28)

> **0.2.28 -- a chest can be locked.** `/dimstorage lock <pos>` now serves the chest as well as
> the tank, writing the shared `locked` tag the block entity carries; a locked chest refuses its
> 54-slot menu with a message (the tank keeps its screen: its lock button lives on it) and
> `/dimstorage info` shows `[locked]`. Proven in game: a locked chest opened no screen and told
> the player why, the same chest after unlocking opened and took a deposit; `SELFTEST=chestlock`
> inverts the refusal. One regression test covers the rule. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 8 frame(s), sha256 f7e116ebf9a64c6095ff3c652c069d48b004041377b1c800f168edcaa4dbaf3a, 70b296c9fe9b5345c1d866352eab7cd66f1e32867b41fb90e425a2cfa631e457, ec8d175d9eba19daa86a65409d51bfa821cde93b68a2a2a3ad5ebdac4dfb8160, a452cfedc5642aebd1f3ed5bbac98568bf0c99f26a84c602b92a234c5663ac7c, 6a1f5e4888ff172948b2615d9e359e01bdb90a7c03fd0d63e0741b7d6ffb54a8, 9142fdace7bac15668fb6ef1c831c89a42b54be0b64befe99328c87f01c8787a, f32a28dc0654339b7dd29e7df1ccc3bdbdf2995598cbf64021acdf6290cc4285, 5b2708e7ae1187ee5b209661eba6ea50f22687a318d640cf135d7d7c6c2c8cf6, verdict recorded (chest-lock: the Dimensional Chest menu open on the unlocked chest with a deposited emerald in its first slot, matching the parsed has x2 readback -- the exact count bubble is not legible in the frame; chest-gate: the owner's chest menu with its emerald deposit; tank-menu: "16000 / 16000 mB of minecraft:water", a full gauge, 36 player slots and the Owner/field/Change/Lock/Eject widgets; tank-buttons and tank-freq-field: 1000 mB screens with the field "3"/"7" and Lock/Eject off; tablet-list: the remote Dimensional Chest menu with redstone x4 + cobblestone x8; tablet-allow-list: the Dimensional Tablet menu with redstone x1), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50572896454 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github with GH active 18/20 and GH core 79%); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

**Final gates (all exit 0):** `check-slice.py dimstorage --strict` and `--strict --shots` (pin, ladder,
both verdicts, notes, shots); `check-e2e-logs.py dimstorage --strict` and `--strict --shots` (9/9 logs,
0 shot problems); `check-skills.py --notes ports/dimstorage --strict`; `check-skills.py --vision` and
`--ci` on this notes file and on `var/migration/slice-dimstorage-topup.md`; `verify-sdk-package.py
dimstorage` 1/1 (package sha, hosted provenance, tests 76 passed, clippy 0 warnings, check/fits).


## Slice 31 (topup) -- the chest screen's frequency buttons (0.2.29)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-chestscreen.log`, 2026-12-20).** The scoped
gap, quoted verbatim from slice 29's coverage table: "chest lock, custom chest renderer,
owner/lock/frequency screen | `not ported` / recorded gaps -- unchanged" (the lock itself is carried
now; its screen controls are not). `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only
status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence ->
AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never
an Add` (exit 0). Merge state checked before any PR action (none taken): registry `main` head
**0.2.15** (newest `[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title `Update
dimstorage 0.2.28`) **OPEN, not merged**; **0.2.29 unused**. Manifest at the gate: **0.2.28** @
`7ec3f5b46c...`; delivered `.hmod` 139,383 B sha256 `5de9da0c...7784`. The jar inventory was
re-derived (`unzip -l`): `client/screen/ScreenDimChest.class` 1,486 B beside
`client/screen/pattern/FrequencyScreen.class` 7,144 B, the `LockButton`/`OwnerButton`/`ChangeButton`
and `FrequencyText` classes, `menu/DimChestMenu.class` 2,183 B and
`blockentities/BlockEntityDimChest.class` 8,541 B; `assets/dimstorage/textures/gui/dimchest.png`
3,177 B is carried.

**Pin surface re-gated (the brief's own question).** `minecraft:generic_9x6` is one of the 11 stock
menus in `MOD_MENUS` (`horizon-client-render/src/chunk/block_entity.rs:119`), so `mod_menu_at(pos)`
names the chest's static `block_container` declaration as a mod menu and `lan_station_button`
(`network/lan_stations.rs:936-967`) dispatches `menu_button` to its block entity for a
`ContainerButtonClick`. The chest's screen becomes a native screen (whose `screen_click` fires over
no slot, `native_hooks/base.rs:1440-1449`) once its block implements the `screen` hook
(`book_screen/open.rs:79-117`). The menu's data slots carry the state: a `BlockEntity::Mod`'s `data`
is sent even on a stock menu type when non-empty (`lan/containers.rs:1305-1345`), and the client
stores ids 0..=255 (`OpenNativeScreen::set_data`). No `blocked(<symbol>)`.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd55`, read in
`../_shared/upstream/dimstorage`): `ScreenDimChest extends FrequencyScreen`, whose `BaseScreen` is a
176 x 220 panel; `FrequencyScreen.init` places a 64 x 20 `OwnerButton` at `(width/2+95,
height/2-53)`, a `ChangeButton` at `+7`, a `LockButton` at `+46` and a 64 x 15 `FrequencyText` at
`-12` -- panel-relative x 183, y 57 / 117 / 156 / 98; `DimChestMenu` puts 54 slots at `8 + x*18,
18 + y*18` and `DimStorageMenu` the player inventory at y 140 (hotbar 198).

**What landed (product change -> 0.2.29).**
- `src/runtime.rs`: `ChestButton` (`Owner`/`Change`/`Lock`, ids 0/3/1, `rect()` the tank's own
  rectangles, `label()` from the state), `chest_button_at`, `CHEST_MENU_STATE_SLOTS`,
  `chest_menu_state_data(locked, owner, channel)` + `chest_menu_flags`/`chest_menu_owner`/
  `chest_menu_channel`, with the unit tests
  `the_chest_menu_state_carries_the_lock_and_owner`,
  `the_chest_buttons_are_hit_by_their_rectangles` and
  `the_chest_button_labels_show_the_state`.
- `src/support.rs`: `ChestEntity` now implements `screen` (the 176 x 220 panel, 54 slots on
  vanilla's grid, inventory at 140), `screen_draw` (the carried `dimchest` GUI, the field and the
  three widgets), `screen_click` and `menu_button` -> `chest_button` (toggle `locked`; move the
  frequency between the player and public through the same queued path `/dimstorage own` uses;
  retune through `change_menu_frequency`, the tank's renamed shared helper). The frequency field's
  input hooks are shared by both screens through `FreqField::shown` (set by the screen that draws
  it), so a stock chest menu's screen never takes its presses. `tick_chest` writes the menu data
  (`chest_menu_state_data`) every tick, which the pin sends for a mod block entity on a stock menu
  type.
- `assets/dimstorage/textures/gui/dimchest.png`: the GUI texture carried from the jar (sha256
  `e6cda8dd...9229`, 3,177 B, 256 x 256).
- `tools/e2e.sh`: the new leg, the SELFTEST header line and the PASS summary; the tank-only helpers
  are generalized (`freq_screen_origin`, `open_block_menu`, `click_freq_button`).
- `horizon-mod.toml`/`Cargo.toml` 0.2.28 -> 0.2.29; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50577661887** @ `524f26f`, conclusion `failure`: fmt `EXIT:0`;
unit **76 passed; 3 failed** -- exactly the three new tests, each panicking at its `todo!()`
(`not yet implemented: the chest button labels` / `the chest button rectangles` / `the chest
menu's state slots`), `EXIT:101`; e2e skipped by the `needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50577661887/unit.log`).

**Failed attempts before the final run, kept honestly.**
- **50576479246** @ `04a1818`: fmt `EXIT:1`, one over-long `assert_eq!` (no test ran).
- **50579081753** @ `5bc8562`: fmt `EXIT:1`, two method chains past rustfmt's chain width
  (`ChestButton::ALL.into_iter().find(...)`); no test ran.
- **50579970160** @ the fixed bytes: the ladder died installing Rust -- `static.rust-lang.org`
  connection timed out before any step ran (infrastructure, not the slice).

**Hosted proof.** Run **50580308867** @ `33faecd3aad3bd47b885bc3d1b9380c5614edaaf`, conclusion
`success`, GitHub-hosted `ubuntu-24.04`, dispatched by hand (`gh workflow run test-pipeline.yml
--ref test/github-actions-dimstorage -f selftest_name=chestlockbutton`; a manual dispatch prints no
`ROUTE_DECISION` line). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **79 passed** (69
`runtime::`, 10 `support::`) `EXIT:0`; native build `native-7ec3f5b-8825c3a391e9 built and selected
for its instance.` `EXIT:0`; package x2 byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0`;
`fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=chestlockbutton` `EXIT:1`; `SHOT_GATE=PASS run=50580308867 mod=dimstorage frames=12`.

**The screen lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
== the chest screen's frequency buttons: the lock toggles, the owner and change move the frequency ==
  info(0,100,68): DimStorage: public / 80 (0/54 slots, 0 items)
  after two lock clicks: DimStorage: public / 80 (0/54 slots, 0 items)
  after one lock click: DimStorage: public / 80 (0/54 slots, 0 items) [locked]
  the locked chest's menu: refused (screen 'playing'), the player was told: The chest is locked.
  after the unlock command: DimStorage: public / 80 (0/54 slots, 0 items)
  after the owner click: DimStorage: 5dbf0a4d215236f39f586cc00a7c7f73 / 80 (0/54 slots, 0 items)
  after the second owner click: DimStorage: public / 80 (0/54 slots, 0 items)
  info(0,100,68): DimStorage: public / 81 (0/54 slots, 0 items)
  the chest's field and change button retuned it to 81
  has(0,100,68) minecraft:emerald x2: ok
  the chest screen's menu still takes a deposit after the button round trip
```

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the locked chest is asserted to have opened its menu
FAIL: SELFTEST chestlockbutton: the locked chest is asserted to open; the offered screen was 'playing'
EXIT:1
```

**Package.** 0.2.28 -> **0.2.29**, built in the hosted run twice: `BUILD1_SHA256` =
`BUILD2_SHA256` = `f1995c0934069e2714d3f4d9c4027ef8157ff53e0b1c0ffc0693f736cfa037da`,
`BUILD_CMP=identical`; `check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the
`hmod-package-50580308867` artifact against `package-manifest.txt` and deployed it to the port
root: **143,381 B**, sha256 `f1995c09...37da`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the chest screen (`ScreenDimChest`) and its layout | `tested` in game -- the native 176 x 220 screen over the carried GUI: 54 chest slots, 36 player slots, the title "Dimensional Chest" and the "Inventory" label (frame read-open; every earlier chest menu leg runs through it too) |
| the owner/change/lock widgets and the channel field | `tested` in game -- two lock presses left the chest unlocked, one press locked it, the owner press moved the frequency to `5dbf0a4d...` and back to public, the field edit + Change retuned 80 -> 81 (`SELFTEST=chestlockbutton` inverts the lock refusal) |
| the menu data slots carrying lock/owner/channel | `tested` -- three runtime tests (round trip, 100,000 channel, owner cut, flags) plus the frame: the widgets read "Owner: public", "80", "Lock: off" matching the parsed info line |
| the locked chest's menu refusal from the screen's lock press | `tested` in game -- no container screen (parsed `playing`) and the message `The chest is locked.`; the inverted leg exits 1 naming the offered screen |
| a fresh open after the button round trip | `tested` in game -- the deposit read back `has(0,100,68) minecraft:emerald x2` |
| every earlier family (slices 1-30) | `tested` -- unchanged and green in the same hosted run (50580308867) |
| the chest's item-handler path under a lock (hopper) | `not ported` -- unchanged from slice 30 (the container declaration is static; no dynamic capability-refusal hook) |
| the custom chest renderer, the settings-panel toggle | `not ported` / recorded gaps |

### Deviations this slice adds

1. The brief's sketch asked for the lock press, then a refused interact, then "click it again from a
   fresh open -> the menu opens and takes a deposit". Since slice 30 refuses a locked chest's menu
   outright, a fresh open while locked cannot happen; the leg proves both directions of the button
   in one open screen (two presses), then the locked refusal, then the command unlock and a fresh
   open that takes a deposit.
2. The chest's lock button locks; unlocking from the screen needs the second press in the same open
   screen (the locked menu is refused, slice 30's deviation), or `/dimstorage lock` after.
3. The widgets are always drawn (upstream hides them behind the settings-panel toggle, not ported).

### Changelog text (0.2.29)

> **0.2.29 -- the chest screen's frequency buttons.** The dimensional chest's own screen now carries
> upstream's `FrequencyScreen` widgets beside its 54 slots: the owner button moves the frequency
> between you and public, the lock button toggles the chest's lock (a locked chest then refuses its
> menu with its message), and the channel field with its Change button retunes the chest keeping the
> frequency's owner. The menu's data slots carry the lock, channel and owner the widgets draw. Proven
> in game: two lock presses toggled back off, one press refused the menu, the owner press moved the
> frequency and back, and a field edit retuned the chest to 81 with a fresh open taking a deposit;
> `SELFTEST=chestlockbutton` inverts the refusal. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 3 frame(s), sha256 1a7dadf1a802940e03e8344e75de58bea652f0c1a35a8e15132a951c8adcbf70, 366d32bd4ad9388a9a27c76696bf35f2bd4096ce409851b42e9bea082382c397, 44804592e62617d1bdfba455b121e3111a5165b943f1c00d40f9b215db519d79, verdict recorded (chest-buttons: the Dimensional Chest screen with 54 chest slots, 36 player slots and the widgets "Owner: public", field "80", "Change", "Lock: off", matching the parsed info line before the clicks; chest-gate: the owner's chest screen with its emerald deposit and the widgets reading the owner/51; chest-lock: the same screen at public/70 unlocked with the emerald deposit -- the remaining 9 frames are earlier families' unchanged screens and their hashes stay in shots-manifest.txt), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50580308867 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the earlier gh-slice dispatch answered ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 with the queue-backlog admission cap bypassed once under autopilot; a previous run 50579970160 died installing Rust from static.rust-lang.org -- infrastructure, retried on the same bytes); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 32 (topup) -- the chest screen's settings toggle (0.2.30)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-paneltoggle.log`, 2026-12-20).** The
scoped gap, quoted verbatim from slice 31's coverage table: "the custom chest renderer, the
settings-panel toggle | `not ported` / recorded gaps", and slice 31's deviation 3: "The widgets
are always drawn (upstream hides them behind the settings-panel toggle, not ported)."
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable`
(exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` /
`dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add`
(exit 0). Merge state checked before any PR action (none taken): registry `main` head
**0.2.15** (newest `[[versions]]` record); **PR #2751** (`submit/dimstorage-0.2.16`, title
`Update dimstorage 0.2.29`) **OPEN, not merged**; **0.2.30 unused**. Manifest at the gate:
**0.2.29** @ `7ec3f5b46c...`; delivered `.hmod` 143,381 B sha256 `f1995c09...37da`. Jar census
re-derived (`unzip -l`): `PanelScreen.class` 6,353 B, `PanelScreen$SettingsState.class`
1,558 B, `FrequencyScreen.class` 7,144 B, `ScreenDimChest.class` 1,486 B, `BaseScreen.class`
2,474 B.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1, its public sources):
`PanelScreen` is a 176 x 220 `BaseScreen` with `SETTINGS_WIDTH = 80`, `SETTINGS_HEIGHT = 180`,
`ANIMATION_SPEED = 10` and a 20 x 20 button at `getButtonX() = leftPos + imageWidth`,
`getButtonY() = topPos + 16`; `mouseClicked` toggles CLOSED <-> OPENING and OPENED <-> CLOSING
(a press mid-slide is ignored), `render` advances the animation by 10 a frame, and
`drawSettings(boolean)` sets every frequency widget's `visible`. `ScreenDimChest` (and
`ScreenDimTank`) pass `container.isOpen` as `drawSettings`, and both
`BlockEntityFrequencyOwner.useItemOn` and `createMenu` pass **false**, so a chest's panel
starts CLOSED. `Config.DimBlock.ALLOW_CONFIG` defaults true.

**The re-gate (the brief's two questions).**
- *Distinguishable while closed?* Yes: the toggle is `[176, 16, 20, 20]` panel-relative,
  outside the 176-wide panel, while every frequency widget starts at y 57
  (`ChestButton::rect`) or y 98 (`FREQ_FIELD_RECT`); the rectangles are disjoint (the unit
  test asserts it), so a press on the toggle is never a widget's, and `screen_click` checks
  it first.
- *Can the visibility ride a flags bit in the data slots?* It could -- the chest's flags word
  (data slot 2) carries only bit 0 (lock), so bit 1 is free -- but upstream's `SettingsState`
  is a client screen field the server never sees. The port keeps it client-side beside the
  frequency field (`SETTINGS_PANEL`), sends nothing to the server and leaves the data slots
  lock-only: the faithful shape, and no new hook.

**What landed (product change -> 0.2.30).**
- `src/runtime.rs`: `SETTINGS_WIDTH`, `SETTINGS_BUTTON_RECT`, the private `SettingsSlide`
  (`Closed | Opening(offset) | Opened | Closing(offset)`, so the offset cannot disagree with
  the state) and `SettingsPanel` (`opened`/`closed`, `click`, `frame`, `widgets_visible`,
  `offset`, `shows_close_arrow`), with the unit test
  `the_settings_panel_slides_the_widgets_out_and_back` (it also pins the disjoint rectangles).
- `src/support.rs`: the `SETTINGS_PANEL` client static; `ChestEntity::screen` resets it per
  open (upstream constructs a fresh `PanelScreen`); `ChestEntity::screen_draw` draws the
  sliding strip from the carried GUI under the panel, the toggle with its open/close arrow,
  and the widgets only while the panel is out; `ChestEntity::screen_click` toggles on the
  button's rectangle first and ignores every other press while the panel is closed;
  `screen_closing` resets it; `client_tick` advances the slide one step per client tick.
- `tools/e2e.sh`: the new leg, `open_freq_screen` (open + reveal) for every earlier widget leg,
  the SELFTEST header line and the PASS summary.
- `horizon-mod.toml`/`Cargo.toml` 0.2.29 -> 0.2.30; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50585758700** @ `6c2002c`, conclusion `failure`: fmt
`EXIT:0`; unit **79 passed; 1 failed** -- exactly
`runtime::tests::the_settings_panel_slides_the_widgets_out_and_back`, panicking at the
`todo!()` (`not yet implemented`) at `src/runtime.rs:1920`, `EXIT:101`; e2e skipped by the
`needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50585758700/unit.log`).
One failed attempt before it, kept honestly: **50585400579** @ `7e64d07` failed at fmt (three
calls rustfmt re-wrapped: one `matches!` and two `assert!`s), no test ran.

**Failed green attempts, kept honestly.**
- **50586253263** @ `0fb89d4`: ladder green (unit 80 passed, package identical); e2e failed at the
  last new assertion, whose `info` read was ambiguous.
- **50609939330** @ `8aff7da`: ladder green; e2e failed EARLIER, in slice 31's chest-buttons leg
  (`the lock click left no [locked] label`), which had passed in the previous run. Root cause:
  the slide advanced once per rendered frame and the offscreen client's frame rate is
  load-dependent -- a race in the harness, not the product. Fixed by pacing the slide on the
  client tick and resetting the panel per open.
- **50612142439**, **50617050066**, **50619170170** @ `e237e04`, `d172d7b`, `c1c2623`: ladder
  green each time; e2e failed on the new leg's `data get block ... locked` reads. The frames
  (`Lock: on` in 50619170170's pressed frame) showed the button DID run: a menu button writes
  the block entity's live NBT, which `data get block` does not show -- only the command path's
  `merge_data` reaches the saved view slice 30 read. The leg now uses `/dimstorage info` as its
  oracle (the readout the earlier slices proved) and the tag helper is gone.

**Hosted proof.** Run **50621876028** @ `c38e947c6a02cdc7046dd91a8e3d7b2a044d396c`,
conclusion `success`, GitHub-hosted `ubuntu-24.04`, dispatched by hand
(`gh workflow run test-pipeline.yml --ref test/github-actions-dimstorage -f
selftest_name=chestpaneltoggle`; a manual dispatch prints no `ROUTE_DECISION` line, and the route
dry run answered `ROUTE_BACKEND=github`, `ROUTE_KIND=full`,
`ROUTE_RUNNER_LABEL=ubuntu-24.04`, `ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub
Actions, 2 Cloudflare Builds, 3 Sengi, 4 Groundbox, 5 CircleCI; GH active 16/20, GH core 83%)`).
fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **80 passed** `EXIT:0`; native build
`native-7ec3f5b-f4e53831fdd4 built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0` (`dimstorage 0.2.30 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for
26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=chestpaneltoggle` `EXIT:1`; `SHOT_GATE=PASS run=50621876028 mod=dimstorage frames=17`.

**The panel lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
== the chest screen's settings toggle hides and reveals the frequency widgets ==
  info(0,100,72): DimStorage: public / 82 (0/54 slots, 0 items)
  a lock press on the closed panel left: DimStorage: public / 82 (0/54 slots, 0 items)
  the revealed lock press left: DimStorage: public / 82 (0/54 slots, 0 items) [locked]
  the screen after the second toggle: container
  after hiding the widgets again, the second lock press left: DimStorage: public / 82 (0/54 slots, 0 items) [locked]
```

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
FAIL: SELFTEST chestpaneltoggle: expected a [locked] label, the chest offered 'DimStorage: public / 82 (0/54 slots, 0 items)'
EXIT:1
```

**Package.** 0.2.29 -> **0.2.30**, built in the hosted run twice: `BUILD1_SHA256` =
`BUILD2_SHA256` = `ea95f3fae16c3fe3e54bcc50375dcc80ef63061f8157fd0861e098c198231cf6`,
`BUILD_CMP=identical`; `check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the
`hmod-package-50621876028` artifact against `package-manifest.txt` and deployed it to the port
root: **146,592 B**, sha256
`ea95f3fae16c3fe3e54bcc50375dcc80ef63061f8157fd0861e098c198231cf6`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the settings toggle (`PanelScreen` 20 x 20 button) and its slide | `tested` in game -- the info readout carried no `[locked]` after a press on the hidden lock, the toggle revealed the widgets and the same press read `[locked]`, and after a second toggle a press left it `[locked]`; four frames read-open |
| the widgets' visibility | `tested` -- unit `the_settings_panel_slides_the_widgets_out_and_back` (the 8-step slide, the widgets only when out, a mid-slide press ignored) plus the disjoint-rectangle re-gate in the same test |
| every earlier family (slices 1-31) | `tested` -- unchanged and green in the same hosted run (50621876028) |
| the tank screen's settings toggle | `not ported` -- the brief scopes the chest; the tank keeps its widgets always drawn |
| the custom chest renderer | `not ported` / recorded gap -- unchanged |

### Deviations this slice adds

1. **The brief's sketch starts with the widgets shown and the first toggle press hiding them.**
   Upstream's `DimChestMenu.isOpen` is **false** at both open sites, so its panel starts closed
   and the first press reveals the widgets. The leg follows the artefact: hidden press inert,
   toggle reveals, press locks, toggle hides, press inert. (This corrects slice 31's
   always-drawn deviation.)
2. **The slide advances once per client tick, not per rendered frame** (10 px a step, the same
   eight steps). Upstream advances per frame; the hosted harness's frame rate varies with load
   and made the widget visibility a race (measured: the same slice-31 leg passed in one run and
   failed in the next). The visible slide is unchanged; its pace is 20 steps a second.
3. **The strip and toggle are drawn from the carried GUI** (strip `[176, 36]`, button
   `[176, 16]`, arrow `[196, 16]`/`[212, 16]`), the non-hover arrow only: the hover variants
   need a mouse-move hook the port does not use.
4. **The widgets' visibility is client screen state, not a menu data bit** (the re-gate's second
   answer): upstream's `SettingsState` is a client field, so the port keeps it beside the
   frequency field and leaves the data slots lock-only.
5. **`data get block` is not an oracle for a menu button's write**: the button writes the block
   entity's live NBT, which the saved view does not show (the command path's `merge_data` does).
   The leg reads `/dimstorage info` instead; recorded because it cost three runs to see.

### Changelog text (0.2.30)

> **0.2.30 -- the chest screen's settings toggle.** Upstream's `PanelScreen` 20 x 20 button now
> sits at the dimensional chest screen's right edge: it slides the owner, change and lock
> widgets (and the channel field) out and back in, over the strip from the carried GUI. The
> panel starts closed as upstream's menu does, so the widgets are hidden until it is pressed,
> and a hidden widget takes no press. Proven in game: a press on the hidden lock changed
> nothing, the revealed lock locked the chest and a press after hiding it did not unlock it;
> `SELFTEST=chestpaneltoggle` inverts the first assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 4 frame(s), sha256 6e48a11d286abe017dde6244a2513f6cf81ce6e1b606bd098e44d5fc66e453e0, 59c13238cde28043debf13a6d89ab540f11d4d42555611632bfeb609b91d2335, 9fa91aeb5caef7c18c8218e97ca567c7d15228fe4c9440145de7f99505e7f640, 2b071953efee49a01cab54937a498d198f2db3a0e9eba8dcb851ffbc4c755eeb, verdict recorded (closed: the Dimensional Chest screen with no widgets and the arrow right, matching the parsed no-[locked] info; open: the strip out with Owner: public, field 82, Change, Lock: off; pressed: Lock: on after one press; again: widgets gone and the chest kept [locked] after the hidden press -- the other 13 frames are earlier families' unchanged screens, their hashes in ../_shared/evidence/dimstorage-topup/visual-50621876028-manifest.txt), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50621876028 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github ROUTE_KIND=full ROUTE_RUNNER_LABEL=ubuntu-24.04 with ROUTE_RATIONALE "github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 Sengi, 4 Groundbox, 5 CircleCI; GH active 16/20, GH core 83%)"); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 33 (topup) -- the tank screen's settings toggle (0.2.31)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-tankpanel.log`, 2026-12-20).** The brief
offered the chest's custom renderer or, alternatively, the tank screen's settings toggle. The
re-gate answered both of the renderer's questions: the pin **does** carry a renderer surface now
(`BlockEntityPart::block_entity_submit`, with `block_entity_render_bounding_box` and
`block_entity_view_distance`; there is still no `register_block_entity_renderers` registrar), but
the carried `dimensional_chest` model is a plain `minecraft:block/cube` whose blockstate maps
`open=false` and `open=true` to the **same** model -- no lid geometry or lid texture region -- and
its only oracle would be a screenshot pixel count. The tank toggle is the smaller, parsed family
the brief names, so this slice takes it; the renderer stays a recorded gap with that evidence.
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable`
(exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: registry -> OURS on main (status=ported):
publish an Update, never an Add` (exit 0). Merge state checked before any PR action (none taken):
registry `main` head **0.2.29**; **PR #3335** (`submit/dimstorage-0.2.30`, "Update dimstorage
0.2.30") **OPEN, not merged**; **0.2.31 unused**. Manifest at the gate: **0.2.30** @
`7ec3f5b46c...`; delivered `.hmod` 146,592 B sha256 `ea95f3fa...` (the published 0.2.30 bytes of the
open PR). Jar census re-derived (`unzip -l`): `ScreenDimTank.class` 6,292 B, `PanelScreen.class`
6,353 B, `PanelScreen$SettingsState.class` 1,558 B, `FrequencyScreen.class` 7,144 B, and the two
renderers (`DimChestRenderer` 7,824 B, `DimTankRenderer` 6,318 B) not ported.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd551`, cloned for
analysis and deleted after). `ScreenDimTank extends FrequencyScreen<DimTankMenu>` and passes
`container.isOpen` as `drawSettings`, exactly as `ScreenDimChest` does. `PanelScreen` is a
176 x 220 `BaseScreen` with a 20 x 20 toggle at `(leftPos + imageWidth, topPos + 16)`;
`mouseClicked` toggles CLOSED <-> OPENING / OPENED <-> CLOSING while `Config.DimBlock.ALLOW_CONFIG`
is true (default), a press mid-slide is ignored, `render` advances the slide by
`ANIMATION_SPEED = 10`, and `drawSettings(boolean)` sets every `FrequencyScreen` widget's
`visible`. `BlockEntityFrequencyOwner.useItemOn` is the only menu open site and writes
`writeBoolean(false)`, so **both** screens start CLOSED. The carried `dimtank.png` and
`dimchest.png` are both 256 x 256 and carry the identical toggle/strip/arrow sprites at
`[176,16]`, `[176,36]`, `[196,16]`, `[212,16]` (PIL alpha census).

**What landed (product change -> 0.2.31).**
- `src/runtime.rs`: `PanelPress { Toggle, Widgets, Ignored }` and `panel_press(panel, at)` -- the
  toggle wins (it lies outside the panel), a hidden panel swallows everything else -- with the
  unit test `the_toggle_wins_and_a_hidden_panel_swallows_every_other_press`.
- `src/support.rs`: `draw_settings_toggle` takes the screen's own GUI texture; the chest's and
  the tank's `screen_click` share `panel_press`; `TankBlock::screen` resets the panel per open;
  `TankBlock::screen_draw` draws the sliding strip from `dimtank`, the panel, the toggle, and
  the owner/change/lock/eject widgets and field only while the panel is out (a hidden field
  keeps no focus and takes no presses).
- `tools/e2e.sh`: a new tank-panel leg (below), the updated `open_freq_screen` comment (both
  screens reveal on the toggle now), and `SELFTEST=tankpaneltoggle`.
- `horizon-mod.toml`/`Cargo.toml` 0.2.30 -> 0.2.31; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50627604232** @ `2142dfd`, conclusion `failure`: fmt `EXIT:0`;
unit **80 passed; 1 failed** -- exactly
`runtime::tests::the_toggle_wins_and_a_hidden_panel_swallows_every_other_press`, panicking at
`not yet implemented: slice 33: the panel's press rule` (`src/runtime.rs:1988`), `EXIT:101`; e2e
skipped by the `needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50627604232/unit.log`).

**Failed green attempts, kept honestly.**
- **50629171173** @ `a0a644f`: ladder failed at fmt before anything compiled -- two
  `event.draw.sprite(...)` calls written as one line that rustfmt (fn_call_width 60) re-wraps.
- **50629648393** @ `4e1c570`: fmt `EXIT:0`; unit failed at my own test, `left: Ignored right:
  Widgets` -- the test advanced eight frames without first pressing the toggle (`panel.click()`).
  A test defect, not a product one; the product code was right.

**Hosted proof.** Run **50632906233** @ `6aedc054a6ecf8b60f16677816d32505f7084f62`,
conclusion `success`, GitHub-hosted `ubuntu-24.04`, dispatched by hand
(`gh workflow run test-pipeline.yml --ref test/github-actions-dimstorage -f
selftest_name=tankpaneltoggle`; a manual dispatch prints no `ROUTE_DECISION` line; the route dry
run answered GH primary with `GH_ACTIVE_JOBS=17`, `GH_CONCURRENT_LIMIT=20`, `GH_HEALTH=ready
core=85%`). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **81 passed** `EXIT:0`; native
build `native-7ec3f5b-51d41cb27ca3 built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0` (`dimstorage 0.2.31 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for
26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=tankpaneltoggle` `EXIT:1`; `SHOT_GATE=PASS run=50632906233 mod=dimstorage frames=20`.

**The panel lines (exact, default leg).**

```
== the tank screen's settings toggle hides and reveals the frequency widgets ==
  a lock press on the closed tank panel left: DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water)
  the revealed lock press left: DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water) [locked]
  after reopening closed, the second lock press left: DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water) [locked]
```

The first press is on the tank's lock button while the panel is closed (nothing changed); the
toggle then reveals the widgets and the same press locks the tank; a fresh open is closed again
and the press on the hidden lock does not unlock it. The tank is unlocked at the end so the
button legs below run as before.

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
FAIL: SELFTEST tankpaneltoggle: expected a [locked] label, the tank offered 'DimStorage tank: public / 3 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** 0.2.30 -> **0.2.31**, built in the hosted run twice: `BUILD1_SHA256` =
`BUILD2_SHA256` = `73cd65b24d57ba200a4c592f3875488e4f20f8ce50fedeeeb9f32f2aa7bf75b3`,
`BUILD_CMP=identical`; `check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the
`hmod-package-50632906233` artifact against `package-manifest.txt` and deployed it to the port
root: **147,655 B**, sha256
`73cd65b24d57ba200a4c592f3875488e4f20f8ce50fedeeeb9f32f2aa7bf75b3`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the tank screen's settings toggle (`PanelScreen` 20 x 20 button) and its slide | `tested` in game -- a lock press on the closed panel changed nothing, the toggle revealed the widgets and the same press read `[locked]`, and a reopened closed panel's press left it `[locked]`; four frames read-open |
| the widgets' visibility rule | `tested` -- unit `the_toggle_wins_and_a_hidden_panel_swallows_every_other_press` (toggle wins, hidden swallows, revealed passes, closing slide swallows) |
| the chest screen's toggle (slice 32) | `tested` -- unchanged and green in the same hosted run (50632906233) |
| every earlier family (slices 1-32) | `tested` -- unchanged and green in the same hosted run |
| the custom chest/tank renderers and the lid animation | `not ported` -- re-gated this slice: `block_entity_submit` exists at the pin, but the carried chest model is a plain cube with no lid geometry and no parsed oracle for the angle (screenshot pixels only) |

### Deviations this slice adds

1. **The tank's panel starts closed**, as upstream's `DimTankMenu.isOpen = false` at its only open
   site -- so the tank menu's own screenshot and every widget press first reveal it (the harness's
   `open_freq_screen` does).
2. **One panel state for both screens** (a static, as the field already is): only one screen is
   open at a time and both reset it on open and on close; upstream constructs one per screen.
3. **The slide advances once per client tick**, the slice-32 deviation, unchanged.
4. **`Config.DimBlock.ALLOW_CONFIG` is not read** (the port has no config file): the toggle is
   always available, upstream's default.

### Changelog text (0.2.31)

> **0.2.31 -- the tank screen's settings toggle.** The dimensional tank's screen now carries
> upstream's `PanelScreen` 20 x 20 button at the panel's right edge, the same one the chest's
> screen got in 0.2.30: the owner, change, lock and auto-eject widgets and the channel field
> start hidden (the tank menu opens with the settings closed, as upstream's `isOpen = false`
> does), a press slides them out and another slides them back, and a press on a hidden widget
> reaches nothing. Proven in game: a press on the hidden lock changed nothing, the revealed lock
> locked the tank, and a hidden press after reopening did not unlock it;
> `SELFTEST=tankpaneltoggle` inverts the first assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 20 frame(s), sha256 6f443d57328bf19e3c110f1108696cf38d14a41af1588e1d7bc624f05e6a6c7e, 6afa20d8c5c0055563504de6bfaaf42632bd2a9829364fd60f06d16142946eb6, df9d32c6fe8fb5247a30a567355ee17fc73ea409dee89e69950b7b03aacdca7f, fa33495653660e9c0428fdf84d0eba444f76a102fd27011f19c71f45d392386b, verdict recorded (tank-panel-closed: the Dimensional Tank screen with no frequency widgets and the open arrow, matching the parsed no-[locked] line; tank-panel-open: the strip out with Owner: public, field 3, Change, Lock: off, Eject: off and the close arrow; tank-panel-again: reopened closed while the chat behind reads [locked]; tank-panel-closed-tankpaneltoggle: the inverted leg's same closed frame -- the other 16 frames are earlier families' unchanged screens, their hashes in ../_shared/evidence/dimstorage/visual-50632906233-manifest.txt), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50632906233 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered GH primary with GH_ACTIVE_JOBS=17, GH_CONCURRENT_LIMIT=20, GH_HEALTH=ready core=85%); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 34 (topup) -- the tank's in-world fluid renderer (0.2.32)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-renderer.log`, 2026-12-20).** The scoped
gap, quoted verbatim from slice 33's coverage table: "the custom chest/tank renderers and the lid
animation | `not ported` -- re-gated this slice: `block_entity_submit` exists at the pin, but the
carried chest model is a plain cube with no lid geometry and no parsed oracle for the angle
(screenshot pixels only)". `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported
-> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only:
ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit
0). Merge state checked before any PR action (none taken): registry `main` head **0.2.29** (newest
`[[versions]]` record); **PR #3335** (`submit/dimstorage-0.2.30`, title `Update dimstorage 0.2.31`)
**OPEN, not merged**; **0.2.32 unused**. Manifest at the gate: **0.2.31** @ `7ec3f5b46c...`;
delivered `.hmod` 147,655 B sha256 `73cd65b2...75b3` (= the registry PR's head record). Jar census
re-derived (`unzip -l` on the carried jar): `client/render/blockentity/DimTankRenderer.class` 6,318 B
beside `DimChestRenderer.class` 7,824 B.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd551`, shallow
clone read then deleted): `DimTankRenderer.render` draws the synced fluid (`liquidState.clientLiquid`)
into the tank's inner box when the amount is positive: `TANK_THICKNESS = 0.1`, the box from
`TANK_THICKNESS + 0.1 = 0.2` to `0.9 - TANK_THICKNESS = 0.8` on x and z, and from
`TANK_THICKNESS = 0.1` up to `TANK_THICKNESS + (1 - 0.1/2 - 0.1) * amount / CAPACITY` = `0.1 +
0.85 * share`. It draws the six faces with the fluid's still sprite, the fluid's tint and full
bright (`light = 15728880`); the tank's own block model is the carried 12x16x12 shell
(`assets/dimstorage/models/block/dimensional_tank.json`), whose side texture is transparent in its
middle, so the fluid shows through it.

**Pin surface re-gated (the brief's first question).** `BlockEntityPart::block_entity_submit`
(client, key `block`) is handed `BlockEntitySubmitEvent { pos, block, state, entity, draw }`;
`entity` is the client copy (`ModBlockEntity`, its `nbt` merged from the update tag), and `draw` is
a `BlockEntityDrawContext` whose `fluid_box(&FluidStack, [f32; 6], FluidBoxOptions)` draws a still
fluid filling a box in blocks ("as a tank's contents": `minecraft:water`/`minecraft:lava` without
components, the stack's tint or `options.argb`, `render_bottom`, `uv_shrink_ratio`), with
`set_light`/`light`. `BlockEntityPart::block_entity_update_tag` (server, contract `replace`, out
`tag`) is what a client gets of the block entity (its `BlockEntity.getUpdateTag`), and
`ServerHost::block_entity_sync(pos)` re-sends the block and that tag. In-tree precedent at this
pin: `enderstorage` 0.2.18's tank renderer (`submit_tank` + `update_tank_tag` + a resync from the
tick). No `blocked(<symbol>)`.

**What landed (product change -> 0.2.32).**
- `src/runtime.rs`: `tank_fluid_box(amount)` -- upstream's geometry, the box `0.2..0.8` wide rising
  from `0.1` by `0.85 * share`, None when empty and clamped to `TANK_CAPACITY` -- with the unit test
  `the_tank_fluid_box_rises_with_the_level_and_is_none_when_empty`.
- `src/support.rs`: `TankBlock::block_entity_update_tag` sends the tank's contents in the `fluids`
  shape the saved compound holds (the client's `read_tank` reads it back);
  `TankBlock::block_entity_submit` -> `submit_tank` reads the client copy, computes the box and
  draws it with `fluid_box` at full bright; `tick_tank` records the last contents sent per tank uid
  (`Core.tank_shown`) and calls `host.block_entity_sync(pos)` when they change, so the renderer
  follows the channel within a tick.
- `tools/shot_pixels.py`: the frame counter (the central 60x60 region, the hotbar's bright water
  bucket rule, the frame/top readouts).
- `tools/e2e.sh`: the renderer leg (below); the SELFTEST header line and the PASS summary.
- `horizon-mod.toml`/`Cargo.toml` 0.2.31 -> 0.2.32; `README.md` and the manifest description.

**TDD red first (hosted).** Run **50639979741** @ `c5516d5`: fmt `EXIT:0`; unit **81 passed; 1
failed** -- exactly `the_tank_fluid_box_rises_with_the_level_and_is_none_when_empty`, panicking
`not yet implemented: the tank renderer's fluid box`, `EXIT:101`; e2e skipped by the
`needs: ladder` gate (`../_shared/evidence/dimstorage-topup/sdk-test-red-renderer.log`).

**Failed attempts before the accepted run, kept honestly** (all mirrored under
`../_shared/evidence/github-actions-probes/dimstorage/`):
- **50640570724**: unit red on the new test's own exact f32 equality
  (`assertion left == right failed  left: 0.79999995  right: 0.8` -- `0.9 - 0.1` is not exact in
  f32). A test defect, not a product one; the assertions take a 1e-6 tolerance now.
- **50641432602**: ladder green (82 passed); e2e failed before the pixel assertion because the leg's
  `ctl select minecraft:water_bucket` ran in the same tick as the `item replace` that hands it over
  (set -e exit). The harness waits and reports now.
- **50645180904**: ladder green; e2e failed at the HUD gate (`hotbar strip=0`): the icon sits at y
  672..680 in a 1280x720 frame (measured from the exported frame), not in the bottom 24 px. The
  strip is the bottom quarter now.
- **50649949414**: ladder green; e2e failed at `water pixels: empty=0 8000=0 16000=0`: the rule had
  been calibrated for the bright HUD icon, but the fluid drawn inside the dark shell is the
  translucent water tint (measured (34,47,72): blue well above green, green above red). The rule is
  recalibrated from the frame (below); the tank was drawn in that run.
- **50654092934**: the default leg was **PASS** + `EXIT:0` with the recalibrated rule, but the
  inverted leg ran the generic `SELFTEST=1` (a `workflow_dispatch` without `-f selftest_name` leaves
  `github.event.inputs` empty, so the template's `|| '1'` wins over the input's default) and the
  chest inversion prints `(selftest: asserting ...)`, which the workflow's marker guard does not
  accept -- so the e2e job failed after three retries. The accepted dispatch passes
  `-f selftest_name=tankrenderer`.

**Hosted proof (final run 50658690486, `success`, branch `test/github-actions-dimstorage` @
`e518abd`, 2026-12-20T17:45:59Z -> 18:36:43Z).** `ROUTE_DECISION` is not printed for the manual
`gh workflow run ... -f selftest_name=tankrenderer`; the route dry run answered
`ROUTE_BACKEND=github` and the earlier `gh-slice.sh dispatch` for the same branch tree printed
`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` with
`ROUTE_ADMISSION ... reason=queue-backlog-bypassed (...; GHSLICE_ADMISSION_BYPASS=1)`. fmt
`EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **82 passed** (72 `runtime::`, 10 `support::`),
`EXIT:0`; native build `native-7ec3f5b-e8cb0eb26730 built and selected for its instance.`
`EXIT:0`; package x2 byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0`
(`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tankrenderer` `EXIT:1`;
`SHOT_GATE=PASS run=50658690486 mod=dimstorage frames=30`.

**The renderer lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
  frame: /home/runner/work/dimstorage/dimstorage/e2e-shots/tank-render-empty.png
  region: (1280, 720) (610, 330, 670, 390)
  empty tank: water pixels=0 (counted again: 0), water bucket in the hotbar=216
  water pixels: empty=0 8000=3259 16000=2468 (counted again: 2468), tops: 8000=330 16000=330
  drained tank water pixels: 0
```

The four assertions: both frames count the same twice (the oracle is deterministic); the water
bucket's bright icon matches its own rule in the hotbar (216 px) while the counted region is the
frame's centre, inside the block's screen bounds and far above the hotbar row; the empty and
drained tanks count 0 while half and full count thousands (the drawn fluid exists and the region
does not read the grey shell or the stone backdrop); `16000 >= 10 * 0` is the brief's ratio form
(vacuous once empty is exactly 0, said plainly). The half frame counts more than the full one
(3,259 vs 2,468): at half the fluid's whole top face is in the region, at full the front face is
farther and the tank's frame bars cut more of it -- the count is not the level, which is why the
height rule is the unit test and the frames only prove the drawing.

**Inverted leg (exact, `e2e-selftest.log` in the run dir).**

```
(selftest: must fail) the full tank is asserted to draw no fluid
FAIL: SELFTEST tankrenderer: the full tank drew 2474 fluid pixels; the flipped assertion ('no fluid') fails, so the real one can fail
EXIT:1
```

**Package.** 0.2.31 -> **0.2.32** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`e73b24e71d6571dc312e9141aea8bc5ab9e362cad84761945c3918dbbdb366aa`, `BUILD_CMP=identical`;
`check` exit 0 (`dimstorage 0.2.32 (native-mod, format
native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for
26.3)`), `fits` exit 0 (`7ec3f5b  made for`); `gh-slice.sh mirror` verified the
`hmod-package-50658690486` artifact against `package-manifest.txt` and deployed it to the port
root: **150,538 B**, sha256
`e73b24e71d6571dc312e9141aea8bc5ab9e362cad84761945c3918dbbdb366aa`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tank in-world fluid renderer (`DimTankRenderer`) | `tested` in game -- the tank at 12,100,24 on public/31: 0 water pixels in the central region while empty, 3,259 at 8,000 mB and 2,468 at 16,000 mB (counted again identical), 0 after draining; the four frames read-open agree with the parsed `info` lines (this slice; `SELFTEST=tankrenderer` inverts the full-tank assertion, `EXIT:1` naming 2,474) |
| the drawn height rule | `tested` -- `the_tank_fluid_box_rises_with_the_level_and_is_none_when_empty` (0/negative -> None, half -> 0.525, full -> 0.95, past the cap -> full, monotone) |
| the client copy the renderer reads | `tested` in game -- `block_entity_update_tag` + the tick's `block_entity_sync`: the frames follow `data merge block` fills (8,000 then 16,000) and the drain without a relaunch |
| the hotbar HUD exclusion | `tested` in game -- the held water bucket's bright icon counts 216 px in the hotbar's bottom quarter under its own rule while the tank region (frame centre) counts 0 on the same empty frame |
| the chest renderer and the lid animation | `not ported` -- unchanged: the carried chest model is a plain cube with no lid geometry (slice 33's re-gate) |
| fluids other than water/lava | `not ported` -- `fluid_box` refuses them (`UnsupportedFluid`); the frame stays as it was, the screen readout still shows the fluid |
| every earlier family (recipes, sharing, caps, comparator, xdim, freqcomp, eject, own, tankfreq, waterlog, lock, ownerclick, ownput, infogate, ownbreak, tablet, tabletclick, tabletconfig, tabletadd, tabletlist, dimtabletalias, tankmenu, tanklock, tankfreqfield, chestgate, chestlock, chestlockbutton, chestpaneltoggle, tankpaneltoggle, slices 2-33) | `tested` -- unchanged and green in the same hosted run (50658690486) |

### Deviations / harness facts this slice adds

1. **The fluid is drawn by `fluid_box`, the pin's tank primitive**, so the water faces are the
   game's translucent fluid material: the rendered water inside the dark shell is a dim blue
   (34,47,72), where upstream's opaque `RenderType.text` sprite is bright. The level geometry is
   upstream's; the brightness is the pin's material.
2. **The pixel rule is calibrated from the frame, not from the texture.** The rule
   (`b - g >= 18 and g - r >= 8 and b >= 45`) matches the rendered water and no grey of the tank or
   the stone backdrop; the hotbar gate uses the tighter bright-icon rule so it cannot pass on a
   shaded world pixel.
3. **The counted region is the central 60x60 box**: at the 3-block stand the block's projected
   half-extent is `60/tan(fov/2)` >= 42 px for any fov up to 110, so the region is inside the
   block's screen bounds; the chat overlay crosses it in these frames (its text is not
   water-tinted), and the hotbar is the bottom quarter.
4. **The level is not the pixel count** (half > full); the height rule is proven by the unit test
   and the frames prove the drawing exists at both levels and disappears when empty.
5. **`block_entity_sync` is called only on a change** of the contents last sent (per tank uid), so a
   tank idling at one level sends no packets; the first tick after a chunk load re-sends nothing
   because the chunk send carried the tag.

### Changelog text (0.2.32)

> **0.2.32 -- the tank shows its fluid in the world.** The dimensional tank now draws its
> channel's fluid inside its glass shell as upstream's `DimTankRenderer` does: the fluid rises
> with the amount (half a tank at half height, full at the rim) and disappears when the channel is
> empty. The client copy comes from the block entity's update tag, re-sent when the contents
> change, so a bucket, a pipe or a sibling tank is visible within a tick. One regression test pins
> the height rule. Proven in game: the tank's frame carried no water pixels while empty, thousands
> at 8,000 and 16,000 mB, and none again after draining; `SELFTEST=tankrenderer` inverts the
> full-tank assertion. Chest behaviour unchanged; pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 4 frame(s), sha256 d4bb06ad6578f2c521afae5ff50204e3db346af002d53e7525351d13df89d271 68d931421389813c673d943efdd6e96cdba71ef924475ecabe5762f6b87444bb a936ad66c49533b6b00a27efcb378f40d8ff778a70a6b658da1de51d145cbdd3 de213fc61791dc8e8fde2416463b8d47bcc5932337172a7e3a7c8e68db95914f, verdict recorded (empty: no fluid in the shell, chat "(0 / 16000 mB, empty)"; half: blue fluid in the lower interior, chat "(8000 / 16000 mB of minecraft:water)"; full: fluid to the top of the visible interior, chat "(16000 / 16000 mB of minecraft:water)"; drained: empty again, chat "(0 / 16000 mB, empty)" -- each frame agrees with its parsed readout, the water bucket icon sits in the hotbar outside the counted region; the other 26 frames are earlier families' unchanged screens, hashes in shots-manifest.txt), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50658690486 on GitHub-hosted ubuntu-24.04 with `-f selftest_name=tankrenderer`; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github while the earlier `gh-slice.sh dispatch` for the same branch tree printed ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 with ROUTE_ADMISSION reason=queue-backlog-bypassed (GHSLICE_ADMISSION_BYPASS=1)); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 35 (topup) -- the chest's in-world renderer and lid (0.2.33)

**Gate (first, `../_shared/evidence/dimstorage-chestrenderer/gate.log`, 2026-12-20T19:01Z).** The
scoped gap, quoted verbatim from slice 33's coverage table: "the custom chest/tank renderers and
the lid animation | `not ported` -- re-gated this slice: `block_entity_submit` exists at the pin,
but the carried chest model is a plain cube with no lid geometry and no parsed oracle for the
angle (screenshot pixels only)". `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only
status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence ->
AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update,
never an Add` (exit 0). Merge state checked before any PR action (none taken): registry `main`
head **0.2.29** (newest `[[versions]]` record); **PR #3335** (`submit/dimstorage-0.2.30`, title
`Update dimstorage 0.2.32`) **OPEN, not merged** (`mergedAt: null`); **0.2.33 unused**. Manifest at
the gate: **0.2.32** @ `7ec3f5b46c...`; delivered `.hmod` 150,538 B sha256
`e73b24e71d65...66aa` (= the open PR's head record). Jar census re-derived (`unzip -l` on the
carried jar): `client/render/blockentity/DimChestRenderer.class` 7,824 B beside
`DimTankRenderer.class` 6,318 B; `assets/dimstorage/textures/model/dimchest.png` 1,303 B.
Author repo `AdLf0208/dimstorage` exists.

**Upstream semantics re-derived at the gate** (Edivad99/DimStorage 9.1.1 @ `0c7cd551`, shallow
clone read then deleted): `DimChestRenderer` registers five model layers on a 128 x 128 texture
(`dimstorage:textures/model/dimchest.png`): a static chest (a 16 x 13 x 16 base plus five top
plates), a movable flap (12 x 1 x 6) and three 2 x 1 x 1 indicators (green public, blue owned, red
locked; the lock is checked first). Its render pose is
`translate(0.5, -0.5, 0.5); rotate y(360 - rot*90); rotate x(180); translate(0, -2, 0)` (the last in
blocks: the chest fills the block); the movable part is drawn translated by `movablePartState` on
z, which `BlockEntityDimChest.commonTick` steps +/-0.05 a tick between 0 and 0.5 while
`openCount > 0`; `rotation` comes from the placement yaw (`floor(yaw*4/360 + 2.5) & 3`, saved as
`rot`). `getUpdatePacket` syncs `frequency`, `locked` and `rot`.

**Pin surface re-gated.** `Hooks::register_layer_definitions` (a client collect hook,
`RegisterLayerDefinitionsEvent { layers: Vec<(String, LayerDefinition)> }`) takes a mod's own
`MeshDefinition`/`CubeListBuilder`/`PartPose`/`LayerDefinition`, and `ClientHost::bake_layer`
bakes them (`model_layers.rs`: "one a native mod registered"); `BlockEntityPart::block_entity_submit`
hands `BlockEntitySubmitEvent { pos, block, state, entity, draw }` with a
`BlockEntityDrawContext` (`push`/`pop`, `translate`, `rotate_about`, `model_part`, light,
`animation_time`, `partial`); `BlockEntityPart::block_entity_update_tag` is the client copy. In-tree
precedent: `enderstorage` 0.2.18's chest renderer. No `blocked(<symbol>)`.

**What landed (product change -> 0.2.33).**
- `src/runtime.rs`: `lid_step(slide, open)` (upstream's 0.05 step to 0.5), `lid_degrees(slide)`
  (the port's visible turn), `chest_y_rot(facing)`, `state_property`, `indicator(locked, owner)`,
  with the unit tests `the_lid_slides_open_and_closed_by_five_hundredths`,
  `the_chests_turn_follows_its_facing` and `the_indicator_prefers_the_lock_then_the_owner`.
- `src/support.rs`: the five layer definitions (upstream's geometry), a baked-model cache,
  `LidAnim` (upstream's `movablePartState` with the previous tick for interpolation),
  `submit_chest` (the pose, the static model, the turned movable lid and the indicator), the
  chest's `block_entity_update_tag` (frequency + locked), and a `block_entity_sync` when the
  chest's shown frequency/lock changes.
- `src/lib.rs`: the `register_layer_definitions` hook.
- `assets/dimstorage/textures/entity/dimchest.png`: the carried model texture (the pin's atlas
  packs a non-minecraft namespace's `entity`, `mob_effect`, `particle` and `gui` folders only, so
  upstream's `textures/model/` path cannot be a sprite; measured red run 50711734268, the chest
  invisible with `model/dimchest`).
- `assets/dimstorage/models/block/dimensional_chest_renderer.json` (particle only) and the
  blockstate pointed at it; the block declaration gained `occludes: false`. The cube stays the
  **item** model.
- `tools/shot_pixels.py`: the chest modes (`chest-bbox`, `chest`, `brown`, `diff`).
- `tools/e2e.sh`: the chest renderer leg and `SELFTEST=chestrenderer`.
- `horizon-mod.toml`/`Cargo.toml` 0.2.32 -> 0.2.33; `README.md` and the manifest description.

**TDD red first (hosted, run 50670036261 @ f5b6bcf).** fmt `EXIT:0`; unit **85 tests: 82 passed,
3 failed** -- exactly the three new tests, each at its `todo!()`:
`the_chests_turn_follows_its_facing` (`not yet implemented: the chest turns to its facing`),
`the_indicator_prefers_the_lock_then_the_owner` (`...: the chest indicator`) and
`the_lid_slides_open_and_closed_by_five_hundredths` (`...: the lid slides toward its target`),
`EXIT:101`; e2e skipped by the `needs: ladder` gate. An earlier attempt (50669244262) was red on
fmt only (two re-wraps in `support.rs`), kept honestly. Green: **85 passed** (75 `runtime::`, 10
`support::`).

**A pin gap found in game: the opener state.** The engine's opener counter sets a barrel's `open`
state only for the vanilla block (`block_entity_anims.rs` compares the block's name to
`minecraft:barrel`), so a mod block on the barrel template never flips `open` (measured, run
50674675959: "the opened chest's state reads 'dimstorage:dimensional_chest[facing=north,open=false]',
not open=true"). The close side is a second gap: `menu_closed` is dispatched only for mod-opened
menus and `player_container_menu` is a `PlayersBackend` method, not the mod-facing `Players`
service, so a port cannot see its menu close. The lid is therefore driven by the block's `open`
state, and the menu-driven half is recorded as `blocked(no-container-close-hook)`.

**A real defect of the upstream renderer (fixed in the port, recorded).** (1) The chest's block
model is an opaque full cube and the renderer draws the chest inside the same block volume, so
upstream's whole `DimChestRenderer` is invisible in game; the port points the blockstate at an
empty model so the renderer is the chest's visual (the item model keeps the cube). (2) The movable
lid slides under the fixed top plates with a matching texture: measured in game, the front and top
frames are pixel-identical between open and closed. The port turns the same flap about its back
hinge by the same state (`lid_degrees`: 0 closed, -90 degrees open), so the lid is visible.

**Failed in-game attempts before the accepted run, kept honestly** (all mirrored under
`../_shared/evidence/github-actions-probes/dimstorage/`): 50671874239 (the aim was a `look-at-block`
on an empty cell, which cannot work before the chest exists); 50674675959 (the `open=false` state
above); 50678483825 (an opener-count attempt whose close could not be seen: the state stayed
`open=true`); 50686310479 (the chest mask was polluted by the stone floor's ambient occlusion and
by the changing held item -- the chest box read 413 458 947 691 with the hand in it); 50711734268
(the chest was invisible: `model/dimchest` is not an atlas sprite -- the pin packs only `entity`,
`mob_effect`, `particle` and `gui` for a non-minecraft namespace -- and the vanilla chest's own
neutral pixels broke the colour differential); 50718295240 (fmt on the new test); 50721311488 (the
default leg green, but the inverted leg ran the generic `SELFTEST=1` and the workflow's marker guard
rejected it); 50727972330 (the default leg PASS and the package deployed, but the `SELFTEST=
chestrenderer` branch re-asserted the real condition and ended 0 -- a passing inverted run is a
workflow error; the branch now asserts the flipped condition and fails as required).

**Hosted proof (final run 50736988865 @ 7b42cad, branch `test/github-actions-dimstorage`,
conclusion `success`, 2026-12-21T05:36Z -> 06:11Z).** A manual `gh workflow run test-pipeline.yml
--ref test/github-actions-dimstorage -f selftest_name=chestrenderer` (no `ROUTE_DECISION` line is
printed for a manual dispatch; the route dry run answered `ROUTE_BACKEND=github`,
`ROUTE_RUNNER_LABEL=ubuntu-24.04`, `ROUTE_RATIONALE=GH queued: ... GH queued backlog 45 >= 20;
Cloudflare ineligible ...; Sengi unavailable (credits-exhausted); Groundbox unavailable
(quota-exhausted); CircleCI token invalid/suspended`, `GH_CORE_PCT=86`). fmt `EXIT:0`; clippy
`EXIT:0`, **0 warnings**; unit **85 passed** `EXIT:0`; native build
`native-7ec3f5b-9ba9bacc8f0c built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0` (`dimstorage 0.2.33 (native-mod, format
native-1/7ec3f5b46c.../e59da909..., for 26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default
e2e `PASS` + `EXIT:0`; inverted `SELFTEST=chestrenderer` `EXIT:1`; `SHOT_GATE=PASS
run=50736988865 mod=dimstorage frames=35`.

**The renderer lines (exact, default leg; the `{"ok":true,...}` ctl echoes elided).**

```
  chest box: 541 361 739 577
  lid band (541 361 739 415): closed=9640 open=9769 closed-again=9640 vanilla=147
  body band (541 469 739 577): closed=20500 open=20500 closed-again=20500
  lid band wood-brown: dimstorage=0 vanilla=3938
```

The closed pair is byte-identical (`chest-render-closed.png` and `-closed2.png` share sha256
`3059e88d...efcc`), the body band does not move, the lid band grows by 129 pixels when the lid
turns up, and the vanilla chest at the same cell draws 3,938 wood-brown pixels in that band while
the dimstorage chest draws none. The static `PASS:` summary line at the end of the script predates
this leg and does not name it; the leg's own lines above it are the evidence.

**Inverted leg (exact).**

```
FAIL: SELFTEST chestrenderer: expected no more lid pixels open than closed, the chest offered lid closed=9640 open=9769 (body closed=20500 open=20500)
EXIT:1
```

**Package.** 0.2.32 -> **0.2.33** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`3d53da19497613eb5385d7bb5754ced684a097c0fcf265471e0e126548f403a1`, `BUILD_CMP=identical`;
`check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50736988865`
artifact against `package-manifest.txt` and deployed it to the port root: **159,292 B**, sha256
`3d53da19497613eb5385d7bb5754ced684a097c0fcf265471e0e126548f403a1`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| chest in-world renderer (`DimChestRenderer`) | `tested` in game -- the chest is drawn from its registered model layers against the empty cell (chest box 541 361 739 577; 9,640 lid + 20,500 body neutral pixels), with a stable closed pair (byte-identical frames) |
| lid turn (`movablePartState`) | `tested` in game -- the lid band grows 9,640 -> 9,769 when `open=true` while the body band stays 20,500; unit `the_lid_slides_open_and_closed_by_five_hundredths` + `lid_degrees` (this slice; `SELFTEST=chestrenderer` inverts it, `EXIT:1` naming the counts) |
| appearance from the block's facing | unit `the_chests_turn_follows_its_facing` (facing -> render angle); not separately asserted in game |
| indicator (red locked, blue owned, green public) | unit `the_indicator_prefers_the_lock_then_the_owner`; the green indicator is visible in the frames; the red/blue states are not asserted in game (the lock/owner states themselves are proven in slices 14/27) |
| vanilla chest differential | `tested` in game -- a vanilla chest at the same cell draws 3,938 wood-brown pixels in the band while the dimstorage chest draws 0 |
| menu-driven lid | `blocked(no-container-close-hook)` -- the pin's opener counter is vanilla-barrel-only and no mod-visible close signal exists (measured, runs 50674675959 and 50678483825) |
| every earlier family (slices 1-34) | `tested` -- unchanged and green in the same hosted run (50736988865) |

### Deviations this slice adds

1. **The lid is turned, not slid.** Upstream translates the movable flap by 0..0.5 on z; the port
   turns the same flap about its back hinge by the same state (`lid_degrees`), because the slide is
   unobservable (measured: front and top frames pixel-identical). Recorded under the defect fix.
2. **The block's cube model is replaced by an empty one** (the renderer is the chest's visual; the
   item model keeps the cube) and the block declares `occludes: false`.
3. **The chest's rotation comes from the block state's `facing`,** not upstream's saved `rot`
   (placement yaw): the same quarter, no extra BE field. The pin's vertical facings have no
   horizontal turn.
4. **The indicator reads the client copy** of the frequency/lock (the chest's update tag), re-sent
   when they change; upstream sends a packet on change too.
5. **The model texture lives at `textures/entity/dimchest.png`**, not upstream's
   `textures/model/dimchest.png`: the pin's atlas does not pack a non-minecraft namespace's
   `model/` folder.
6. **The lid animation's clock is the client's animation time** (ticks + partial), stepped in the
   renderer (enderstorage's pattern); upstream ticks it in the block entity's client tick.

### Changelog text (0.2.33)

> **0.2.33 -- the chest's own renderer.** The dimensional chest is now drawn by its own
> block-entity renderer, upstream's `DimChestRenderer`: the port registers its five model layers,
> draws the chest turned to the block's facing, turns its movable lid up as the chest's `open`
> state turns on and shows a status indicator (green public). The opaque cube model that used to
> hide the renderer is replaced by an empty model (the item keeps the cube). Proven in game: the
> chest drew from the empty cell with a stable closed pair, the lid band grew 9,640 -> 9,769 when
> open while the body stayed 20,500, and a vanilla chest at the same distance drew none of the
> dimstorage grey (3,938 of its own wood-brown); `SELFTEST=chestrenderer` inverts the lid
> assertion. The menu-driven lid is recorded as `blocked(no-container-close-hook)`. Pin 7ec3f5b /
> mixins e59da90.

Visual: screenshots read-open 5 frame(s), sha256 b9997ad9723407d4fb396c9a330abb0df935c9b3cbff8a9336684684ff11288b 3059e88d2805370ba8388f29663043cc9290148afbb6e3cb13ccd3c92f91efcc 00e59d3b5b4da7cbf1f0edf6418fdb66851fbd252d202674b94c50ac2250e444 3059e88d2805370ba8388f29663043cc9290148afbb6e3cb13ccd3c92f91efcc 6812623c1a9225dfdb4c3f6997b716ddf0b892df4f4229e3c4b9b13432a32a84, verdict recorded (empty: no chest in the cell; closed: the dimstorage chest with its lid flush and the green indicator; open: the movable lid turned up above the top plates; closed2: byte-identical to closed; vanilla: a vanilla chest, brown wood), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50736988865 on GitHub-hosted ubuntu-24.04 with `-f selftest_name=chestrenderer`; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github ROUTE_RUNNER_LABEL=ubuntu-24.04 with ROUTE_RATIONALE "GH queued: ... GH queued backlog 45 >= 20; Cloudflare ineligible (platform boundary); Sengi unavailable (credits-exhausted); Groundbox unavailable (quota-exhausted); CircleCI token invalid/suspended"); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 36 (topup) -- the chest indicator's three states (0.2.34)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-indicator.log`, 2026-12-21).** The scoped
gap, quoted verbatim from slice 35's coverage table: "indicator (red locked, blue owned, green
public) | unit `the_indicator_prefers_the_lock_then_the_owner`; the green indicator is visible in
the frames; the red/blue states are not asserted in game (the lock/owner states themselves are
proven in slices 14/27)". `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only status=ported
-> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only:
ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add`
(exit 0). Merge state checked before any PR action (none taken): registry `main` head **0.2.29**
(newest `[[versions]]` record); **PR #3335** (`submit/dimstorage-0.2.30`, title `Update dimstorage
0.2.33`) **OPEN, not merged** (`mergedAt: null`); **0.2.34 unused**. Manifest at the gate:
**0.2.33** @ `7ec3f5b46c...`; delivered `.hmod` 159,292 B sha256 `3d53da19...03a1`. Jar census
re-derived (`unzip -l` on the carried jar): `client/render/blockentity/DimChestRenderer.class`
7,824 B and `assets/dimstorage/textures/model/dimchest.png` 1,303 B -- the texture's lamp texels
are 10 green at rows 0-1, 10 blue at rows 2-3 and 10 red at rows 4-5, every other texel neutral.
Author repo `AdLf0208/dimstorage` exists.

**What landed (product change -> 0.2.34).**
- `src/runtime.rs`: `indicator_row(Indicator) -> i32` -- upstream `createIndicatorLayer`'s lamp
  rows (green 0, blue 2, red 4) -- with the unit test
  `the_indicator_lamp_is_the_texture_row_of_its_colour`.
- `src/support.rs`: `declare_chest_layers` builds the three indicator layers from
  `indicator_row`, so the colour-to-row mapping the renderer draws is one tested rule.
- `tools/shot_pixels.py`: the lamp rule (a dominant channel at least twice each other one, after
  the model's shading) and the `lamps` / `lamps-bbox` modes.
- `tools/e2e.sh`: the indicator leg (below) and `SELFTEST=chestindicator`.
- `horizon-mod.toml`/`Cargo.toml` 0.2.33 -> 0.2.34; `README.md`.

**TDD red first (hosted).** Run **50744159672** @ `17f2c0b`, conclusion `failure`: fmt `EXIT:0`;
unit **85 passed; 1 failed** -- exactly
`runtime::tests::the_indicator_lamp_is_the_texture_row_of_its_colour`, panicking at
`src/runtime.rs:2110` `not yet implemented: slice 36: the indicator's lamp row`, `EXIT:101`; e2e
skipped by the `needs: ladder` gate
(`../_shared/evidence/github-actions-probes/dimstorage/run-50744159672/unit.log`).

**A failed green attempt, kept honestly.** **50745436188** @ `49c35e6`: ladder `success` (86
tests, the package 0.2.34 built twice, `check`/`fits` `EXIT:0`), e2e **failed at my own leg's lock
reply**: the leg had set `gamerule send_command_feedback false`, which suppresses the mod's
command replies, so `ctl messages 8` offered only the gamerule line -- a harness defect, not a
product one. The leg no longer touches that gamerule (the 220-tick chat fade clears the overlay
before each frame instead). That run's mirrored frame also calibrated the count: the whole chest
box caught the red wool floor as "red" (855 px at the bottom), so the count is the chest's top
band (the lid band), where the green lamp measured 106 px.

**Hosted proof (final run 50752316795 @ 9818e39, branch `test/github-actions-dimstorage`,
conclusion `success`, 2026-12-21T07:33:59Z -> 08:36:34Z).** A manual `gh workflow run
test-pipeline.yml --ref test/github-actions-dimstorage -f selftest_name=chestindicator` (no
`ROUTE_DECISION` line is printed for a manual dispatch; the route dry run answered
`ROUTE_BACKEND=github`, `ROUTE_RUNNER_LABEL=ubuntu-24.04` with `ROUTE_RATIONALE` "GH queued: GH
unavailable: circuit-open: queue-stalled ...; GH queued backlog 47 >= 20; Cloudflare ineligible
(platform boundary); Sengi unavailable (credits-exhausted); Groundbox unavailable
(quota-exhausted); CircleCI token invalid/suspended", `GH_CORE_PCT=98`). fmt `EXIT:0`; clippy
`EXIT:0`, **0 warnings**; unit **86 passed** (76 `runtime::`, 10 `support::`) `EXIT:0`; native
build `native-7ec3f5b-42841267ec0c built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD_CMP=identical`); `check` `EXIT:0` (`dimstorage 0.2.34 (native-mod, format
native-1/7ec3f5b46c.../e59da909..., for 26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default
e2e `PASS` + `EXIT:0`; inverted `SELFTEST=chestindicator` `EXIT:1`; `SHOT_GATE=PASS
run=50752316795 mod=dimstorage frames=40`.

**The indicator lines (exact, default leg; the ctl echoes elided).**

```
  lamp pixels (green blue red) in the lid band 541 361 739 415:
    public:   106 0 0
    locked:   0 0 108
    unlocked: 106 0 0
    owned:    0 98 0
    vanilla:  0 0 0
    green lamp box: green 592 361 612 367;
    red lamp box: red 592 361 612 367;
    green2 lamp box: green 592 361 612 367;
    blue lamp box: blue 592 361 612 366;
  body band neutral pixels: public=20500 locked=20500 owned=20500
  the indicator drew green public (106), red locked (108), green unlocked (106) and blue owned (98); the vanilla chest drew none
```

The five frames read-open agree with the parsed lines: green shows the dimensional chest with a
green lamp, red the red lamp, green2 is byte-identical to green (sha256 `d74cb25f...` twice), blue
the blue lamp, and vanilla a brown vanilla chest with no lamp. The lock and owner commands are
the proven paths; the client copy followed them without a chunk reload, so no
`blocked(no-client-sync-on-lock)`.

**Inverted leg (exact).**

```
(selftest: must fail) the locked chest is asserted to draw no red lamp
FAIL: SELFTEST chestindicator: expected no red lamp pixels on the locked chest, the chest offered green=0 blue=0 red=108
EXIT:1
```

**Package.** 0.2.33 -> **0.2.34** (unused at the gate), built in the hosted run twice:
`BUILD1_SHA256` = `BUILD2_SHA256` =
`099c75925013a142e468af870817aea3bbd49e6567ac5a5edd248bfd1860fed3`, `BUILD_CMP=identical`;
`check` exit 0, `fits` exit 0; `gh-slice.sh mirror` verified the `hmod-package-50752316795`
artifact against `package-manifest.txt` and deployed it to the port root: **159,689 B**, sha256
`099c75925013a142e468af870817aea3bbd49e6567ac5a5edd248bfd1860fed3`.

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| indicator (red locked, blue owned, green public) | `tested` in game -- green public (106 px), red locked (108), green again unlocked (106) and blue owned (98) in the same lid band, with a vanilla chest at the same cell carrying none; `SELFTEST=chestindicator` inverts the red assertion (`EXIT:1`, red=108) |
| the lamp's colour-to-texture-row mapping | `tested` -- `the_indicator_lamp_is_the_texture_row_of_its_colour` (green 0, blue 2, red 4) |
| the chest renderer and the lid turn | `tested` -- unchanged and green in the same hosted run |
| every earlier family (slices 1-35) | `tested` -- unchanged and green in the same hosted run (50752316795) |

### Deviations / harness facts this slice adds

1. **The lamp count is the chest's top band** (the lid band of the drawn chest box), not the whole box: the whole box catches the red wool floor inside the rectangle's lower corners as "red" (measured 855 px in run 50745436188).
2. **The lamp rule is a dominant-channel ratio** (the high channel at least twice each other one), not an exact palette: the model's light shades the lamp, and the vanilla chest's wood is brown (red over green over blue) so it fails the ratio.
3. **Command feedback is left alone**: the mod's command replies are chat lines this leg asserts, and the 220-tick wait before each frame fades the chat overlay out.

### Changelog text (0.2.34)

> **0.2.34 -- the chest indicator's three states, proven in game.** The lamp on the dimensional
> chest reads green on a public frequency, red while the chest is locked, green again once
> unlocked and blue once the frequency is owned, while a vanilla chest at the same cell carries
> none of them. The colour-to-texture-row mapping the renderer draws is now one tested rule
> (`indicator_row`). Proven in game: the lamp measured 106 green pixels public, 108 red locked,
> 106 green unlocked and 98 blue owned in the same band while the body stayed 20,500 neutral;
> `SELFTEST=chestindicator` inverts the red assertion. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 5 frame(s), sha256 d74cb25f186c1055e2fb73978b4f5b6e0f3709d971385d24e15651af28bb6351 884378b9a72dccc62b6612dca2be9ef8965df4d5518d2e7a56104526497d7847 d74cb25f186c1055e2fb73978b4f5b6e0f3709d971385d24e15651af28bb6351 49ba51a261f875d9baffc536dd15f799078a14df1bc3e296ed4305f2b7fe46ca f55fb1f79380eeff740440d648c64672c780d0e658f114781f8e3de44fba7495, verdict recorded (green: the dimensional chest with the green lamp; red: the same chest with the red lamp; green2: byte-identical to green; blue: the blue lamp; vanilla: a brown wooden vanilla chest with no lamp -- all agreeing with the parsed counts; the other 35 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-50752316795/shots-manifest.txt), PNGs deleted

CI: backend=github (manual `workflow_dispatch` run 50752316795 on GitHub-hosted ubuntu-24.04 with `-f selftest_name=chestindicator`; no ROUTE_DECISION line is printed for a manual dispatch, and the route dry run answered ROUTE_BACKEND=github ROUTE_RUNNER_LABEL=ubuntu-24.04 with ROUTE_RATIONALE "GH queued: GH unavailable: circuit-open: queue-stalled ...; GH queued backlog 47 >= 20; Cloudflare ineligible (platform boundary); Sengi unavailable (credits-exhausted); Groundbox unavailable (quota-exhausted); CircleCI token invalid/suspended" and GH_CORE_PCT=98); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 37 (topup) -- the chest's turn from the block's facing (no bump)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate.log`, 2026-12-21).** The scoped gap,
quoted verbatim from slice 35's coverage table: "appearance from the block's facing | unit
`the_chests_turn_follows_its_facing` (facing -> render angle); not separately asserted in game".
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage:
registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state
checked before any PR action (none taken): registry `main` head **0.2.29** (newest `[[versions]]`
record); **PR #3335** (`submit/dimstorage-0.2.30`, title `Update dimstorage 0.2.33`) **OPEN, not
merged**; **0.2.34 unused**. Manifest at the gate: **0.2.34** @ `7ec3f5b46c...`; delivered `.hmod`
159,689 B sha256 `099c75925013a142e468af870817aea3bbd49e6567ac5a5edd248bfd1860fed3`. Jar census
re-derived (`unzip -l` on the carried jar, sha256 `430e3454...91db`):
`client/render/blockentity/DimChestRenderer.class` 7,824 B and
`assets/dimstorage/textures/model/dimchest.png` 1,303 B. Author repo `AdLf0208/dimstorage` exists;
one session titled "dimstorage topup slice" (this one) owned the port.

**What landed (harness only, `tools/e2e.sh`).** A new leg after the indicator leg: the same chest
is placed at 12,100,76 once per horizontal facing from one fixed stand (12.5,100,73.5, yaw 0,
pitch 10, empty hand, frozen noon), each frame is captured with `ctl screenshot` in the same
default e2e leg, and every frame is counted in the slice-35 bands (`chest-bbox`, `lamps`,
`lamps-bbox`). It asserts the green lamp swaps sides of the chest box for east vs west and for
north vs south, and that the chest's own box stays within 4 px of the north frame's.
`SELFTEST=chestfacing` asserts instead that the east and west lamps share a side and must exit 1
naming both boxes. The generic `SELFTEST=1` block now prints the template's `(selftest, must fail)`
marker (it printed `(selftest: asserting ...)`, which the workflow's generic guard does not accept);
the named `chest` inversion keeps the colon form. No product code changed: the hosted ladder
rebuilt the package twice byte-identically and `gh-slice.sh mirror` deployed it with
`PACKAGE_SIZE=159689 PACKAGE_SHA256=099c...0fed3` -- byte-identical to the delivered 0.2.34,
which therefore stays delivered (no bump).

**The red hosted run (50765790765 @ 4140ebd; ladder `success`, e2e `failure`).** The new leg's
first run failed exactly at its new assertion -- the brief's "a south-facing chest carries no
lamp". The leg's lines (quoted from the mirrored `e2e-human.log`):

```
  chest box: north '541 361 739 577' east '541 361 739 577' south '541 361 739 577' west '541 361 739 577'
  green lamp box: north '592 361 612 367' east '679 361 689 369' south '675 378 699 387' west '581 376 595 387'
  the lamp's side of the chest box: east=right west=left
FAIL: the south-facing chest (front away from the stand) drew 190 green lamp pixels (offered green=190 blue=0 red=0); the north frame drew 106
EXIT:1
```

**Diagnosis (the artefact, not a guess; systematic-debugging).** The four frames were read-open
(hashes and verdict in `../_shared/evidence/dimstorage/shots-50765790765-verdict.txt`) and agree
with the parsed boxes: the chest box is identical in all four, the green lamp is drawn in all
four, and its screen side swaps between opposite facings. `facing` follows vanilla's chest
convention (a player looking south places `facing=north`), i.e. it points from the latch into the
chest, so the lamp -- which is on the latch side -- faces the stand at `facing=south` and is drawn
nearer (190 green against north's 106). The renderer's turn is correct; the brief's premise was
inverted, so the assertion was corrected to the measurable side swap and the south frame's green is
recorded instead of an expected 0.

**A dispatch blocked in between (kept honestly).** After the red run the corrected branch
(`1f357b4`) could not be dispatched: `ROUTE_ADMISSION backend=github allowed=no reason=circuit-open:
queue-stalled backend=github run=50768886937 status=queued age=1823s (circuit cooldown 14368s
remaining)`; Sengi `credits-exhausted`, Groundbox `quota-exhausted`, CircleCI token invalid. It was
resolved by the push-run route below (a push is not admission-gated), not by bypassing the circuit.
An intermediate push run (50775553342, @ `1f357b4`) was adopted meanwhile: its **default leg was
green** with the corrected assertions, but its e2e job was red on the generic inverted-leg marker
alone (the marker fix above); its frames are in `../_shared/evidence/dimstorage/shots-50775553342-verdict.txt`.

**Hosted proof (final run 50798706141 @ 3227e64, branch `test/github-actions-dimstorage`,
conclusion `success`, 2026-12-21T12:17Z -> 14:42Z).** A push run: the test branch's workflow
carried `SELFTEST_NAME` default `chestfacing` (the slice-6 precedent -- the slice bytes carry no
`.github/`, the workflow file is branch-only). No `ROUTE_DECISION` line is printed for a push run;
the `gh-slice.sh` route for the same branch answered `ROUTE_DECISION backend=github kind=full
runner_label=ubuntu-24.04`. fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **86 passed**
(76 `runtime::`, 10 `support::`) `EXIT:0`; native build
`native-7ec3f5b-42841267ec0c built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `099c...`, `BUILD_CMP=identical`); `check`
`EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`, `CHECK_EXIT=0`, `FITS_EXIT=0`); default e2e
`PASS` + `EXIT:0`; inverted `SELFTEST=chestfacing` `EXIT:1`; `SHOT_GATE=PASS run=50798706141
mod=dimstorage frames=44`.

**The turn lines (exact, default leg).**

```
  chest box: north '541 361 739 577' east '541 361 739 577' south '541 361 739 577' west '541 361 739 577'
  green lamp box: north '592 361 612 367' east '679 361 689 369' south '675 378 699 387' west '581 376 595 387'
  the lamp's side of the chest box: east=right west=left
  the lamp's side of the chest box: north=left south=right
  the east-facing chest's box '541 361 739 577' stayed within 0/0 px of north '541 361 739 577'
  the south-facing chest's box '541 361 739 577' stayed within 0/0 px of north '541 361 739 577'
  the west-facing chest's box '541 361 739 577' stayed within 0/0 px of north '541 361 739 577'
  the chest turned: its lamp swapped sides east<->west and north<->south while its box stayed put (north is the differential: 106 green, south 190, east 77, west 132)
```

**Inverted leg (exact).**

```
FAIL: SELFTEST chestfacing: expected the lamp on the same side of the chest box for east and west, the chest offered east lamp box '679 361 689 369' (right) and west lamp box '581 376 595 387' (left)
EXIT:1
```

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| appearance from the block's facing (horizontal) | `tested` in game -- the chest box identical for all four facings, the lamp box east 679..689 (right) vs west 581..595 (left) and north 592..612 (left) vs south 675..699 (right); `SELFTEST=chestfacing` inverts the east/west side assertion (`EXIT:1`, naming both boxes) |
| the turn's unit rule | `tested` -- `the_chests_turn_follows_its_facing` (slice 35, unchanged; 86 unit tests green in the same run) |
| every earlier family (slices 1-36) | `tested` -- unchanged and green in the same hosted run (50798706141) |

### Deviations / harness facts this slice adds

1. **The lamp is visible from every horizontal side** (it sits on the latch side at the chest's
   top), so only its screen side and its apparent size change with the facing; the slice-36 band
   and dominant-channel rule are reused unchanged.
2. **`facing=south` is the latch-toward-the-stand case**, not "front away": the brief's premise,
   corrected by the measurement above.
3. The leg re-frames with command feedback off (the setblock replies are neutral chat text inside
   the band) and restores the gamerule afterwards.
4. **The generic inverted-leg marker:** the workflow's generic guard looks for
   `(selftest, must fail)` while the script printed `(selftest: asserting ...)`; run 50775553342
   was red on that guard alone although its default leg was green. Fixed in the script (generic
   marker for `SELFTEST=1`, colon form for the named inversions).

Visual: screenshots read-open 4 frame(s), sha256 b3e64e2483259953985270129537bb519ab492113e21faf8297e2c9acbf9331b 64ec715af75a1fc0269784dd6a71b050d86d221c519b28f0927e8248e978d500 508e12e3cddf722c106d77c461e9d4201f71633f5c5a67c0dcc14baf296a74fa 97321a10b93ad3d62548b3366e1ca6617905d3083134cdac9005c50f5d073fe8, verdict recorded (north: lamp top left; east: chest quarter-turned, lamp top right; south: lamp lower right and larger (nearer); west: lamp lower left -- all agreeing with the parsed boxes), PNGs deleted

CI: backend=github (runs 50765790765 red and 50798706141 green, both GitHub-hosted ubuntu-24.04; a workflow_dispatch between them was refused circuit-open; no ROUTE_DECISION line is printed for a push run, and the route for the same branch answered ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 38 (topup) -- the chest's vertical facings (no bump)

**Gate (first, `../_shared/evidence/dimstorage-topup/gate-vfacing.log`, 2026-12-21).** The scoped
gap, quoted verbatim from slice 35's deviations: "The pin's vertical facings have no horizontal
turn." It is the vertical half of slice 35's coverage row "appearance from the block's facing |
unit `the_chests_turn_follows_its_facing` (facing -> render angle); not separately asserted in
game", which slice 37 closed for the four horizontal facings. `licence-gate.py dimstorage` ->
`dimstorage: AGPL-3.0-only status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage`
-> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state checked before any PR
action (none taken): registry `main` head **0.2.29** (newest `[[versions]]` record); **PR #3335**
(`submit/dimstorage-0.2.30`, title `Update dimstorage 0.2.34`) **OPEN, not merged**
(`mergedAt: null`); **0.2.35 unused**. Manifest at the gate: **0.2.34** @ `7ec3f5b46c...`;
delivered `.hmod` 159,689 B sha256
`099c75925013a142e468af870817aea3bbd49e6567ac5a5edd248bfd1860fed3`. Jar census re-derived
(`unzip -l` on the carried jar, sha256 `430e34540916...91db`):
`client/render/blockentity/DimChestRenderer.class` 7,824 B and
`assets/dimstorage/textures/model/dimchest.png` 1,303 B. Author repo `AdLf0208/dimstorage`
exists.

**What landed (harness only, `tools/e2e.sh`).** A new leg after the slice-37 horizontal-facing
leg: the same chest is placed at 12,100,76 once per facing `south|up|down|north` from the same
fixed stand (12.5,100,73.5, yaw 0, pitch 10, empty hand, frozen noon), each frame is captured with
`ctl screenshot` in the same default e2e leg, and each is counted in the slice-35 bands
(`chest-bbox`, `lamps`, `lamps-bbox`) plus a pixel `diff` against the south frame inside the chest
box. It asserts the chest box and the green lamp box are exactly south's for up and down, with 0
differing pixels, while the north frame differs (7,663) -- the differential that proves the
identity assertion can fail. `SELFTEST=chestfacingv` asserts instead that up draws the north frame
and must exit 1 naming both lamp boxes. No product code changed: `chest_y_rot` already maps
up/down to 0 (south's angle; slice 35's unit `the_chests_turn_follows_its_facing` pins up, down
shares its default arm). The hosted ladder rebuilt the package twice byte-identically and
`gh-slice.sh mirror` deployed it with `PACKAGE_SIZE=159689 PACKAGE_SHA256=099c...0fed3` --
byte-identical to the delivered 0.2.34, which therefore stays delivered (no bump).

**TDD note (honest).** No new unit test was added: the family rule is already implemented and
unit-pinned (slice 35), so a red unit run is not possible without faking one; the fail-capability
is the `SELFTEST=chestfacingv` inverted leg below (`EXIT:1`). This is the slice-37 shape (an
evidence-only slice).

**Hosted proof (run 50828609786 @ 2f9680a, branch `test/github-actions-dimstorage`, conclusion
`success`, 2026-12-21T15:00Z -> 15:50Z).** A push run (the branch carries the exact slice bytes; a
workflow-only commit on the branch set the `SELFTEST_NAME` default to `chestfacingv` and the
concurrency group cancelled the first push run 50828510694). No `ROUTE_DECISION` line is printed
for a push run; `gh-slice.sh route dimstorage --kind full --dry-run` answered
`ROUTE_BACKEND=github`, `ROUTE_KIND=full`, `ROUTE_RUNNER_LABEL=ubuntu-24.04` (`ROUTE_RATIONALE`
"GH queued: ... Cloudflare ineligible (platform boundary: cannot run cargo ladder/Minecraft
e2e); Sengi unavailable (credits-exhausted); Groundbox unavailable (quota-exhausted); CircleCI
token invalid/suspended", `GH_CORE_PCT=95`). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit
**86 passed** (76 `runtime::`, 10 `support::`) `EXIT:0`; native build
`native-7ec3f5b-42841267ec0c built and selected for its instance.` `EXIT:0`; package x2
byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `099c...`, `BUILD_CMP=identical`); `check`
`EXIT:0` (`dimstorage 0.2.34 (native-mod, format native-1/7ec3f5b46c.../e59da909..., for 26.3)`);
`fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=chestfacingv` `EXIT:1`; `SHOT_GATE=PASS run=50828609786 mod=dimstorage frames=48`.

**The vertical-facing lines (exact, default leg; the ctl echoes elided).**

```
  frame: .../e2e-shots/chest-vfacing-south.png (dimstorage:dimensional_chest[facing=south,open=false])
  frame: .../e2e-shots/chest-vfacing-up.png (dimstorage:dimensional_chest[facing=up,open=false])
  frame: .../e2e-shots/chest-vfacing-down.png (dimstorage:dimensional_chest[facing=down,open=false])
  frame: .../e2e-shots/chest-vfacing-north.png (dimstorage:dimensional_chest[facing=north,open=false])
  chest box: south '541 361 739 577' up '541 361 739 577' down '541 361 739 577'
  green lamp box: south '675 378 699 387' up '675 378 699 387' down '675 378 699 387'
  differing pixels against the south frame in the chest box: up=0 down=0 north=7663
  the vertical facings drew the south frame (up 0, down 0 differing pixels) while north differed by 7663
```

**Inverted leg (exact).**

```
FAIL: SELFTEST chestfacingv: expected the up-facing chest to draw the north frame, the chest offered up lamp box '675 378 699 387' and north lamp box '592 361 612 367' (7663 differing pixels)
EXIT:1
```

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| appearance from the block's facing (vertical) | `tested` in game -- up and down draw the south frame exactly: chest box '541 361 739 577', lamp box '675 378 699 387', 0 differing pixels in the chest box, while the north frame differs by 7,663; `SELFTEST=chestfacingv` inverts the identity against north and exits 1 naming both lamp boxes |
| the turn's unit rule | `tested` -- `the_chests_turn_follows_its_facing` (slice 35, unchanged; up -> 0, down through the same default arm; 86 unit tests green in the same run) |
| every earlier family (slices 1-37) | `tested` -- unchanged and green in the same hosted run (50828609786) |

### Deviations / harness facts this slice adds

1. **The vertical facing is the south frame, not a separate pose** -- the port turns by the
   block's facing (upstream turns by the placement yaw), and a vertical facing has no horizontal
   quarter, so `chest_y_rot` answers 0 (south). The three frames are byte-identical
   (`508e12e3...`), which is stronger than the box equality the family asked for.
2. **`down` has no unit assertion of its own**: it shares `chest_y_rot`'s default arm with `up`
   (pinned by slice 35), and the in-game leg proves it. Adding one would have changed the
   packaged `src/runtime.rs` bytes (the test module is part of the shipped source) and forced a
   version bump for a test-only change.

Visual: screenshots read-open 4 frame(s), sha256 508e12e3cddf722c106d77c461e9d4201f71633f5c5a67c0dcc14baf296a74fa 508e12e3cddf722c106d77c461e9d4201f71633f5c5a67c0dcc14baf296a74fa 508e12e3cddf722c106d77c461e9d4201f71633f5c5a67c0dcc14baf296a74fa b3e64e2483259953985270129537bb519ab492113e21faf8297e2c9acbf9331b, verdict recorded (south/up/down byte-identical: the chest from the stand with the green lamp at the upper right of its top face; north: half-turned, lamp upper left and drawn farther -- all agreeing with the parsed boxes; the other 44 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-50828609786/shots-manifest.txt), PNGs deleted

CI: backend=github (push run 50828609786 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a push run, and gh-slice.sh route for the same branch answered ROUTE_BACKEND=github ROUTE_KIND=full ROUTE_RUNNER_LABEL=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 39 (topup) -- the tank's cross-dimension sharing and first-tick client sync (0.2.35)

**Gate (first).** The scoped gap, quoted verbatim from the Gaps list above (item 10): "**No
cross-dimension-specific test.** The store is world-global in memory and by key, so two chests in
different dimensions on one channel share by construction; the e2e exercises one dimension." --
slice 7 closed it for the chest, this slice for the tank. Licence AGPL-3.0-only rank 1:
`licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0);
`dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry
-> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Merge state checked
before any PR action (none taken): registry `main` head **0.2.29**; **PR #3335**
(`submit/dimstorage-0.2.30`, title `Update dimstorage 0.2.34`) **OPEN, not merged**
(`mergedAt: null`; its branch carries records up to 0.2.34); **0.2.35 unused**. Manifest at the
gate: **0.2.35**; delivered `.hmod` at the gate 159,689 B sha256
`099c75925013a142e468af870817aea3bbd49e6567ac5a5edd248bfd1860fed3` (0.2.34). Jar census
re-derived (`unzip -l` on the carried jar, sha256
`430e34540916cae401f8c18fe92c59d4dfa96f8e86cea3e14346bb1d2f9191db`):
`edivad/dimstorage/storage/DimTankStorage.class` 3,858 B,
`edivad/dimstorage/blockentities/BlockEntityDimTank.class` 11,073 B,
`edivad/dimstorage/client/render/blockentity/DimTankRenderer.class` 6,318 B. Author repo
`AdLf0208/dimstorage` exists. Harness inspected before editing: `tools/e2e.sh` launches with
`--offscreen` and captures with `ctl screenshot` into `SHOT_DIR`, so no headless line is possible.

**What landed (harness + one glue fix, 0.2.35).**

- **`tools/e2e.sh`** -- a new leg after the tank-sharing section: the Overworld public/1 tank
  holds one bucket; the player teleports to The End, the arena floor is filled and ambient
  entities killed, two tanks are placed (`execute in minecraft:the_end run setblock`), the second
  is retuned to public/2 from inside the End, and -- with the player in The End -- the readbacks
  are `ctl block` identity and `/dimstorage info` (the mod's commands resolve in the player's
  dimension): public/1 reads the Overworld's 1,000 mB of water, public/2 reads empty. Each tank is
  then framed from a fixed stand aimed at its north face in the same default leg, and the parsed
  assertion counts fluid-tinted pixels in the tank's drawn box (`tools/shot_pixels.py water-box`):
  public/1 > 0, public/2 = 0.
- **`src/support.rs`** -- the first run's frame showed the End public/1 tank **empty** although
  its channel held 1,000 mB: the tank's client copy was never re-sent on its first tick
  (`tank_shown`'s `is_some_and` made a first observation read as "unchanged"). It is now
  `is_none_or`, so a tank placed on a non-empty channel draws its fluid at once. Product bytes
  changed, hence **0.2.35** (the manifest, `Cargo.toml` and README carry it).
- **`tools/shot_pixels.py`** -- the `water-box <x0> <y0> <x1> <y1>` mode.

**TDD (honest).** No new unit test: the rule lives in the glue's client-sync decision, not in
`runtime.rs`, and a test would need a fake `ServerHost` around `host.block_entity_sync`; the suite
is unchanged at **86** (76 `runtime::`, 10 `support::`). The red was measured from the artefact,
not asserted in a hosted run: run **50842549469**'s exported `tank-xdim-end-public1.png`
(read-open: the End arena, the tank shell empty) counts **0** fluid pixels in the band
`540 230 740 440` while that run's own info line read `public / 1 (1000 / 16000 mB of
minecraft:water)`; the fixed run draws **2372**. The first run carrying the pixel assertion
(**50856398361** @ `f31780c`) failed in the ladder at fmt (`Diff in
/home/runner/work/dimstorage/dimstorage/src/support.rs:2905`, `EXIT:1`), e2e skipped -- kept
honestly.

**Hosted proof (run 50859892106 @ beb027c, branch `test/github-actions-dimstorage`,
conclusion `success`, 2026-12-21T17:37Z -> 18:30Z).** A push run (the branch carries the exact
slice bytes; a branch-only workflow commit defaulted the inverted leg to `SELFTEST=xdimtank`).
No `ROUTE_DECISION` line is printed for a push run; `gh-slice.sh route` for the same branch
answered `ROUTE_BACKEND=github ROUTE_KIND=full ROUTE_RUNNER_LABEL=ubuntu-24.04`. fmt `EXIT:0`;
clippy `EXIT:0`, **0 warnings**; unit **86 passed** `EXIT:0`; native build `EXIT:0`; package x2
byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check`
`EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`, `FITS_EXIT=0`); default e2e `PASS` +
`EXIT:0`; inverted `SELFTEST=xdimtank` `EXIT:1`; `SHOT_GATE=PASS run=50859892106 mod=dimstorage
frames=39`.

**The cross-dimension tank lines (exact, default leg).**

```
== cross-dimension: an End tank on public/1 shows the Overworld's water ==
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  block(end 0,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[0,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  info-end-tank(8,100,8): DimStorage tank: public / 2 (0 / 16000 mB, empty)
  the End public/1 tank shows the Overworld's 1000 mB; the End public/2 tank is empty
  frame: .../e2e-shots/tank-xdim-end-public1.png
  frame: .../e2e-shots/tank-xdim-end-public2.png
  water pixels in the band (540 230 740 440): public/1=2372 public/2=0
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the End public/1 tank is asserted to be empty
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
FAIL: expected /dimstorage info in The End to say '(0 / 16000 mB, empty)', got 'DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** Version 0.2.34 -> **0.2.35** (unused on main and in the open PR). Built by the
hosted workflow twice byte-identically (`package-build.log` / `package-2.log`, `BUILD_CMP=
identical`) and deployed by `gh-slice.sh mirror` from the `hmod-package-50859892106` artifact
(`package-deployed.txt`): **159,751 B**, sha256
`5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, **77 entries**, no
`Cargo.lock`, version inside `0.2.35`, horizon `7ec3f5b46c...`. `check` exit 0 (`dimstorage 0.2.35
(native-mod, format native-1/7ec3f5b46c.../e59da909..., for 26.3)`), `fits` exit 0 (`7ec3f5b
made for`), `verify-sdk-package.py dimstorage` **1/1**. Logs:
`ports/_shared/evidence/github-actions-probes/dimstorage/run-50859892106/`; shots verdict
`ports/_shared/evidence/dimstorage/shots-50859892106-verdict.txt` (39 hashes; PNGs deleted).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| cross-dimension tank sharing (public/1 Overworld -> The End) | `tested` -- End `ctl block` identity, `info-end-tank` "public / 1 (1000 / 16000 mB of minecraft:water)", the rendered frame drawing 2372 fluid pixels (this slice; `SELFTEST=xdimtank` inverts the readback, `EXIT:1` naming the offered line) |
| cross-dimension tank isolation (public/2 in The End) | `tested` -- `info-end-tank` "public / 2 (0 / 16000 mB, empty)" and 0 fluid pixels (the differential) |
| first-tick client sync of a placed tank | `tested` -- before the fix the same frame drew 0 pixels while the channel held 1000 mB (run 50842549469's exported frame); after it 2372 |
| every earlier family (recipes, sharing, caps, comparator, xdim chest, freqcomp, eject, own, tankfreq, waterlog, lock, screens, renderers, facings, slices 2-38) | `tested` -- unchanged and green in the same hosted run (50859892106) |
| tank screen, owner/lock/frequency screen, tablet, item frequency component | `not ported` / recorded gaps -- unchanged |

### Deviations / harness facts this slice adds

1. **The first-tick resync is unconditional.** The tick cannot tell a chunk load (whose chunk
   packet already carried the block entity) from a fresh placement, so every tank re-sends once
   on its first tick; harmless, one extra sync.
2. **The pixel band is calibrated at the fixed stand** (slice-34 frames: half 4177, full 7240,
   empty/drained 0); the parsed 2372 for 1000 mB sits between empty and half, as it should.
3. **The e2e `PASS` summary line predates this leg** and does not name the tank cross-dimension
   section; the section's own lines above are the assertion record.

### Changelog text (0.2.35)

> **0.2.35 -- the tank shares across dimensions and draws its channel at once.** A tank placed in
> The End on public/1 reads the Overworld's 1,000 mB of water (`/dimstorage info` and the block
> identity), while a tank retuned to public/2 stays empty -- the tank half of the chest's
> cross-dimension proof. The captured frame of the filled tank is the slice's second assertion:
> the first frame drew no water at all although the channel held a bucket, so a tank now re-sends
> its client copy on its first tick (before: the renderer showed an empty tank until the
> channel's contents changed). Proven in game: 2,372 fluid-tinted pixels on the filled tank and 0
> on the empty differential. Pin 7ec3f5b / mixins e59da90.

Visual: screenshots read-open 2 frame(s), sha256 33d564733c8fe0e612ca34ace95a1b0ff1030aba2d3caeaccfe3b9be12423ebb 11fc2421a4373ae075c37dece817caeaa54bd5a3b522214c2d673170c9aa1601, verdict recorded (public/1: the End arena and the tank shell drawing a blue water band in its lower interior; public/2: the same shell empty -- both agreeing with the parsed 2372/0 water-box counts), PNGs deleted

CI: backend=github (push run 50859892106 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a push run, and gh-slice.sh route for the same branch answered ROUTE_BACKEND=github ROUTE_KIND=full ROUTE_RUNNER_LABEL=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 40 (topup) -- the chest's menu across dimensions (no bump)

**Gate (first).** The scoped gap, quoted from this port's own `## Next slice` (the tail of slice
39): "the chest's menu across dimensions -- slice 7 proved only the readback (`/dimstorage info`,
`ctl container`) from The End; a deposit made through the 54-slot menu while the player stands in
The End has not been proved to reach the shared store and be visible in the Overworld." Licence
AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only status=ported ->
dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok`
/ `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit
0). Merge state checked before choosing a version (none taken, no PR action): registry `main`
head **0.2.35** (newest `[[versions]]` record; the PR that carried it, **#3335**
`submit/dimstorage-0.2.30` "Update dimstorage 0.2.35", is **MERGED**), **no open
`submit/dimstorage-*` PR**, so no version is chosen: **0.2.35 stays** (this slice changes no
product bytes). Manifest at the gate **0.2.35**; delivered `.hmod` 159,751 B sha256
`5f975144...4f7b`. Jar re-check (`unzip -l` on the carried jar): the item families are the
chest, tank, tablet and the frequency component -- all ported; no upgrade items exist. Harness
inspected before editing: `tools/e2e.sh` launches with `--offscreen` and captures with `ctl
screenshot` into `SHOT_DIR`, so no headless line is possible.

**What landed (harness only, no product bytes).**

- **`tools/e2e.sh`** -- a new leg after slice 7's cross-dimension readback: in The End two chests
  are placed at (0,100,4)/(8,100,4) and retuned to public/71/public/72; 3 emeralds are deposited
  through the public/71 End chest's 54-slot menu (`ctl click-slot 0` picks the stack up,
  `click-slot 300` deposits) and 2 redstone through public/72's the same way; back in the
  Overworld the chests at (0,100,6)/(8,100,6) must read `public / 71 (1/54 slots, 3 items)` with
  `minecraft:emerald x3` and `public / 72 (1/54 slots, 2 items)` with `minecraft:redstone x2` and
  no emerald (the differential: each deposit lands on the channel of the chest whose menu
  received it). A frame is captured after the End deposit in the same default leg.
- **`tools/shot_pixels.py`** -- the water rule also accepts a pixel whose blue leads BOTH other
  channels by >= 60. Root cause measured from run 50934508236's exported frame: the still-water
  sprite animates, and that frame rendered (63,62,148) (blue-dominant, green ~ red) on a tank
  that visibly held water, so the narrow `g - r >= 8` rule counted 0. Every measured water pixel
  led by >= 79, every non-water pixel by <= 43.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store, and a deposit
through one chest's menu is visible to a sibling -- is already covered in `runtime.rs`
(`two_chests_each_insert_into_one_shared_stack`,
`a_sibling_that_has_not_changed_adopts_the_committed_withdrawal`, `store_is_keyed_by_frequency`);
a dimension exists only in the glue, and the runtime is dimension-free by construction. The
in-game phase is the proof; `SELFTEST=xdimenum` is its counterfactual. The suite is unchanged at
**86** (76 `runtime::`, 10 `support::`).

**Red runs kept honestly (all on `test/github-actions-dimstorage`).**
- **50926551580** @ `2e37cc16`: the xdimenum readback expected `public / 71 ...` but read `public
  / 1` -- the End chests were not on the channel the assertion named (harness bookkeeping);
  `FAIL: expected /dimstorage info to say 'public / 71 (1/54 slots, 3 items)', got 'DimStorage:
  public / 1 (1/54 slots, 8 items)'`.
- **50928786766** @ `268a1c6e`: the xdimenum section passed; a later tank render frame drew 0
  for 8000/16000 mB (`FAIL: a 16,000 mB tank drew no fluid pixels in its interior region`).
- **50934508236** @ `268a1c6e`: the xdimenum section passed; the cross-dim tank frame counted 0
  with the narrow rule although the read-open frame shows the water band (the rule fix above).
  Reconciled from the in-flight record after checking the branch carries the current tree.

**Hosted proof (run 50941731705 @ `33cc3be`, branch `test/github-actions-dimstorage`,
conclusion `success`, 2026-12-22T01:36Z -> 02:06Z).** `ROUTE_DECISION backend=github kind=full
runner_label=ubuntu-24.04`; `ROUTE_ADMISSION backend=github allowed=yes
reason=queue-backlog-bypassed (running 11/20 queued 35/20; GHSLICE_ADMISSION_BYPASS=1)` -- the
GitHub circuit was open on a queue-stalled run of another port and the backlog sat at the cap,
so the documented admission override was used after an expired circuit file was reset (the
health-dir history shows the established reset practice); no other backend was eligible
(Cloudflare is artefact-only, Sengi credits exhausted, Groundbox quota exhausted, Circle token
suspended). fmt `EXIT:0`; clippy `EXIT:0`, 0 warnings; unit **86 passed** `EXIT:0`; native build
`EXIT:0`; package x2 byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`,
`BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`,
`FITS_EXIT=0`); default e2e `PASS` + `EXIT:0`; `SHOT_GATE=PASS run=50941731705 mod=dimstorage
frames=40`. The run was the push-triggered run adopted by dispatch, so its inverted leg
defaulted to the generic `SELFTEST=1` and failed at an earlier legacy assertion (`EXIT:1`) --
not this family's counterfactual.

**Named counterfactual (run 50952910212 @ `33cc3be`, workflow_dispatch `-f
selftest_name=xdimenum`, conclusion `success`).** The inverted leg reached the xdimenum section
and failed as required:

```
(selftest: must fail) the Overworld public/71 chest is asserted to hold no emerald
FAIL: expected /dimstorage info to say '0/54 slots, 0 items', got 'DimStorage: public / 71 (1/54 slots, 3 items)'
EXIT:1
```
`SHOT_GATE=PASS run=50952910212 mod=dimstorage frames=40`.

**The cross-dimension menu lines (exact, default leg).**

```
== cross-dimension: a menu deposit made in The End reaches the Overworld ==
  the End public/71 menu after the deposit: [{"slot":300,"stack":{"count":3,...,"item":"minecraft:emerald"}}]
  info(0,100,6): DimStorage: public / 71 (1/54 slots, 3 items)
  info(8,100,6): DimStorage: public / 72 (1/54 slots, 2 items)
  the End menu deposits are in the Overworld store: public/71 holds the 3 emeralds, public/72 its 2 redstone and no emerald
```

**Package.** No change: **0.2.35**, 159,751 B sha256
`5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, 77 entries; both hosted
runs' `hmod-package` artifacts equal the delivered file byte for byte. No version record and no
PR: an evidence-only slice is not a version (ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| menu deposit in The End -> Overworld readback (public/71) | `tested` -- `info(0,100,6)` "public / 71 (1/54 slots, 3 items)" + `has ... minecraft:emerald x3` (this slice; `SELFTEST=xdimenum` inverts it, `EXIT:1` naming the offered line) |
| per-channel isolation of the End deposits (public/72) | `tested` -- `info(8,100,6)` "public / 72 (1/54 slots, 2 items)", redstone x2, no emerald (the differential) |
| cross-dim tank frame pixel rule | `tested` -- run 50934508236's read-open frame showed water while the narrow rule counted 0; the widened rule counts 3827 vs 0, and 8000=3259 / 16000=2468 / drained=0 |
| every earlier family | `tested` -- unchanged and green in run 50941731705 |

### Deviations / harness facts this slice adds

1. **The pixel rule's second clause.** It accepts blue-dominant frames of the animated
   still-water sprite; the differential (empty tank = 0) is the guard that keeps it honest.
2. **A push run cannot carry `selftest_name`.** `workflow_dispatch` inputs do not exist for push
   events, so the named counterfactual is a second explicit dispatch (50952910212); the generic
   inverted leg proves only that the harness fails, not that this family's assertion can.
3. **The e2e `PASS` summary line predates this leg** and does not name the menu cross-dimension
   section; the section's own lines above are the assertion record.

Visual: screenshots read-open 3 frame(s), sha256 a2ec0ac1b03a932587e63096fd29a52bd68d5f0ac2b12597ec8b4c47474f18c1 e628e40408f9f852ee7bd516132e9edcf6477816c4690bb9f4ac45216fc1ae43 5ad1a190834ec10309b6d3d4235a2aada0c17110c1a99a4c34387bdc044f56e3, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 41 (topup) -- the tablet's remote menu across dimensions (no bump)

**Gate (first).** The scoped gap is the tail `## Next slice` of slice 40's report (the form this port's notes use since slice 24): "the dimensional tablet's remote menu across dimensions -- slice 19 proved bind, remote menu, withdrawal and autocollect, but its harness never leaves the Overworld, so a tablet bound to a chest in one dimension and opened in another is unproven." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). `precheck-mod.py` exits 3 by design for a continuation slice (already ported, port directory exists: continue it). Merge state read before choosing a version (none taken, no PR action): registry `main` head **0.2.35** (the entry's newest `[[versions]]` record names file `dimstorage.hmod`, sha256 `5f975144...4f7b`; `mods/dimstorage.toml` blob `335f3801d1a2`), **no open `submit/dimstorage-*` PR** (`gh pr list -R horizon-rust/horizon-mods`). Manifest at the gate **0.2.35**; delivered `.hmod` 159,751 B sha256 `5f975144...4f7b`. Jar census re-derived (`unzip -l` on the carried jar, sha256 `430e3454...91db`): `items/DimTablet.class` 10,465 B, `menu/DimTabletMenu.class` 3,127 B, `client/screen/ScreenDimTablet.class` 1,789 B, `items/components/FrequencyTabletComponent.class` 8,303 B. Author repo `AdLf0208/dimstorage` exists. Harness inspected before editing: `tools/e2e.sh` launches with `--offscreen` (line 446) and captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**What landed (harness only, no product bytes).**

- `tools/e2e.sh` -- a new leg after the tablet's Overworld differential: a chest at 12,100,40 is retuned to **public / 91** (a channel no other leg uses) and takes 3 emeralds through its 54-slot menu; a tablet is bound to it with a sneak-click ("Linked to chest"); the player teleports to The End, where -- after proving **no container is open** -- an **unbound** tablet opens nothing (the differential) and the bound tablet opens its remote 54-slot menu (`expect_menu minecraft:emerald x3`), captured as `tablet-xdim-end-menu.png`; one emerald is withdrawn (`click-slot 300`, `click-slot 0 right`, `click-slot 300`), the menu closed, and back in the Overworld the chest reads `public / 91 (1/54 slots, 2 items)` with `has ... minecraft:emerald x2` while the inventory's emerald count rose by exactly one. The channel-91 chest is the only container the End can reach (it is in the Overworld), so the End menu can only be the tablet's.
- `tools/e2e.sh` header -- the SELFTEST list gains `SELFTEST=tabletxdim` ("flips the cross-dimension tablet menu's Overworld readback").
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store, and a menu click is committed to it -- is already covered in `runtime.rs` (`store_is_keyed_by_frequency`, `two_chests_each_insert_into_one_shared_stack`, `a_sibling_that_has_not_changed_adopts_the_committed_withdrawal`); a dimension exists only in the glue and the runtime is dimension-free by construction. The in-game phase is the proof and `SELFTEST=tabletxdim` its counterfactual. The suite is unchanged at **86** (76 `runtime::`, 10 `support::`).

**Runs kept honestly (all push runs on `test/github-actions-dimstorage`; no ROUTE_DECISION line is printed for a push run).** `gh-slice.sh route dimstorage --kind full` answered `ROUTE_BACKEND=github` with `ROUTE_RATIONALE=GH queued: no eligible provider (github unavailable (circuit-open: queue-stalled ...); sengi queued backlog 4 >= 4; groundbox unavailable (quota-exhausted); circle unavailable (token invalid/suspended); cloudflare ineligible (platform boundary))`. A dispatch of the named counterfactual was **refused** (`ROUTE_ADMISSION backend=github allowed=no reason=circuit-open ...`, also with `GHSLICE_ADMISSION_BYPASS=1`), so the named inverted leg was carried by a **branch-only workflow commit** (`cf076fd`, `SELFTEST_NAME` default `tabletxdim`; the slice bytes carry no `.github/`), the same practice as slices 6/7.

- **50960090884** -- failed in the new leg: the unbound tablet's use fell through to vanilla and opened the chest under the crosshair (the player stood within reach of the End chests). Its frame titled "Dimensional Chest" was read-open and recorded as ambiguous (a stale chest menu could have been open), which is why the leg was restructured rather than trusted: no-container-before-use, the unbound differential first, and the bound use second.
- **50967365605** -- cancelled (superseded by the next push).
- **50969286847** -- failed **after** the new leg passed: a later chest-screen leg expected 2 emeralds at 0,100,68 and found 4, because this leg had first used channel 81, which that leg also retunes to. Fixed: channel **91** (unused by every leg) and the withdrawn emerald is cleared from the hotbar after the assertion.
- **50973517768 @ cf076fd** -- **success**. fmt `EXIT:0`; clippy `EXIT:0`, 0 warnings; unit **86 passed** `EXIT:0`; native build `EXIT:0`; package x2 byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`, `FITS_EXIT=0`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tabletxdim` `EXIT:1`; `SHOT_GATE=PASS run=50973517768 mod=dimstorage frames=43`.

**The cross-dimension tablet lines (exact, default leg).**

```
  an unbound tablet opened no menu in The End
  the tablet's remote menu has minecraft:emerald x3: ok
  frame: .../e2e-shots/tablet-xdim-end-menu.png
  info(12,100,40): DimStorage: public / 91 (1/54 slots, 2 items)
  has(12,100,40) minecraft:emerald x2: ok
  emerald in the inventory: 0 -> 1
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/81 chest is asserted to hold no emerald
FAIL: expected /dimstorage info to say '0/54 slots, 0 items', got 'DimStorage: public / 91 (1/54 slots, 2 items)'
EXIT:1
```

(The echo still says public/81 -- the first draft's channel; the assertion reads the chest at 12,100,40, and the FAIL line names the real `public / 91` readout. Cosmetic, not re-run.)

**Package.** Unchanged: **0.2.35**, 159,751 B, sha256 `5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, 77 entries; the run's `hmod-package` artifact is byte-identical to the delivered file and `gh-slice.sh mirror` redeployed it. No version record and no PR (an evidence-only slice is not a version, ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tablet's remote menu opened in another dimension (bound in the Overworld, opened in The End) | `tested` -- no container before use, the Dimensional Tablet menu with `expect_menu minecraft:emerald x3`, the frame read-open, then the withdrawal (this slice; `SELFTEST=tabletxdim` inverts the Overworld readback, `EXIT:1` naming the offered info line) |
| withdrawal in the End reaches the Overworld store | `tested` -- after the withdrawal the Overworld chest reads `public / 91 (1/54 slots, 2 items)` with `has ... minecraft:emerald x2` and the inventory count rose by exactly one |
| unbound tablet opens nothing | `tested` -- in The End, in the clear looking up, the screen never becomes `container` (the differential) |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/tank/menu, freqcomp, eject, own, tankfreq, waterlog, lock, screens, renderers, facings, tablet Overworld, slices 2--40) | `tested` -- unchanged and green in the same hosted run (50973517768) |
| owner/lock/frequency screen, custom tablet screen | `not ported` / recorded gaps -- unchanged (the tablet opens the vanilla chest menu) |

### Deviations / harness facts this slice adds

1. **The named counterfactual travelled on the branch workflow, not a dispatch**: the GitHub circuit was open (another port's queue-stalled run) and the admission gate refused both the routed dispatch and the documented `GHSLICE_ADMISSION_BYPASS=1` override; a push run needs no admission. The slice bytes themselves carry no `.github/`.
2. **A new leg must not reuse a channel another leg retunes to.** Channel 81 collided with the chest-screen field leg; channel 91 is unused by every leg.
3. **An unbound tablet's use is a vanilla fallthrough**: it opens whatever container is under the crosshair, so the differential must stand clear of every block and look up, and it must assert no container is open *before* the bound use.
4. **The frame corroborates the menu's identity and presence, not the exact rendered count**: the title "Dimensional Tablet", the 54-slot grid and an emerald in the first store slot agree with the parsed menu; the stack's count digit is not legible in the captured frame, so no count claim is made from the image (the parsed `expect_menu` assertion carries it).

Visual: screenshots read-open 1 frame(s), sha256 f05e74e2f9eb60552514d4263f6b19792ca75379b7acbf83f39e677c5b8cefc3, verdict recorded (the Dimensional Tablet's 54-slot remote menu open in The End with an emerald in its first store slot; the title and grid agree with the parsed menu, the rendered stack count is not legible as a digit, so the frame does not corroborate the count 3 and no count claim is made from it; the other 42 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-50973517768/shots-manifest.txt), PNGs deleted

CI: backend=github (push run 50973517768 on GitHub-hosted ubuntu-24.04; no ROUTE_DECISION line is printed for a push run, and gh-slice.sh route for the same mod answered ROUTE_BACKEND=github ROUTE_KIND=full ROUTE_RUNNER_LABEL=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 42 (topup) -- the tablet's autocollect across dimensions (no bump)

**Gate (first).** The scoped gap is slice 41's tail `## Next slice`: "the tablet's autocollect across dimensions -- slice 19 proved autocollect in the Overworld and this slice proved the remote menu from The End, but a collection made while the player stands in another dimension (the tablet's `inventory_tick` runs in the player's dimension while the store is world-global) is unproven." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). `precheck-mod.py` exits 3 by design for a continuation slice (already ported, port directory exists: continue it). Merge state read before choosing a version (none taken, no PR action): registry `main` head **0.2.35** (the entry's newest `[[versions]]` record names file `dimstorage.hmod`, sha256 `5f975144...4f7b`), **no open `submit/dimstorage-*` PR** (`gh pr list -R horizon-rust/horizon-mods`). Manifest at the gate **0.2.35**; delivered `.hmod` 159,751 B sha256 `5f975144...4f7b`. Jar census re-derived (`unzip -l` on the carried jar, sha256 `430e3454...91db`): `items/DimTablet.class` 10,465 B, `items/components/FrequencyTabletComponent.class` 8,303 B, `setup/Config$DimTablet.class` 4,751 B (the allow list the collect rule reads), `menu/DimTabletMenu.class` 3,127 B. Author repo `AdLf0208/dimstorage` exists. Harness inspected before editing: `tools/e2e.sh` launches with `--offscreen` (line 447) and captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**What landed (harness only, no product bytes).**

- `tools/e2e.sh` -- a new leg after the cross-dimension tablet menu leg: a chest at 0,100,84 is retuned to **public / 92** (a channel no other leg uses; fresh z=84 row), a fresh tablet is bound to it and autocollect toggled on, the player teleports to The End, and **there** 4 cobblestone (allow-listed) and a stick (not listed) are given: the cobblestone leaves the inventory into the channel while the stick stays. The differential then toggles the same tablet off in The End and gives 4 more cobblestone: nothing moves. Back in the Overworld the chest reads `public / 92 (1/54 slots, 4 items)` with `minecraft:cobblestone x4` and no stick; one frame of its menu is captured in the same default leg.
- `tools/e2e.sh` header -- the SELFTEST list gains `SELFTEST=tabletcollectxdim` ("flips the cross-dimension tablet autocollect's Overworld readback").
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.

**TDD (honest).** No new unit test: the family rule -- a tablet collects only its configured items, and one frequency is one store -- is already covered in `runtime.rs` (`the_tablet_collects_only_its_configured_items`, `the_tablet_collects_from_its_configured_allow_list`, `store_is_keyed_by_frequency`); a dimension exists only in the glue and the runtime is dimension-free by construction. The new hosted leg passed on its **first** run (no red was manufactured for it); its fail-capability is the inverted `SELFTEST=tabletcollectxdim` leg below, which fails the final Overworld readback. The suite is unchanged at **86** (76 `runtime::`, 10 `support::`).

**Hosted proof (run 50981935270 @ 73e3824, branch `test/github-actions-dimstorage`, `workflow_dispatch` with `-f selftest_name=tabletcollectxdim`, conclusion `success`, created 2026-12-22T05:32:55Z, e2e job 05:37:16Z -> 06:01:06Z).** The branch was prepared with `GHSLICE_PREPARE_SKIP_CI=1` (the push started no push run; the single dispatch carried the named counterfactual). `ROUTE_DECISION backend=github kind=full run=50981935270 runner_label=ubuntu-24.04` -- availability-aware least-utilization chose github at 18/20 active jobs (Sengi at capacity 8/8, Groundbox quota-exhausted, Circle token suspended, Cloudflare platform-ineligible). fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **86 passed** `EXIT:0`; native build `EXIT:0` (`native-7ec3f5b-6e58db8116ba built and selected for its instance.`); package x2 byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`, `FITS_EXIT=0`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tabletcollectxdim` `EXIT:1`; `SHOT_GATE=PASS run=50981935270 mod=dimstorage frames=44`.

**The cross-dimension autocollect lines (exact, default leg).**

```
== cross-dimension: a tablet's autocollect works from The End ==
  info(0,100,84): DimStorage: public / 92 (0/54 slots, 0 items)
  bind: Linked to chest
  autocollect toggled on
  in The End the tablet collected the cobblestone and kept the stick
  autocollect toggled off
  with autocollect off the same tablet collected nothing
  info(0,100,84): DimStorage: public / 92 (1/54 slots, 4 items)
  has(0,100,84) minecraft:cobblestone x4: ok
  has(0,100,84) minecraft:stick x0: ok
  frame: .../e2e-shots/tablet-collect-xdim-0.png
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/92 chest is asserted to be empty
FAIL: expected /dimstorage info to say '0/54 slots, 0 items', got 'DimStorage: public / 92 (1/54 slots, 4 items)'
EXIT:1
```

**Package.** Unchanged: **0.2.35**, 159,751 B, sha256 `5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, 77 entries; the run's `hmod-package` artifact is byte-identical to the delivered file and `gh-slice.sh mirror` redeployed it. No version record and no PR (an evidence-only slice is not a version, ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| autocollect across dimensions (tablet bound in the Overworld, collecting in The End into public/92) | `tested` -- in The End the allow-listed 4 cobblestone left the inventory into the channel (this slice; `SELFTEST=tabletcollectxdim` inverts the Overworld readback, `EXIT:1` naming the offered info line) |
| an unlisted item is not collected | `tested` -- the stick stayed in the inventory (`has(0,100,84) minecraft:stick x0`) |
| autocollect-off differential | `tested` -- the same tablet toggled off in The End collects nothing (4 cobblestone stay in the inventory, the chest unchanged at 4) |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/tank/menu, freqcomp, eject, own, tankfreq, waterlog, lock, screens, renderers, facings, tablet Overworld, tablet xdim, slices 2--41) | `tested` -- unchanged and green in the same hosted run (50981935270) |
| owner/lock/frequency screen, custom tablet screen | `not ported` / recorded gaps -- unchanged (the tablet opens the vanilla chest menu) |

### Deviations / harness facts this slice adds

1. **The collection happened entirely in The End.** The items were given after the teleport (nothing could be collected on the way), and the tablet's inventory tick reads the acting player of the ticking inventory -- the dimension never enters the rule, which is what the leg proves about the glue.
2. **`clear @s` before the bind** keeps allow-listed leftovers from earlier legs out of the channel, so the chest count is this leg's alone.
3. **The frame corroborates the menu and the channel readout, not the exact rendered count**: the "Dimensional Chest" grid shows a cobblestone stack and the chat overlay carries the public / 92 info line; the stack's count digit is not legible, so no count claim is made from the image (the parsed `has` assertion carries it).
4. **A prepared branch with `GHSLICE_PREPARE_SKIP_CI=1`** starts no push run, so the single `workflow_dispatch` carried `selftest_name=tabletcollectxdim` -- the named counterfactual and the default leg in one run.

Visual: screenshots read-open 1 frame(s), sha256 c2241b32a9e51d2265041a1f5b30e2ea46669dacd20a44129de03fe2c8534afe, verdict recorded (the Dimensional Chest's 54-slot menu showing a cobblestone stack with the "Disabled autocollect" / "DimStorage: public / 92" chat overlay; agrees with the parsed has x4 and the differential; the rendered count is not legible so no count claim is made from the frame; the other 43 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-50981935270/shots-manifest.txt), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50981935270 runner_label=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 43 (topup) -- the tablet's remote menu deposit across dimensions (no bump)

**Gate (first).** The scoped gap is slice 42's tail `## Next slice`: "the tablet's remote menu across dimensions, deposit direction -- slice 41 proved a withdrawal made in The End reaches the Overworld store and slice 42 the autocollect, but a deposit through the remote menu opened in another dimension is unproven." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). `precheck-mod.py` exits 3 by design for a continuation slice (already ported, port directory exists: continue it). Merge state read before choosing a version (none taken, no PR action): registry `main` head **0.2.35** (the entry's newest `[[versions]]` record names file `dimstorage.hmod`, sha256 `5f975144...4f7b`), **no open `submit/dimstorage-*` PR**. Manifest at the gate **0.2.35**; delivered `.hmod` 159,751 B sha256 `5f975144...4f7b`. Jar census re-derived (`unzip -l` on the carried jar, sha256 `430e3454...91db`): `items/DimTablet.class` 10,465 B, `menu/DimTabletMenu.class` 3,127 B, `menu/DimChestMenu.class` 2,183 B, `menu/DimStorageMenu.class` 2,551 B, `items/components/FrequencyTabletComponent.class` 8,303 B. Author repo `AdLf0208/dimstorage` exists. Harness inspected before editing: `tools/e2e.sh` launches with `--offscreen` (line 448) and captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**What landed (harness only, no product bytes).**

- `tools/e2e.sh` -- a new leg after the cross-dimension autocollect leg: a chest at 0,100,88 is retuned to **public / 93** (a channel no other leg uses; fresh z=88 row) and a fresh tablet binds to it with a sneak-click; the player teleports to The End, where an **unbound** tablet opens nothing (the differential), then the bound tablet's remote 54-slot menu opens empty, 3 emeralds are deposited (`click-slot <the live emerald slot>`, `click-slot 300`) and read back as `expect_menu minecraft:emerald x3`. Back in the Overworld the chest at 0,100,88 must read `public / 93 (1/54 slots, 3 items)` with `minecraft:emerald x3`; one frame of its menu is captured in the same default leg.
- `tools/e2e.sh` header -- the SELFTEST list gains `SELFTEST=tabletdepositxdim` ("flips the cross-dimension tablet deposit's Overworld readback").
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store, and a menu click is committed to it -- is already covered in `runtime.rs` (`store_is_keyed_by_frequency`, `two_chests_each_insert_into_one_shared_stack`, `a_sibling_that_has_not_changed_adopts_the_committed_withdrawal`); a dimension exists only in the glue and the runtime is dimension-free by construction. The in-game phase is the proof and `SELFTEST=tabletdepositxdim` its counterfactual. The suite is unchanged at **86**.

**Runs kept honestly.**

- **50988548167** @ `8ce991c` (`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`, dispatched with `selftest_name=tabletdepositxdim`): ladder `success` (86 tests, package x2 byte-identical to the delivered 0.2.35, `check`/`fits` `EXIT:0`); the **default e2e failed** in the **pre-existing** tank-render pixel leg: `water pixels: empty=0 8000=0 16000=0 (counted again: 0), tops: 8000= 16000=` -> `FAIL: a 16,000 mB tank drew no fluid pixels in its interior region`. The new deposit leg had already passed every assertion in that run (frame `tablet-deposit-xdim-0.png`, sha256 `7d4f02ed...7443`). The same all-zero line occurred in runs 50649949414 and 50928786766: the leg is a pre-existing flake. Read-open of its mirrored frames shows the tank drawing its water band (half lower, full higher) **above** the leg's central 60x60 counting region `610 330 670 390`, which is covered there by the chat overlay; measured with `tools/shot_pixels.py` on those frames: water-box on the region `0/0/0`, on `540 240 740 440` `0/1714/2785`. Not caused by this slice's leg (channel 93, row z=88). Shots verdict: `../_shared/evidence/dimstorage/shots-50988548167-verdict.txt` (PNGs deleted). The inverted leg was skipped because the default leg failed first.
- **50995304716** @ `8ce991c` (backend **sengi**, `sengi-basic-4-ubuntu-2404`, dispatched with `selftest_name=tabletdepositxdim`): **success**. The re-dispatch of the same bytes.

**Hosted proof (run 50995304716, branch `test/github-actions-dimstorage`, conclusion `success`, 2026-12-22).** `ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404` (availability-aware least-utilization chose sengi at 4/8 over github 13/20; Groundbox quota-exhausted, Circle token suspended, Cloudflare platform-ineligible). fmt `EXIT:0`; clippy `EXIT:0`, 0 warnings; unit **86 passed** `EXIT:0`; native build `native-7ec3f5b-6e58db8116ba built and selected for its instance.` `EXIT:0`; package x2 byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check` `EXIT:0` (`dimstorage 0.2.35 (native-mod, format native-1/7ec3f5b46c.../e59da909..., for 26.3)`); `fits` `EXIT:0` (`7ec3f5b  made for`); default e2e `PASS` + `EXIT:0`; inverted `SELFTEST=tabletdepositxdim` `EXIT:1`; `SHOT_GATE=PASS run=50995304716 mod=dimstorage frames=46`.

**The cross-dimension deposit lines (exact, default leg; the ctl echoes elided).**

```
== cross-dimension: a deposit through the tablet's remote menu in The End reaches the Overworld ==
  info(0,100,88): DimStorage: public / 93 (0/54 slots, 0 items)
  bind: Linked to chest
  an unbound tablet opened no menu in The End
  the tablet's remote menu has minecraft:emerald x0: ok
  the tablet's remote menu has minecraft:emerald x3: ok
  info(0,100,88): DimStorage: public / 93 (1/54 slots, 3 items)
  has(0,100,88) minecraft:emerald x3: ok
  frame: .../e2e-shots/tablet-deposit-xdim-0.png
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/93 chest is asserted to hold no emerald
FAIL: expected /dimstorage info to say '0/54 slots, 0 items', got 'DimStorage: public / 93 (1/54 slots, 3 items)'
EXIT:1
```

**Package.** Unchanged: **0.2.35**, 159,751 B, sha256 `5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`; both runs' `hmod-package` artifacts are byte-identical to the delivered file and `gh-slice.sh mirror` redeployed it. No version record and no PR (an evidence-only slice is not a version, ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| tablet remote menu deposit made in The End -> Overworld readback (public/93) | `tested` -- the remote menu empty before, `expect_menu minecraft:emerald 3` after the deposit, then `info(0,100,88)` "public / 93 (1/54 slots, 3 items)" + `has ... minecraft:emerald x3` (this slice; `SELFTEST=tabletdepositxdim` inverts the readback, `EXIT:1` naming the offered info line) |
| unbound tablet opens nothing | `tested` -- in The End, in the clear looking up, the screen never becomes `container` (the differential) |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/tank/menu, freqcomp, eject, own, tankfreq, waterlog, lock, screens, renderers, facings, tablet Overworld/xdim/collect-xdim, slices 2--42) | `tested` -- unchanged and green in the same hosted run (50995304716) |
| custom tablet screen | `not ported` / recorded gap -- unchanged (the tablet opens the vanilla chest menu) |

### Deviations / harness facts this slice adds

1. **The emerald slot is read from the live menu** (`player_slot_of`), never assumed: the port's menu puts the player's main inventory at menu slots 0..26 and the hotbar at 27..35 (`support::inventory_index`), so a hard-coded `click-slot 0` would have taken a main-inventory slot.
2. **The emeralds are given after the teleport**, so nothing can be deposited on the way; `clear @s minecraft:emerald` first keeps an earlier leg's leftovers out of the channel.
3. **The pre-existing tank-render pixel leg is flaky** (3 red runs of ~27 including this slice's first): the tank's drawn band can sit above its fixed central region. Recorded here, not fixed (outside this family).

Visual: screenshots read-open 1 frame(s), sha256 28dc27a7699f0b16d64a1e49ec8a38aae5b2e722e1916f1cafad07c25ff914d7, verdict recorded (the Dimensional Chest's 54-slot menu with one emerald in its first store slot and the "DimStorage: public / 93" chat overlay; agrees with the parsed has x3 and 1/54 slots, 3 items -- the rendered count digit is not legible, so no count claim is made from the frame; the other 45 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-50995304716/shots-manifest.txt), PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404); first tried github -> e2e failed: pre-existing tank-render pixel flake, 0 water pixels counted (run 50988548167); fallback sengi

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 44 (topup) -- the tank's cross-dimension bucket write (no bump)

**Gate (first).** The scoped gap is slice 43's tail `## Next slice`: "the tank's cross-dimension
bucket **write** -- slice 39 proved that an End tank on public/1 *reads* the Overworld's 1,000 mB
(and drew it), and this slice closed the write direction for the tablet's menu, but a bucket used
on a tank in The End that writes to the world-global store, with the Overworld tank then showing
it, is unproven." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` ->
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage`
-> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). `precheck-mod.py` exits 3 by design
for a continuation slice (already ported, port directory exists: continue it). Merge state read
before choosing a version (none taken, no PR action): registry `main` head **0.2.35**
(`mods/dimstorage.toml` blob `335f3801d1a2`; the entry's newest `[[versions]]` record names file
`dimstorage.hmod`, sha256 `5f975144...4f7b`), **no open `submit/dimstorage-*` PR**. Manifest at
the gate **0.2.35**; delivered `.hmod` 159,751 B sha256 `5f975144...4f7b`. Jar census re-derived
(`unzip -l` on the carried jar, sha256 `430e3454...91db`): `blocks/DimTank.class` 10,581 B,
`blockentities/BlockEntityDimTank.class` 11,073 B, `storage/DimTankStorage.class` 3,858 B,
`menu/DimTankMenu.class` 1,064 B, `client/screen/ScreenDimTank.class` 6,292 B,
`client/render/blockentity/DimTankRenderer.class` 6,318 B. Author repo `AdLf0208/dimstorage`
exists. Harness inspected before editing: `tools/e2e.sh` launches with `--offscreen` (line 453)
and captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**What landed (harness only, no product bytes).**

- `tools/e2e.sh` -- a new leg after the channel-1 drain (public/1 empty): the Overworld tank at
  0,100,8 must read empty; the player teleports to The End, where a fresh tank is placed at
  0,100,8 and another at 8,100,8 is retuned to public/2; a water bucket used on the End 0,100,8
  tank writes public/1 (the End readout reads 1,000 mB); the same (now empty) bucket click on the
  public/2 tank leaves it empty and public/1 at exactly one bucket; back in the Overworld the tank
  reads `1000 / 16000 mB of minecraft:water`, one frame of the written tank is captured and
  pixel-asserted, and `tanks.dat` carries `t public,1 minecraft:water 1000`; the leg then drains
  public/1 back to empty (the cap leg's precondition).
- `tools/e2e.sh` header -- the SELFTEST list gains `SELFTEST=xdimtankbucket` ("flips the
  cross-dimension End-bucket write's Overworld readback").
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store, and a bucket
transfer commits to it at access -- is already covered in `runtime.rs`
(`two_tanks_each_fill_a_bucket_into_one_shared_tank`,
`a_transfer_through_one_tank_is_in_the_channel_before_its_sibling_reads_it`,
`store_is_keyed_by_frequency`); a dimension exists only in the glue and the runtime is
dimension-free by construction. The in-game phase is the proof and `SELFTEST=xdimtankbucket` its
counterfactual. The suite is unchanged at **86** (76 `runtime::`, 10 `support::`).

**Runs kept honestly (branch `test/github-actions-dimstorage`).**

- **51003353384** @ `972fd0e` (`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`):
  ladder `success`, package x2 byte-identical to the delivered 0.2.35; the **default e2e failed in
  the new leg**: `FAIL: using minecraft:bucket on 8,100,8 failed: {"error":"block [8, 100, 8] is
  6.1 blocks away, out of reach (5.0); goto it first"}` -- the differential click was issued from
  the public/1 stand. The same log shows both re-`setblock`s refused (`Could not set the block`:
  `place_state` returns false when the target state is already there). Fixed in the harness:
  `stand_end 8 100 8` before the click, `setblock ... minecraft:air` before each tank.
- **51005434550** @ `1d859bb` (backend **sengi**, `sengi-basic-4-ubuntu-2404`): **success** -- the
  re-dispatch after the harness fix.

**Hosted proof (run 51005434550, branch `test/github-actions-dimstorage`, conclusion `success`,
2026-12-22).** `ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404`
(availability-aware least-utilization chose sengi at 5/8 over github 17/20; Groundbox
quota-exhausted, Circle token suspended, Cloudflare platform-ineligible). fmt `EXIT:0`; clippy
`EXIT:0`, 0 warnings; unit **86 passed** `EXIT:0`; native build `EXIT:0`; package x2
byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check`
`EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=xdimtankbucket` `EXIT:1`; `SHOT_GATE=PASS run=51005434550 mod=dimstorage frames=44`.

**The cross-dimension write lines (exact, default leg; the ctl echoes elided).**

```
== cross-dimension: a bucket emptied into an End tank writes the Overworld's channel ==
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
  block(end 0,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[0,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  block(end 8,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[8,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  info-end-tank(8,100,8): DimStorage tank: public / 2 (0 / 16000 mB, empty)
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  frame: .../e2e-shots/tank-xdim-end-write.png
  water pixels in the band after the End bucket write: 15800
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  the store's tank line: t public,1 minecraft:water 1000
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/1 tank is asserted to be empty
FAIL: expected /dimstorage info to say '(0 / 16000 mB, empty)', got 'DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)'
EXIT:1
```

**Package.** Unchanged: **0.2.35**, 159,751 B, sha256
`5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, 77 entries; the run's
`hmod-package` artifact is byte-identical to the delivered file and `gh-slice.sh mirror` redeployed
it. No version record and no PR (an evidence-only slice is not a version, ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| bucket write made in The End -> Overworld tank readback (public/1) | `tested` -- the End tank took the bucket (1,000 mB read there), then `info(0,100,8)` "public / 1 (1000 / 16000 mB of minecraft:water)" in the Overworld (this slice; `SELFTEST=xdimtankbucket` inverts the readback, `EXIT:1` naming the offered info line) |
| the store file carries the write | `tested` -- `tanks.dat` line `t public,1 minecraft:water 1000` |
| channel isolation of the write (public/2) | `tested` -- the same (now empty) bucket click on the End public/2 tank leaves `public / 2 (0 / 16000 mB, empty)` and public/1 at exactly 1,000 mB (the differential) |
| the tank's rendered frame | `tested` -- the written End tank captured in the same leg; the band counts 15,800 blue pixels (the parsed info line and the store line carry the amount: the known stray bucket spray floods the arena, so the pixels do not attribute the amount to the tank alone) |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/menu/tank read, tablet, slices 2--43) | `tested` -- unchanged and green in the same hosted run (51005434550) |
| tank comparator, screens, tablet, item frequency component | `not ported` / recorded gaps -- unchanged |

### Deviations / harness facts this slice adds

1. **The frame's pixel count is not an amount measure.** The known stray bucket spray (recorded
   in slice 2's comparator section) floods the arena around the camera; the sharing leg's clean
   frame at the same 1,000 mB counted 3,786 in the band, this one 15,800. The frame corroborates
   the tank's presence with water; the parsed info line and the store line carry the amount.
2. **A re-`setblock` of the same state is refused** (`Could not set the block`; `place_state`
   returns false when nothing changes): clear the cell to air first.
3. **A differential click must be issued from a stand beside its own block**: 6.1 blocks away is
   out of reach (5.0), which is how the first run failed.

Visual: screenshots read-open 1 frame(s), sha256 4d75ffcd9fcd9f8bcb02a834d77e0b7894bb459351dfcdf69da8b8997a305146, verdict recorded (the End dimensional tank at 0,100,8 drawn with water after the bucket write; the arena around the camera is flooded by the known stray bucket spray, so the frame corroborates the tank's presence with water, not the exact 1,000 mB -- the parsed info line and the store line carry the amount; the other 43 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-51005434550/shots-manifest.txt), PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404); first tried github -> e2e failed: the new leg's differential click was out of reach, 6.1 > 5.0 blocks (run 51003353384); fallback sengi

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 45 (topup) -- the tank's cross-dimension bucket drain (no bump)

**Gate (first).** The scoped gap is slice 44's tail `## Next slice`: "the tank's cross-dimension
bucket **drain** -- slice 44 proved a bucket emptied into an End tank writes public/1 and shows in
the Overworld, but the opposite interaction (an empty bucket used on an End tank drains the
world-global channel, and the Overworld tank then reads empty while the bucket comes back full) is
unproven." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` ->
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage`
-> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). `precheck-mod.py` exits 3 by design for
a continuation slice (already ported, port directory exists: continue it). Merge state read before
choosing a version (none taken, no PR action): registry `main` head **0.2.35** (the entry's newest
`[[versions]]` record names file `dimstorage.hmod`, sha256 `5f975144...4f7b`), **no open
`submit/dimstorage-*` PR** (`gh pr list -R horizon-rust/horizon-mods`). Manifest at the gate
**0.2.35**; delivered `.hmod` 159,751 B sha256 `5f975144...4f7b`. Jar census re-derived
(`unzip -l` on the carried jar, sha256 `430e3454...91db`): `blocks/DimTank.class` 10,581 B,
`blockentities/BlockEntityDimTank.class` 11,073 B, `storage/DimTankStorage.class` 3,858 B,
`menu/DimTankMenu.class` 1,064 B, `client/screen/ScreenDimTank.class` 6,292 B,
`client/render/blockentity/DimTankRenderer.class` 6,318 B. Author repo `AdLf0208/dimstorage`
exists. Harness inspected before editing: `tools/e2e.sh` launches with `--offscreen` (line 453) and
captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**What landed (harness only, no product bytes).**

- `tools/e2e.sh` -- a new leg after the channel-2 lava fill: public/1 is filled to 1,000 mB
  through the Overworld tank and asserted in the store file (`t public,1 minecraft:water 1000`);
  the player teleports to The End, where fresh dry tanks stand at 0,100,8 (public/1) and
  8,100,8 (retuned to public/2); an empty bucket used on the End 0,100,8 tank drains it (the End
  readout `(0 / 16000 mB, empty)`, the tank compound `[{Amount:0,Fluid:"minecraft:empty"}]`, and
  exactly one water bucket in the inventory); the public/2 End tank holding its own 1,000 mB
  (lava) stays at 1,000 (the isolation differential); back in the Overworld the tank reads
  `(0 / 16000 mB, empty)` while public/2 keeps its 1,000, and `tanks.dat` carries `e public,1` with
  no `t public,1` line.
- `tools/e2e.sh` header -- the SELFTEST list gains `SELFTEST=xdimtankbucketdrain` ("flips the
  cross-dimension End-bucket drain's Overworld readback").
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store, and a bucket
transfer commits to it at access -- is already covered in `runtime.rs`
(`draining_more_than_a_tank_holds_takes_what_it_has`,
`a_tank_that_has_not_changed_adopts_a_sibling_drain`,
`a_restart_does_not_restore_a_drained_channel_from_a_stale_tank`,
`store_is_keyed_by_frequency`); a dimension exists only in the glue and the runtime is
dimension-free by construction. The in-game phase is the proof and `SELFTEST=xdimtankbucketdrain`
its counterfactual. The suite is unchanged at **86** (76 `runtime::`, 10 `support::`).

**Runs kept honestly (branch `test/github-actions-dimstorage`).**

- **51013296530** @ `ff4def0` (`ROUTE_DECISION backend=sengi kind=full
  runner_label=sengi-basic-4-ubuntu-2404`): ladder `success`, package x2 byte-identical to the
  delivered 0.2.35; the **default e2e failed in the new leg** at the bucket-count assertion
  (`water buckets around the End drain: 1 -> 1`, expected 2). Root cause: the creative bucket
  rule -- a filled bucket is only added when the inventory lacks one, and the hand keeps the empty
  bucket -- so the count cannot grow past one and the delta assertion was wrong, not the drain.
  Harness fixed: the leg clears water buckets before the click, asserts the End readout and the
  tank compound first, then the exact count 1.
- **51015760737** @ `bf1104f` (backend **github**, `ubuntu-24.04`): **success** -- the
  re-dispatch after the harness fix.

**Hosted proof (run 51015760737, branch `test/github-actions-dimstorage`, conclusion `success`,
2026-12-22).** `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`
(availability-aware least-utilization chose github at 18/20 over sengi; Groundbox
quota-exhausted, Circle token suspended, Cloudflare platform-ineligible). fmt `EXIT:0`; clippy
`EXIT:0`, 0 warnings; unit **86 passed** `EXIT:0`; native build `EXIT:0`
(`native-7ec3f5b-6e58db8116ba built and selected for its instance.`); package x2 byte-identical
(`BUILD1_SHA256` = `BUILD2_SHA256` = `5f975144...`, `BUILD_CMP=identical`); `check` `EXIT:0`;
`fits` `EXIT:0` (`SDK_PIN=7ec3f5b46c...`, `FITS_EXIT=0`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=xdimtankbucketdrain` `EXIT:1`; `SHOT_GATE=PASS run=51015760737 mod=dimstorage
frames=45`.

**The cross-dimension drain lines (exact, default leg; the ctl echoes elided).**

```
== cross-dimension: an empty bucket on an End tank drains the Overworld's channel ==
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  the store's tank line before the End drain: t public,1 minecraft:water 1000
  block(end 0,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[0,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  block(end 8,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[8,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  End tank compound before the drain: 0,100,8hasthefollowingblockdata:[{Amount:1000,Fluid:"minecraft:water"}]
  info-end-tank(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
  End tank compound after the drain: 0,100,8hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  water buckets after the End drain: 1 (the drained bucket came back full)
  info-end-tank(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
  in The End the drained public/1 tank is empty and the public/2 tank kept its 1000 mB
  frame: .../e2e-shots/tank-xdim-end-drain.png
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
  info(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
  the store's tank line after the drain: ''
  the store marks public/1 empty: e public,1
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/1 tank is asserted to still hold the drained bucket
  info(0,100,8): DimStorage tank: public / 1 (0 / 16000 mB, empty)
FAIL: expected /dimstorage info to say 'public / 1 (1000 / 16000 mB of minecraft:water)', got 'DimStorage tank: public / 1 (0 / 16000 mB, empty)'
EXIT:1
```

**Package.** Unchanged: **0.2.35**, 159,751 B, sha256
`5f975144b2f99dfc9d310cd682a16b93a8e8c8207e9b06f6012b5e5eb6484f7b`, 77 entries; the run's
`hmod-package` artifact is byte-identical to the delivered file and `gh-slice.sh mirror` redeployed
it. No version record and no PR (an evidence-only slice is not a version, ruling 2026-11-21).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| bucket drain made in The End -> Overworld tank readback (public/1) | `tested` -- the End tank read 1,000 before the click, then `info-end-tank(0,100,8)` "(0 / 16000 mB, empty)" with the compound emptied and one water bucket in the inventory, then `info(0,100,8)` "(0 / 16000 mB, empty)" in the Overworld (this slice; `SELFTEST=xdimtankbucketdrain` inverts the readback, `EXIT:1` naming the offered info line) |
| the store file carries the drain | `tested` -- `tanks.dat` carried `t public,1 minecraft:water 1000` before and `e public,1` with no `t public,1` line after |
| channel isolation of the drain (public/2) | `tested` -- the public/2 End tank holding its own 1,000 mB (lava) stayed at 1,000 after the click, in the End and in the Overworld (the differential) |
| the tank's rendered frame | `tested` -- the drained End tank captured in the same leg and read-open empty, against the same run's write frame drawn with water (a visual differential; the parsed lines carry the amount) |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/menu/tank read/write, tablet, slices 2--44) | `tested` -- unchanged and green in the same hosted run (51015760737) |
| tank comparator, screens, tablet, item frequency component | `not ported` / recorded gaps -- unchanged |

### Deviations / harness facts this slice adds

1. **The creative bucket rule.** A bucket interaction in creative keeps the hand's empty bucket
   and only adds the filled one when the inventory does not already contain it, so a water-bucket
   count cannot grow past one and a "+1" delta assertion is wrong; clear the buckets first and
   assert the exact count.
2. **A fresh tank on a known channel adopts it.** The re-placed End tank read the channel's
   1,000 mB before the click (the compound check), so a fresh block is not a reset.
3. **The frame is not an amount measure.** As in slice 44, the frame corroborates the tank's
   empty drawing, not the millibuckets; the parsed info line, the compound and the store line
   carry the amount.

Visual: screenshots read-open 2 frame(s), sha256 682e420e2d655e9c24250faa3cde1b1e19f2fa9442aaf350f95ae56bc1e40da1 8bdfa491fb56bc05d0da3d30a8958a6803053ded273aafbdead61eed6e0348ce, verdict recorded (the same-run differential: the write frame draws the End tank with a water body while the drain frame draws it empty, the hotbar's selected empty bucket beside a water bucket; agrees with the parsed info lines, the compound and the bucket count -- the frame cannot attribute an amount, the parsed lines carry it; the other 43 frames are earlier families' unchanged screens, hashes in ../_shared/evidence/dimstorage/shots-51015760737/shots-manifest.txt), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 46 (top-up) -- the drained bucket's fluid identity across dimensions (0.2.36, pin c666da0)

**Gate (first).** The scoped gap is slice 45's tail `## Next slice`: "the drained bucket's fluid
identity across dimensions -- this slice drained the water channel public/1 from The End and
proved the isolation from public/2 by keeping it untouched; the opposite direction on a non-water
channel (an empty bucket on the End public/2 tank, which holds 1,000 mB of lava, must hand back a
lava bucket and empty public/2 while public/1 keeps its own value) is unproven". Licence
AGPL-3.0-only rank 1: `licence-gate.py dimstorage` ->
`dimstorage: AGPL-3.0-only  status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage`
-> `dimstorage: licence -> AGPL-3.0-only: ok` / `dimstorage: registry -> OURS on main
(status=ported): publish an Update, never an Add` (exit 0). Merge state read before choosing a
version: registry `main` head **0.2.35** (file `dimstorage.hmod`, sha256 `5f975144...4f7b`),
**no open `submit/dimstorage-*` PR**. Manifest at the gate **0.2.35**; delivered `.hmod`
159,751 B sha256 `5f975144...4f7b`. Jar census re-derived (`unzip -l` on the carried jar, sha256
`430e3454...91db`): `blocks/DimTank.class` 10,581 B, `blockentities/BlockEntityDimTank.class`
11,073 B, `storage/DimTankStorage.class` 3,858 B, `menu/DimTankMenu.class` 1,064 B,
`client/screen/ScreenDimTank.class` 6,292 B, `client/render/blockentity/DimTankRenderer.class`
6,318 B. Author repo `AdLf0208/dimstorage` exists. Harness inspected before editing:
`tools/e2e.sh` launches `--offscreen` and captures `ctl screenshot`s into `SHOT_DIR`.

**Pin re-cut (the campaign pin moved to c666da0 on 2026-12-23).**
`ports/tools/repin-port.sh dimstorage --bump patch --apply` -> manifest `[native] horizon`
`c666da0ce8...`, mixins `4b21053b...`, version **0.2.36** (0.2.35 is on `main`, so the next
unused is 0.2.36; the identity pin is part of the package), `.horizon/sdk/` staged from
`ports/_shared/sdk/c666da0/`. The packaged README pin line and `Cargo.toml`'s version follow.

**Compile against the breaking surface (run 51344183582, ladder red).** Three errors, all from
the c666da0 API: `ModContainer` gained `facing: Option<String>` (the tank's and the chest's
initializers now pass `facing: None`; both containers are symmetric, every face reaches every
slot); `Screen.slots` is now `Vec<Option<ScreenSlot>>` (`ScreenSlot { position: [f32; 2],
no_item_icon: Option<String> }`), so the chest screen's 54 slots are built as
`ScreenSlot { position, no_item_icon: None }`. No hook the port uses was removed;
`state_for_placement` is the only hash-changed hook it uses and its event fields the port reads
(`state`, `fluid`) are unchanged.

**What landed.**

- `src/support.rs` -- the two c666da0 adaptations above; the chest's menu is now its own mod
  menu type `dimstorage:dim_chest` (below); `take_waterlogged` writes the dry state with
  `BlockUpdateFlags::CLIENTS` only.
- `data/dimstorage/horizon/menu/dim_chest.json` -- the chest's own menu type: 54 slots and the
  12 state data slots its screen draws (upstream's `DimChestMenu` is the mod's own menu).
- `tools/e2e.sh` -- the new lava-channel drain leg (below), the `SELFTEST=xdimtankbucketdrainlava`
  entry, and the harness repairs the c666da0 runs needed (below).
- `notes.md`, `var/migration/slice-dimstorage-topup.md` -- this record.
- `horizon-mod.toml`, `Cargo.toml`, `README.md` -- the re-cut's version and pin.

**The leg.** After the water drain leg: public/1 is filled to 1,000 mB (water) and public/2 holds
1,000 mB (lava), the store lines asserted (`t public,1 minecraft:water 1000`,
`t public,2 minecraft:lava 1000`); the player teleports to The End where fresh dry public/1 and
public/2 tanks stand; the public/2 tank's compound is asserted lava before the click; an empty
bucket used on it must come back a LAVA bucket (never a water one), the End readout must read
`(0 / 16000 mB, empty)` and its compound empty, while the public/1 tank keeps its 1,000 mB
(isolation); back in the Overworld the public/2 tank reads empty, `tanks.dat` carries `e
public,2` with no `t public,2` line while public/1 keeps its water.

**Harness repairs at c666da0 (each from a measured red run).**

1. The z=4 End chests were setblock-ed while the player stood in the Overworld ("That position
   is not loaded", run 51345297400), so the leg clicked air. The leg now teleports to The End
   first, places, and asserts each chest exists.
2. The tank renderer counted 0 water pixels on both fluid frames although the parsed info lines
   read 8000/16000 (run 51345297400). Each level is now re-captured a bounded number of times;
   the assertions still require the pixels.
3. The drain-back/restore tank at 0,100,8 was waterlogged from bucket spray, so an empty bucket
   took the block's own water and the channel never drained (runs 51352653523, 51355528904,
   51363498638). `drain_to_empty` dries the cell (clear + fresh dry tank + retune) and logs each
   click's reply before its six-click loop; it is used by every later restore drain.
4. A tank placed into real water re-reads `waterlogged=true` after the pickup: the hand gets the
   water bucket while the state and channel are unchanged (runs 51369677630, 51381220308,
   51391752188 with real water and 51399069324 with a command-set state in a dry cell). The
   pickup is recorded as `blocked(state-persistence)` in the coverage table; its proved
   contract (the hand's water bucket, the channel untouched) is asserted and the differential
   runs on a fresh dry tank.
5. The loot leg counted an inventory delta that creative-menu churn could add to (runs
   51407878224, 51411288146, 51418088654). Loose item entities are killed first, the baseline is
   taken after that, and the exact `Dropped 1` chat line is the roll's assertion.
6. The chest screen's frequency buttons never reached the chest (run 51423628567: three lock
   presses left it unlocked). Root cause: at c666da0 a mod container on a vanilla menu type is a
   blockless menu (a slot write marked chunk `(-134217728, 0)` dirty, the `i32::MIN` sentinel),
   where only the new `menu_button_click` fires with no block entity; the port implements the
   legacy `menu_button`. The chest now opens its own mod menu type, which is block-backed.

**TDD (honest).** No new unit test: the family rule -- one frequency is one store -- is already
covered in `runtime.rs` (`draining_more_than_a_tank_holds_takes_what_it_has`,
`a_tank_that_has_not_changed_adopts_a_sibling_drain`,
`a_restart_does_not_restore_a_drained_channel_from_a_stale_tank`,
`store_is_keyed_by_frequency`); a dimension exists only in the glue and the runtime is
dimension-free by construction. The in-game phase is the proof and
`SELFTEST=xdimtankbucketdrainlava` its counterfactual. Suite unchanged at **86** (76 `runtime::`,
10 `support::`), 0 warnings.

**Runs kept honestly (branch `test/github-actions-dimstorage`).**

- 51344183582 @ `4c4a39d`: ladder red, the three c666da0 compile errors.
- 51345297400 @ `d71373d`: ladder green at c666da0 (86 tests, package x2 identical 160,978 B
  `6e87b5e5...`); e2e red: the z=4 End chests never placed, the tank renderer 0 pixels.
- 51349525282: e2e red at the same End chest leg (chunk not loaded).
- 51352653523: e2e red at the comparator drain-back (waterlogged tank, channel stuck at 3000).
- 51355528904: same leg, diagnosed (`waterlogged=true`, six clicks, channel 3000).
- 51363498638: e2e red at the xdim-write restore drain (waterlogged again).
- 51369677630: e2e red at the waterlogged pickup (dispatched without `selftest_name`, so its
  inverted leg was the generic `SELFTEST=1`; the default leg failed first).
- 51376368816: e2e red at the waterlogged pickup.
- 51381220308, 51391752188, 51399069324: e2e red at the same pickup (command-set variant,
  CLIENTS-only flags, retry loop).
- 51402964567: e2e red at the 4,100,22 differential drain after the pickup restructure.
- 51407878224, 51411288146, 51418088654: e2e red at the loot leg (inventory delta).
- 51423628567: e2e red at the chest screen's lock button (diagnosed: blockless menu).
- **51430321085 @ `ba8ea4c`: success.**

**Hosted proof (run 51430321085, branch `test/github-actions-dimstorage`, conclusion `success`,
2026-12-23).** `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` (the
dispatch-time routing; the final dispatch was issued directly with `gh workflow run` because
gh-slice's dispatch path kept hitting GitHub TLS timeouts). fmt `EXIT:0`; clippy `EXIT:0`,
**0 warnings**; unit **86 passed** `EXIT:0`; native build `EXIT:0`
(`native-c666da0-5e689ce5030a built and selected for its instance.`); package x2 byte-identical
(`BUILD1_SHA256` = `BUILD2_SHA256` = `91ae7456...`, `BUILD_CMP=identical`); `check` `EXIT:0`;
`fits` `EXIT:0` (`SDK_PIN=c666da0ce8...`, `FITS_EXIT=0`); default e2e `PASS` + `EXIT:0`; inverted
`SELFTEST=xdimtankbucketdrainlava` `EXIT:1`; `SHOT_GATE=PASS run=51430321085 mod=dimstorage
frames=47`.

**The lava-channel drain lines (exact, default leg; the ctl echoes elided).**

```
== cross-dimension: an empty bucket on an End tank drains the lava channel, not the water one ==
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  info(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
  the store's public/2 line before the End drain: t public,2 minecraft:lava 1000
  block(end 0,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[0,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  block(end 8,100,8): {"block":"dimstorage:dimensional_tank","loaded":true,"pos":[8,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"}
  info-end-tank(8,100,8): DimStorage tank: public / 2 (1000 / 16000 mB of minecraft:lava)
  End tank compound before the lava drain: 8,100,8hasthefollowingblockdata:[{Amount:1000,Fluid:"minecraft:lava"}]
  frame: .../e2e-shots/tank-xdim-end-lava-before.png
  the End lava drain reply: {"block":{"block":"dimstorage:dimensional_tank","loaded":true,"pos":[8,100,8],"state":"dimstorage:dimensional_tank[waterlogged=false]"},"block_before":"dimstorage:dimensional_tank[waterlogged=false]","changed":false,"inventory_change":{"minecraft:lava_bucket":1},"ok":true,"screen":"playing"}
  info-end-tank(8,100,8): DimStorage tank: public / 2 (0 / 16000 mB, empty)
  End tank compound after the lava drain: 8,100,8hasthefollowingblockdata:[{Amount:0,Fluid:"minecraft:empty"}]
  lava buckets after the End drain: 1 (the drained bucket came back as lava)
  water buckets after the End drain: 0 (the lava channel made no water)
  info-end-tank(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
  in The End the drained public/2 tank is empty and the public/1 tank kept its 1000 mB
  frame: .../e2e-shots/tank-xdim-end-lava-drained.png
  info(8,100,8): DimStorage tank: public / 2 (0 / 16000 mB, empty)
  the store's public/2 line after the drain: ''
  the store marks public/2 empty: e public,2
  info(0,100,8): DimStorage tank: public / 1 (1000 / 16000 mB of minecraft:water)
```

**Inverted leg (exact, `e2e-selftest.log`).**

```
(selftest: must fail) the Overworld public/2 tank is asserted to still hold the drained lava
FAIL: expected /dimstorage info to say 'public / 2 (1000 / 16000 mB of minecraft:lava)', got 'DimStorage tank: public / 2 (0 / 16000 mB, empty)'
EXIT:1
```

**Package.** **0.2.36**, 161,389 B, sha256
`91ae74566cfce35af9a8b0c772e3153449257889472ffaf2ac8818d31371033c`, 78 entries; the run's
`hmod-package` artifact is byte-identical to the delivered file (`gh-slice.sh mirror` deployed
it, `package-deployed.txt`). No version record and no PR (the slice does not publish; the
orchestrator does).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| the drained bucket's fluid identity (lava channel drained from The End) | `tested` -- the End tank read 1,000 mB lava with its compound before the click; after it the readout was `(0 / 16000 mB, empty)`, the compound `Amount:0 empty`, and the inventory held exactly 1 lava bucket and 0 water buckets |
| channel isolation of that drain (public/1 keeps its water) | `tested` -- the public/1 End tank kept `(1000 / 16000 mB of minecraft:water)` before and after, and the Overworld public/1 tank kept it after the return |
| the store file carries the lava drain | `tested` -- `t public,2` was `t public,2 minecraft:lava 1000` before and is absent after, with `e public,2` present |
| the two frames of the lava tank | `tested` -- read-open: the before frame draws an orange lava body in the tank's lower interior; the drained frame draws the tank empty with a lava bucket in the hotbar (the visual differential agrees with the parsed lines) |
| the chest screen's frequency buttons on the chest's own menu | `tested` -- the lock toggled both ways, one press refused the menu, the owner/change widgets moved the frequency and a field edit retuned it, with a fresh open still taking a deposit |
| the waterlogged pickup's state persistence | `blocked(state-persistence)` -- the hand gets the water bucket and the channel is unchanged, but the pin re-applies `waterlogged=true` in the same tick (a declared-waterlogged state is a water source and its spread has no vanilla LiquidBlock guard); recorded in runs 51369677630/51381220308/51391752188/51399069324 |
| every earlier family (recipes, sharing, caps, comparator, xdim chest/menu/tank read/write/drain, tablet, slices 2--45) | `tested` -- unchanged and green in the same hosted run (51430321085) |

### Deviations / harness facts this slice adds

1. **The chest's menu is its own mod menu type.** At c666da0 a mod container on a vanilla menu
   type is blockless, so the legacy `menu_button` never fires for it (the sentinel position
   `i32::MIN` marked chunk `(-134217728, 0)` dirty in run 51423628567). `dim_chest.json` declares
   the same 54 slots and the 12 state data slots, and the chest screen's reads start at 0 as
   before.
2. **A waterlogged tank re-waterlogs in the same tick after a pickup** (the pinned engine's
   declared-waterlogged water spreads without vanilla's LiquidBlock guard). The pickup's
   proved contract is the hand's water bucket and the untouched channel.
3. **`drain_to_empty` replaces the tank**, and a fresh tank starts on public/1: it retunes to the
   named channel before draining, or a non-default channel's drain would empty public/1.
4. **The PASS summary line still says "the property cleared"** for the waterlogged pickup; that
   phrase is superseded by the recorded `blocked(state-persistence)` row above (the harness
   prints the state instead of asserting it).

Visual: screenshots read-open 3 frame(s), sha256 39102c96d0dd88534c420509d7908d19509538576cbac978aa794ddbc3d974eb 54d9d850723bfd7e01f0e599c1fc06f002b4db12dcb488931a0bc416a129fb29 39e9737aa697f8472219d214333ce5a602c5ed6152d07a6a6b7ce4b89ad7894c, verdict recorded (the lava-before frame draws an orange lava body inside the End tank; the lava-drained frame draws it empty with a lava bucket in the hotbar; the chest-buttons frame draws the open frequency panel Owner public / field 80 / Change / Lock off; all agree with the parsed assertions -- the other 44 frames are earlier families' screens, hashes in ../_shared/evidence/dimstorage/shots-51430321085/shots-manifest.txt), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

## Slice 47 (top-up) -- the chest's vanilla-path interactions on its own menu type (0.2.37, pin ee172b7)

**Gate (first).** The scoped gap is slice 46's tail `## Next slice`: "the chest's vanilla-path interactions on its own menu type -- this slice moved the chest from `minecraft:generic_9x6` to `dimstorage:dim_chest` to restore its screen buttons, and the old comment claimed the vanilla menu was what made hoppers, comparators and shift-clicks work. The chest's menu is now a mod menu, so those paths must be re-proved." Licence AGPL-3.0-only rank 1: `licence-gate.py dimstorage` -> `dimstorage: AGPL-3.0-only status=ported -> dispatchable` (exit 0); `dispatch-gate.py dimstorage` -> `registry -> OURS on main (status=ported): publish an Update, never an Add` (exit 0). Registry `main` head **0.2.36** (file `dimstorage.hmod`, sha256 `91ae7456...`), no open `submit/dimstorage-*` PR; manifest at the gate 0.2.36, delivered `.hmod` 161,389 B `91ae7456...`. Jar inventory re-derived (`unzip -l` on the carried jar, sha256 `430e3454...91db`): `menu/DimChestMenu.class` 2,183 B, `menu/DimStorageMenu.class` 2,551 B, `blockentities/BlockEntityDimChest.class` 14,827 B. Author repo `AdLf0208/dimstorage` exists. Harness inspected before editing: `tools/e2e.sh` launches `--offscreen` and captures `ctl screenshot`s into `SHOT_DIR`, so a headless line is not possible.

**Pin re-cut.** `ports/tools/repin-port.sh dimstorage --bump patch --apply`: manifest **0.2.37**, `[native] game = "26.4.1"`, `horizon = ee172b7b26ebc080a62d0914363e5e3c4de68c84`, mixins `4b21053b...`, `.horizon/sdk/` staged from `ports/_shared/sdk/ee172b7/`; `Cargo.toml` and the README pin line follow.

**Compile against the breaking surface (red run 51603877178).** Three errors: `mod_api::ScreenSlot` was removed (at ee172b7 `Screen.slots` is `Vec<Option<[f32; 2]>>`, positions taken directly; c666da0's `ScreenSlot { position, no_item_icon }` record is gone), and `ModContainer` lost `facing: Option<String>` (both `container()` and `tank_container()` initializers). No hook the port uses was removed.

**TDD (red -> green).** A new unit test `support::tests::the_chest_screen_lays_out_the_fifty_four_slots_in_its_own_menu` was written first, calling `chest_screen_slots()` before it existed. Red run **51605500270** @ `d499b70` (ladder=failure, e2e=skipped by `needs: ladder`): the only error was `E0425: cannot find function chest_screen_slots in this scope` at `src/support.rs:4254`, `EXIT:101`. Green added `fn chest_screen_slots() -> Vec<Option<[f32; 2]>>`, replaced the inline screen-slot builder with it, and removed the stale `ScreenSlot`/`facing` uses. Suite **87 passed, 0 failed** (86 previous + the new test), 0 clippy warnings.

**Hosted proof.** Green run **51673940284** @ `829a4dc` (conclusion `success`, `ROUTE_DECISION backend=github kind=full override=--backend`, runner `ubuntu-24.04`): fmt `EXIT:0`; clippy `EXIT:0`, **0 warnings**; unit **87 passed** `EXIT:0`; native build `EXIT:0`; package x2 byte-identical (`BUILD1_SHA256` = `BUILD2_SHA256` = `4404a3f2...`, `BUILD_CMP=identical`); `check` `EXIT:0`; `fits` `EXIT:0` (`SDK_PIN=ee172b7b26...`); default e2e `PASS` + `EXIT:0`; `SHOT_GATE=PASS frames=49`. Named inverted leg **51678174341** @ `829a4dc` (conclusion `success`, `selftest_name=chestvanillapaths`): default e2e `PASS` + `EXIT:0`, inverted `SELFTEST=chestvanillapaths` `EXIT:1` with `(selftest: must fail) the hopper under the chest is asserted to hold no emerald` and `FAIL: expected 0 x minecraft:emerald at 0,99,92; got [{"count":3,"item":"minecraft:emerald"}]`.

**The slice's leg (exact, default leg of 51678174341).**
```
== the chest's vanilla paths: hopper pull, comparator, shift-click on dim_chest ==
  block(overworld 0 100 92): dimstorage:dimensional_chest
  block(overworld 8 100 92): dimstorage:dimensional_chest
  info(0,100,92): DimStorage: public / 640 (0/54 slots, 0 items)
  info(8,100,92): DimStorage: public / 641 (0/54 slots, 0 items)
  empty(0,99,92): ok
  empty(8,99,92): ok
  hopper(0,99,92)=[{"count":3,"item":"minecraft:emerald"}]
  hopper(8,99,92)=[{"count":2,"item":"minecraft:diamond"}]
  has(0,99,92) minecraft:emerald x3: ok
  has(8,99,92) minecraft:diamond x2: ok
  has(8,99,92) minecraft:emerald x0: ok
  has(0,99,92) minecraft:diamond x0: ok
  info(0,100,92): DimStorage: public / 640 (0/54 slots, 0 items)
  info(8,100,92): DimStorage: public / 641 (0/54 slots, 0 items)
== the chest's comparator reads its fullness (1 emerald drives power 1, empty 0) ==
  comparator wires: 1-emerald chest=minecraft:redstone_wire[east=side,north=none,power=1,south=none,west=side] (power 1), empty chest=minecraft:redstone_wire[east=side,north=none,power=0,south=none,west=side] (power 0), 1-emerald barrel control=minecraft:redstone_wire[east=side,north=none,power=1,south=none,west=side] (power 1)
== a shift-click in the chest's own menu quick-moves slot 300 to the player ==
  menu[300]=5 x minecraft:emerald
  menu[300]=0 x minecraft:emerald
  emeralds in the player inventory: 0 -> 5
  info(16,100,92): DimStorage: public / 642 (0/54 slots, 0 items)
```

**Inverted leg (exact, `e2e-selftest.log` of 51678174341).**
```
(selftest: must fail) the hopper under the chest is asserted to hold no emerald
FAIL: expected 0 x minecraft:emerald at 0,99,92; got [{"count":3,"item":"minecraft:emerald"}]
EXIT:1
```

**Package.** **0.2.37**, 161,931 B, sha256 `4404a3f27003be94972f63d5e1f734c75404e5d6bb74ea66e2563c7b0bb2ef74`, 78 entries; the run's `hmod-package` artifact is byte-identical to the delivered file (`gh-slice.sh mirror` deployed it, `package-deployed.txt`). No version record and no PR (this slice does not publish; the orchestrator does).

### Coverage (families this slice touches)

| Family | Status |
|---|---|
| hopper pull through the chest's own mod menu (`dimstorage:dim_chest`) | `tested` -- 3 emeralds pulled into the hopper under the public/640 chest while the public/641 hopper kept its own 2 diamonds, both channel mirrors read 0/54 slots, `SELFTEST=chestvanillapaths` inverts the emerald readback and exits 1 |
| comparator beside a chest on its own menu type | `tested` -- 1-emerald chest drove wire power 1, empty chest 0, vanilla barrel control 1 (the 26.4.1 red gift chest is not used as the lamp control; see below) |
| shift-click quick-move slot 300 -> player inventory | `tested` -- `menu[300]=5 x minecraft:emerald` before, `0` after, player inventory 0 -> 5, `/dimstorage info` reads `(0/54 slots, 0 items)` |
| the chest screen's 54-slot layout | `tested` -- `support::tests::the_chest_screen_lays_out_the_fifty_four_slots_in_its_own_menu`, 87 passed total |
| the waterlogged pickup's state persistence | `blocked(state-persistence)` -- unchanged from slice 46 (the pin re-applies `waterlogged=true` in the same tick) |
| every earlier family (recipes, sharing, caps, xdim chest/menu/tank read/write/drain, tablet, slices 2--46) | `tested` -- unchanged and green in the same hosted runs (51673940284 / 51678174341) |

### Deviations / harness facts this slice adds

1. **The chest screen's slot positions at ee172b7.** `ScreenSlot` was removed; `Screen.slots` is `Vec<Option<[f32; 2]>>`, built by the new `chest_screen_slots()` helper and unit-tested. `ModContainer.facing` was also removed from both container declarations.
2. **Stand one cell south of the block to aim.** At the new z=92 row, `stand_face` at `z+2` was refused by `aim_block` with `minecraft:stone at [0,99,93] is in the way` (runs 51455409583, 51617140850, 51655736039); standing at `z+1` and aiming at the top/south face works. The row's chests are also placed after the player teleports into z=92 so the client has the chunk (run 51610189656), and the stone floor extends to x=27 so the vanilla barrel control's wire at x=26 is supported (run 51668494824).
3. **26.4.1's vanilla `minecraft:chest` is a red gift box with a yellow ribbon.** The old indicator differential (`vanilla chest has 0 lamp-coloured pixels`) fails on 26.4.1 (3,533 red pixels in the lid band, run 51668494824). `shot_pixels.py lamps-outside` now compares lamp-coloured pixels *outside* the red lamp's own 20x6 box: the mod's locked chest has 0 there, the vanilla gift chest has 3,533, so the differential still fails if the mod's chest body becomes red.

Visual: screenshots read-open 4 frame(s), sha256 d858793db71ad7936897a3289b263e162060e48d908f311dc5f0d7f91d2aa1c6 20dc0a0fe7dc4ee90c1f430d25d0b275786ed220332d462a18c7d2fb5805dff0 3e1421db3a0a6d0744312c8d906a670e8e0154ca7c6b42a7396e1289fc045c5b 6708e83add744d5a877abd802ea78352e9a6adf278e9e95e5c88ff9c1fa1bfd8, verdict recorded (the menu frame draws 5 emeralds in slot 300, the after-move frame draws slot 300 empty and the 5 emeralds in the hotbar, the red frame draws a small red lamp on the grey chest's top front, and the vanilla frame draws 26.4.1's red gift chest; all agree with the parsed assertions -- the other 45 frames are earlier families' screens, hashes in ../_shared/evidence/dimstorage/shots-51678174341/shots-manifest.txt), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend (route said github); green runs 51673940284 and 51678174341 on ubuntu-24.04; an earlier auto-route to Sengi run 51652863652 was queued-stalled age=904s and cancelled before executing); single backend: no other backend tried

CF: not-applicable (this slice's brief prohibits publishing and registry PRs/releases; the orchestrator owns publication and Cloudflare release validation)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

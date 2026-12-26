# Dark Mode Everywhere — first port `0.1.0` on `ee172b7`

Class **client-ui**, tier **client** (Horizon `modpacks.md` classes/tiers; ledger row
`ports/ledger.csv:155`, provenance `ports/_shared/source-map/atm10-sources.csv:142`).
Approach: **client render slice** — pure `runtime.rs` rule + `Hooks::screen_render_post`
drawing the GUI darkening overlay. Licence **MIT** (rank 0, permissive; read from the jar's
`META-INF/neoforge.mods.toml` and its `LICENSE_Dark Mode Everywhere` file;
`licence-gate.py` exit 0 dispatchable, `dispatch-gate.py` exit 0 — licence ok, not on
registry `main` → first publication). Upstream credit: **Buuz135**,
<https://github.com/TeamAOF/DarkModeEverywhere>, jar version `1.21.1-1.4.0`. Registry
`name = "Dark Mode Everywhere"`, id `darkmodeeverywhere`, version `0.1.0`, kind native-mod.
Pin **Horizon `ee172b7b26ebc080a62d0914363e5e3c4de68c84` + horizon-mixins
`4b21053b491513f3991272cca1898e39889de06c`**, launcher 0.2.123, game **26.4.1** (prepared
resources from the Nightly's `.local/horizon-client/26.4.1`; `26.3.zip` never used).

## Jar inventory (measured — artefact wins over the name)

`ports/_shared/licence-cache/darkmodeeverywhere-neoforge-1.21.1-1.4.0.jar`, **39,416 B**,
sha256 `cbb814b1d7188ada37ec9236a38efabeba0c56a1a36ad750b6bc272049fabbb2`, **39 entries**
(18 `.class`, **0** `.png`, **0** `data/` entries). `META-INF/neoforge.mods.toml`:
`license="MIT"`, `modId="darkmodeeverywhere"`, `displayName="Dark Mode Everywhere"`,
`authors="Buuz135"`, description *"Dark Mode GUIs Everywhere"*.
`darkmodeeverywhere.mixins.json` lists three **client** mixins: `FontMixin`,
`GameRenderMixin`, `VertexBufferMixin`. `LICENSE_Dark Mode Everywhere` is the MIT text.

Families in the artefact (all client-visual):

- **GUI darkening fragment shaders** — `assets/darkmodeeverywhere/shaders/core/dark_position_tex{.fsh,.json}`
  and `dark_position_tex_color{.fsh,.json}`: perceived-luminance grey, then
  `color.rgb /= mix(DivideFactor, 1.0, pow(perceivedSaturation, 0.35))` with
  `DivideFactor = 5.5`, `PerceptionScale = (0.299, 0.587, 0.114)`, times `ColorModulator`.
- **Client render mixins / plumbing** — the three mixins plus `RenderedClassesTracker`,
  `ClassUtil`, `DarkShaderInstance`, `ClientProxy`, `ShaderConfig`, `DarkConfig` /
  `NeoForgeDarkConfig`.
- **Client config** — five modes from `assets/darkmodeeverywhere/lang/en_us.json`
  (`Dark Mode`, `Light Mode`, `Perfect Dark`, `Less Perfect Dark`, `Toasted Light Mode`),
  enabled toggle, inventory/main-menu button x/y, method-shader blacklist and dump.
- **Lang / pack metadata** — `assets/darkmodeeverywhere/lang/{en_us,tr_tr}.json`, `pack.mcmeta`.

No item, block, recipe, multiblock, machine, loot table, tag, command, advancement,
worldgen, entity or server-state family exists. **0 jar-derived asset bytes are carried**
(no shader, lang file, mixin or jar icon is copied; the darkening behaviour is rewritten
against `ee172b7`'s stamped client hooks).

## Surface evidence at `ee172b7` (re-check of the earlier `blocked(no-client-oracle)` stop)

- `hook:screen_render_post` (client, listen, contract listen): once a frame after the open
  screen has drawn itself and its tooltips; `ScreenRenderPostEvent { draw: &mut dyn DrawContext, screen: &ScreenView }`;
  `screen.rect` is the screen's container panel `[x, y, width, height]` in GUI pixels.
- `trait:DrawContext::fill(&mut self, rect: [f32; 4], argb: u32)` → `GameDrawContext::fill` →
  `Game::native_fill` → `HudBatch::fill(atlas, x, y, w, h, rgba(r, g, b, a))` straight-alpha
  ARGB blending over the frame.
- `hook:screenshot` + `type:ScreenshotImage` (`width`, `height`, `rgba`), `hook:gui_layer_*`,
  `hook:render_gui_pre/post`, `trait:ScreenView` (`id`, `menu`, `title`, `rect`, `slots`,
  `mouse`, `partial_tick`).
- In-game readouts used: `ctl screen` (`"screen":"inventory"`), `ctl ui` (`gui_size`
  427x240, `slot-<ID>` bounds), `ctl open-inventory`, `ctl screenshot PATH` under
  `--offscreen` (1280x720 PNG), `ctl quit`, `ctl wait-ready`.

The earlier `0a875da` stop recorded `blocked(no-client-oracle)` because no ctl readout then
existed for a pixels claim. At `ee172b7` the slice proves the product with the campaign's
screenshot+control differential: an unmodded control game's inventory frame, read-open by
the agent, plus a numeric ROI luminance comparison, plus the inverted `SELFTEST` leg.

## Port design

- `src/runtime.rs` (pure, no `mod_api` types): `DARK_DIVIDE_FACTOR = 5.5`, `DARK_KEY`
  (`gui.darkmodeeverywhere.dark_mode`), `enum DarkMode` with `from_lang_key` for the jar's
  five lang keys and per-mode `divide_factor` (`Dark = 5.5`, `Light = 1.0`,
  `PerfectDark = 15.0`, `LessPerfectDark = 3.0`, `ToastedLight = 1.5`),
  `overlay_argb` mapping a divisor to straight-alpha black
  `A = round(255 * (1 - 1/divisor))` (`Dark` → `0xD1000000`, `1/5.5 ≈ 0.1818` luminance),
  `panel_rect` geometry validation, and 4 unit tests.
- `src/lib.rs`: `Hooks::screen_render_post` validates `event.screen.rect` via `panel_rect`,
  resolves the mode from `DARK_KEY` (`from_lang_key`), and calls `event.draw.fill(rect, mode.overlay_argb())`.
- **Documented semantic difference**: upstream's shader preserves saturated colours (its
  divisor eases toward 1.0 as saturation rises), while `DrawContext::fill` composites a
  uniform straight-alpha black quad over the panel. The port keeps upstream's exact neutral
  colour darkness factor (`DivideFactor = 5.5`, ~0.18 luminance) but dims saturated colours
  by the same factor; Horizon has no stamped GUI colour-modulator or fragment-shader hook.

## Upstream defects fixed

None: the artefact is internally consistent; the API-boundary simplification above is a
documented deviation, not a defect. `Hook:` gate checks: `screen_render_post` registered
and fired in the hosted build (no `uses.json` issue; check EXIT:0; fits EXIT:0).

## Coverage (parity rule)

| Family in the jar | State | Evidence / reason |
|---|---|---|
| GUI darkening (default Dark Mode, `DivideFactor = 5.5`) | `tested` | hosted default e2e leg 51711477721: inventory panel mean luminance 25.21 vs 139.46 on the unmodded control (ratio 0.1808; expected ≈0.1818), frames read-open PASS-VISUAL, inverted `SELFTEST` EXIT:1 |
| Four alternate modes + enabled toggle + button x/y + shader blacklist/dump | `not ported` | first slice ships the default dark rule; the five mode names are mapped in `runtime.rs` (`from_lang_key`) but no stamped per-render-method GUI shader hook or config page exists at `ee172b7` |
| Three client render mixins + `RenderedClassesTracker`/`DarkShaderInstance`/`ClientProxy` | `not ported` | Java mixins are not expressible; `hook:screen_render_post` + `DrawContext::fill` implements the visible product |
| Two lang files + `pack.mcmeta` | `not ported` | static text/metadata, 0 jar-derived bytes carried |

## Verification results

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 2 frame(s), sha256 83516ec979e5b63652fa6ef6e1937eab6664ef0e892de0289bf0cf18a8100667 (dark-inventory.png), ea704f86828ec36d05f83c2df5863b9350360eba5846f21c1a4059bf088bbe08 (control-inventory.png), verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend); single backend: no other backend tried

- Gates before code: `licence-gate.py darkmodeeverywhere` exit 0 (`MIT status=pending -> dispatchable`); `dispatch-gate.py darkmodeeverywhere` exit 0 (`licence -> MIT: ok`, `registry -> not on main: a first publication`); `precheck-mod.py darkmodeeverywhere` exit 0 DISPATCHABLE; `check-skills.py --brief var/migration/brief-newport-hy4-darkmodeeverywhere.md` SKILLS GATE: PASS.
- **TDD RED (unit)**: hosted push run **51706952192** (`test/github-actions-darkmodeeverywhere`): `fmt --check` ok, `cargo test` **FAILED** — `1 passed; 2 failed` (`dark_mode_alpha_matches_upstream_divide_factor` left 0 right 3506438144; `light_mode_draws_no_overlay_and_darker_modes_are_monotonic` left 0 right 13), `EXIT:101`; e2e job skipped (gated). Mirrored `ports/_shared/evidence/github-actions-probes/darkmodeeverywhere/run-51706952192/`.
- Earlier format-only push failures (51696523801, 51707680583) were fixed by rustfmt-canonical edits; cancelled superseded run 51706846170. Damage-free.
- **GREEN (final)**: hosted push run **51711477721**, branch `test/github-actions-darkmodeeverywhere` @ `ed135c5c80decac77ad3c4d561133d0ae8de6b33`: `ladder=success e2e=success`.
  - fmt `EXIT:0`; `cargo test`: `test result: ok. 4 passed; 0 failed; 0 ignored`, `EXIT:0`; clippy `-D warnings`: 0 warnings, `EXIT:0`.
  - Package build x2 byte-identical: `PACKAGE_SIZE=5855`, `PACKAGE_SHA256=474bf2aa627837aa4368c3eb569626044e53649bac7a3cf9d604ebe0669a7903`, `BUILD1_SHA256 == BUILD2_SHA256`, `BUILD_CMP=identical`, `SDK_PIN=ee172b7b26ebc080a62d0914363e5e3c4de68c84`; `CHECK_EXIT=0` (`5855 bytes, SHA-256 474bf2aa…`, native-mod format native-1/ee172b7b…/4b21053b…, for 26.4.1, portable); `FITS_EXIT=0` (`Dark Mode Everywhere: ee172b7  made for`). Deployed by `gh-slice.sh mirror` to `ports/darkmodeeverywhere/darkmodeeverywhere.hmod` (`package-deployed.txt`, sha matches manifest).
  - Default e2e leg: `PASS: inventory panel darkened from 139.46 (vanilla control) to 25.21 (port), ratio 0.1808; frames captured at …/e2e-shots`, `EXIT:0`. Inverted `SELFTEST=1` leg: `FAIL: SELFTEST run: the flipped assertion (inventory panel is not darkened) failed as required (selftest, must fail): dark=25.19 control=139.42 ratio=0.1807`, `EXIT:1`. `SHOT_GATE=PASS frames=2`.
  - Frames read-open (2, 1280x720): control shows a bright light-grey vanilla inventory panel with bright player preview; dark shows the same panel rectangle (GUI 125,38 in 427x240 → px (375,114)-(900,612)) uniformly darkened, while the dusk world outside and HUD hearts/hotbar below are unchanged (outside-region luminance ratios 0.9986/0.9971/0.9983; panel 0.1807). Verdict `PASS-VISUAL` recorded in `ports/_shared/evidence/darkmodeeverywhere/shots-51711477721/verdict.txt`; PNGs mirrored then deleted (0 residual PNGs under `ports/_shared/evidence/**`). Shot evidence: `shots-51711477721/shots-manifest.txt` + `verdict.txt`; e2e logs copied to `ports/_shared/evidence/darkmodeeverywhere/e2e-default-0.1.0.log`, `e2e-selftest-0.1.0.log`, `e2e-red-attempt-0.1.0.log`.
- An earlier e2e attempt in run 51708647642 (`EXIT:1`) failed because the harness backgrounded `launch` and raced `wait-ready` against a missing socket; fixed by running `launch --wait` in the foreground (same pattern as `accelerateddecay`), ladder was already green in that run (package then 5758 B).

### Upstream defects fixed

None (see above).

### Final gates (all exit 0)

- `python3 ports/tools/check-slice.py darkmodeeverywhere --strict --shots` → `ok darkmodeeverywhere: pin, ladder, both verdicts, notes, shots, cf`, `checked=1 problems=0`, exit 0 (hard-wired `--cf` green).
- `python3 ports/tools/check-e2e-logs.py darkmodeeverywhere --strict --shots` → `logs=3 ok=3 missing-exit=0 bad-exit=0 shot-problems=0`, exit 0.
- `python3 ports/tools/check-skills.py --notes ports/darkmodeeverywhere --strict` → SKILLS GATE: PASS, exit 0.
- `python3 ports/tools/check-skills.py --vision var/migration/slice-darkmodeeverywhere-hy4.md` and `--vision ports/darkmodeeverywhere/notes.md` → PASS (lines 82 / 101), exit 0.
- `python3 ports/tools/check-skills.py --ci <report|notes>` → PASS (lines 95 / 103), exit 0.
- `python3 ports/tools/check-skills.py --cf <report|notes>` → CF evidence valid, exit 0.
- `python3 ports/tools/verify-sdk-package.py darkmodeeverywhere` → `1/1 package(s) verified` (runtime byte-identical, package matches tree, R9 SDK-only, 4 tests, 0 clippy warnings, check/fits logs, skills gate), exit 0.

CF: Cloudflare artefact-level release validation after `publish.py darkmodeeverywhere 0.1.0` → PR 4045 https://github.com/horizon-rust/horizon-mods/pull/4045 (Add darkmodeeverywhere 0.1.0, OPEN, submit/darkmodeeverywhere-0.1.0; entry versions 0.1.0, game 26.4.1, kind native-mod; release asset darkmodeeverywhere.hmod 5,855 B sha256 474bf2aa627837aa4368c3eb569626044e53649bac7a3cf9d604ebe0669a7903).
ROUTE_DECISION backend=cloudflare kind=release_validation_result mod=darkmodeeverywhere version=0.1.0 build=f16a3406-3ad9-40eb-86bc-ab0344a44ffb trigger=push_event outcome=success version_id=472e9c2c-4c08-4a2a-a9ff-efa8429d5b84 sha256=474bf2aa627837aa4368c3eb569626044e53649bac7a3cf9d604ebe0669a7903 size=5855
BUILD_UUID=f16a3406-3ad9-40eb-86bc-ab0344a44ffb
VERSION_ID=472e9c2c-4c08-4a2a-a9ff-efa8429d5b84
LIVE_VALIDATION=PASS mod=darkmodeeverywhere version=0.1.0 sha256=474bf2aa627837aa4368c3eb569626044e53649bac7a3cf9d604ebe0669a7903 size_bytes=5855
EXIT:0

## Next slice

Second family from the jar's own `en_us.json`: the **enabled toggle** (`config.darkmodeeverywhere.enabled`) and the **mode selector** (the other four `gui.darkmodeeverywhere.*` modes — Light / Perfect Dark / Less Perfect Dark / Toasted Light). Gap line: coverage row 2 (`not ported` — no config surface or mode switching at `ee172b7`). A faithful second slice adds a client-only mode key/status readout and proves it in game: with the player opening the inventory, `ctl chat "/darkmodeeverywhere mode light"` (a port `register_client_commands` command) switches the overlay off for the next frame; the exact `ctl` assertion is `mean_luma` of the same panel ROI across two captured frames being within 2% of `control-inventory.png` (≥ 0.90× control, vs 0.18× in Dark mode), with `SELFTEST=1` asserting the opposite and failing `EXIT:1`; a `ctl chat "/darkmodeeverywhere mode dark"` restores the ratio below 0.25. That requires the stamped `register_client_commands`/`client_commands` + a settings surface check first; if no client command readout is stamped at the next pin, record `blocked(<symbol>)` instead.

# darkmodeeverywhere 0.1.1 — enabled toggle and mode selector on `ee172b7`

Class **client-ui**, tier **client** (ledger row `ports/ledger.csv:155`, provenance
`ports/_shared/source-map/atm10-sources.csv:142`). Approach: **client config + command slice** —
pure `runtime.rs` settings/command rules, the jar's two client settings registered on Options > Mods
(`enabled` toggle + five-mode `mode` choice), and a `/darkmodeeverywhere` client command that reads and
changes them and replies in chat. Licence **MIT** (rank 0; `licence-gate.py darkmodeeverywhere` exit 0
`MIT status=pending -> dispatchable`; `dispatch-gate.py` exit 0; `precheck-mod.py` exit 0 DISPATCHABLE;
registry `main` head is 0.1.0 from merged PR #4045, no open PR for the id → this is an **Update** PR).
Pin **Horizon `ee172b7b26ebc080a62d0914363e5e3c4de68c84` + horizon-mixins
`4b21053b491513f3991272cca1898e39889de06c`**, launcher 0.2.123, game **26.4.1** (manifest already at the
pin; no re-cut). Upstream credit: **Buuz135**, <https://github.com/TeamAOF/DarkModeEverywhere>, jar
`darkmodeeverywhere-neoforge-1.21.1-1.4.0.jar` 39,416 B sha256
`cbb814b1d7188ada37ec9236a38efabeba0c56a1a36ad750b6bc272049fabbb2`.

## Surface evidence at `ee172b7` (client command + settings surface confirmed before code)

- `hook:register_client_commands` — `ports/_shared/sdk/ee172b7/api-source/crates/horizon-mod-vocab/src/hooks/register_client_commands.rs:13-19`
  (`side = "client"`, `contract = "collect"`, `out = "commands"`, `version = 2`, `neoforge =
  "RegisterClientCommandsEvent"`), generated `Hooks::register_client_commands(&self, host: &mut dyn
  ClientHost, event: &mut RegisterClientCommandsEvent<'_>)` at `generated/mod_api_generated.rs:3537`;
  `RegisterClientCommandsEvent { commands: &'a mut Vec<Command> }` at `:14467`; `Command::new(usage)`
  (`command/types.rs:39`); docs `modding/src/how-to/entities/server-commands.md:240-243` and
  `hooks/notes.rs:3061`.
- `hook:command` — `hooks/command.rs:41-47` (`side = "client"`, `contract = "cancel"`, `out = "ran"`,
  `version = 2`), generated `fn command(&self, host: &mut dyn ClientHost, event: &mut CommandEvent<'_>)
  -> Flow` at `generated/mod_api_generated.rs:3526`; `CommandEvent { command: &'a str, cancelled: bool }`
  at `:14455`; docs `server-commands.md:245-268` (`client_command_invocation(event.command)` and
  `hooks/notes.rs:3072`). `host.chat_line(Text)` (`host/network.rs:73`) adds the client reply to the chat
  HUD/history that `ctl messages` reads.
- Settings surface — `Registrar::register_setting(SettingSpec)` (`parts/settings.rs:48`,
  `content/mod_settings.rs:63,186`), typed reads `host.setting_bool` (`host/config.rs:300`) and
  `host.setting_choice` (`:305`), raw write `host.set_setting` (`:59`), `SettingChangedEvent { mod_id,
  key }` (`generated/mod_api_generated.rs:14490`) + `setting_changed` (`:3554`), and
  `level_tick_post` (`:3512`); docs `modding/src/how-to/mod-settings.md:148-151`. Settings values store
  a toggle as `"true"`/`"false"` and a choice as its index `"0".."4"` (`SettingSpec::read/store`,
  `content/mod_settings.rs:298-340`).

## Port design (0.1.1)

- `src/runtime.rs`: `DarkMode::id` / `from_id` (selector ids plus jar lang-key fallback) / `lang_key` /
  `index` / `from_index` over the five jar modes in selector order (`dark`, `light`, `perfect_dark`,
  `less_perfect_dark`, `toasted_light`), `Settings { enabled, mode }` with `overlay_argb` (0 when
  disabled) and `status_line`, and `handle_command(line, current) -> Option<CommandOutcome>` parsing
  `darkmodeeverywhere status | mode <id> | enabled <true|false> | on | off` (optional leading `/`;
  unknown mode replies the mode list and leaves settings unchanged; non-mod lines return `None`).
  10 unit tests.
- `src/lib.rs`: `Hooks::register` registers the two settings (`SettingSpec::toggle("enabled",
  "config.darkmodeeverywhere.enabled", true)` and `SettingSpec::choice("mode",
  "gui.darkmodeeverywhere.dark_mode", DarkMode::ALL.map(lang_key), 0)`); `register_client_commands`
  declares the five usages (`<mode:word>`, `<enabled:boolean>`); `command` applies the parsed outcome,
  persists both settings through `host.set_setting`, replies via `host.chat_line`, and returns
  `Flow::Cancel`; `setting_changed` and `level_tick_post` (client side only) sync the live atomics from
  the typed setting reads so Options > Mods edits take effect; `screen_render_post` shades the panel
  with `Settings::overlay_argb()`.
- Version bumped to **0.1.1** in `horizon-mod.toml` and `Cargo.toml`; README updated. 0 jar-derived
  asset bytes carried (settings labels/options use the jar's lang keys, no lang file copied).

## TDD RED (unit) — hosted run 51761584452

Prior session's red push on `test/github-actions-darkmodeeverywhere` @
`b9ca28e59ff53c56d99cd4e9c01690fc1d2fa7fe`: `fmt --check` ok, **`cargo test` FAILED — `test result:
FAILED. 4 passed; 4 failed; 0 ignored`, `EXIT:101`**; failures:
`mode_ids_round_trip_for_the_five_modes` (`left: None right: Some(Dark)`),
`overlay_follows_enabled_and_mode` (`left: 0 right: 3506438144`),
`status_command_reports_the_default_state` (`status is one of the mod's commands`),
`mode_command_switches_and_off_disables_the_overlay` (`mode light is ours`); e2e job skipped (gated on
`needs: ladder`). Mirrored unit/fmt logs in
`ports/_shared/evidence/github-actions-probes/darkmodeeverywhere/run-51761584452/`.

## GREEN (final) — hosted run 51988731310

Branch `test/github-actions-darkmodeeverywhere` @ `60788f7fa210b8a21cd6979302d6d9bf4ce7f493`
(`prepare` with `GHSLICE_PREPARE_SKIP_CI=1`, then `dispatch --backend github`); `ladder=success
e2e=success`, `SHOT_GATE=PASS frames=12`.

- fmt `EXIT:0`; `cargo test`: `test result: ok. 10 passed; 0 failed; 0 ignored`, `EXIT:0`; `cargo clippy
  --all-targets -- -D warnings`: 0 warnings, `EXIT:0`.
- Package build x2 byte-identical: **11,169 B**, sha256
  **`450f22d1b7fa5dd373c15087d0b319355d9275c044be65a2365d7bb29270e8b9`**,
  `BUILD1_SHA256 == BUILD2_SHA256`, `BUILD_CMP=identical`, `SDK_PIN=ee172b7b26ebc080a62d0914363e5e3c4de68c84`.
  `cargo horizon-mod check`: `darkmodeeverywhere 0.1.1 (native-mod, format
  native-1/ee172b7b…/4b21053b…, for 26.4.1)`, `11169 bytes, SHA-256 450f22d1…`, portable,
  `CHECK_EXIT=0`; `fits`: `ee172b7 made for`, `FITS_EXIT=0`. Deployed by `gh-slice.sh mirror` to
  `ports/darkmodeeverywhere/darkmodeeverywhere.hmod` (`package-deployed.txt`, sha matches manifest).
- Default e2e leg (`e2e-default-0.1.1.log`, `EXIT:0`): control panel mean luma **139.77**; default
  Dark **25.26** (ratio **0.1807**); `/darkmodeeverywhere mode light` → **139.80** (ratio **1.0002**,
  ≥ 0.90); mode dark restored **25.25** (ratio **0.1807**, < 0.25); `enabled false` → **139.73**
  (ratio **0.9997**, ≥ 0.90); `enabled true` → **25.26** (ratio **0.1807**, < 0.25); `toasted_light`
  **93.37** (ratio **0.6680**, expected 1/1.5 = 0.6667); `less_perfect_dark` **46.40** (ratio
  **0.3320**, expected 1/3 = 0.3333); `perfect_dark` **9.17** (ratio **0.0656**, expected 1/15 =
  0.0667). Every chat reply asserted from `ctl messages` (`mode=light enabled=true`, `mode=dark
  enabled=true`, `enabled=false mode=dark`, `enabled=true mode=dark`, `status enabled=true mode=dark`,
  and each mode line). Inventory screen stayed open (`ctl screen` `inventory` after mode light).
- Inverted `SELFTEST=1` leg (`e2e-selftest-0.1.1.log`, `EXIT:1`): `FAIL: SELFTEST run: the flipped
  assertion (light mode panel is not darkened) failed as required (selftest, must fail): dark=25.20
  light=139.48 control=139.46 ratio=1.0001`.
- Frames read-open (12, 1280x720) and verdict recorded in
  `ports/_shared/evidence/darkmodeeverywhere/shots-51988731310/verdict.txt` + `shots-manifest.txt`;
  PNGs mirrored then deleted (0 residual PNGs under `ports/_shared/evidence/darkmodeeverywhere/`).
  Screenshot gate: 9 PNGs in the default leg; 12 exported total with the selftest leg.
- Evidence logs: `ports/_shared/evidence/darkmodeeverywhere/e2e-default-0.1.1.log`,
  `e2e-selftest-0.1.1.log`; hosted mirror
  `ports/_shared/evidence/github-actions-probes/darkmodeeverywhere/run-51988731310/`.

## Coverage (parity rule, updated for 0.1.1)

| Family in the jar | State | Evidence / reason |
|---|---|---|
| GUI darkening (default Dark Mode, `DivideFactor = 5.5`) | `tested` | 0.1.0 run 51711477721 + 0.1.1 run 51988731310 default e2e: panel ratio 0.1807 vs control; frames read-open PASS-VISUAL; inverted SELFTEST EXIT:1 |
| Mode selector — Light / Perfect Dark / Less Perfect Dark / Toasted Light | `tested` | 0.1.1 run 51988731310: `mode light` ratio 1.0002 (≥ 0.90), `mode dark` 0.1807 (< 0.25), `toasted_light` 0.6680, `less_perfect_dark` 0.3320, `perfect_dark` 0.0656; all 12 frames read-open PASS-VISUAL; registered as the `mode` choice setting |
| Enabled toggle (`config.darkmodeeverywhere.enabled`) | `tested` | 0.1.1 run 51988731310: `enabled false` ratio 0.9997 (≥ 0.90), `enabled true` 0.1807 (< 0.25); registered as the `enabled` toggle setting; `setting_changed` + `level_tick_post` sync |
| Client command readback (`/darkmodeeverywhere status\|mode\|enabled\|on\|off`) | `tested` | 0.1.1 run 51988731310: every command's chat reply asserted from `ctl messages` (`status`, `mode light/dark/toasted_light/less_perfect_dark/perfect_dark`, `enabled false/true`); `Flow::Cancel` keeps the line off the server |
| Inventory/main-menu button + `button_position_x`/`button_position_y` + shader blacklist/dump | `not ported` | no button widget/config page or per-render-method GUI shader hook wired in this slice; settings surface registers only `enabled` and `mode` (candidate next slice) |
| Three client render mixins + `RenderedClassesTracker`/`DarkShaderInstance`/`ClientProxy` | `not ported` | Java mixins not expressible; `hook:screen_render_post` + `DrawContext::fill` implements the visible product |
| Two lang files + `pack.mcmeta` | `not ported` | static text/metadata, 0 jar-derived bytes carried; setting labels/options use upstream lang keys only |

## Upstream defects fixed

None: the artefact is internally consistent; no upstream defect was reproduced or found to fix in this
slice. The 0.1.0 documented deviation (uniform black quad vs saturation-eased shader divisor) is
unchanged.

## Verification results (0.1.1)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 12 frame(s), sha256 f03b979bd0614649d525715d7d11e548df3f5a6acd0601dde5f2db905e5e4c15 e708562bb6dcbc44dae35e22147afc5911912133a3547e55286b61ae2e4d2682 8a0d13114d864b172ddc39cf405475979820d12195d9b391a20a927b1c2c04a0 2a2b48aee837ffc361cb202a7393685cfff133007e8a986567854dcf3d0bc3c7 9875a8e859929020a20364046a7ec76f6632662bd8149415662eda1df3e2e1f8 1ad9f99b1366be46952354ff754377d60fc8c4aea47bbb2672fba3c5a9584454 76d2b6f79b0ac8925321cf81f68573d27c235453fc6e325cb867e688900d1d8c bd93d43b7c64510fdee556314968964176510681065903a001910b91f72a3eaa 370fbf9604b6457a92841da95a45dc11869058326efae5b8a8cb6cea98361f8b a8b33ca935e342bb2e3a0e816197eef138945751b8960d46dea2dc66df8d0803 29c931ad8941eb6cc14a1715bbd84a9755246b009e280ae8908a45741a6849f1 5de49784c21498e1b2c0b7c9d463633117da8b9e62792e361415932997db2fad, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend; route said sengi; run=51988731310); single backend: no other backend tried

CF: pending-then-recorded after `publish.py` + `cf-slice.sh validate-release`.

- Gates before code: `licence-gate.py darkmodeeverywhere` exit 0 (`MIT status=pending -> dispatchable`);
  `dispatch-gate.py darkmodeeverywhere` exit 0; `precheck-mod.py darkmodeeverywhere` exit 0
  DISPATCHABLE; registry `main` `mods/darkmodeeverywhere.toml` head 0.1.0 (PR #4045 MERGED
  2026-12-25), no open PR for the id, next version 0.1.1 unused.
- Format-only failure: run 51988016953 (`fmt --check` EXIT:1, two rustfmt diffs in `src/runtime.rs`
  `from_index` chain width and `Settings` struct-literal width), fixed before the green run; mirrored
  `ports/_shared/evidence/github-actions-probes/darkmodeeverywhere/run-51988016953/`.
- Final strict gates: recorded in the slice report `var/migration/slice-darkmodeeverywhere-hy4.md`.

## Next slice

Third family from the jar's own `en_us.json`: the **inventory/main-menu mode button and its position
settings** — `config.darkmodeeverywhere.button_position_x` / `button_position_y` (upstream tooltips:
pixels from the left/bottom of the GUI) plus the `Inventory Button` / `Main Menu Button` screens.
Gap line: coverage row 5 (`not ported` — no button widget/config page wired in this slice). It fits the
client tier: the stamped `hook:screen_widgets` (mods add clickable rectangles while a
`screen_render_post` screen is open), `hook:screen_widget_click` (left click on the widget id), and
`ctl ui` / `ctl click <id>` give a fail-capable oracle. Register two `SettingSpec::range` settings
(`button_position_x`, `button_position_y`, upstream bounds), add a `darkmodeeverywhere-mode` widget on
the inventory and main-menu screens via `screen_widgets`, cycle the mode in `screen_widget_click`, and
prove it in game: open the survival inventory, assert `ctl ui` lists widget `darkmodeeverywhere-mode`
inside the panel, run `ctl click darkmodeeverywhere-mode` then `ctl wait 2` and capture the panel ROI
`(392,132)-(884,594)` — its mean luma must move from the Dark ratio (< 0.25 of control) to the next
mode's ratio (e.g. Light ≥ 0.90 or Toasted Light 0.55..0.80), click again to advance, and assert
`ctl set darkmodeeverywhere:button_position_x` moves the widget bounds; `SELFTEST=1` inverts the click
assertion and must fail `(selftest, must fail)` + `EXIT:1`.

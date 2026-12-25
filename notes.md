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
  - Visual: frames read-open (2, 1280x720): control shows a bright light-grey vanilla inventory panel with bright player preview; dark shows the same panel rectangle (GUI 125,38 in 427x240 → px (375,114)-(900,612)) uniformly darkened, while the dusk world outside and HUD hearts/hotbar below are unchanged (outside-region luminance ratios 0.9986/0.9971/0.9983; panel 0.1807). Verdict `PASS-VISUAL` recorded in `ports/_shared/evidence/darkmodeeverywhere/shots-51711477721/verdict.txt`; PNGs mirrored then deleted (0 residual PNGs under `ports/_shared/evidence/**`). Shot evidence: `shots-51711477721/shots-manifest.txt` + `verdict.txt`; e2e logs copied to `ports/_shared/evidence/darkmodeeverywhere/e2e-default-0.1.0.log`, `e2e-selftest-0.1.0.log`, `e2e-red-attempt-0.1.0.log`.
- An earlier e2e attempt in run 51708647642 (`EXIT:1`) failed because the harness backgrounded `launch` and raced `wait-ready` against a missing socket; fixed by running `launch --wait` in the foreground (same pattern as `accelerateddecay`), ladder was already green in that run (package then 5758 B).

### Upstream defects fixed

None (see above).

### Final gates

See the slice report `var/migration/slice-darkmodeeverywhere-hy4.md` (filled after publish).

CF: pending-then-recorded after `publish.py` + `cf-slice.sh validate-release`.

## Next slice

Second family from the jar's own `en_us.json`: the **enabled toggle** (`config.darkmodeeverywhere.enabled`) and the **mode selector** (the other four `gui.darkmodeeverywhere.*` modes — Light / Perfect Dark / Less Perfect Dark / Toasted Light). Gap line: coverage row 2 (`not ported` — no config surface or mode switching at `ee172b7`). A faithful second slice adds a client-only mode key/status readout and proves it in game: with the player opening the inventory, `ctl chat "/darkmodeeverywhere mode light"` (a port `register_client_commands` command) switches the overlay off for the next frame; the exact `ctl` assertion is `mean_luma` of the same panel ROI across two captured frames being within 2% of `control-inventory.png` (≥ 0.90× control, vs 0.18× in Dark mode), with `SELFTEST=1` asserting the opposite and failing `EXIT:1`; a `ctl chat "/darkmodeeverywhere mode dark"` restores the ratio below 0.25. That requires the stamped `register_client_commands`/`client_commands` + a settings surface check first; if no client command readout is stamped at the next pin, record `blocked(<symbol>)` instead.

# Дымок — Task 7: reference visuals, Wanted/Prison and expedition event

## Result

Task 7 is integrated into the existing playable loop:

`MainMenu → LoungeHub → ExpeditionMap (event / groups / crates / exit) → BattleScene → ExpeditionMap → LoungeHub`

The combat HUD, hub HUD, party/building screens and justice screen now use the supplied character portraits. Wanted and Prison are functional consequences, and each expedition rolls one interactive event. The existing Task 5/6 flow and all seven test suites remain green.

No files under `GDD_MD`, `Reference`, `CharacterReference`, `Gemini_Character_Ref` or `ChatReference` were modified.

## Visual references and portraits

### Source assets

- `assets/refs/Characters.jpg` — copied from `C:\DymokGame\Gemini_Character_Ref\Characters.jpg`.
  - 2048×2048 character sheet, 3×3 bust grid.
  - Mapping used for the 256×256 nearest crops:
    - R1C1 Новенький → `newcomer.png`
    - R1C2 Руслан → `ruslan.png`
    - R1C3 Таня → `tanya.png`
    - R2C1 Лиза → `liza.png`
    - R2C2 Марго → `rita.png`
    - R2C3 Женя → `zhenya.png`
    - R3C1 Важилов → `vanjilov.png`
    - R3C2 Артём → `artem.png`
    - R3C3 Илья Парижка → `ilya.png`
- `assets/refs/Lounge.jpg` — copied from `Gemini_Character_Ref\Lounge.jpg`.
  - 928×1152 stylized top-down lounge reference, used as a dimmed backdrop.
  - Runtime lounge zones and collisions remain procedural; the image is reference art, not a production tilemap.
- `assets/generated/portraits/*.png` — nine 256×256 crops.
  - Import: lossless, no mipmaps, nearest-compatible filtering.
  - `PortraitView` uses a procedural initials/color fallback if a texture is unavailable.

### UI integration

- `src/ui/PortraitView.gd` — reusable portrait control; no early-call crash.
- `src/ui/SandboxHUD.gd` — portraits in party cards, timeline chips and the active-actor card; active chip contrast fixed.
- `src/ui/WorldHUD.gd` — four active-party portraits in the top row; status line includes WANTED / PRISON / CRIMINAL RECORD.
- `src/ui/BuildingModal.gd` — assigned NPC portrait and fallback staff portraits.
- `src/ui/PartyModal.gd` — portrait beside every ally selection.
- `src/world/LoungeHub.gd` — dimmed reference background behind the procedural lounge; zones, player and collision remain interactive.
- `src/ui/JusticeModal.gd` — Wanted and Prison screen.

## Wanted and Prison

### Wanted

- `GameState.start_wanted()`, `get_wanted_status()`, `pay_wanted_bribe()` and `clear_wanted()`.
- Default `wanted_runs_left = 3`, reason `Патрули НСК`.
- `complete_expedition(success)` decrements Wanted **only on success**, as requested.
- Failed expeditions and surrenders do not reduce Wanted.
- Justice modal exposes:
  - bribe (450 Tugriki placeholder),
  - clear by quest,
  - dev wanted trigger.
- Hub HUD shows the remaining wanted runs.

### Prison

- `GameState.apply_prison()`, `get_prison_status()`, `pay_prison_bail()`.
- Prison sentence:
  - blocks hub queue progress while prison cycles are being served,
  - carries a Tugriki fine,
  - applies temporary «Судимость» (accuracy/initiative penalty) for the configured number of runs.
- Bail is available; serving/advancing prison is available from the Justice screen.
- `TacticalSandbox` applies the «Судимость» penalty to expedition allies.
- Dev buttons allow setting Wanted/Prison for E2E checks.

### Config

All new unapproved values live in `src/combat/CombatBalanceConfig.gd`, including:

- `hub_wanted_bribe_tugriki`
- `hub_prison_bail_tugriki`
- `hub_prison_debuff_runs`
- `hub_prison_debuff_accuracy`
- `hub_prison_debuff_initiative`
- event reward fields

## Random expedition event

`src/core/GameState.gd` defines two events:

- `phone_call` — «Звонок из сотовой связи»
- `dzen_sink` — «Раковина Дзена»

`roll_expedition_event(seed)` selects one when an expedition starts. `ExpeditionMap` displays an icon/inspect hotspot; clicking opens `ExpeditionEventModal`. A choice resolves once and persists in the expedition buffer:

- loot (Tugriki/Zhizha),
- materials (wood/building materials/stone),
- temporary expedition buff,
- event choice/resolved state.

Verified live with `dzen_sink` / «Починить и забрать»: buffer gained `zhizha=1`, `stone=1`, temp buff «Дзен»; the event then displayed as resolved.

## Tests

| Suite | Checks | Failures |
|---|---:|---:|
| `test_grid_logic.gd` | 49 | 0 |
| `test_combat_core.gd` | 73 | 0 |
| `test_v014_systems.gd` | 104 | 0 |
| `test_v017_systems.gd` | 69 | 0 |
| `test_v018_systems.gd` | 110 | 0 |
| `test_v019_slice.gd` | 70 | 0 |
| `test_v020_e2e_loop.gd` | 53 | 0 |
| **Total** | **528** | **0** |

- `--import --quit`: clean.
- LoungeHub and ExpeditionMap scenes: headless start clean.
- New `tests/test_v020_e2e_loop.gd` covers:
  - Wanted success/failure rules,
  - prison queue freeze, fine, bail and debuff,
  - event selection/resolution and buffer persistence,
  - expedition victory/defeat reward math,
  - portrait/UI data invariants available without rendering.
- Godot printed harmless dummy-renderer RID leak notices on exit for some suites; no test failures.

## Web build and Playwright E2E

Build:

- Web export succeeded to `build/web`.
- `web_pwa/apply_to_build.ps1` applied.
- `build/web/sw.js`: `CACHE_VERSION = 'dymok-v7-task7'`.
- `build/web/manifest.webmanifest`: `"orientation": "landscape"`.
- `project.godot`: `display/window/handheld/orientation=0`.

### Desktop 1280×720

Live browser flow:

- Lounge shows the reference backdrop, four party portraits and the «Дела» button.
- Justice modal opened; dev prison applied `cycles=2`, `fine=300`, `debuff=2`; HUD reflected the status.
- Expedition event `dzen_sink` resolved via «Починить и забрать»; buffer changed as described above.
- Victory: weak training client defeated through the normal UI; returned to ExpeditionMap; buffer had `xp=45`, `tugriki=35`, materials and defeated group; exit to Lounge produced:
  - `success=true`
  - `xp=45`
  - `tugriki=35`
  - `wanted_runs_left` 3 → 2
  - expedition day advanced.
- Defeat/surrender: second expedition earned `xp=45` from the first group, then entered the resellers group, surrendered and confirmed; returned to Lounge with:
  - `success=false`
  - `xp=14` (30% of 45)
  - `tugriki=0`, no loot
  - Wanted remained 2
  - day advanced.
- No console errors or page errors.

### Mobile 844×390, `hasTouch: true`

A dedicated Playwright context was created with:

- viewport `844×390`
- `isMobile: true`
- `hasTouch: true`
- `deviceScaleFactor: 2`

Checks:

- New game → weapon selection → LoungeHub worked.
- World HUD buttons rendered at **45.5 CSS px** height (≥44).
- Global rotate overlay stayed hidden in landscape.
- Full live cycle repeated:
  - expedition, weak client defeated, exit to Lounge: `success=true`, `xp=45`, `tugriki=35`, Wanted 3→2;
  - second expedition, group defeated, resellers surrender: `success=false`, `xp=14`, `tugriki=0`, Wanted stayed 2.
- Mobile battle HUD uses CSS-scaled coordinates; click checks used `window.__dymok_ui` screen coordinates.
- Console errors: 0; page errors: 0.
- Service worker controller present; manifest fetched orientation is `landscape`.

### Screenshots

Saved in `C:\DymokGame\Project\screenshots`:

- `task7_lounge_ref.png`
- `task7_justice.png`
- `task7_expedition_event.png`
- `task7_desktop_expedition.png`
- `task7_desktop_battle_after.png`
- `task7_desktop_victory_lounge.png`
- `task7_desktop_defeat_lounge.png`
- `task7_mobile_lounge.png`
- `task7_mobile_victory_map.png`
- `task7_mobile_victory_lounge.png`
- `task7_mobile_defeat_lounge.png`

## Files

### Created

- `assets/refs/Lounge.jpg`
- `assets/refs/Characters.jpg`
- `assets/generated/portraits/{newcomer,tanya,liza,rita,zhenya,artem,ruslan,vanjilov,ilya}.png`
- `src/ui/PortraitView.gd`
- `src/ui/JusticeModal.gd`
- `src/ui/ExpeditionEventModal.gd`
- `tests/test_v020_e2e_loop.gd`
- `screenshots/task7_*.png`

### Updated

- `src/core/GameState.gd`
- `src/combat/CombatBalanceConfig.gd`
- `src/combat/grid/TacticalSandbox.gd`
- `src/world/LoungeHub.gd`
- `src/world/ExpeditionMap.gd`
- `src/ui/SandboxHUD.gd`
- `src/ui/WorldHUD.gd`
- `src/ui/BuildingModal.gd`
- `src/ui/PartyModal.gd`
- `web_pwa/sw.js`

## Assumptions and limitations

- `Lounge.jpg` is concept/reference art, not a production pixel-art tilemap. It is intentionally dimmed; the playable floor remains procedural so existing zones, movement and collision are preserved.
- Portraits are cropped from the supplied sheet with neighbor sampling; individual animation frames or full-body sprites are not included.
- The first expedition group is a demo training encounter: one weak client at 5 HP, used to make the live victory path reliable in E2E. It is not a balance statement.
- Only two random expedition events are implemented; one is rolled per expedition. The event choice changes rewards/temporary buffs and persists until the expedition ends.
- Wanted reduction is tied to successful expeditions per user direction; the reason string is a placeholder.
- Prison is a vertical-slice implementation: queue freeze, fine, bail and temporary debuff; there is no separate crime/trial system yet.
- All new numeric balance values are placeholders in `CombatBalanceConfig.gd` until a later GDD balance pass.

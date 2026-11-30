# Дымок — Task 8: visual upgrade (GDD v0.20)

## Result

Task 8 is implemented on the existing GDD v0.20 vertical slice. The lounge now uses a clean generated floorplan, the roster and key NPCs use generated pixel sprites, the expedition map has atmospheric art and sprite markers, and the tactical battle has character sprites, a rendered arena backdrop, status/grid polish and combat VFX.

The visual layer does not change combat rules, damage formulas, AI, initiative, turn economy or save data.

## Image generation standard

The project image-generation standard is now **MAI-2.7 Flash**:

- API: `router.ai` / `POST https://routerai.ru/api/v1/images`
- model: `microsoft/mai-image-2.7-flash`
- `ROUTERAI_API_KEY` read from the environment
- assets stored under `assets/generated/`
- Godot import: Nearest filter, `mipmaps/generate=false`, no blur

This is fixed in the project `AGENTS.md`, the global OpenCode `AGENTS.md`, and `assets/generated/README.md`. The active `opencode.json` image-generation setting already points to the Flash model. No secret values are included in the report.

## Generated visual assets

- `assets/generated/lounge_clean.png` — 1365×768 clean full-bleed lounge floorplan. No readable text/signs/UI; the room layout follows the supplied `Lounge.jpg`.
- `assets/generated/expedition_bg.png` — 1365×768 Novosibirsk courtyard at night.
- `assets/generated/battle_bg.png` — 1365×768 isometric courtyard arena.
- `assets/generated/sprites/newcomer.png`, `tanya.png`, `liza.png`, `rita.png`, `zhenya.png`, `artem.png`, `ruslan.png` — 64×96 transparent full-body sprites based on the supplied portraits.
- `assets/generated/sprites/vanjilov.png`, `ilya.png` — key NPC sprites.
- `assets/generated/sprites/vlad.png`, `furniture.png`, `kirill.png` — staff sprites that replace the remaining grey procedural placeholders in the lounge.
- `assets/generated/sprites/enemy_client.png`, `enemy_reseller.png`, `enemy_dumydym.png` — enemy variants.
- `assets/generated/sprites/icon_crate.png`, `icon_phone.png`, `icon_sink.png`, `icon_group.png` — 96×96 transparent map icons.

All sprites are normalized to a common 64×96 canvas, use a limited palette and have transparent backgrounds. The generated single-frame sprites are animated in Godot through procedural idle, walk, attack, hit and KO poses.

## Lounge hub

`src/world/LoungeHub.gd` + `WorldActor.gd`:

- `lounge_clean.png` is the only hub backdrop; the old dim reference and all permanent room labels / `NPC:` / level labels / exit text are gone.
- Eight zone hitboxes follow the actual rooms in the clean floorplan. Permanent overlays are removed; a quiet proximity/hover marker and a HUD hint show the building/NPC/level only when relevant.
- Player starts on a clear corridor. Collision is limited to the outer boundary and meaningful furniture; the main routes between all rooms are connected.
- NPC/ally sprites are placed in the rooms: Artem, Liza, Ilya, Ruslan, Tanya, Rita, Zhenya, Vanjilov (when available), plus the player newcomer. Staff without a dedicated generated sprite keep a procedural fallback.
- `WorldPlayer.gd` uses the newcomer sprite with WASD/arrow and click movement, collision and camera behavior preserved.
- The mobile reward/failure toast is moved to the lower HUD band; it does not overlap the top lounge card row.

## Expedition map

`src/world/ExpeditionMap.gd`:

- `expedition_bg.png` is the atmospheric full-screen backdrop.
- Crates use `icon_crate`; the event uses `icon_phone` / `icon_sink` depending on the rolled event; enemy groups use `icon_group` plus enemy sprites.
- Player uses the newcomer sprite; map collision, click-to-move, crate loot, group encounters, event modal, exit and all debug coordinates are preserved.
- Hover/proximity outlines and HUD hints replace cluttered painted labels.

## Battlefield and VFX

`src/combat/grid/GridUnit.gd`:

- Generated ally/enemy `Sprite2D` textures replace the procedural body for known IDs.
- Mapping: roster IDs → `sprites/<id>.png`; `client_*` → `enemy_client`; `dealer*`/`reseller*` → `enemy_reseller`; `foe_*`/`dumydym*` → `enemy_dumydym`.
- Idle bob, walk bounce, attack lunge, cast pose, hit flash/shake and KO rotation are procedural and respect `visual_scale`.
- Existing HP/energy/shield bars, name plates, five status-category markers and depth sorting remain.

`src/combat/CombatVFX.gd`:

- Transient effects for hits, misses, projectiles, beams, casts, status bursts, AoE and Ultimates.
- Heavy/critical hits and Ultimates add screen shake; effects use `delta`/tweens so `x1/x2/x3` battle speed applies.
- Effects are drawn above the board, do not capture input and free themselves.

`src/combat/grid/TacticalSandbox.gd`:

- `battle_bg.png` rendered under the translucent diamond grid.
- Improved reachable/target/selected/LOS outlines, status readability and floor contrast.
- VFX hooks for attacks, skills, Ultimates and status effects; the existing combat logic and debug API are retained.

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
| `test_v021_visual_polish.gd` | 108 | 0 |
| **Total** | **636** | **0** |

- `--headless --import --quit`: clean.
- Headless `LoungeHub.tscn`, `ExpeditionMap.tscn`, `main.tscn` and `MainMenu.tscn`: clean startup.
- `test_v021_visual_polish.gd` checks backgrounds, normalized sprite dimensions/alpha, texture loading, icons, import settings, helper scripts and scene instantiation.
- Godot dummy renderer emits RID leak notices at shutdown for some test processes; no assertion or runtime failures.

## Web/PWA and Playwright

- Web export succeeded to `build/web`.
- `web_pwa/apply_to_build.ps1` applied.
- `CACHE_VERSION = 'dymok-v8-task8'`.
- Manifest: `"orientation": "landscape"`.
- `project.godot`: `display/window/handheld/orientation=0`.

### Desktop 1280×720

- Clean lounge rendered with generated art, player/NPC sprites, working HUD and no persistent room labels.
- Expedition map rendered with generated courtyard, sprite crates/groups/event markers and working exit.
- Battle rendered with generated arena, active-party ally sprites plus enemy sprites, VFX cast rings/floating feedback and readable status UI.
- Full live loop:
  - victory through a normal ranged skill; returned to expedition map; exit to lounge;
  - defeat through surrender; returned to lounge with failure summary;
  - reward/XP/Wanted/day values updated correctly.
- No console errors or page errors in the tested flow.

### Mobile 844×390 (`hasTouch`, DPR=2)

- New game → lounge → expedition → battle → victory/defeat loop passed.
- World HUD buttons measured **45.5 CSS px** (≥44).
- Mobile reward toast is in the lower HUD band and does not cover the top lounge card row.
- Screenshot exported at CSS size 844×390.
- Portrait 390×844: global rotate overlay becomes visible; returning to landscape hides it.
- No console errors or page errors.

## Screenshots

Saved in `C:\DymokGame\Project\screenshots`:

- `task8_lounge_clean.png`
- `task8_expedition_map.png`
- `task8_battle_sprites_vfx.png`
- `task8_mobile_844x390.png`
- `task8_portrait_rotate.png` (extra orientation check)

## Files

### Created

- `assets/generated/lounge_clean.png`
- `assets/generated/expedition_bg.png`
- `assets/generated/battle_bg.png`
- `assets/generated/sprites/{newcomer,tanya,liza,rita,zhenya,artem,ruslan,vanjilov,ilya,vlad,furniture,kirill,enemy_client,enemy_reseller,enemy_dumydym}.png`
- `assets/generated/sprites/{icon_crate,icon_phone,icon_sink,icon_group}.png`
- `src/world/WorldActor.gd`
- `src/combat/CombatVFX.gd`
- `tests/test_v021_visual_polish.gd`
- `task8_*.png` screenshots

### Updated

- `src/world/LoungeHub.gd`
- `src/world/WorldPlayer.gd`
- `src/world/ExpeditionMap.gd`
- `src/ui/WorldHUD.gd`
- `src/ui/SandboxHUD.gd`
- `src/ui/MainMenu.gd` (version label)
- `src/combat/grid/GridUnit.gd`
- `src/combat/grid/TacticalSandbox.gd`
- `web_pwa/sw.js`
- `AGENTS.md`
- `assets/generated/README.md`
- `MORNING_REPORT.md`

No files under `GDD_MD`, `Reference`, `CharacterReference`, `Gemini_Character_Ref` or `ChatReference` were modified.

## Assumptions and limitations

- Generated sprites are single-frame 64×96 images; Godot adds procedural pose animation rather than a hand-authored multi-frame sheet. This keeps the asset count and web build small.
- The lounge uses a static 16:9 generated backdrop stretched over the 1800×1000 hub world; gameplay zones and collisions are aligned to the visible rooms, but the art itself does not scroll independently per room.
- The expedition backdrop is a screen-space ambience layer; map markers and the player move over it as in the existing vertical slice.
- The first expedition group remains the intentional one-enemy / 5 HP E2E encounter, not a balance statement.
- Vlad, Kirill and Furniture now have generated staff sprites in the same 64×96 style; Vanjilov and Ilya are also generated. Any future unknown actor ID still falls back to the procedural silhouette.
- Battle background scale is calculated at scene start; live viewport resize is not a supported runtime path.
- All new numeric balance values remain in `CombatBalanceConfig.gd` placeholders where applicable.

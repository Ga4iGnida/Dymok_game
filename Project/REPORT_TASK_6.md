# Дымок — Task 6: playable vertical slice (GDD v0.19)

## Result

Implemented a playable loop:

`MainMenu → LoungeHub → ExpeditionMap → BattleScene (EXPEDITION) → ExpeditionMap → LoungeHub`

The existing `SANDBOX` battle remains available from the main menu and uses the same combat HUD.

## Implemented

### Balance and core state

- `src/combat/CombatBalanceConfig.gd`
  - `WORKING PRESET v2 — GDD v0.19`.
  - Ultimate charge per battle: attack `18`, skill `22`, item `15`, rest `15`, move `5`, damage taken `12`.
  - Hub values: building cap `10`, upgrade Tugriki/material steps, shop income, lounge XP, NPC speed/quality/quantity (cap `+75%`), wanted runs `3`, Vanjilov cycle `7`, prison fine/cycles, new-game resources, expedition rewards.
  - All unapproved numbers remain in this file.
- `src/core/GameState.gd` (autoload)
  - Wallet (Tugriki/Zhizha/Premii), materials (wood/building_materials/stone).
  - 7-hero roster from `RosterLoader`; levels, XP, points, weapon levels, unlocked passives, Ultimate charge, boss points.
  - Active party `1+3`, consumables, eight buildings, assigned NPCs, queues, day, wanted runs, prison state.
  - Expedition buffer: loot, materials, XP, defeated groups, position, active encounter.
  - Victory pays encounter loot/XP; defeat resets Ultimate charges and keeps 30% of accumulated XP with no loot.
  - Save/load through the separate game slot.
- `src/core/SaveManager.gd`
  - Added `user://game_save_slot_1.json` API; battle-sandbox save slot is unchanged.
- `src/core/SceneManager.gd`
  - Fade transitions, scene paths, battle mode, return path from the passive tree.
  - Global rotate-device overlay; portrait detection uses browser CSS dimensions on Web.
  - `finish_battle(victory)`: victory returns to the expedition map; defeat completes the expedition as failed and returns to the lounge.

### Passive tree

- `src/characters/PassiveTreeData.gd`
  - Deterministic connected graph, 72 nodes per hero (`root + 5 clusters + 6 bridges`).
  - Small / Notable / Keystone nodes, cluster names and effects.
  - Neighbour-only unlock; BFS-safe refund; connected-path validation.
- `src/ui/PassiveTreeView.gd` + `.tscn`
  - Seven character tabs, pan/zoom (wheel, touch pinch, `+/-/Центр`), node hover card.
  - Graph drawing, unlock/refund actions, 15 demo points and `+5` test points.
  - Back returns to the lounge or main menu depending on entry path.

### Lounge hub

- `src/world/LoungeHub.gd` + `.tscn`
  - Walkable 2D lounge with camera, collisions, eight colour-coded building zones.
  - Click/E opens the building modal.
  - Top HUD: currencies, materials, day, wanted runs, party/passives/save/menu/expedition.
  - Vanjilov visible every 7 days and a dev summon button.
- `src/ui/WorldHUD.gd`
  - Responsive landscape HUD. Mobile button height is `84` logical units, which is `45.5 CSS px` at 844×390.
  - Web debug `window.__dymok_world_hud` reports CSS coordinates.
- `src/world/WorldPlayer.gd`
  - WASD/arrows and click-to-move pixel character with collision capsule and Camera2D.
- `src/ui/BuildingModal.gd`, `src/ui/PartyModal.gd`
  - Building levels 1–10, costs, NPC assignment, job queue start.
  - Party selection: Newcomer + 3 allies.

### Expedition map and battle integration

- `src/world/ExpeditionMap.gd` + `.tscn`
  - Walkable yard, two loot crates, two enemy groups, exit to lounge.
  - Loot and group state persist in the expedition buffer.
  - Camera zoom `0.78` so both groups and the exit are visible at 1280×720.
- `src/combat/grid/TacticalSandbox.gd`
  - `SANDBOX` and `EXPEDITION` modes driven by `SceneManager.battle_mode`.
  - Expedition uses the real GameState roster, active party, weapon levels, consumables and encounter enemy definitions.
  - Loads Ultimate charge per ally and persists it after the battle.
  - Quick items consume `GameState.consumables`.
  - Victory/defeat resolves the encounter, updates GameState and schedules the scene transition after the result card.
- `src/ui/SandboxHUD.gd`
  - Existing six-zone landscape combat HUD retained.
  - Timeline names are clipped/ellipsized instead of bleeding under the active card.
  - Mobile mode uses CSS-aware `44 px` touch targets.
  - Active timeline chip uses dark text on the gold active background.
- `src/ui/MainMenu.gd` + `.tscn`
  - Generated background, title «ДЫМОК», Continue/New Game/Passive Tree/Sandbox/Settings.
  - Weapon selection modal and settings speed x1–x3.
  - New game is saved immediately so Continue works after reload.
  - Web debug `window.__dymok_menu` with CSS coordinates.

### Project / PWA

- `project.godot`: main scene `res://src/ui/MainMenu.tscn`; `GameState` and `SceneManager` autoloads; landscape orientation already set.
- `web_pwa/manifest.webmanifest`: `"orientation": "landscape"`.
- `web_pwa/sw.js`: `CACHE_VERSION = 'dymok-v6-task6'`.
- Background: `assets/generated/main_menu_bg.png` (imported, Nearest filtering; procedural fallback in the menu).

## Verification

### Godot

All commands used `C:\DymokGame\Godot_v4.7.2-stable_win64.exe`.

| Suite | Check | Result |
|---|---:|---:|
| `test_grid_logic.gd` | 49 | 0 failures |
| `test_combat_core.gd` | 73 | 0 failures |
| `test_v014_systems.gd` | 104 | 0 failures |
| `test_v017_systems.gd` | 69 | 0 failures |
| `test_v018_systems.gd` | 110 | 0 failures |
| `test_v019_slice.gd` (new) | 70 | 0 failures |
| **Total** | **475** | **0 failures** |

Additional checks:

- `--headless --path ... --import --quit`: clean.
- Main scene `--headless --path ... --quit`: no runtime errors.
- Direct `LoungeHub.tscn` and `ExpeditionMap.tscn` headless runs: no runtime errors.
- Headless integration smoke of expedition battle endings:
  - victory preserved Ultimate charge, wrote encounter XP, cleared the encounter and changed scene to `ExpeditionMap.tscn`;
  - defeat reset Ultimate charge to 0, marked the buffer inactive and changed scene to `LoungeHub.tscn`.
- Web export: `--export-release "Web" build/web/index.html` completed.
- PWA script applied; served `sw.js` contains `dymok-v6-task6`; manifest orientation is `landscape`.

### Playwright / Web

Desktop (`1280×720`):

- Main menu rendered with background and five buttons.
- Continue loaded the saved game into the lounge.
- Lounge HUD rendered currencies, materials, day/wanted and navigation.
- Passive tree opened from the lounge: **72 nodes**, zoom `0.8`, 15 points; seven tabs present.
- Expedition map opened: two crates, two groups, exit; player can move.
- Entered the first encounter: battle scene loaded **7 units** (4 allies + 3 encounter enemies), six-zone HUD visible.
- No browser console errors during the checked flow.
- `manifest.webmanifest` and `sw.js` are controlled by the service worker.

Mobile landscape (`844×390`):

- Main menu and lounge rendered.
- `window.__dymok_rotate.visible == false` in landscape.
- World HUD buttons: `45.5 CSS px` high (`84` logical units at `1.846` scale), meeting the `44 px` minimum.

Portrait (`390×844`):

- Global rotate overlay is visible (`window.__dymok_rotate.visible == true`), text instructs to rotate the device.
- The overlay covers the game; no scene-specific rotation logic is duplicated.

Screenshots (required names):

- `screenshots/task6_main_menu.png`
- `screenshots/task6_passive_tree.png`
- `screenshots/task6_lounge_hub.png`
- `screenshots/task6_expedition_map.png`
- `screenshots/task6_battle_from_world.png`
- `screenshots/task6_mobile_844x390.png`

Additional evidence: `screenshots/task6_portrait_rotate.png`.

## Decisions / assumptions

- Ultimate gain values follow the user’s example (`18/22/15/15/5/12`); other numbers remain placeholders in `CombatBalanceConfig`.
- Hub upgrade formula: `base + (next_level - 1) * step`; level cap 10.
- NPC triple boost: `1.0 + score * coefficient`, capped at `1.75`; score depends on assigned NPC SPECIAL and building type.
- Passive tree: 72 deterministic nodes per hero; root is always unlocked; refund is rejected if it disconnects any node from the root.
- Demo passive points are granted to reach 15 per character when the tree opens; this is a test/demo affordance, not final progression.
- Expedition enemy definitions and demo equipment are placeholder content, not balance.
- Ultimate charge:
  - carries between encounters of one expedition;
  - resets on battle defeat (and at the end of an expedition);
  - victory preserves charge until the expedition is completed.
- On a failed expedition, 30% of **accumulated** XP is granted; no loot is paid. A defeat in the final battle therefore keeps 30% of XP earned earlier in that expedition.
- The lounge day counter advances once per completed/failed expedition; Vanjilov is available every 7th day.
- Main menu “New Game” immediately writes the game save so “Continue” is available after reload.
- The generated main-menu background is the only new binary asset; all other visuals are procedural.

## Limitations

- The full victory/defeat E2E transition was not completed through the browser UI. It was exercised headlessly through `_end_combat` transitions (victory → expedition map, defeat → lounge, Ultimate reset/GameState resolution); browser E2E covered entry, HUD and turn/AI flow.
- Prison penalties are configured and stored but have no dedicated UI.
- Building jobs and Vanjilov are basic prototype interactions; no long-form dialogue or economy balancing.
- Mobile 844×390 is usable and meets the 44 px button minimum, but some secondary HUD labels are intentionally small in landscape.
- Enemies use the existing placeholder combat stats; no GDD-final enemy balance was added.

## Files touched

Core and combat:

- `src/combat/CombatBalanceConfig.gd`
- `src/combat/grid/TacticalSandbox.gd`
- `src/ui/SandboxHUD.gd`
- `src/core/GameState.gd`
- `src/core/SceneManager.gd`
- `src/core/SaveManager.gd`
- `src/characters/PassiveTreeData.gd`
- `src/world/WorldPlayer.gd`
- `src/world/LoungeHub.gd` / `.tscn`
- `src/world/ExpeditionMap.gd` / `.tscn`
- `src/ui/MainMenu.gd` / `.tscn`
- `src/ui/PassiveTreeView.gd` / `.tscn`
- `src/ui/WorldHUD.gd`
- `src/ui/BuildingModal.gd`
- `src/ui/PartyModal.gd`
- `project.godot`
- `web_pwa/sw.js`

Tests and content:

- `tests/test_v019_slice.gd`
- `tests/test_v018_systems.gd` (updated Ultimate expectations)
- `assets/generated/main_menu_bg.png`
- `screenshots/*`

# Отчёт Task 10 — восстановление визуала и UX

## Итог

Визуальный слой переработан не перекраской, а по геометрии:
канонический лаунж возвращён из `lounge_clean_wide_raw.png`; верхняя панель
мира стала тонкой; экспедиция получила 20-px маску проходимости, проверку
footprint спавнов и foreground-cutout’ы; бой — раздельные контракты
`blocks_movement` / `blocks_los` / `foreground_occluder`, крупные читаемые
юниты, кольцо выбранной цели и компактное описание по запросу. Игровые
формулы, экономика, статусы, сохранения и публичные `window.__dymok_*`
не менялись.

## Что исправлено

### Лаунж

- `assets/generated/lounge_clean.png` заменён точной копией
  `lounge_clean_wide_raw.png` (1365×768). Runtime только масштабирует
  источник; планировка не перерисовывалась.
- 8 зон привязаны к реальным помещениям: магазин, кухня, бар, лаундж,
  ВИП, компы, хозблок, контракты. Для lounge/VIP/kitchen используются
  несколько областей одной зоны, чтобы кликабельной была вся комната.
- Вместо крупных портретов поверх мебели — компактные подписи комнат
  (`МАГАЗИН · 1`, `КУХНЯ · 1`, …), выбранная комната показывает
  bottom-left инспектор с портретом NPC, уровнем и подсказкой открытия.
- Свободной ходьбы/ходунка в лаунже нет; клик/тап по комнате открывает
  `BuildingModal`. Ванжилов занимает отдельную небольшую точку в коридоре,
  не поверх мебели.
- `__dymok_lounge` расширен: комнаты, подписи, уровни, inspector, state.

### WorldHUD

- Полоса на всю ширину и два полноширинных баннера убраны.
- Слева — тонкий статус-блок: валюты, материалы, день/розыск/тюрьма.
- Сверху по центру — название локации и подзаголовок.
- Справа — компактная сетка 3×2 (`Отряд`, `Древо`, `Сохр.`, `Меню`,
  `Дела`, `Выйти`/`Лаундж`); на мобильном кнопки 45.5 CSS px.
- Toast и hint — небольшие панели по контенту, а не пустые полосы.
- Сигналы и `window.__dymok_world_hud` сохранены.

### Экспедиция

- Введена маска проходимости **90×45 по 20 px** (4050 клеток) из 10
  авторских полигонов видимых объектов; старые широкие `StaticBody2D`
  удалены, движение идёт по BFS по маске.
- Координаты полигонов заданы в системе исходного фона и масштабируются
  через `_bg_point`, поэтому маска совпадает с растянутым полотном.
- Спавны ящиков/групп/события/старта проверяют footprint, а не только
  центр 60-px клетки; событие закреплено в видимой средней части двора.
- Игрок 88 px, враги 72 px; камера desktop 1.0 / mobile 1.35. Спрайт
  игрока получил кольцо и подпись `ВЫ`.
- 5 foreground-cutout’ов (`crate_stack`, `barrels`, `phone_booth`,
  `kiosk`, `car`) имеют alpha и z-index по foot point: игрок за объектом
  перекрывается, перед объектом — рисуется сверху. Исходный фон не
  удалён; cutout является точной копией участка с alpha-маской.
- Выход — небольшая вывеска, а не большой зелёный прямоугольник.
- `__dymok_expedition` сохраняет старые ключи и добавляет fine-grid,
  foreground count, screen height игрока.

### Бой

- `GridModel` получил независимые флаги препятствий:
  `blocks_movement`, `blocks_los`, `foreground_occluder`; `blocks_shot()`
  теперь читает LOS-флаг, старые CellType и тесты сохранены.
- Для фона боя размечены foreground-клетки (dumpster/barrels); это
  визуальный контракт, не влияющий на клик и LOS.
- `_safe_spawn_cell()` не даёт поставить юнита в стену/декор/занятую
  клетку. Убраны конфликтные low-obstacle на старых спавнах; formation
  растянут, foe_3 перенесён.
- Спрайты увеличены (`SPRITE_SCALE 0.78`, desktop visual 1.2): крупнее,
  с team-footing ring. Выбранный враг получает отдельное кольцо, а не
  только подсветку клетки.
- HUD описания: постоянная пустая панель удалена. Текст появляется по
  hover/tap, растёт только на 2–3 строки, закрывается `×` или сам через
  9 секунд. На мобильном базовая полоса статуса скрыта; save/load/reset
  скрыты, чтобы не занимать 44-px пустую полосу.
- Backpack на мобильном перестроен: текст и кнопки «Взять» больше не
  перекрываются, строки скроллятся.
- `__dymok_ui` дополнен `status`, `foreground_cells`, `info_visible`,
  `info_extra`, `selected` у юнитов.

## Изменённые файлы

- `src/world/LoungeHub.gd`, `src/world/ExpeditionMap.gd`,
  `src/world/WorldPlayer.gd`
- `src/ui/WorldHUD.gd`, `src/ui/SandboxHUD.gd`
- `src/combat/grid/GridModel.gd`, `src/combat/grid/GridUnit.gd`,
  `src/combat/grid/TacticalSandbox.gd`
- `src/core/GameState.gd` — видимая точка события
- `assets/generated/lounge_clean.png` — копия канонического источника
- `assets/generated/foreground/*.png` — 5 cutout’ов
- `tests/test_v023_task10.gd` — новый suite
- `web_pwa/sw.js` — `CACHE_VERSION = 'dymok-v10-task10'`
- `screenshots/.gdignore`
- `GDD_MD`, `Reference`, `CharacterReference`, `Gemini_Character_Ref`,
  `ChatReference` не изменялись; `ChatReference` целиком не читался.

## Проверки

### Импорт, сцены, тесты

- `Godot --headless --path C:\DymokGame\Project --import --quit` — чисто.
- `Godot --headless --path C:\DymokGame\Project --quit` — без runtime
  script errors.
- Все 10 suite’ов: **934 checks / 0 failures**.

| Suite | Checks |
|---|---:|
| `test_grid_logic.gd` | 49 |
| `test_combat_core.gd` | 73 |
| `test_v014_systems.gd` | 104 |
| `test_v017_systems.gd` | 69 |
| `test_v018_systems.gd` | 110 |
| `test_v019_slice.gd` | 70 |
| `test_v020_e2e_loop.gd` | 53 |
| `test_v021_visual_polish.gd` | 108 |
| `test_v022_task9.gd` | 146 |
| `test_v023_task10.gd` | 152 |
| **Итого** | **934** |

`test_v023_task10.gd` проверяет канонический лаунж и его 8 зон, компактный
инспектор, отсутствие портретов поверх комнат, 90×45 маску, 10 полигонов,
footprint спавнов, путь старт→выход, foreground-cutout’ы, раздельные
movement/LOS/foreground-флаги, safe spawn, кольцо выбранного врага,
скрытое по умолчанию описание и его закрытие.

RID/leak warnings dummy-рендерера при выходе отдельных suite’ов — известный
шум, не failures; наблюдался до Task 10.

### Web / PWA

- Web export: `build/web/index.html`, `index.pck` (~83 MB).
- `web_pwa/apply_to_build.ps1` применён.
- `build/web/sw.js`: `CACHE_VERSION = 'dymok-v10-task10'`.
- `build/web/manifest.webmanifest`: `"orientation": "landscape"`.
- HTTP server `127.0.0.1:8000` отдал build; service worker очищался перед
  финальными проверками.

### Playwright

Desktop `1280×720`:
- Continue → Lounge: канонический пол, 8 подписей комнат, компактный HUD;
  клик по «Магазину» открыл BuildingModal, закрытие работает.
- «Выйти» → Expedition: крупный игрок с подписью `ВЫ` и кольцом, ящики,
  две группы, событие и выход видимы; верхняя панель не занимает полосу
  на всю ширину.
- Sandbox: 4 навыка, выбор врага даёт кольцо, описание «Отчёт за чистоту»
  открывается по клику и закрывается; Backpack API и кнопки работают.
- Console errors / pageerror: **0**.

Mobile landscape `844×390`, `hasTouch`, `isMobile`, DPR 2:
- Lounge: HUD-кнопки **45.5 CSS px**, комнаты кликабельны.
- Expedition: игрок/группы/событие читаемы; игрок не под HUD.
- Battle: быстрые предметы **44.4 CSS px**, кольцо закрытия описания
  **44.4 CSS px**, круги навыков **64.5 CSS px**. Описание по тапу
  занимает 2 строки и закрывается; Backpack открывается, строки
  скроллятся, кнопки «Взять» доступны.
- Portrait `390×844`: показан глобальный overlay
  «Поверните устройство горизонтально».

Скриншоты после:
- `screenshots/task10_lounge.png`
- `screenshots/task10_lounge_building.png`
- `screenshots/task10_expedition.png`
- `screenshots/task10_battle.png`
- `screenshots/task10_mobile_lounge.png`
- `screenshots/task10_mobile_expedition.png`
- `screenshots/task10_mobile_battle.png`
- `screenshots/task10_mobile_skill_info.png`
- `screenshots/task10_mobile_backpack.png`
- `screenshots/task10_rotate_overlay.png`

До: `screenshots/task9_lounge.png`, `task9_expedition.png`,
`task9_battle.png` (проблемные состояния из предыдущей задачи).

## Допущения и ограничения

- Канонический лаунж — top-down концепт-план; 8 зон являются
  прямоугольными/составными областями реальных комнат. Точная
  архитектурная геометрия GDD не восстанавливалась.
- Столкновения экспедиции — логическая walkability-маска 90×45, а не
  попиксельный collision. Это осознанно: маска исключает крупные
  препятствия и узкие проходы, но не повторяет каждый пиксель крыши.
- Foreground-cutout’ы вырезаны из того же фона по авторским alpha-маскам;
  это не production-слои художника. Они не меняют фон и не влияют на
  клики/поиск пути.
- В боевом фоне dumpster остаётся запечённым; для него добавлен
  foreground-контракт и запрет спавна, но отдельный art-sprite поверх
  сцены не добавлялся. Выбранная цель всегда получает кольцо выше
  обычных юнитов.
- На мобильном боевом HUD скрыты save/load/reset, чтобы не держать
  пустую полосу. Сохранения доступны в хабе/меню.
- Backpack на узком мобильном экране использует скролл; длинные описания
  предметов могут обрезаться многоточием.
- Task 10 не повторял полный live kill-цикл победы/поражения: логика
  покрыта `test_v020_e2e_loop.gd` (53 checks), полный live-цикл был
  проверен в Task 7. В этой задаче проверены загрузка, кликабельность,
  движение, выбор цели, описание, Backpack, мобильная раскладка и
  поворотный overlay.
- `window.__dymok_*` остаётся debug-контрактом; некоторые поля
  публикуются с задержкой 0.4–0.5 с, поэтому сразу после tap debug может
  отставать от уже видимого UI.

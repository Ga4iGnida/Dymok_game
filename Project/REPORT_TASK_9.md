# Отчёт Task 9 — мрачный пиксельный 90-х стиль и UX

## Что сделано

- Перерисованы визуальные ассеты в едином grim dark 90s pixel-art стиле:
  - 12 портретов `assets/generated/portraits/*.png` — 512×512, жёсткая пиксельная сетка, тёмная палитра;
  - 12 спрайтов `assets/generated/sprites/*.png` — 64×96, прозрачный фон;
  - 4 map-иконки `icon_crate`, `icon_phone`, `icon_sink`, `icon_group` — 96×96;
  - 12 боевых иконок `assets/generated/icons/*.png` — 96×96, прозрачный фон;
  - фоны `lounge_clean.png`, `expedition_bg.png`, `battle_bg.png`, `main_menu_bg.png` — тёмные 90-е локации без запечённых надписей.
- Убраны голубые neon/ glossy-акценты из основных экранов: MainMenu, WorldHUD, SandboxHUD, BuildingModal, PartyModal, JusticeModal, ExpeditionEventModal, rotate-overlay.
- Лаунж переделан в **обзорный кликабельный хаб**:
  - нет свободной ходьбы и игровой камеры за игроком;
  - 8 зон (`shop`, `kitchen`, `bar`, `lounge`, `vip`, `computers`, `housekeeping`, `contracts`);
  - 9 портретов (8 зон + Ванжилов), портреты центрированы в зонах;
  - портрет считается NPC/работника зоны, клик открывает BuildingModal;
  - верхняя панель: валюты, материалы, день, розыск и компактные действия.
- Вылазка переведена на **невидимую сетку 30×15 по 60 px**:
  - мировое полотно вместо статичного экранного фона — камера движется вместе с игроком;
  - блокеры соответствуют крупным объектам двора (сараи, забор/стены, киоск, телефон, машина, ящики, бочки, лестницы);
  - спавн-точки ящиков, двух групп, события и выхода разводятся по свободным клеткам с шагом;
  - клик/тап ведёт игрока по BFS-пути; клавиатурная ходьба отключена.
- Бой:
  - камера с зумом `0.75–2.2` и панорамированием (колесо, правый/средний drag, touch-drag, кнопки `+`, `−`, `⟲`);
  - компактный HUD: полные имена отряда, инициатива, активный участник, кнопки Инспект/Авто/Скорость;
  - круглые слоты навыков с иконками, стоимостью, дальностью и полным описанием (в строке информации и тултипе);
  - быстрые расходники с реальными иконками;
  - «Рюкзак» — модальное окно со списком расходников, счётчиками, описаниями, кнопками «Использовать», пассивными навыками и скроллом;
  - один ход = одна базовая атака **или** одна способность; движение, предметы и отдых остаются отдельными действиями;
  - «Сдаться» с подтверждением и завершением боя.
- PWA:
  - `web_pwa/sw.js` → `CACHE_VERSION = 'dymok-v9-task9'`;
  - `web_pwa/manifest.webmanifest` → `"orientation": "landscape"`, тёмная тема;
  - `project.godot` → `window/handheld/orientation=0`, `default_clear_color` в тёмно-коричневом.

## Основные изменённые файлы

- `src/world/LoungeHub.gd`, `src/world/ExpeditionMap.gd`, `src/world/WorldPlayer.gd`
- `src/ui/WorldHUD.gd`, `src/ui/BuildingModal.gd`, `src/ui/PartyModal.gd`, `src/ui/JusticeModal.gd`, `src/ui/ExpeditionEventModal.gd`, `src/ui/PortraitView.gd`
- `src/ui/SandboxHUD.gd`, `src/combat/grid/TacticalSandbox.gd`, `src/combat/grid/GridUnit.gd`, `src/combat/TurnEconomy.gd`
- `src/ui/MainMenu.gd`, `src/core/SceneManager.gd`
- `project.godot`, `web_pwa/sw.js`, `web_pwa/manifest.webmanifest`
- `assets/generated/**` (портреты, спрайты, иконки, фоны)
- `tests/test_v022_task9.gd`

`GDD_MD`, `Reference`, `CharacterReference`, `Gemini_Character_Ref`, `ChatReference` не изменялись. `ChatReference` целиком не читался.

## Проверки

### Импорт и сцены

- `Godot --headless --path C:\DymokGame\Project --import --quit` — чисто, без parse/script errors.
- Headless-запуск `LoungeHub.tscn`, `ExpeditionMap.tscn`, `main.tscn`, `MainMenu.tscn`, `PassiveTreeView.tscn` — без runtime-ошибок.

### Тесты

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
| `test_v022_task9.gd` | 146 | 0 |
| **Итого** | **782** | **0** |

Новый `test_v022_task9.gd` проверяет:
- 12 портретов 512×512, 12 иконок 96×96 с alpha, фоны, import-настройки `mipmaps=false`, `compress=0`;
- один ход = атака или способность, отдых только до действия, ульта завершает ход;
- 8 кликабельных зон лаунжа, 9+ портретов, отсутствие свободной ходьбы;
- сетку 30×15, blockers, свободные и различные клетки ящиков/групп/события, путь старт→выход, мировой фон;
- камеру боя, зум/сброс, API рюкзака, иконки навыков/предметов, описание с дальностью и энергией.

`test_v017`/`test_v018`/`test_v019`/`test_v021` при выходе печатают известные RID-leak предупреждения dummy-рендерера; это не failure и наблюдалось до Task 9.

### Web / PWA

- Web export: `build/web/index.html`, `index.pck` (~89 MB вместе с исходными ассетами и скриншотами).
- PWA применён: `CACHE_VERSION = dymok-v9-task9`, manifest `orientation: landscape`.
- HTTP server на `127.0.0.1:8000` отдал `index.html`, `manifest.webmanifest`, `sw.js` с ожидаемыми значениями.

### Playwright E2E

Desktop `1280×720`:
- MainMenu → New Game → выбор оружия → Lounge.
- Lounge: 8 зон, клик по «Бару» открывает BuildingModal, закрытие работает; scaffold `window.__dymok_lounge`.
- «Выйти» → Expedition; клик по маркеру группы → Battle.
- UI debug `window.__dymok_ui`; камера после двух нажатий `+` — `zoom = 1.3924`.
- Полное описание «Завяли помидоры» отображается с дальностью, уроном, замедлением, дебаффом и энергией.
- Backpack открыт, первый предмет использован: `food_shaurma` 2 → 1; кнопки «Использовать» доступны.
- Console messages / pageerror: **0**.

Mobile `844×390`, `hasTouch`, `isMobile`, DPR 2:
- MainMenu, Lounge, Expedition и Battle загружены.
- CSS-высоты: HUD-кнопки ≈47 px, боевые действия ≈46 px, навыки ≈64.5 px, быстрые предметы ≈44.4 px — не ниже 44 px.
- Полное описание навыка на мобильном отображается в 3 строках.
- Backpack на мобильном открывается, строки и кнопки «Использовать» читаемы; список скроллится.
- Console messages / pageerror: **0**.

Portrait `390×844`:
- Показан глобальный overlay «Поверните устройство горизонтально»; `window.__dymok_rotate.visible = true`.

Скриншоты:
- `screenshots/task9_main_menu.png`
- `screenshots/task9_new_game_modal.png`
- `screenshots/task9_lounge.png`
- `screenshots/task9_building_modal.png`
- `screenshots/task9_expedition.png`
- `screenshots/task9_battle.png`
- `screenshots/task9_battle_zoom_skill.png`
- `screenshots/task9_skill_description.png`
- `screenshots/task9_backpack.png`
- `screenshots/task9_passive_tree.png`
- `screenshots/task9_mobile_menu.png`
- `screenshots/task9_mobile_lounge.png`
- `screenshots/task9_mobile_expedition.png`
- `screenshots/task9_mobile_battle.png`
- `screenshots/task9_mobile_skill_description.png`
- `screenshots/task9_mobile_backpack.png`
- `screenshots/task9_mobile_portrait.png`

## Допущения и ограничения

- Фоны — сгенерированные 2.5D-локации; сетка вылазки логическая, а коллизии — крупные прямоугольные силуэты, а не попиксельная маска. Поэтому маркеры могут стоять рядом с крышами/стенами; непроходимые крупные объекты и границы соблюдаются.
- Восемь зон лаунжа сопоставлены комнатам приблизительно (например, `computers` — центральная зона с креслом/столом); важна кликабельность и портрет, а не архитектурная точность GDD-планировки.
- На части одежды остаётся маленький фирменный `Vmed`; это разрешённый бренд из GDD, а не случайный текст. Фоны — без вывесок и подписей.
- Мобильный Layout плотный: панель описания занимает заметную часть поля, но текст и кнопки читаемы; Backpack использует скролл.
- Task 9 не повторял полный kill-цикл победы/поражения: в этой задаче проверены вход в бой, зум, описание, рюкзак и мобильная раскладка; полный victory/defeat-цикл был проверен в Task 7.
- RID-leak сообщения Godot при выходе тестов — известный шум dummy-рендерера; 782 проверки и 0 failures.
- `window.__dymok_*` — debug-контракт для E2E; он сохранён и расширен.

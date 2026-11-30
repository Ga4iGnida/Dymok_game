# Утренний отчёт — фундамент проекта «Дымок» (Godot 4.7.2)

Дата: 30 ноября 2026. Режим: полная автономность, без уточняющих вопросов.

## 1. Что сделано

Создан чистый проект Godot 4.7.2 в `C:\DymokGame\Project` и рабочая интерактивная песочница изометрического тактического поля. Реализована только утверждённая в GDD v0.11 инфраструктура: SPECIAL, ресурсы персонажа/статуса, 6 типов клеток, навигация, линия огня, direction of attack, сохранения. Формулы урона, скиллы, баланс и сюжет **не придумывались**.

### Конфигурация

- `project.godot`: `config_version=5`, `run/main_scene=res://src/main.tscn`, Features `("4.7", "GL Compatibility")`.
- Рендерер `gl_compatibility` для desktop/mobile/web — стабильный WebGL и iOS Safari.
- `textures/canvas_textures/default_texture_filter=0` (Nearest), `window/stretch/mode="canvas_items"`, `aspect="expand"`.
- `input_devices/pointing/emulate_mouse_from_touch=false` + дебаунс 250 мс в коде — тап не дублируется кликом.
- Автозагрузки: `EventBus`, `SaveManager`.

### Созданные файлы

```
AGENTS.md
project.godot
src/main.tscn
src/core/EventBus.gd
src/core/SaveManager.gd
src/characters/SpecialStats.gd
src/characters/CharacterData.gd
src/combat/statuses/StatusEffectData.gd
src/combat/grid/GridModel.gd
src/combat/grid/GridPathfinder.gd
src/combat/grid/LineOfSight.gd
src/combat/grid/GridUnit.gd
src/combat/grid/TacticalSandbox.gd
src/ui/SandboxHUD.gd
src/data/README.md
src/data/roster.json
web_pwa/manifest.webmanifest
web_pwa/sw.js
web_pwa/README_WEB_SETUP.md
assets/generated/pwa_icon.png  (+ 512 / 192 варианты, .import, README.md)
tests/test_grid_logic.gd
MORNING_REPORT.md
```

(`.gd.uid` и `.import` созданы движком при импорте; временный `_probe.tmp` удалён.)

### Ключевые решения, принятые автономно

- Песочница: Новенький + Таня, Рита, Лиза против трёх процедурных противников. Остальные три союзника (Артём, Женя, Руслан) перечислены в `src/data/roster.json`, но в поле не выведены — в GDD состав активного отряда равен 4.
- Дистанция в HUD — манхэттенская (клетки, 4 соседа). Угол атаки: FRONT / SIDE / BACK по доминирующей оси ромба.
- Навигация — BFS по 4 соседям (эквивалент A* при одинаковой цене шага); LOS — Брезенхэм, концы линии не блокируют.
- `SaveManager` пишет `{"schema_version":1,"data":{...}}` в `user://save_slot_1.json`. Битый/несовместимый файл даёт пустой словарь без ошибок в логе (использован `JSON.parse()`, а не `JSON.parse_string()`).
- context7 в каталоге MCP-инструментов отсутствует; для сверки API использован `exa` (docs.godotengine.org 4.7) и сам движок 4.7.2 как источник правды.

## 2. Результаты прогонов Godot 4.7.2

Бинарник: `C:\DymokGame\Godot_v4.7.2-stable_win64.exe` → `4.7.2.stable.official.ed1daf0bf`.

| Команда | Результат |
|---|---|
| `--headless --path ... --import --quit` | exit 0, ошибок парсинга/типов/предупреждений нет; все `.gd` и `.tscn` загружены, глобальные классы зарегистрированы |
| `--headless --path ... --script res://tests/test_grid_logic.gd` | **Checks: 49 / Failures: 0, ALL TESTS PASSED**, exit 0 |
| `--headless --path ... --quit` (запуск `main.tscn`) | exit 0, `_ready()` выполнен, runtime-ошибок нет |

Что покрыто автотестами (49 проверок): кламп базы SPECIAL 1..100, баф >100, дебаф с полом 1, 7 параметров; проходимость и блокировка выстрела для всех 6 типов клеток; прострел через `LOW_OBSTACLE`/`PIT` и блокировка `WALL`/`HIGH_OBSTACLE`/`UNIT` с возвратом блокирующей клетки; FRONT/SIDE/BACK для всех 4 `Facing`; запись → чтение → восстановление `SaveManager`,Missing/broken file.

В ходе проверки найдены и исправлены реальные ошибки GDScript 4.7: вызов enum как функции (`CellType(value)`) заменён на `int(...)`, неверный аргумент `_select_unit()`, лог-ошибка `JSON.parse_string()` на битом файле. Финальные логи содержат 0 строк `ERROR`/`WARNING`/`FAIL`.

## 3. Web / PWA и Playwright

- Web-сборка **не проверялась через Playwright**: в `%APPDATA%\Godot\export_templates` нет шаблонов экспорта 4.7.2 (папка пуста, `4.7.2.stable` отсутствует). Шаблоны не скачивались насильно.
- Заготовка PWA подготовлена: `manifest.webmanifest` ( standalone, «Дымок», цвета, PNG-иконки), `sw.js` (`CACHE_VERSION`, offline, чистка старых кэшей, IndexedDB не трогается), `README_WEB_SETUP.md` с шагами экспорта и тестом в Safari на iPhone.
- Иконка PWA сгенерирована через **router.ai**, текущий стандарт модели — `microsoft/mai-image-2.7-flash` (MAI-2.7 Flash), ключ `ROUTERAI_API_KEY` читается из окружения. Original 1024×1024 + Nearest-даунскейл до 512/192, `.import` с `mipmaps/generate=false`, глобальный фильтр Nearest. Стоимость генерации ≈ 3.77 ₽.
- Правило генерации и требования к Pixel Art зафиксированы в `AGENTS.md`; процедурные заглушки остаются валидным фоллбэком.

## 4. Как запустить утром и что потыкать

**В один клик:** двойной клик по `C:\DymokGame\Godot_v4.7.2-stable_win64.exe` → в менеджере проектов открыть `C:\DymokGame\Project` → **Play** (F5). Либо из консоли:

```
"C:\DymokGame\Godot_v4.7.2-stable_win64.exe" --path "C:\DymokGame\Project"
```

**В песочнице:**

1. Клик/тап по союзнику (Новенький, Таня, Рита, Лиза) — вокруг него появится синяя подсветка, в HUD — дальность и число клеток.
2. Клик/тап по синей клетке — юнит плавно идёт по пути и разворачивается стрелкой по направлению движения.
3. Наведение/клик/тап по врагу — линия огня зелёная (LOS есть) или красная с подсветкой блокирующей клетки (LOS нет); союзник разворачивается к цели; в HUD — дистанция, статус LOS и угол FRONT/SIDE/BACK.
4. Кнопки `Save` → `Load` → `Reset` в левой верхней панели: проверка `user://save_slot_1.json` и статус в HUD.
5. На телефоне/узком окне — те же действия тапом; панель растягивается по ширине экрана, мышиные клики после тапа не дублируются.

## 5. Чего не проверялось

- Реальный Web-экспорт и Safari на iPhone (нет export templates) — только headless-прогон движка и PWA-заготовки.
- Визуальная интерактивность мышью/тачем в окне (проверено только создание сцены headless без runtime-ошибок); логика выбора/пути/LOS покрыта автотестами.
- Формулы урона, способности, статусы сверх базового ресурса и цветов — сознательно не реализованы: в GDD они не утверждены.

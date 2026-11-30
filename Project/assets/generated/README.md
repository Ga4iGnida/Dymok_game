# Сгенерированные ассеты

Иконка PWA сгенерирована через **router.ai** (`POST https://routerai.ru/api/v1/images`), модель `microsoft/mai-image-2.7-flash` (MAI-2.7 Flash), с ключом `ROUTERAI_API_KEY` из окружения.

- `pwa_icon.png` — оригинал 1024×1024, PNG с прозрачным фоном.
- `pwa_icon_512.png`, `pwa_icon_192.png` — уменьшены методом **Nearest Neighbor** (без сглаживания), для `manifest.webmanifest`.
- Промпт: изометрический ромб с дымком и тлеющим угольком, 16-bit pixel art, жёсткие пиксельные края, без антиалиасинга, ограниченная палитра, прозрачный фон, без текста.

## Task 8 visual assets

Все ассеты Task 8 сгенерированы через **router.ai** (`POST https://routerai.ru/api/v1/images`), модель `microsoft/mai-image-2.7-flash` (MAI-2.7 Flash), по референсам `assets/refs/Lounge.jpg`, `Characters.jpg` и портретам из `assets/generated/portraits/`.

- `lounge_clean.png` — 1365×768, чистый full-bleed pixel-art план лаунжа без текста/табличек.
- `expedition_bg.png` — 1365×768, двор Немировича ночью.
- `battle_bg.png` — 1365×768, изометрическая арена для тактического боя.
- `sprites/*.png` — 64×96, прозрачный фон: 7 героев, Ванжилов, Илья, Влад, Мебельщик, Кирилл, 3 врага.
- `sprites/icon_*.png` — 96×96, прозрачный фон: ящик, телефон, раковина, группа врагов.

Спрайты нормализованы к единому размеру и палитре; игровые анимации (idle/шаг/удар/получение урона/КО) строятся процедурно поверх цельного кадра. Все текстуры подключаются с фильтром **Nearest** и без мипмапов.

## Импорт в Godot

Проект использует `textures/canvas_textures/default_texture_filter=0` (Nearest) и `gl_compatibility`. Мипмапы для 2D-пиксельных текстур не нужны; если `.import`-файл содержит `process/filter`, он выставлен в `0`.

## Fallback

Если `ROUTERAI_API_KEY` отсутствует или запрос не прошёл — генерация пропускается, используется процедурная графика через `_draw()` / `Polygon2D`. Это валидный режим работы, см. `AGENTS.md`.

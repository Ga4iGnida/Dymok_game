# Web / PWA — сборка и проверка (Godot 4.7.2)

## Автоматический цикл

```powershell
$g = "C:\DymokGame\Godot_v4.7.2-stable_win64.exe"
$p = "C:\DymokGame\Project"
& $g --headless --path $p --import --quit
& $g --headless --path $p --export-release "Web" "$p\build\web\index.html"
powershell -ExecutionPolicy Bypass -File "$p\web_pwa\apply_to_build.ps1"
```

`apply_to_build.ps1` копирует `manifest.webmanifest`, `sw.js` и PNG-иконки из `assets/generated/` в `build/web/`, переключает `index.html` на наши manifest/SW/apple-touch-icon и удаляет сгенерированные Godot `index.manifest.json` / `index.service.worker.js`.

## Почему без COOP/COEP

В `export_presets.cfg`:

- `variant/thread_support=false` — single-threaded Web-сборка;
- `variant/extensions_support=false`;
- `progressive_web_app/ensure_cross_origin_isolation_headers=false`.

Поэтому сборка не требует специальных заголовков и работает на простом статическом хостинге и в iOS Safari.

## Локальная проверка

```powershell
python -m http.server 8000 --bind 127.0.0.1 --directory "$p\build\web"
# открыть http://127.0.0.1:8000/
```

`file://` не подойдёт — Service Worker требует http/https.

## Что проверено через Playwright

- Desktop 1280×720 и mobile-подобный 390×844 (`hasTouch`, `isMobile`, DPR 2).
- Canvas рендерится, `console.error` и `pageerror` — 0.
- `<link rel="manifest" href="manifest.webmanifest">`, SW зарегистрирован как `sw.js`.
- `Save` → `page.reload()` → `Load`: IndexedDB `/userfs` создаётся, статусы «Сохранено: слот 1» и «Загружено: слот 1».
- Офлайн-перезагрузка при заполненном кэше `dymok-v2-task2` — игра запускается.

## Обновления и сохранения

- При каждом релизе менять `CACHE_VERSION` в `sw.js`. Старые кэши удаляются в `activate`, IndexedDB (`/userfs`) не затрагивается.
- `APP_SHELL` содержит `index.js`, `index.wasm`, `index.pck`, worklet-файлы и иконки — офлайн доступен сразу после установки SW.
- PWA-иконки: `assets/generated/pwa_icon_192.png` и `pwa_icon_512.png`; для iOS — `pwa_icon_180.png` как apple-touch-icon.

## Safari / iPhone

- Serve по HTTPS (или туннель), Safari → «Поделиться» → «На главный экран».
- Проверить тап по союзнику, движение по синим клеткам, линию огня по врагу, кнопки Save/Load/Reset и офлайн после первой загрузки.

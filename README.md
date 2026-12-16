<p align="center"><img src="README-banner.svg" alt="Дымок — standalone Godot tactical RPG" width="100%"></p>

<p align="center">
  <img src="https://img.shields.io/badge/ENGINE-Godot_4.7-478cbf?style=for-the-badge&logo=godotengine&logoColor=white" alt="Godot 4.7">
  <img src="https://img.shields.io/badge/LANGUAGE-GDScript-5b9bd5?style=for-the-badge" alt="GDScript">
  <img src="https://img.shields.io/badge/GENRE-Tactical_Roguelite-9a8056?style=for-the-badge" alt="Tactical roguelite">
</p>

# «Дымок» — самостоятельная тактическая RPG

**«Дымок»** — одиночная 2D Tactical Turn-Based Roguelite RPG с пиксельной графикой, исследованием локаций и пошаговыми тактическими сражениями.

Действие происходит в Новосибирске вокруг коллектива вейп-шопа и лаундж-бара «Дымок». Проект сочетает чёрный юмор, сюжетные события, развитие отряда и базы, экипировку и экспедиции.

> **Важно:** это отдельный проект на Godot. Он не связан с Telegram-ботом и HTML5-игрой из репозиториев [telegram-poop-bot](https://github.com/Ga4iGnida/telegram-poop-bot) и [telegram-poop-game](https://github.com/Ga4iGnida/telegram-poop-game).

## Скриншоты

<p align="center">
  <img src="Project/screenshots/task10_battle.png" alt="Тактическое сражение" width="48%">
  <img src="Project/screenshots/task10_expedition.png" alt="Экспедиция" width="48%">
</p>
<p align="center">
  <img src="Project/screenshots/task10_lounge.png" alt="Лаундж-бар" width="48%">
  <img src="Project/screenshots/task10_lounge_building.png" alt="Развитие лаундж-бара" width="48%">
</p>

## Ключевые особенности

- **Тактические пошаговые бои** на поле с позиционированием и фланкингом.
- **Отряд из четырёх персонажей:** главный герой и три выбранных союзника.
- **Развитие персонажей:** SPECIAL, пассивные деревья, навыки, ультимативные способности и экипировка.
- **Экспедиции и события:** исследование локаций, рискованные решения и roguelite-прогресс.
- **Развитие базы:** лаундж-бар с постройками, NPC и улучшениями.
- **Горизонтальный интерфейс** с поддержкой Web/PWA и дополнительными целевыми платформами.

## Документация

| Документ | Описание |
|---|---|
| [GDD v0.21](GDD_MD/game_design_document_v0_21.md) | Актуальный игровой дизайн-документ |
| [GDD v0.20](GDD_MD/game_design_document_v0_20.md) | Предыдущая версия GDD |
| [Project/](Project/) | Проект Godot: сцены, скрипты, ресурсы и тесты |

## Запуск проекта

1. Установите **Godot 4.7**.
2. Откройте Godot Project Manager.
3. Выберите **Import** и укажите файл `Project/project.godot`.
4. Запустите проект из редактора.

Главная сцена настроена в `Project/project.godot`.

## Технологии

- Godot 4.7
- GDScript
- 2D rendering / GL Compatibility
- Web/PWA export configuration

## Структура репозитория

| Путь | Назначение |
|---|---|
| `Project/src/` | Игровой код и сцены |
| `Project/assets/` | Ресурсы проекта |
| `Project/tests/` | Тесты |
| `Project/web_pwa/` | Web/PWA-материалы |
| `Project/screenshots/` | Скриншоты текущего прототипа |
| `GDD_MD/` | Игровой дизайн и визуальные промпты |
| `Reference/` | Референсные материалы |

## Статус

Основной GDD находится на версии **0.21**. Механическая база и концепция проекта зафиксированы в документе; реализация и полировка продолжаются.

---

<p align="center"><sub>Independent Godot project · Novosibirsk setting · Tactical turn-based RPG</sub></p>

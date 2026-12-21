# Patent & Copyright Search

Локально-ориентированное (local-first) кроссплатформенное приложение для поиска, анализа и перевода патентной документации и объектов авторского права.

## Архитектурные принципы

- **Local-first**: локальное кэширование, история поиска, проекты/подборки и офлайн-словари хранятся в SQLite (`drift`).
- **Clean Architecture**: разделение на слои `domain`, `data` и `presentation`, управление состоянием через `Riverpod`.
- **Единая модель данных**: унифицированный формат патентных записей и контракт синхронизации (`id` UUID, `updatedAt`, `deleted` tombstone, `deviceId`, `schemaVersion`).
- **Модульные провайдеры**:
  - `PatentProvider` — подключаемые источники патентных данных (и реестры авторского права).
  - `AiProvider` — локальный режим (v1), BYOK (v2), облачная подписка (v3).
  - `Translator` — локальный офлайн-переводчик патентных текстов (CTranslate2 + защита формул/позиций + глоссарий).

## Структура монорепозитория

```text
patent_search/
├── apps/
│   └── desktop/            # Flutter-приложение (Windows desktop first)
├── packages/
│   └── core/               # Общие модели, интерфейсы провайдеров, БД (drift), бизнес-логика
├── data/
│   └── dictionaries/       # Версионируемые RU<->EN патентные словари, синонимы и индекс МПК/СПК
├── tools/
│   └── translator/         # Python-пайплайн подготовки корпусов, обучения, оценки и экспорта CTranslate2
└── docs/                   # Исследование источников (sources.md) и архитектура (ARCHITECTURE.md)
```

## Этапы разработки (Stage 0 + параллельные треки)

- **Environment Setup**: установка toolchain (Git, Flutter, Visual Studio 2022 Build Tools C++), инициализация репозитория.
- **Stage 0 — Research & Architecture** (`docs/`): аудит патентных API и реестров авторского права (`sources.md`), проектирование архитектуры и контрактов (`ARCHITECTURE.md`).
- **Track — Dictionaries** (`data/dictionaries/`): курируемый RU↔EN глоссарий, группы синонимов, индекс МПК/СПК (A–H), валидация и `manifest.json` с SHA-256.
- **Track — Offline Translator** (`tools/translator/`): пайплайн защиты терминов/формул/ссылочных позиций, сбор и выравнивание корпусов, дообучение, оценка BLEU/chrF и экспорт в CTranslate2 `int8` для интеграции через Dart FFI.

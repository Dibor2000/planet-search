# Архитектура системы (Patent & Copyright Search Desktop, v1.0)

Документ описывает финальную архитектуру десктопного приложения **Patent Search Desktop** (Stages 0–16, версия **1.0.0**) для патентного поиска, анализа патентоспособности, поиска объектов авторского права и офлайн-перевода (**local-first**, **offline-capable**, **sync-ready**).

---

## 1. Структура монорепозитория

```text
patent_search/
├── apps/
│   └── desktop/                         # Flutter Desktop приложение (Windows x64)
│       ├── assets/
│       │   ├── data/                    # Встроенные выборки открытых данных (rospatent_sample.csv, rospatent_software_sample.csv)
│       │   └── dictionaries/            # RU<->EN глоссарий, синонимы, индекс МПК/СПК
│       ├── lib/
│       │   ├── app/                     # App, GoRouter, Riverpod-провайдеры БД/поиска/перевода, WindowsSecureKeyStorage, AppErrorBoundary
│       │   ├── design_system/           # Тема (AppTheme), токены (colors/radii/spacing/typography) и UI-компоненты
│       │   ├── features/                # Presentation-модули: welcome, home, search_results, modes, patent_detail, library, transfer, settings, gallery
│       │   ├── l10n/                    # Локализации (app_ru.arb, app_en.arb и генерируемый AppLocalizations)
│       │   └── main.dart                # Инициализация WidgetsFlutterBinding, RotatingFileLogger, AppErrorBoundary, ProviderScope
│       ├── test/                        # Модульные, виджетные и E2E-тесты
│       └── windows/                     # Нативный Windows runner, CMake, custom app_icon.ico
├── packages/
│   └── core/                            # Чистый Dart-пакет бизнес-логики и данных (без зависимости от Flutter UI)
│       ├── lib/
│       │   ├── domain/                  # Модели (Patent, CopyrightWork, SyncMetadata, ...), интерфейсы провайдеров и репозиториев
│       │   ├── data/                    # drift БД (AppDatabase), репозитории, провайдеры (EPO OPS, USPTO, Rospatent, Copyright)
│       │   ├── logging/                 # AppLogger и RotatingFileLogger
│       │   ├── services/                # search/, translation/, patentability/, transfer/, updates/
│       │   └── patent_search_core.dart  # Публичный barrel-экспорт пакета
│       └── test/                        # Unit-тесты ядра (db, search, translation, providers, patentability, transfer, ops)
├── data/
│   └── dictionaries/                    # Версионированные JSON-словари и manifest.json с SHA-256
├── tools/
│   └── translator/                      # Python-пайплайн подготовки корпусов, обучения, оценки и экспорта CTranslate2 int8
├── packaging/
│   └── windows/                         # Inno Setup 6 (installer.iss), MSIX (msix_config.yaml), build_release.ps1, update_manifest.sample.json
├── scripts/
│   └── ci.ps1                           # Скрипт проверки: dart analyze/test, flutter gen-l10n/analyze/test
└── docs/
    ├── sources.md                       # Исследование API и обоснование выбора источников (Stage 0)
    ├── ARCHITECTURE.md                  # Настоящий документ (обновлён для v1.0)
    ├── PRIVACY.md                       # Двуязычная (RU/EN) политика конфиденциальности и правовая оговорка
    └── release.md                       # Руководство по релизной сборке, упаковке, подписи и обновлениям (RU)
```

Разделение на `packages/core` и `apps/desktop` гарантирует, что доменные модели, парсеры XML/JSON/CSV, зашифрованная база `drift`, поисковый конвейер, анализатор патентоспособности, сервис `.patdata` и модуль обновлений тестируются чистым `dart test` без зависимости от Flutter-движка.

---

## 2. Clean Architecture, Riverpod и зашифрованный `drift` (`sqlite3mc` + `win32`)

### 2.1. Слои приложения

1. **`domain` (`packages/core/lib/domain/`)**
   * **Модели (`models/`):** `Patent`, `CopyrightWork`, `FavoriteItem`, `PatentCollection`, `PatentNote`, `SavedSearch`, `SearchHistoryItem`, `PatentCacheEntry`, `TranslationCacheEntry`, `UserProfile`, `SyncMetadata`.
   * **Контракты (`interfaces/`):** `PatentProvider`, `CopyrightProvider`, `AiProvider`, `Translator`, `AuthRepository`, `SettingsRepository`, `SearchHistoryRepository`, `FavoritesRepository`, `CollectionsRepository`, `NotesRepository`, `SavedSearchesRepository`, `TranslationCacheRepository`, `PatentCacheRepository`.

2. **`data` (`packages/core/lib/data/`)**
   * **Зашифрованное локальное хранилище (`AppDatabase`, `schemaVersion = 2`):**
     * Использует `drift` поверх **SQLite3MultipleCiphers (`sqlite3mc`)**, подключаемого через build hook `sqlite3: source: sqlite3mc` в `apps/desktop/pubspec.yaml`.
     * Файл базы данных хранится по пути `<appSupportDir>/patent_search_encrypted.sqlite`.
     * В `appDatabaseProvider` (`apps/desktop/lib/app/database_provider.dart`) при открытии БД выполняется проверка `PRAGMA cipher_version;` / `PRAGMA cipher;` и применяется `PRAGMA key = '<hex_key>';`.
     * **Управление ключом (`WindowsSecureKeyStorage`, `apps/desktop/lib/app/secure_key_storage.dart`):** при первом запуске генерируется криптостойкий 256-битный hex-ключ (`Random.secure()`), который сохраняется в **Windows Credential Manager** (`CredWrite`/`CredRead` через пакет `win32` FFI) под именем `PatentSearch.DbEncryptionKey`.
   * **Таблицы с контрактом синхронизации (`SyncRecord`):**
     * `SettingsEntries` (`SettingRow`)
     * `UserProfiles` (`UserProfileRow`)
     * `SearchHistoryEntries` (`SearchHistoryRow`)
     * `FavoriteEntries` (`FavoriteRow`)
     * `CollectionEntries` (`CollectionRow`)
     * `NoteEntries` (`NoteRow`)
     * `SavedSearchEntries` (`SavedSearchRow`)
     * `TranslationCacheEntries` (`TranslationCacheRow`)
     * `PatentCacheEntries` (`PatentCacheRow`)
   * **Репозитории (`repositories/`):** `DriftSettingsRepository`, `LocalAuthRepository`, `DriftSearchHistoryRepository`, `DriftFavoritesRepository`, `DriftCollectionsRepository`, `DriftNotesRepository`, `DriftSavedSearchesRepository`, `DriftTranslationCacheRepository`, `DriftPatentCacheRepository`.

3. **`presentation` (`apps/desktop/lib/`)**
   * Управление состоянием построено на `flutter_riverpod` (`Provider`, `FutureProvider`, `AsyncNotifier`/`StateNotifier`).
   * Навигация реализована через `GoRouter` (`routerProvider` в `apps/desktop/lib/app/router.dart`) с автоматическим редиректом на `/welcome` при первом запуске.
   * Глобальная защита от сбоев UI обеспечена через `AppErrorBoundary` (`apps/desktop/lib/app/error_boundary.dart`).

---

## 3. Единая модель патента (`Patent`) и контракт синхронизации (`SyncRecord`)

### 3.1. Модель `Patent`

Все внешние и локальные источники нормализуются в неизменяемую модель `Patent` (`packages/core/lib/domain/models/patent.dart`), содержащую поля `id`, `source`, `number`, `country`, `kind`, `title`, `abstract`, `claims`, `description`, `language`, `status` (через `StatusNormalizer`), `filingDate`, `pubDate`, `priorityDate`, `applicants`, `inventors`, `ipc`, `cpc`, `images` (`PatentImage`), `pdfUrl`, `sourceUrl`, `familyId`, `citations` (`PatentCitation`), `score`, `scoreExplanation` (`ScoreExplanation`).

### 3.2. Контракт синхронизации (`SyncRecord`)

Каждая пользовательская таблица реализует контракт синхронизации (`packages/core/lib/domain/models/sync_metadata.dart`):

| Поле | Тип | Назначение |
|---|---|---|
| `id` | `String` (UUID) | Глобально уникальный первичный ключ, создаваемый офлайн |
| `updatedAt` | `DateTime` (UTC) | Метка времени последнего изменения для разрешения конфликтов (`lastWriteWins` и др.) |
| `deleted` | `bool` (tombstone) | Мягкое удаление для корректного распространения удалений при обмене |
| `deviceId` | `String` | Идентификатор устройства, внёсшего изменение |
| `schemaVersion` | `int` | Версия схемы записи для совместимости при импорте/синхронизации |

---

## 4. Провайдеры данных, устойчивость HTTP и поиск

### 4.1. Патентные провайдеры (`PatentProvider`)

* **`EpoOpsPatentProvider` (`epo_ops_provider.dart`):** OAuth 2.0 `client_credentials`, XML-парсер ответов EPO OPS v3.2, загрузка библиографии, рефератов, формул, описаний, семейств INPADOC, правового статуса и факсимиле.
* **`UsptoPatentProvider` (`uspto_provider.dart`):** интеграция PatentsView API v1 (поиск и метрики) + USPTO Open Data Portal (ODP v1 для статусов и File Wrapper PDF).
* **`RospatentOpenDataProvider` & `RospatentApiProvider` (`rospatent_provider.dart`):** импорт открытых CSV/JSON-данных ФИПС для мгновенного офлайн-поиска + опциональный онлайн-адаптер по пользовательскому токену.
* **`CachedPatentProvider` (`cached_patent_provider.dart`):** прозрачный слой кэширования поверх любого `PatentProvider` с сохранением в `PatentCacheEntries`.
* **`FederatedPatentSearchService` (`federated_patent_search.dart`):** параллельный опрос активных провайдеров, прогрессивная доставка результатов (`SearchProgress`), таймауты и отмена через `CancellationToken`.
* **Устойчивость сети:** `ResilientHttpClient` (повторные попытки с backoff при временных ошибках/429/5xx) и `RateLimiter` (ограничение RPS и параллелизма на провайдер), типизированные исключения `provider_exceptions.dart`.

### 4.2. Провайдеры авторского права (`CopyrightProvider`)

В `packages/core/lib/domain/interfaces/copyright_provider.dart` и `packages/core/lib/data/providers/copyright_providers.dart` реализованы:
* **`CrossRefCopyrightProvider`** — поиск научных публикаций и DOI через `https://api.crossref.org/works`.
* **`OpenLibraryCopyrightProvider`** — поиск книг и текстовых произведений через Open Library API.
* **`RospatentSoftwareProvider`** — локальный и открытый реестр программ для ЭВМ и баз данных (на базе `rospatent_software_sample.csv` / CSV-дампов).
* **`FederatedCopyrightSearchService`** — агрегирующий поиск по всем активным провайдерам авторского права в единую модель `CopyrightWork`.

### 4.3. Интеллектуальная подготовка и ранжирование (`QueryPreparationService`)

Пайплайн `QueryPreparationService` (`packages/core/lib/services/search/query_preparation_service.dart`) объединяет локальные NLP-компоненты:
1. `LanguageDetector` — определение языка запроса (`ru` / `en` / смешанный).
2. `TextNormalizer` и `RuEnLemmatizer` (`stemmer.dart`) — токенизация и нормализация/лемматизация терминов.
3. `GlossaryTranslator` — двуязычное расширение запроса (RU↔EN термины и синонимы из `PatentDictionary`).
4. `IpcCpcClassifier` — предсказание релевантных индексов МПК/СПК по тексту запроса.
5. `ProviderQueryBuilder` — построение специализированных поисковых выражений под каждый провайдер.
6. `FamilyDeduplicator` — группировка и дедупликация дубликатов по патентному семейству.
7. `PatentRanker` (`bm25_ranker.dart`) — локальное BM25/взвешенное переранжирование с прозрачным `ScoreExplanation`.

---

## 5. Анализ патентоспособности и отчёты (`PatentabilityAnalyzer`)

* **`PatentabilityAnalyzer` (`packages/core/lib/services/patentability/patentability_analyzer.dart`):**
  * Извлекает ключевые технические признаки из описания идеи пользователя.
  * Сопоставляет каждый признак с найденным уровнем техники (названия, рефераты, формулы) и формирует матрицу `FeatureComparisonRow` (`isCoveredByPriorArt`, `matchingPatentNumbers`, `matchConfidence`, `matchedFields`).
  * Вычисляет уровень риска коллизии `PatentabilityRisk` (`low`, `medium`, `high`).
* **`PdfReportExporter` (`pdf_report_exporter.dart`):**
  * Генерирует структурированный PDF-отчёт о проверке патентоспособности с таблицей признаков, найденными документами и обязательной оговоркой о неюридическом характере отчёта.

---

## 6. Офлайн-перевод (`OfflineTranslatorService` + `CTranslate2FfiBackend`)

Архитектура перевода (`packages/core/lib/services/translation/`):
* **`PatentTextProtector` (`text_protection.dart`):** сегментация предложений, маскирование защищённых фрагментов (пункты формулы, ссылочные позиции вида `10`, `фиг. 2`, химические и математические обозначения) и пост-обработка терминов по отраслевому глоссарию (`GlossaryRule`).
* **`CTranslate2FfiBackend` (`ctranslate2_ffi_backend.dart`):** Dart FFI обёртка над нативной C++ библиотекой CTranslate2 (`pt_init`, `pt_translate_batch`, `pt_free_string`, `pt_last_error`, `pt_unload`), выполняющая инференс в выделенном isolate.
* **`LanguagePackManager` (`language_pack_manager.dart`):** управление установкой, проверкой SHA-256 и удалением языковых пакетов в `<appSupportDir>/translator_packs`.
* **`OfflineTranslatorService` (`offline_translator_service.dart`):**
  * Сериализованная FIFO-очередь задач перевода с поддержкой `CancellationToken`.
  * Кэширование переведённых блоков по SHA-256 в `TranslationCacheRepository`.
  * Прозрачный fallback на словарный `GlossaryTranslator`, если нативная DLL CTranslate2 или языковой пакет не установлены.

---

## 7. Перенос данных (`.patdata`), логирование и автообновления

### 7.1. Зашифрованный экспорт/импорт (`PatdataService`)

`PatdataService` и `PatdataCrypto` (`packages/core/lib/services/transfer/`) реализуют переносимый формат `.patdata`:
* Сжатие таблиц пользователя (`SearchHistoryEntries`, `FavoriteEntries`, `CollectionEntries`, `NoteEntries`, `SavedSearchEntries`, `SettingsEntries`, опционально кэшей и профилей) в ZIP-архив (`archive`) с JSON-манифестом.
* Шифрование архива алгоритмом **AES-GCM** на ключе, производном от пароля пользователя.
* Принудительное исключение секретов и учётных данных из экспорта.
* При импорте поддерживаются стратегии разрешения конфликтов `ConflictResolutionStrategy`: `lastWriteWins`, `preferIncoming`, `preferLocal`.

### 7.2. Журналирование с ротацией (`RotatingFileLogger`)

`RotatingFileLogger` (`packages/core/lib/logging/rotating_file_logger.dart`) интегрирован с `AppLogger` в `apps/desktop/lib/main.dart`:
* Запись структурированных UTC-строк (`[ISO8601] [LEVEL] [logger] message`) в `<appSupportDir>/logs/patent_search.log`.
* Автоматическая ротация при превышении `maxFileSizeBytes` (5 МБ) с хранением до `maxBackups` (3) архивных файлов (`.log.1` – `.log.3`).

### 7.3. Проверка и загрузка обновлений (`UpdateService`)

`UpdateService` (`packages/core/lib/services/updates/update_service.dart`) обеспечивает безопасное обновление на Windows:
* Загружает и валидирует JSON-манифест `UpdateManifest` (`version`, `releaseDate`, `changelogRu`, `changelogEn`, `downloadUrl`, `sha256`, `sizeBytes`, `mandatory`, `minSupportedVersion`).
* Сравнивает версии по SemVer (`compareSemver`).
* Потоково скачивает установщик во временный `.part`-файл с событиями `UpdateDownloadProgress` (`downloading`, `verifying`, `ready`, `error`, `cancelled`), поддержкой `CancellationToken` и обязательной проверкой **SHA-256** (удаляя повреждённые файлы при несовпадении хэша).

---

## 8. Экраны и навигация Desktop UI (`apps/desktop/lib/`)

| Маршрут (`GoRouter`) | Экран / Модуль | Назначение и ключевые виджеты |
|---|---|---|
| `/welcome` | `WelcomeScreen` | Первый запуск: приветствие, выбор гостевого или локального профиля, переключение языка (RU/EN) и темы |
| `/` | `HomeScreen` | Главный рабочий экран: строка поиска (`AppSearchField`, фокус по `Ctrl+K`), 5 режимов (`SearchMode`: `standard`, `advanced`, `patentability`, `copyright`, `byNumber`), `HistorySidebar`, `AdvancedSearchPanel`, `SearchProgressView`, `ResultsToolbar`, `PatentResultCard`, `CopyrightResultsList`, `PatentabilityReportView` |
| `/patent/:number` | `PatentDetailScreen` | Карточка патента: библиография, статус, переключение перевода текста с кэшированием, `HighlightedText`, `PatentGallery` / `PatentImageSlider`, скачивание PDF, `PatentNotesSection` |
| `/library` | `LibraryScreen` | Библиотека пользователя: избранное, коллекции, сохранённые поиски |
| `/transfer` | `TransferWizardScreen` | Пошаговый мастер экспорта и импорта зашифрованных архивов `.patdata` |
| `/settings` | `SettingsScreen` | 6 разделов настроек: Основные (язык/тема), Источники поиска, ИИ, Данные и кэш (очистка и переход к `/transfer`), Аккаунт, О программе (`LanguagePacksSection`, `UpdateController` для проверки/загрузки обновлений, диалоги Privacy Policy & Legal Disclaimer) |
| `/gallery` | `ComponentGalleryScreen` | Витрина компонентов дизайн-системы для визуального контроля токенов и виджетов |

Дополнительно весь UI обёрнут в `AppErrorBoundary` (`FlutterError.onError`, `PlatformDispatcher.instance.onError`, `ErrorWidget.builder`), отображающий экран восстановления с краткой сводкой, копированием деталей ошибки и возвратом на `/`.

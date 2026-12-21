# Политика конфиденциальности / Privacy Policy

**Приложение / Application:** Patent Search Desktop (`patent_search_desktop`, v1.0.0)  
**Последнее обновление / Last updated:** 2026-12-21  
**Применимые стандарты / Applicable principles:** 152-ФЗ РФ (применительно к локальной обработке), GDPR (принципы data minimization, privacy by design, portability, erasure)

---

## Русская версия (RU)

### 1. Принцип Local-First и состав локальных данных

Patent Search Desktop спроектирован по архитектуре **local-first**. Разработчик не размещает ваши рабочие данные на централизованных серверах. Все пользовательские данные хранятся исключительно на вашем устройстве в каталоге поддержки приложения (`<appSupportDir>`):

- **Профиль пользователя (`UserProfiles`):** локальный/гостевой профиль (отображаемое имя и сгенерированный UUID).
- **Рабочее пространство:** история поиска (`SearchHistoryEntries`), сохранённые поиски (`SavedSearchEntries`), избранные патенты (`FavoriteEntries`), коллекции (`CollectionEntries`) и заметки (`NoteEntries`).
- **Локальный кэш:** кэш патентных документов (`PatentCacheEntries`) и кэш переводов (`TranslationCacheEntries`).
- **Настройки и секреты:** параметры приложения (`SettingsEntries`), пользовательские сайты поиска и опциональные API-ключи внешних реестров/ИИ (не экспортируются в `.patdata`).
- **Офлайн-ресурсы:** встроенные словари и загружаемые языковые пакеты (`<appSupportDir>/translator_packs`).

Файл базы данных: `<appSupportDir>/patent_search_encrypted.sqlite`.

### 2. Шифрование при хранении и защита ключа

- База данных SQLite (`drift`) шифруется при хранении с использованием **SQLite3MultipleCiphers (`sqlite3mc`)**.
- 256-битный ключ шифрования создаётся локально через криптостойкий генератор `Random.secure()`.
- Ключ хранится в защищённом хранилище **Windows Credential Manager** под именем `PatentSearch.DbEncryptionKey` (`WindowsSecureKeyStorage`, вызовы `CredRead`/`CredWrite`). Ключ никогда не записывается в открытые конфиг-файлы и не отправляется по сети.

### 3. Нулевая телеметрия и локальные журналы

- Приложение **не собирает и не передаёт** телеметрию, аналитику использования, отчёты о сбоях, рекламные или отслеживающие идентификаторы, файлы cookie или историю поиска разработчику или рекламным сетям.
- Журналы диагностики (`RotatingFileLogger`) ведутся **строго локально** в `<appSupportDir>/logs/patent_search.log` (ротация по 5 МБ, до 3 архивных файлов). Пользователь может просматривать и удалять их в любой момент.

### 4. Внешние сетевые соединения и передача данных третьим лицам

Сетевые запросы выполняются **только по инициативе пользователя** и направляются напрямую в соответствующий внешний сервис:

1. **Подключённые патентные и научные реестры (до 25 встроенных источников):** Google Patents, Роспатент/ФИПС, OpenAlex, CrossRef, arXiv, Zenodo, OSTI.gov, NASA NTRS, PubMed, ClinicalTrials.gov, HAL, EconBiz, DataCite, Europe PMC, UKRI, OpenAIRE, DOAJ, CiNii, Open Canada, CSIRO, Internet Archive, PLOS, а также при наличии ваших ключей — EPO OPS и USPTO (PatentsView/ODP). Передаются только поисковые термины, фильтры и (для спецреестров) ваши API-ключи.
2. **Встроенный переводчик запросов без ИИ:** для мультиязычного поиска без API-ключа текст запроса переводится через публичные сервисы перевода (с резервным fallback на MyMemory). Профиль, заметки, история и API-ключи в переводчик не отправляются.
3. **Опциональный ИИ-поиск (режим «Свой API-ключ»):** при ручной активации и вводе собственного ключа запрос и краткие метаданные кандидатов отправляются напрямую в указанный API согласно политике конфиденциальности соответствующего провайдера.
4. **Пользовательские сайты поиска:** запросы отправляются исключительно по URL-шаблонам, которые вы добавили в разделе «Настройки → Поиск и источники».
5. **Офлайн-пакеты перевода и обновления:** загрузка языковых пакетов (`LanguagePackManager`) и проверка обновлений (`UpdateService`) с обязательной проверкой контрольной суммы **SHA-256**.

### 5. Права пользователя: экспорт, очистка и удаление (152-ФЗ РФ / GDPR)

- **Экспорт и переносимость (`.patdata`):** через экран переноса (`/transfer`) вы можете выгрузить историю, избранное, коллекции, заметки, сохранённые поиски и кэш в архив `.patdata`, зашифрованный **AES-GCM** по выбранному вами паролю. Любые API-ключи, токены и секреты принудительно **исключаются** из экспорта.
- **Очистка данных в приложении:** в разделе «Настройки → Данные и кэш» можно очистить историю поиска и локальный кэш.
- **Полное и необратимое удаление:** удалите каталог `<appSupportDir>` (включая `patent_search_encrypted.sqlite`, `translator_packs` и `logs`) и удалите запись `PatentSearch.DbEncryptionKey` в «Диспетчере учётных данных Windows».

### 6. Возрастные ограничения и изменения политики

Приложение предназначено для исследователей, инженеров, разработчиков и специалистов по интеллектуальной собственности и не предназначено для намеренного сбора данных лиц младше 16 лет. Актуальная редакция политики всегда поставляется вместе с очередным релизом приложения и доступна в разделе «Настройки → О программе → Политика конфиденциальности».

---

## English Version (EN)

### 1. Local-First Architecture & Stored Data

Patent Search Desktop follows a **local-first** architecture. The developer operates no central database for your workspace data. All user data resides exclusively on your device inside `<appSupportDir>`:

- **User profile (`UserProfiles`):** local/guest profile (display name and generated UUID).
- **Workspace records:** search history (`SearchHistoryEntries`), saved searches (`SavedSearchEntries`), bookmarks/favorites (`FavoriteEntries`), collections (`CollectionEntries`), and notes (`NoteEntries`).
- **Caches:** patent document cache (`PatentCacheEntries`) and translation cache (`TranslationCacheEntries`).
- **Settings & credentials:** app preferences (`SettingsEntries`), custom search sites, and optional user-supplied API keys (excluded from `.patdata` exports).
- **Offline assets:** bundled dictionaries and downloaded NMT language packs (`<appSupportDir>/translator_packs`).

Database file: `<appSupportDir>/patent_search_encrypted.sqlite`.

### 2. Encryption at Rest & Key Storage

- The `drift` SQLite database is encrypted at rest using **SQLite3MultipleCiphers (`sqlite3mc`)**.
- A 256-bit encryption key is generated locally using `Random.secure()`.
- The key is stored in **Windows Credential Manager** under target `PatentSearch.DbEncryptionKey` (`WindowsSecureKeyStorage` via `CredRead`/`CredWrite`). It is never written to plaintext files or transmitted over the network.

### 3. Zero Telemetry & Local Logs

- Patent Search Desktop collects and sends **zero telemetry**, analytics, crash reports, cookies, advertising IDs, or search metrics.
- Diagnostic logs (`RotatingFileLogger`) are written **strictly locally** to `<appSupportDir>/logs/patent_search.log` (5 MB rotation, up to 3 backup files).

### 4. Outbound Network Connections & Third-Party Processing

Outbound requests occur **only when initiated by the user** and go directly to the respective service:

1. **Built-in patent & scientific registries (up to 25 sources):** Google Patents, Rospatent/FIPS, OpenAlex, CrossRef, arXiv, Zenodo, OSTI.gov, NASA NTRS, PubMed, ClinicalTrials.gov, HAL, EconBiz, DataCite, Europe PMC, UKRI, OpenAIRE, DOAJ, CiNii, Open Canada, CSIRO, Internet Archive, PLOS, and (with user-supplied keys) EPO OPS and USPTO (PatentsView/ODP). Only query terms, filters, and optional registry API keys are sent.
2. **Built-in non-AI query translator:** translates search queries across registry languages via public translation endpoints (with MyMemory fallback) so foreign results are discoverable without an AI key. No profile data or API keys are sent.
3. **Optional AI search (BYOK):** when enabled with your own API key, queries and top candidate snippets are sent directly to the configured AI API endpoint under that provider's terms and privacy policy.
4. **Custom search sites:** requests go solely to URL templates you configured in *Settings -> Search & Sources*.
5. **Language packs & updates:** optional NMT language pack downloads (`LanguagePackManager`) and **SHA-256**-verified application update checks (`UpdateService`).

### 5. User Rights: Portability, Cleanup & Erasure (GDPR / 152-FZ)

- **Export (`.patdata`):** export your workspace into an **AES-GCM** password-encrypted `.patdata` archive via `/transfer`. All API keys and secret tokens are strictly excluded from exports.
- **In-app cleanup:** clear search history or local caches at any time under *Settings -> Data & Cache*.
- **Complete erasure:** delete `<appSupportDir>` (database, language packs, logs) and remove `PatentSearch.DbEncryptionKey` from Windows Credential Manager.

### 6. Children's Privacy & Updates

The software is intended for researchers, engineers, and IP professionals and does not knowingly collect personal data from children. Policy updates are bundled with new releases and accessible under *Settings -> About -> Privacy Policy*.

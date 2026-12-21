# Инструкция по релизной сборке и распространению для Windows (v1.0)

Данное руководство описывает пошаговый процесс сборки, упаковки, подписи кода и публикации релизов десктопного приложения **Patent Search Desktop** (`patent_search_desktop.exe`) для Windows x64.

---

## 1. Предварительные требования

Перед началом сборки убедитесь, что на сборочной машине Windows 10/11 (x64) установлены:

1. **Flutter SDK** (`>= 3.4.0` Dart SDK) с включённой поддержкой Windows desktop (`flutter config --enable-windows-desktop`), в `PATH` (или по пути `C:\src\flutter\bin`).
2. **Visual Studio 2022** (или Build Tools) с рабочей нагрузкой *Desktop development with C++* (MSVC, Windows 10/11 SDK, CMake).
3. **Git** для Windows.
4. **Inno Setup 6** (для создания `.exe`-установщика `PatentSearch-Setup-1.0.0.exe` через `iscc.exe`).
5. **Windows SDK (`signtool.exe`)** — входит в Visual Studio / Windows SDK, требуется для цифровой подписи кода.
6. *(Опционально для MSIX)* пакет **`msix`** (`dart pub add --dev msix` в `apps/desktop` при необходимости сборки `.msix`).

> [!IMPORTANT]
> В PowerShell 5.1 (стандартная оболочка Windows) не используйте операторы `&&` и `||` — разделяйте команды символом `;` и проверяйте `$LASTEXITCODE`.

---

## 2. Предрелизная проверка (CI и локализации)

Перед сборкой релиза выполните полный прогон анализа, генерации локализаций и тестов:

```powershell
powershell -ExecutionPolicy Bypass -File d:\Gem\patent_search\scripts\ci.ps1
```

Скрипт последовательно выполняет:
1. `dart analyze` и `dart test` в `packages/core`.
2. `flutter gen-l10n`, `flutter analyze` и `flutter test` в `apps/desktop`.

---

## 3. Сборка Windows Release (`flutter build windows --release`)

Для ручной сборки release-артефакта выполните:

```powershell
$env:Path = "C:\src\flutter\bin;$env:Path"
Set-Location d:\Gem\patent_search\apps\desktop
flutter gen-l10n
flutter build windows --release
```

При необходимости передачи встроенных API-ключей на этапе компиляции используйте `--dart-define`:

```powershell
flutter build windows --release `
  --dart-define=EPO_OPS_CONSUMER_KEY=... `
  --dart-define=EPO_OPS_CONSUMER_SECRET=... `
  --dart-define=USPTO_PATENTSVIEW_API_KEY=... `
  --dart-define=USPTO_ODP_API_KEY=...
```

Результат сборки располагается в каталоге:
`d:\Gem\patent_search\apps\desktop\build\windows\x64\runner\Release\`

Проверьте наличие ключевых файлов:
- `patent_search_desktop.exe`
- `flutter_windows.dll`
- нативной библиотеки `sqlite3mc` (в `Release\` / `native_assets`)
- каталога `data\flutter_assets\` (включая `assets/dictionaries/` и `assets/data/`)

---

## 4. Автоматизированная сборка релиз-скриптом `build_release.ps1`

Для воспроизводимой сборки используйте скрипт `d:\Gem\patent_search\packaging\windows\build_release.ps1`:

```powershell
powershell -ExecutionPolicy Bypass -File d:\Gem\patent_search\packaging\windows\build_release.ps1 `
  -Version "1.0.0" `
  -DownloadBaseUrl "https://releases.example.com/patent-search"
```

Скрипт выполняет следующие шаги:
1. Запускает `..\..\scripts\ci.ps1` (можно пропустить флагом `-SkipCi` при повторной упаковке).
2. Выполняет `flutter build windows --release` в `apps/desktop`.
3. При наличии Inno Setup (`iscc.exe`) компилирует `packaging/windows/installer.iss` в `packaging/windows/output/PatentSearch-Setup-1.0.0.exe` (можно пропустить флагом `-SkipInstaller`).
4. Вычисляет `SHA-256` и размер в байтах (`sizeBytes`) итогового артефакта.
5. Генерирует `packaging/windows/output/update_manifest.json` (UTF-8 без BOM), совместимый со схемой `UpdateManifest.fromJson` из `packages/core`.

---

## 5. Упаковка установщика Inno Setup 6 (`installer.iss`)

Скрипт `d:\Gem\patent_search\packaging\windows\installer.iss` формирует установщик `PatentSearch-Setup-1.0.0.exe`:

- **Архитектура:** Windows x64 (`ArchitecturesAllowed=x64compatible` для Inno Setup 6.3+ и `x64` для 6.0–6.2).
- **Языки мастера установки:** английский (`Default.isl`) и русский (`Languages\Russian.isl`).
- **Ярлыки и задачи:** меню «Пуск», опциональный ярлык на рабочем столе (`desktopicon`).
- **Ассоциация файлов:** регистрация расширения `.patdata` (`PatentSearch.PatdataArchive` в `HKA\Software\Classes`, поддерживающей установку как для текущего пользователя, так и для всех пользователей).
- **Удаление:** чистый деинсталлятор, удаляющий исполняемые файлы, ярлыки и записи реестра ассоциации `.patdata`, сохраняя пользовательскую зашифрованную базу данных в `%APPDATA%` / `%LOCALAPPDATA%`.

Ручная компиляция установщика после `flutter build windows --release`:

```powershell
Set-Location d:\Gem\patent_search\packaging\windows
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" /DMyAppVersion=1.0.0 installer.iss
```

---

## 6. Упаковка MSIX (`msix_config.yaml`)

Конфигурация `d:\Gem\patent_search\packaging\windows\msix_config.yaml` подготовлена для сборки пакета `.msix` (Microsoft Store или корпоративного распространения):

1. В `apps/desktop/pubspec.yaml` временно или постоянно добавьте в `dev_dependencies` пакет `msix` (например, `msix: ^3.18.0`), либо используйте глобальную утилиту.
2. В `packaging/windows/msix_config.yaml` замените заглушку `publisher: CN=PLACEHOLDER_PUBLISHER_ID` на точный `Subject` вашего сертификата подписи (или Publisher ID из Microsoft Partner Center).
3. Убедитесь, что указаны корректные пути и параметры:
   - `logo_path: ../../apps/desktop/windows/runner/resources/app_icon.ico`
   - `capabilities: internetClient`
   - `file_extension: .patdata`
4. Выполните сборку:

```powershell
Set-Location d:\Gem\patent_search\apps\desktop
flutter build windows --release
dart run msix:create --config-file ../../packaging/windows/msix_config.yaml
```

Готовый файл `PatentSearch-1.0.0.msix` будет создан в `packaging/windows/output/`.

---

## 7. Подписание кода (`signtool.exe`)

Подпись обязательна для минимизации предупреждений Windows SmartScreen (для `.exe`) и **строго обязательна** для установки `.msix`.

### 7.1. Продакшн-подпись (EV / OV Code Signing сертификат)

Подписывайте сначала основной бинарник `patent_search_desktop.exe` (до запуска Inno Setup!), а затем сам установщик `PatentSearch-Setup-1.0.0.exe` или `.msix`:

```powershell
$SignTool = "C:\Program Files (x86)\Windows Kits\10\bin\10.0.22621.0\x64\signtool.exe"
$TimestampUrl = "http://timestamp.digicert.com"

# 1. Подпись приложения перед упаковкой в Inno Setup
& $SignTool sign /fd SHA256 /tr $TimestampUrl /td SHA256 /a `
  "d:\Gem\patent_search\apps\desktop\build\windows\x64\runner\Release\patent_search_desktop.exe"

# 2. Пересборка установщика и подпись PatentSearch-Setup-1.0.0.exe
& $SignTool sign /fd SHA256 /tr $TimestampUrl /td SHA256 /a `
  "d:\Gem\patent_search\packaging\windows\output\PatentSearch-Setup-1.0.0.exe"

# 3. Проверка подписи
& $SignTool verify /pa /v "d:\Gem\patent_search\packaging\windows\output\PatentSearch-Setup-1.0.0.exe"
```

При использовании файла `.pfx` укажите `/f "path\to\cert.pfx" /p "<password>"`. Для аппаратного токена EV (HSM / SafeNet) используйте `/sha1 <THUMBPRINT>` или `/n "<Subject Name>"`.

### 7.2. Самоподписанный тестовый сертификат (для внутреннего QA / MSIX)

```powershell
# Создание тестового сертификата (запуск от имени администратора для импорта в хранилище)
$cert = New-SelfSignedCertificate `
  -Type Custom `
  -Subject "CN=PatentSearchTest" `
  -KeyUsage DigitalSignature `
  -FriendlyName "Patent Search Test Signing" `
  -CertStoreLocation "Cert:\CurrentUser\My" `
  -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")

$pwd = ConvertTo-SecureString -String "TestPass123!" -Force -AsPlainText
Export-PfxCertificate -Cert $cert -FilePath "d:\Gem\patent_search\packaging\windows\output\test_cert.pfx" -Password $pwd

# Подпись тестового артефакта
& $SignTool sign /fd SHA256 /f "d:\Gem\patent_search\packaging\windows\output\test_cert.pfx" /p "TestPass123!" `
  "d:\Gem\patent_search\packaging\windows\output\PatentSearch-Setup-1.0.0.exe"
```

> [!WARNING]
> Для установки `.msix`, подписанного самоподписанным сертификатом, на тестовом ПК необходимо предварительно импортировать публичный `.cer`-сертификат в хранилище `TrustedPeople` или `Root` локального компьютера. Не публикуйте тестовый `.pfx` и пароль в репозиторий.

---

## 8. Хостинг манифеста автообновлений и чек-лист SHA-256

Сервис `UpdateService` (`packages/core/lib/services/updates/update_service.dart`) загружает JSON-манифест по HTTPS и проверяет целостность установщика потоковым расчётом **SHA-256** перед передачей файла пользователю.

### Формат манифеста (`update_manifest.json`)

Эталонная структура приведена в `packaging/windows/update_manifest.sample.json`:

| Поле | Тип | Описание |
|---|---|---|
| `version` | `string` | SemVer версии (например, `"1.0.0"`), сравнивается через `compareSemver` |
| `releaseDate` | `string` | Дата релиза в ISO-8601 UTC (`"2026-12-17T00:00:00Z"`) |
| `changelogRu` | `string` | Описание изменений на русском языке |
| `changelogEn` | `string` | Описание изменений на английском языке |
| `downloadUrl` | `string` | Прямая HTTPS-ссылка на подписанный `PatentSearch-Setup-<ver>.exe` |
| `sha256` | `string` | SHA-256 хэш установщика в нижнем регистре (64 hex-символа) |
| `sizeBytes` | `int` | Точный размер файла установщика в байтах |
| `mandatory` | `bool` | Флаг обязательного обновления |
| `minSupportedVersion` | `string?` | Опциональная минимальная поддерживаемая версия для принудительного обновления |

> [!CAUTION]
> Если вы подписываете `PatentSearch-Setup-1.0.0.exe` **после** запуска `build_release.ps1`, цифровая подпись изменяет байты и хэш файла. Обязательно пересчитайте `sha256` и `sizeBytes` уже **подписанного** финального файла перед публикацией `update_manifest.json`!

### Чек-лист перед публикацией релиза

1. [ ] Запустить `scripts/ci.ps1` и убедиться, что все тесты и анализаторы завершились с кодом `0`.
2. [ ] Проверить, что `apps/desktop/pubspec.yaml` (`version`) и `settings_screen.dart` (`kSettingsAppVersion`) соответствуют версии релиза.
3. [ ] Подписать `patent_search_desktop.exe` и итоговый установщик `PatentSearch-Setup-<ver>.exe` (`signtool verify /pa`).
4. [ ] Пересчитать SHA-256 финального подписанного файла:
   ```powershell
   (Get-FileHash -Path ".\output\PatentSearch-Setup-1.0.0.exe" -Algorithm SHA256).Hash.ToLowerInvariant()
   (Get-Item ".\output\PatentSearch-Setup-1.0.0.exe").Length
   ```
5. [ ] Обновить `sha256`, `sizeBytes` и `downloadUrl` в `update_manifest.json` и проверить валидность JSON.
6. [ ] Загрузить установщик и `update_manifest.json` на HTTPS-хостинг (GitHub Releases / S3 / CDN с корректным `Content-Type: application/json`).
7. [ ] Проверить установку на чистой Windows 10/11 VM: запуск приложения, открытие `.patdata`, проверка обновления через экран «Настройки -> О программе», корректная деинсталляция.

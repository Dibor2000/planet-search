; Inno Setup 6 Script for Patent Search Desktop (Windows x64)
; Build prerequisites:
;   flutter build windows --release (in apps/desktop)
; Compile with:
;   iscc installer.iss
;   or via build_release.ps1

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

#define MyAppName "Patent Search"
#define MyAppPublisher "Patent Search"
#define MyAppURL "https://github.com/Dibor2000/planet-search"
#define MyAppExeName "patent_search_desktop.exe"
#define BuildReleaseDir "..\..\apps\desktop\build\windows\x64\runner\Release"
#define PatdataProgId "PatentSearch.PatdataArchive"

[Setup]
; Unique application identifier (keep constant across versions for clean upgrades)
AppId={{B7E4E82A-6E1D-4D8E-9C3A-8C9F2A1D4E01}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\PatentSearch
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
DisableProgramGroupPage=yes
#if VER >= EncodeVer(6, 3, 0)
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#else
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
#endif
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=output
OutputBaseFilename=PatentSearch-Setup-{#MyAppVersion}
SetupIconFile=..\..\apps\desktop\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ChangesAssociations=yes
CloseApplications=yes
RestartApplications=no
ShowLanguageDialog=auto
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Desktop Installer
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[CustomMessages]
english.PatdataFileDesc=Patent Search Data Archive (.patdata)
russian.PatdataFileDesc=Архив данных Patent Search (.patdata)
english.TypeFull=Full installation (with offline translation packs)
russian.TypeFull=Полная установка (с офлайн-пакетами перевода)
english.TypeCompact=Compact installation (application only)
russian.TypeCompact=Базовая установка (только приложение)
english.TypeCustom=Custom installation
russian.TypeCustom=Выборочная установка
english.CompCore=Patent Search Desktop (Core application)
russian.CompCore=Patent Search Desktop (Основное приложение)
english.CompLangPacks=Offline translation language packs
russian.CompLangPacks=Офлайн-пакеты перевода
english.CompLangEnRu=English -> Russian (EN -> RU)
russian.CompLangEnRu=Английский -> Русский (EN -> RU)
english.CompLangRuEn=Russian -> English (RU -> EN)
russian.CompLangRuEn=Русский -> Английский (RU -> EN)
english.CompLangDeRu=German -> Russian (DE -> RU)
russian.CompLangDeRu=Немецкий -> Русский (DE -> RU)
english.CompLangZhRu=Chinese -> Russian (ZH -> RU)
russian.CompLangZhRu=Китайский -> Русский (ZH -> RU)
english.CompLangJaRu=Japanese -> Russian (JA -> RU)
russian.CompLangJaRu=Японский -> Русский (JA -> RU)

[Types]
Name: "full"; Description: "{cm:TypeFull}"
Name: "compact"; Description: "{cm:TypeCompact}"
Name: "custom"; Description: "{cm:TypeCustom}"; Flags: iscustom

[Components]
Name: "core"; Description: "{cm:CompCore}"; Types: full compact custom; Flags: fixed
Name: "langpacks"; Description: "{cm:CompLangPacks}"; Types: full
Name: "langpacks\en_ru"; Description: "{cm:CompLangEnRu}"; Types: full
Name: "langpacks\ru_en"; Description: "{cm:CompLangRuEn}"; Types: full
Name: "langpacks\de_ru"; Description: "{cm:CompLangDeRu}"; Types: full
Name: "langpacks\zh_ru"; Description: "{cm:CompLangZhRu}"; Types: full
Name: "langpacks\ja_ru"; Description: "{cm:CompLangJaRu}"; Types: full

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "associatepatdata"; Description: "{cm:AssocFileExtension,{#MyAppName},.patdata}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: core
Source: "langpacks\en-ru\*"; DestDir: "{userappdata}\com.patentsearch\patent_search_desktop\translator_packs\patent-translator-en-ru"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: langpacks\en_ru
Source: "langpacks\ru-en\*"; DestDir: "{userappdata}\com.patentsearch\patent_search_desktop\translator_packs\patent-translator-ru-en"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: langpacks\ru_en
Source: "langpacks\de-ru\*"; DestDir: "{userappdata}\com.patentsearch\patent_search_desktop\translator_packs\patent-translator-de-en"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: langpacks\de_ru
Source: "langpacks\zh-ru\*"; DestDir: "{userappdata}\com.patentsearch\patent_search_desktop\translator_packs\patent-translator-zh-en"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: langpacks\zh_ru
Source: "langpacks\ja-ru\*"; DestDir: "{userappdata}\com.patentsearch\patent_search_desktop\translator_packs\patent-translator-ja-en"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: langpacks\ja_ru

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Registry]
; Register .patdata encrypted transfer archive association (supports both per-user HKCU and per-machine HKLM via HKA)
Root: HKA; Subkey: "Software\Classes\.patdata"; ValueType: string; ValueName: ""; ValueData: "{#PatdataProgId}"; Flags: uninsdeletevalue; Tasks: associatepatdata
Root: HKA; Subkey: "Software\Classes\.patdata\OpenWithProgids"; ValueType: string; ValueName: "{#PatdataProgId}"; ValueData: ""; Flags: uninsdeletevalue; Tasks: associatepatdata
Root: HKA; Subkey: "Software\Classes\{#PatdataProgId}"; ValueType: string; ValueName: ""; ValueData: "{cm:PatdataFileDesc}"; Flags: uninsdeletekey; Tasks: associatepatdata
Root: HKA; Subkey: "Software\Classes\{#PatdataProgId}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#MyAppExeName},0"; Tasks: associatepatdata
Root: HKA; Subkey: "Software\Classes\{#PatdataProgId}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""; Tasks: associatepatdata

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Clean up any temporary runtime logs placed inside the installation folder while preserving user data in AppData
Type: filesandordirs; Name: "{app}\logs"
Type: dirifempty; Name: "{app}"

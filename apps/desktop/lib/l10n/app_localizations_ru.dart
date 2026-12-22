// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Поиск патентов';

  @override
  String get emptyStateTitle => 'Рабочее пространство готово';

  @override
  String get emptyStateMessage =>
      'Локальный поиск, анализ и перевод патентной документации.';

  @override
  String get themeLabel => 'Тема';

  @override
  String get themeSystem => 'Система';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeToggleToDark => 'Переключить на тёмную тему';

  @override
  String get themeToggleToLight => 'Переключить на светлую тему';

  @override
  String get languageLabel => 'Язык';

  @override
  String get languageRu => 'RU';

  @override
  String get languageEn => 'EN';

  @override
  String get openComponentGallery => 'Галерея компонентов';

  @override
  String get galleryTitle => 'Галерея дизайн-системы';

  @override
  String get gallerySubtitle =>
      'Интерактивная витрина 10 базовых компонентов UI';

  @override
  String get galleryBackToHome => 'На главную';

  @override
  String get gallerySectionButtons => 'Кнопки (AppButton)';

  @override
  String get gallerySectionSearch => 'Поле поиска (AppSearchField)';

  @override
  String get gallerySectionModes => 'Чипы режимов (ModeChip)';

  @override
  String get gallerySectionStatuses => 'Статусы патентов (StatusBadge)';

  @override
  String get gallerySectionMatchScore =>
      'Оценка совпадения (MatchScoreIndicator)';

  @override
  String get gallerySectionPatentCard =>
      'Карточка патента (PatentCardPlaceholder)';

  @override
  String get gallerySectionDialog => 'Диалоговое окно (AppDialog)';

  @override
  String get gallerySectionTooltips => 'Подсказки (AppTooltip)';

  @override
  String get gallerySectionEmptyState => 'Пустое состояние (EmptyState)';

  @override
  String get gallerySectionSkeletons =>
      'Скелетоны загрузки (SkeletonBox и PatentCardSkeleton)';

  @override
  String get galleryButtonPrimary => 'Основная';

  @override
  String get galleryButtonSecondary => 'Вторичная';

  @override
  String get galleryButtonGhost => 'Прозрачная';

  @override
  String get galleryButtonDanger => 'Опасная';

  @override
  String get galleryButtonSmall => 'Маленькая';

  @override
  String get galleryButtonMedium => 'Средняя';

  @override
  String get galleryButtonLarge => 'Большая';

  @override
  String get galleryButtonLoading => 'Загрузка';

  @override
  String get galleryButtonDisabled => 'Неактивна';

  @override
  String get galleryButtonExpanded => 'Во всю ширину';

  @override
  String galleryButtonClicked(String label) {
    return 'Нажата кнопка: $label';
  }

  @override
  String get gallerySearchHint =>
      'Поиск по номеру патента, МПК или ключевым словам...';

  @override
  String gallerySearchQueryLabel(String query) {
    return 'Текущий запрос: $query';
  }

  @override
  String get gallerySearchEmptyQuery => 'Запрос пуст';

  @override
  String get gallerySearchActionLabel => 'Найти';

  @override
  String get modeKeywordSearch => 'По ключевым словам';

  @override
  String get modeSemanticSearch => 'Семантический поиск';

  @override
  String get modeImageSearch => 'Поиск по чертежам';

  @override
  String get modeSoonLabel => 'Скоро';

  @override
  String get modeImageSoonTooltip =>
      'Поиск по изображениям появится в следующих версиях';

  @override
  String gallerySelectedMode(String mode) {
    return 'Выбран режим: $mode';
  }

  @override
  String get statusActive => 'Действует';

  @override
  String get statusPending => 'Заявка';

  @override
  String get statusExpired => 'Истёк';

  @override
  String get statusRevoked => 'Отозван';

  @override
  String get statusUnknown => 'Неизвестно';

  @override
  String get matchScoreLabel => 'Совпадение';

  @override
  String get matchScoreHigh => 'Высокое (92%)';

  @override
  String get matchScoreMedium => 'Среднее (64%)';

  @override
  String get matchScoreLow => 'Низкое (28%)';

  @override
  String get galleryPatentSampleTitle =>
      'Способ локального векторного индексирования и поиска патентных формул с гибридным ранжированием';

  @override
  String get galleryPatentSampleSummary =>
      'Изобретение относится к системам информационного поиска и обеспечивает быстрый офлайн-поиск по формуле и описанию изобретения с объяснимым ранжированием совпадений и локальным кешированием чертежей.';

  @override
  String get galleryPatentSampleCountry => 'RU';

  @override
  String get galleryPatentSampleNumber => 'RU 2794102 C1';

  @override
  String get galleryPatentSampleDate => '2024-03-18';

  @override
  String galleryPatentCardTapped(String number) {
    return 'Открыта карточка: $number';
  }

  @override
  String get galleryPatentImageLabel => 'Чертёж 1';

  @override
  String get galleryDialogTrigger => 'Открыть диалог';

  @override
  String get galleryDialogDangerTrigger => 'Открыть опасный диалог';

  @override
  String get galleryDialogTitle => 'Подтверждение действия';

  @override
  String get galleryDialogContent =>
      'Локальный индекс будет пересобран из сохранённых документов. Это не повлияет на исходные файлы патентов.';

  @override
  String get galleryDialogDangerTitle => 'Удалить локальный кэш?';

  @override
  String get galleryDialogDangerContent =>
      'Все сохранённые фрагменты и векторные индексы будут удалены без возможности восстановления.';

  @override
  String get galleryDialogConfirm => 'Подтвердить';

  @override
  String get galleryDialogDelete => 'Удалить';

  @override
  String get galleryDialogCancel => 'Отмена';

  @override
  String get galleryDialogResultConfirmed => 'Диалог подтверждён';

  @override
  String get galleryDialogResultCancelled => 'Диалог отменён';

  @override
  String get galleryTooltipTarget => 'Наведите или сфокусируйтесь';

  @override
  String get galleryTooltipMessage =>
      'Компактная подсказка дизайн-системы с чётким контрастом';

  @override
  String get galleryTooltipSecondaryTarget => 'Горячая клавиша';

  @override
  String get galleryTooltipSecondaryMessage =>
      'Нажмите Escape, чтобы очистить или снять фокус с поиска';

  @override
  String get galleryEmptyTitle => 'Патенты не найдены';

  @override
  String get galleryEmptyDescription =>
      'Попробуйте изменить ключевые слова, снять фильтры по странам или расширить диапазон дат.';

  @override
  String get galleryEmptyAction => 'Сбросить фильтры';

  @override
  String get galleryEmptyActionTriggered => 'Фильтры сброшены';

  @override
  String get gallerySkeletonBoxLabel => 'Базовые блоки SkeletonBox';

  @override
  String get gallerySkeletonCardLabel => 'Заглушка карточки PatentCardSkeleton';

  @override
  String get welcomeTitle => 'Добро пожаловать в Поиск патентов';

  @override
  String get welcomeSubtitle =>
      'Локальное рабочее пространство для поиска, анализа и перевода патентов. Ваши данные надёжно зашифрованы на этом устройстве.';

  @override
  String get welcomeContinueAsGuest => 'Продолжить как гость';

  @override
  String get welcomeGuestHint =>
      'Начните работу сразу без регистрации — поиск, избранное и заметки сохраняются локально.';

  @override
  String get welcomeRemoteAuthDivider => 'Облачные аккаунты';

  @override
  String get welcomeAuthYandex => 'Войти через Яндекс ID';

  @override
  String get welcomeAuthEmail => 'Войти по Email';

  @override
  String get welcomeRemoteAuthSoonTooltip =>
      'Удалённый вход и облачная синхронизация появятся в версии v2';

  @override
  String get homeGuestProfileLabel => 'Локальный гость';

  @override
  String get homeHistoryTitle => 'История поиска';

  @override
  String get homeHistorySearchHint => 'Поиск по истории...';

  @override
  String get homeHistoryGroupPinned => 'Закреплённые';

  @override
  String get homeHistoryGroupToday => 'Сегодня';

  @override
  String get homeHistoryGroupYesterday => 'Вчера';

  @override
  String get homeHistoryGroupEarlier => 'Раньше';

  @override
  String get homeHistoryEmptyTitle => 'История поиска пуста';

  @override
  String get homeHistoryEmptyFilter => 'Совпадений в истории не найдено';

  @override
  String get homeHistoryCollapseTooltip => 'Свернуть историю';

  @override
  String get homeHistoryExpandTooltip => 'Развернуть историю';

  @override
  String get homeHistoryMenuTooltip => 'Открыть историю поиска';

  @override
  String get homeHistoryPinTooltip => 'Закрепить';

  @override
  String get homeHistoryUnpinTooltip => 'Открепить';

  @override
  String get homeHistoryDeleteTooltip => 'Удалить запись';

  @override
  String homeHistoryResultCount(int count) {
    return 'Результатов: $count';
  }

  @override
  String get homeSettingsTooltip => 'Настройки';

  @override
  String get homeDialogClose => 'Закрыть';

  @override
  String get homeSearchHint =>
      'Введите ключевые слова, номер патента или описание задачи...';

  @override
  String get homeSearchClearTooltip => 'Очистить запрос';

  @override
  String get homeSearchSubmitLabel => 'Найти';

  @override
  String get searchModeStandard => 'Обычный';

  @override
  String get searchModeAdvanced => 'Расширенный';

  @override
  String get searchModePatentability => 'Патентоспособность';

  @override
  String get searchModeCopyright => 'Авторское право';

  @override
  String get searchModeByNumber => 'По номеру';

  @override
  String get searchModeSoonTooltip =>
      'Этот режим поиска появится в следующих версиях';

  @override
  String get homeResultsPreviewHeading => 'Предпросмотр результатов';

  @override
  String homeResultsPreviewSubtitle(String query, String mode) {
    return 'Запрос: «$query» · Режим: $mode (демо-предпросмотр — поисковые провайдеры подключатся на этапе 7)';
  }

  @override
  String get homeResultsBackButton => 'Новый поиск';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsBackToHome => 'Назад';

  @override
  String get settingsSectionGeneral => 'Основные';

  @override
  String get settingsSectionSearchSources => 'Поиск и источники';

  @override
  String get settingsSectionAi => 'ИИ';

  @override
  String get settingsSectionDataCache => 'Данные и кэш';

  @override
  String get settingsSectionAccount => 'Аккаунт';

  @override
  String get settingsSectionAbout => 'О программе';

  @override
  String get settingsGeneralSubtitle =>
      'Внешний вид, язык интерфейса и параметры автоматического перевода.';

  @override
  String get settingsThemeDescription =>
      'Выберите светлую, тёмную или системную тему оформления.';

  @override
  String get settingsLanguageDescription =>
      'Переключение языка интерфейса между русским и английским.';

  @override
  String get settingsAutoTranslateTitle => 'Автоперевод результатов';

  @override
  String get settingsAutoTranslateDescription =>
      'Автоматически переводить иностранные рефераты и формулы патентов на язык интерфейса.';

  @override
  String get settingsSearchSourcesSubtitle =>
      'Языки поиска по умолчанию, патентные ведомства и активные источники данных.';

  @override
  String get settingsSearchLanguagesTitle => 'Языки поиска по умолчанию';

  @override
  String get settingsSearchLanguagesDescription =>
      'Языки, используемые для расширения запросов и двуязычного сопоставления.';

  @override
  String get settingsSearchCountriesTitle => 'Страны и ведомства по умолчанию';

  @override
  String get settingsSearchCountriesDescription =>
      'Юрисдикции, выбираемые по умолчанию при новом поиске.';

  @override
  String get settingsEnabledSourcesTitle => 'Источники данных';

  @override
  String get settingsEnabledSourcesDescription =>
      'Патентные базы, используемые при выполнении поиска.';

  @override
  String get settingsSourceGooglePatents => 'Google Patents (Весь мир)';

  @override
  String get settingsSourceGooglePatentsDescription =>
      'Бесплатный мировой поиск патентов (US, EP, WO, CN, JP, KR, DE) с полной формулой, чертежами и PDF со страницы без API-ключа.';

  @override
  String get settingsSourceCrossRef => 'CrossRef (Мировые DOI)';

  @override
  String get settingsSourceCrossRefDescription =>
      'Бесплатная международная база научных статей, патентных цитирований и технических публикаций без API-ключа.';

  @override
  String get settingsSourceArxiv => 'arXiv (Препринты)';

  @override
  String get settingsSourceArxivDescription =>
      'Бесплатный международный архив технических и научных препринтов с прямыми ссылками на PDF без API-ключа.';

  @override
  String get settingsSourceZenodo => 'CERN Zenodo (Европейский архив)';

  @override
  String get settingsSourceZenodoDescription =>
      'Бесплатный европейский репозиторий исследований, отчётов и наборов данных с PDF без API-ключа.';

  @override
  String get settingsSourceOstiUs => 'OSTI.GOV (Минэнерго США)';

  @override
  String get settingsSourceOstiUsDescription =>
      'Бесплатный реестр НИОКР, патентов и технических отчётов Минэнерго США без API-ключа.';

  @override
  String get settingsSourceNasaNtrs => 'NASA NTRS (США)';

  @override
  String get settingsSourceNasaNtrsDescription =>
      'Бесплатная база аэрокосмических отчётов, разработок NASA и PDF без API-ключа.';

  @override
  String get settingsSourcePubmedUs => 'NIH PubMed (США)';

  @override
  String get settingsSourcePubmedUsDescription =>
      'Бесплатный медицинский и биотехнологический индекс США для поиска уровня техники без API-ключа.';

  @override
  String get settingsSourceClinicalTrialsUs => 'ClinicalTrials.gov (США)';

  @override
  String get settingsSourceClinicalTrialsUsDescription =>
      'Бесплатный реестр клинических и фармацевтических исследований США без API-ключа.';

  @override
  String get settingsSourceHalFr => 'HAL Archive (Франция)';

  @override
  String get settingsSourceHalFrDescription =>
      'Бесплатный открытый архив CNRS/INRIA (Франция) с научными трудами и PDF без API-ключа.';

  @override
  String get settingsSourceEconbizDe => 'EconBiz ZBW (Германия)';

  @override
  String get settingsSourceEconbizDeDescription =>
      'Бесплатный немецкий портал Лейбница (ZBW) с промышленными исследованиями и PDF без API-ключа.';

  @override
  String get settingsSourceDataciteDe => 'DataCite TIB (Германия / Мир)';

  @override
  String get settingsSourceDataciteDeDescription =>
      'Бесплатный реестр DOI (TIB Ганновер) технических датасетов, ПО и отчётов без API-ключа.';

  @override
  String get settingsSourceEuropePmc => 'Europe PMC (Великобритания / ЕС)';

  @override
  String get settingsSourceEuropePmcDescription =>
      'Бесплатный европейский биотехнологический индекс с прямыми PDF без API-ключа.';

  @override
  String get settingsSourceUkriUk => 'UKRI GtR (Великобритания)';

  @override
  String get settingsSourceUkriUkDescription =>
      'Бесплатный британский портал инновационных грантов и инженерных проектов без API-ключа.';

  @override
  String get settingsSourceOpenaireEu => 'OpenAIRE (Евросоюз)';

  @override
  String get settingsSourceOpenaireEuDescription =>
      'Бесплатный общеевропейский архив научных и технологических проектов Horizon EU без API-ключа.';

  @override
  String get settingsSourceDoaj => 'DOAJ (Швеция / 130+ стран)';

  @override
  String get settingsSourceDoajDescription =>
      'Бесплатный шведский каталог рецензируемых журналов более чем из 130 стран без API-ключа.';

  @override
  String get settingsSourceCiniiJp => 'CiNii Research (Япония)';

  @override
  String get settingsSourceCiniiJpDescription =>
      'Бесплатный японский реестр NII с техническими публикациями и проектами KAKEN без API-ключа.';

  @override
  String get settingsSourceOpenCanada => 'Open Canada (Канада)';

  @override
  String get settingsSourceOpenCanadaDescription =>
      'Бесплатный государственный портал технических отчётов и данных Канады без API-ключа.';

  @override
  String get settingsSourceCsiroAu => 'CSIRO Data Portal (Австралия)';

  @override
  String get settingsSourceCsiroAuDescription =>
      'Бесплатный австралийский национальный архив научных и инженерных исследований без API-ключа.';

  @override
  String get settingsSourceInternetArchive => 'Internet Archive (США / Мир)';

  @override
  String get settingsSourceInternetArchiveDescription =>
      'Бесплатный архив исторических патентов USPTO, инженерных справочников и сканов без API-ключа.';

  @override
  String get settingsSourcePlos => 'PLOS (США / Мир)';

  @override
  String get settingsSourcePlosDescription =>
      'Бесплатный открытый реестр научных публикаций без API-ключа.';

  @override
  String get settingsSourceOpenAlex => 'OpenAlex (онлайн-поиск)';

  @override
  String get settingsSourceOpenAlexDescription =>
      'Бесплатный открытый индекс научных публикаций и технических документов без API-ключа.';

  @override
  String get settingsSourceEpoOps => 'EPO Open Patent Services (OPS)';

  @override
  String get settingsSourceEpoOpsDescription =>
      'Европейские и PCT-документы, рефераты и патентные семейства (нужны бесплатные API-ключи ниже).';

  @override
  String get settingsSourceUspto => 'USPTO PatentsView';

  @override
  String get settingsSourceUsptoDescription =>
      'Выданные патенты и опубликованные заявки США (нужен бесплатный API-ключ ниже).';

  @override
  String get settingsSourceRospatent => 'Открытые данные Роспатента';

  @override
  String get settingsSourceRospatentDescription =>
      'Реестр патентов Российской Федерации и евразийские документы.';

  @override
  String get settingsApiKeysTitle => 'API-ключи источников';

  @override
  String get settingsApiKeysDescription =>
      'Необязательные ключи для прямого поиска в реестрах EPO OPS, USPTO и Роспатента. Сохраняются локально и не включаются в экспорт .patdata.';

  @override
  String get settingsApiKeyEpoConsumerKeyLabel => 'EPO OPS Consumer Key';

  @override
  String get settingsApiKeyEpoConsumerSecretLabel => 'EPO OPS Consumer Secret';

  @override
  String get settingsApiKeyUsptoPatentsViewLabel => 'USPTO PatentsView API Key';

  @override
  String get settingsApiKeyUsptoOdpLabel => 'USPTO ODP API Key';

  @override
  String get settingsApiKeyRospatentTokenLabel => 'Роспатент API Bearer Token';

  @override
  String get settingsApiKeysSaveButton => 'Сохранить ключи';

  @override
  String get settingsApiKeysSavedMessage =>
      'API-ключи сохранены и применены к поиску.';

  @override
  String get settingsSearchLangEn => 'EN · Английский';

  @override
  String get settingsSearchLangRu => 'RU · Русский';

  @override
  String get settingsSearchLangZh => 'ZH · Китайский';

  @override
  String get settingsSearchLangJa => 'JA · Японский';

  @override
  String get settingsSearchLangKo => 'KO · Корейский';

  @override
  String get settingsSearchLangDe => 'DE · Немецкий';

  @override
  String get settingsSearchLangFr => 'FR · Французский';

  @override
  String get settingsSearchLangEs => 'ES · Испанский';

  @override
  String get settingsCountryWo => 'WO · ВОИС (PCT)';

  @override
  String get settingsCountryEp => 'EP · ЕПВ';

  @override
  String get settingsCountryUs => 'US · США';

  @override
  String get settingsCountryRu => 'RU · Россия';

  @override
  String get settingsCountryCn => 'CN · Китай';

  @override
  String get settingsCountryJp => 'JP · Япония';

  @override
  String get settingsCountryKr => 'KR · Корея';

  @override
  String get settingsCountryDe => 'DE · Германия';

  @override
  String get settingsCountryFr => 'FR · Франция';

  @override
  String get settingsCountryGb => 'GB · Великобритания';

  @override
  String get settingsCountryCa => 'CA · Канада';

  @override
  String get settingsCountryAu => 'AU · Австралия';

  @override
  String get settingsAiSubtitle =>
      'Выберите режим работы ИИ и задачи, использующие локальные или облачные модели.';

  @override
  String get settingsAiModeTitle => 'Режим ИИ';

  @override
  String get settingsAiModeDescription =>
      'Локальный режим работает офлайн на устройстве. Свой API-ключ позволяет подключить любого совместимого ИИ-провайдера по ссылке и ключу для расширения запросов и переранжирования; облачная подписка появится позже.';

  @override
  String get settingsAiModeLocal => 'Локальный';

  @override
  String get settingsAiModeByok => 'Свой API-ключ';

  @override
  String get settingsAiModeSubscription => 'Подписка';

  @override
  String get settingsAiModeSoonTooltip =>
      'Облачная подписка ИИ появится в следующих версиях';

  @override
  String get settingsAiProviderTitle => 'Свой ИИ-провайдер';

  @override
  String get settingsAiProviderHint =>
      'Укажите ссылку API любого совместимого ИИ-провайдера (OpenAI-совместимый API, OpenRouter, DeepSeek, Anthropic, локальный Ollama/LM Studio и др.) и свой API-ключ. Ключ хранится локально и не включается в экспорт .patdata.';

  @override
  String get settingsAiProviderUrlLabel => 'Ссылка провайдера (URL)';

  @override
  String get settingsAiProviderUrlPlaceholder => 'https://api.openai.com/v1';

  @override
  String get settingsAiProviderUrlInvalid =>
      'Введите корректную ссылку провайдера с http:// или https://.';

  @override
  String get settingsAiApiKeyLabel => 'API-ключ';

  @override
  String get settingsAiModelLabel => 'Модель (необязательно)';

  @override
  String get settingsAiModelPlaceholder =>
      'например, gpt-4o-mini, deepseek-chat, claude-3-5-haiku-latest';

  @override
  String get settingsAiFetchModelsButton => 'Найти модели';

  @override
  String get settingsAiFetchingModels => 'Анализ моделей провайдера...';

  @override
  String settingsAiModelsFound(int count) {
    return 'Найдено моделей: $count';
  }

  @override
  String get settingsAiModelsSelectLabel => 'Выберите найденную модель';

  @override
  String get settingsAiModelsEmpty =>
      'Провайдер не вернул подходящих текстовых моделей. Вы можете указать модель вручную ниже.';

  @override
  String get settingsAiModelsNeedCredentials =>
      'Сначала укажите корректную ссылку провайдера и API-ключ, чтобы найти доступные модели.';

  @override
  String settingsAiModelsError(String error) {
    return 'Не удалось получить список моделей от провайдера ($error). Вы можете указать модель вручную.';
  }

  @override
  String get settingsAiProviderSaveButton => 'Сохранить';

  @override
  String get settingsAiProviderSavedMessage =>
      'Настройки ИИ-провайдера сохранены и активны для поиска.';

  @override
  String get settingsAiTasksTitle => 'Задачи ИИ';

  @override
  String get settingsAiTaskTranslationTitle => 'Перевод';

  @override
  String get settingsAiTaskTranslationDescription =>
      'Использовать согласование терминов с помощью ИИ при переводе формул и рефератов.';

  @override
  String get settingsAiTaskSearchTitle => 'Поиск';

  @override
  String get settingsAiTaskSearchDescription =>
      'Подбор синонимов, подсказок МПК и семантическое расширение запросов.';

  @override
  String get settingsDataCacheSubtitle =>
      'Управление локальной историей поиска, памятью переводов и кэшем патентов.';

  @override
  String get settingsClearHistoryTitle => 'История поиска';

  @override
  String get settingsClearHistoryDescription =>
      'Удалить все сохранённые поисковые запросы, включая закреплённые, из локальной базы данных.';

  @override
  String get settingsClearHistoryButton => 'Очистить историю поиска';

  @override
  String get settingsClearHistoryDialogTitle => 'Очистить историю поиска?';

  @override
  String get settingsClearHistoryDialogBody =>
      'Все записи истории поиска, включая закреплённые запросы, будут безвозвратно удалены с этого устройства.';

  @override
  String get settingsClearHistorySuccess => 'История поиска очищена.';

  @override
  String get settingsClearCacheTitle => 'Кэш переводов и патентов';

  @override
  String get settingsClearCacheDescription =>
      'Очистить сохранённые переводы и удалить устаревшие снимки патентных документов.';

  @override
  String get settingsClearCacheButton => 'Очистить кэш';

  @override
  String get settingsClearCacheDialogTitle => 'Очистить локальный кэш?';

  @override
  String get settingsClearCacheDialogBody =>
      'Все сохранённые переводы и устаревшие записи кэша патентов будут удалены.';

  @override
  String get settingsClearCacheSuccess => 'Локальный кэш очищен.';

  @override
  String get settingsDialogCancel => 'Отмена';

  @override
  String get settingsDialogConfirmClear => 'Очистить';

  @override
  String get settingsAccountSubtitle =>
      'Текущий локальный профиль и переносная резервная копия данных.';

  @override
  String get settingsAccountProfileIdLabel => 'UUID профиля';

  @override
  String get settingsAccountBackupTitle => 'Резервная копия (.patdata)';

  @override
  String get settingsAccountBackupDescription =>
      'Экспорт или импорт зашифрованных коллекций, заметок и настроек.';

  @override
  String get settingsAccountExportButton => 'Экспорт .patdata';

  @override
  String get settingsAccountImportButton => 'Импорт .patdata';

  @override
  String get settingsAccountBackupSoonTooltip =>
      'Зашифрованный экспорт и импорт .patdata появятся в следующих версиях';

  @override
  String get settingsAboutSubtitle =>
      'Версия приложения, правовое уведомление и статус обновлений.';

  @override
  String get settingsAboutVersionLabel => 'Версия';

  @override
  String get settingsAboutDisclaimerTitle => 'Правовое уведомление';

  @override
  String get settingsAboutDisclaimerBody =>
      'Приложение «Поиск патентов» предоставляет инструменты информационного поиска, перевода и анализа. Результаты поиска и переводы не являются юридической консультацией или официальным заключением о патентоспособности.';

  @override
  String get settingsCheckUpdatesButton => 'Проверить обновления';

  @override
  String settingsUpdatesUpToDate(Object version) {
    return 'Установлена актуальная версия ($version).';
  }

  @override
  String get searchStagePreparing => 'Анализ и нормализация запроса...';

  @override
  String get searchStageTranslating =>
      'Перевод патентных терминов и подбор синонимов...';

  @override
  String get searchStageClassifying => 'Определение классов МПК/CPC...';

  @override
  String get searchStageBuildingQueries =>
      'Построение запросов для источников...';

  @override
  String get searchStageSearchingExact => 'Точный поиск по патентным базам...';

  @override
  String get searchStageSearchingExpanded =>
      'Расширенный поиск с учётом синонимов...';

  @override
  String get searchStageDeduplicating => 'Дедупликация патентных семейств...';

  @override
  String get searchStageRanking =>
      'Ранжирование результатов по релевантности...';

  @override
  String get searchStageCompleted => 'Поиск завершён';

  @override
  String get searchStageFailed => 'Ошибка поиска';

  @override
  String get searchStageCancelled => 'Поиск отменён';

  @override
  String get searchCancelButton => 'Отмена';

  @override
  String get searchRetryButton => 'Повторить';

  @override
  String get searchPredictedIpcLabel => 'Прогноз МПК/CPC';

  @override
  String get homeResultsHeading => 'Результаты поиска';

  @override
  String homeResultsSummary(int count, String query, String mode) {
    return 'Найдено: $count · Запрос: «$query» · Режим: $mode';
  }

  @override
  String get patentNoAbstract => 'Реферат отсутствует.';

  @override
  String searchPartialErrorBanner(String providers) {
    return 'Некоторые источники вернули ошибку ($providers), поэтому показаны не все результаты. Для получения полных результатов попробуйте включить VPN.';
  }

  @override
  String searchIntermediateResultsBanner(int count) {
    return 'Идёт поиск… Показаны промежуточные результаты ($count)';
  }

  @override
  String get searchCachedResultsBanner =>
      'Показаны локально сохранённые результаты поиска';

  @override
  String get searchRefreshCachedButton => 'Обновить';

  @override
  String get searchEmptyTitle => 'Патенты не найдены';

  @override
  String searchEmptyDescription(String query) {
    return 'По запросу «$query» ничего не найдено. Попробуйте изменить ключевые слова или проверить активные источники в настройках.';
  }

  @override
  String get searchErrorTitle => 'Ошибка поиска';

  @override
  String get searchErrorDescription =>
      'Не удалось выполнить поиск из-за ошибки источника данных или сети. Проверьте подключение или попробуйте включить VPN и повторите попытку.';

  @override
  String get searchCancelledTitle => 'Поиск отменён';

  @override
  String searchCancelledDescription(String query) {
    return 'Поиск по запросу «$query» был остановлен до завершения.';
  }

  @override
  String resultsShowingCount(int shown, int filtered) {
    return 'Показано $shown из $filtered';
  }

  @override
  String resultsShowingFilteredCount(int shown, int filtered, int total) {
    return 'Показано $shown из $filtered (всего $total)';
  }

  @override
  String get resultsSortLabel => 'Сортировка';

  @override
  String get resultsSortRelevance => 'Релевантность';

  @override
  String get resultsSortFilingDate => 'Дата подачи';

  @override
  String get resultsSortPubDate => 'Дата публикации';

  @override
  String get resultsSortCountry => 'Страна';

  @override
  String get resultsSortStatus => 'Статус';

  @override
  String get resultsSortAscendingTooltip => 'По возрастанию';

  @override
  String get resultsSortDescendingTooltip => 'По убыванию';

  @override
  String get resultsFilterCountryLabel => 'Страна';

  @override
  String get resultsFilterStatusLabel => 'Статус';

  @override
  String get resultsFilterYearFromHint => 'Год с';

  @override
  String get resultsFilterYearToHint => 'Год по';

  @override
  String get resultsFilterIpcHint => 'МПК (напр. H01M)';

  @override
  String get resultsResetFiltersButton => 'Сбросить фильтры';

  @override
  String resultsLoadMoreButton(int remaining) {
    return 'Показать ещё (осталось $remaining)';
  }

  @override
  String get resultsFilteredEmptyTitle => 'Нет подходящих патентов';

  @override
  String resultsFilteredEmptyDescription(int total) {
    return 'По активным фильтрам ничего не найдено. Сбросьте фильтры, чтобы увидеть все результаты ($total).';
  }

  @override
  String patentCardFilingDatePrefix(String date) {
    return 'Подан $date';
  }

  @override
  String get patentSliderNoImages => 'Нет чертежей';

  @override
  String get patentSliderLoadError => 'Изображение недоступно';

  @override
  String patentSliderImageSemantics(int index, int total) {
    return 'Чертёж $index из $total';
  }

  @override
  String get settingsLanguagePacksTitle => 'Офлайн-пакеты перевода';

  @override
  String get settingsLanguagePacksDescription =>
      'Квантованные модели int8 работают на CPU.';

  @override
  String get settingsLanguagePacksLoading =>
      'Загрузка списка языковых пакетов...';

  @override
  String get settingsLanguagePacksLoadError =>
      'Не удалось загрузить список языковых пакетов.';

  @override
  String get settingsLanguagePacksRetryButton => 'Повторить';

  @override
  String get settingsLanguagePackStatusNotInstalled => 'Не установлен';

  @override
  String get settingsLanguagePackStatusInstalled => 'Установлен';

  @override
  String settingsLanguagePackStatusDownloading(int percent) {
    return 'Загрузка ($percent%)';
  }

  @override
  String get settingsLanguagePackStatusVerifying => 'Проверка SHA-256...';

  @override
  String get settingsLanguagePackStatusExtracting => 'Распаковка...';

  @override
  String get settingsLanguagePackStatusCorrupted => 'Повреждён';

  @override
  String get settingsLanguagePackStatusError => 'Ошибка';

  @override
  String get settingsLanguagePackStatusCancelled => 'Отменено';

  @override
  String get settingsLanguagePackDownloadButton => 'Скачать';

  @override
  String get settingsLanguagePackCancelButton => 'Отмена';

  @override
  String get settingsLanguagePackDeleteButton => 'Удалить';

  @override
  String get settingsLanguagePackDeleteDialogTitle => 'Удалить языковой пакет?';

  @override
  String settingsLanguagePackDeleteDialogBody(String pair) {
    return 'Удалить офлайн-пакет $pair с этого устройства? Его можно будет скачать повторно позже.';
  }

  @override
  String get settingsLanguagePackConfirmDelete => 'Удалить';

  @override
  String settingsLanguagePackErrorBanner(String message) {
    return 'Ошибка загрузки: $message';
  }

  @override
  String settingsLanguagePackSizeMb(String size) {
    return '$size МБ';
  }

  @override
  String get patentDetailBackTooltip => 'Назад к результатам';

  @override
  String get patentDetailFavoriteAdd => 'В избранное';

  @override
  String get patentDetailFavoriteRemove => 'Удалить из избранного';

  @override
  String get patentDetailCopyLink => 'Копировать ссылку';

  @override
  String get patentDetailLinkCopied => 'Ссылка скопирована';

  @override
  String get patentDetailOpenSource => 'Открыть источник';

  @override
  String get patentDetailOpenSourceFailed => 'Не удалось открыть ссылку';

  @override
  String get patentDetailDownloadPdf => 'Скачать PDF';

  @override
  String get patentDetailDownloadPdfTitle => 'Сохранить PDF патента';

  @override
  String get patentDetailDownloadPdfPathLabel => 'Путь сохранения';

  @override
  String get patentDetailDownloadPdfPathHint =>
      'Укажите полный путь к файлу (.pdf)';

  @override
  String get patentDetailDownloadPdfConfirm => 'Скачать';

  @override
  String get patentDetailDownloadPdfCancel => 'Отмена';

  @override
  String patentDetailDownloadPdfProgress(int percent) {
    return 'Загрузка PDF ($percent%)';
  }

  @override
  String patentDetailDownloadPdfSaved(String path) {
    return 'PDF сохранён: $path';
  }

  @override
  String get patentDetailDownloadPdfUnavailable =>
      'Ссылка на PDF недоступна для этого патента';

  @override
  String patentDetailDownloadPdfError(String message) {
    return 'Ошибка загрузки PDF: $message';
  }

  @override
  String get patentDetailTranslateToRu => 'Перевести на RU';

  @override
  String get patentDetailAiTranslate => 'ИИ-перевод';

  @override
  String get patentDetailShowOriginal => 'Оригинал';

  @override
  String get patentDetailMachineTranslationBadge => 'Машинный перевод';

  @override
  String get patentDetailAiTranslationBadge => 'ИИ-перевод';

  @override
  String get patentDetailAiNotConfigured =>
      'Чтобы использовать ИИ-перевод, укажите ссылку провайдера и API-ключ в разделе «Настройки → ИИ → Свой API-ключ».';

  @override
  String get patentDetailOpenSettingsAction => 'Настройки';

  @override
  String get patentDetailTranslatingBlock => 'Перевод...';

  @override
  String patentDetailTranslationError(String message) {
    return 'Ошибка перевода: $message';
  }

  @override
  String get patentDetailLoadingDetails =>
      'Загрузка полных сведений патента...';

  @override
  String get patentDetailMetaNumber => 'Номер публикации';

  @override
  String get patentDetailMetaCountry => 'Страна / ведомство';

  @override
  String get patentDetailMetaKind => 'Код вида';

  @override
  String get patentDetailMetaFilingDate => 'Дата подачи';

  @override
  String get patentDetailMetaPubDate => 'Дата публикации';

  @override
  String get patentDetailMetaPriorityDate => 'Дата приоритета';

  @override
  String get patentDetailMetaApplicants => 'Заявители';

  @override
  String get patentDetailMetaInventors => 'Авторы';

  @override
  String get patentDetailMetaClassification => 'МПК / CPC';

  @override
  String get patentDetailMetaFamilyId => 'ID семейства';

  @override
  String get patentDetailMetaCitations => 'Цитирования';

  @override
  String get patentDetailSectionAbstract => 'Реферат';

  @override
  String get patentDetailSectionClaims => 'Формула изобретения';

  @override
  String get patentDetailSectionDescription => 'Описание';

  @override
  String get patentDetailSectionGallery => 'Чертежи и рисунки';

  @override
  String get patentDetailNoClaims => 'Формула изобретения отсутствует.';

  @override
  String get patentDetailNoDescription => 'Описание отсутствует.';

  @override
  String get patentDetailNoImages => 'Чертежи отсутствуют.';

  @override
  String get patentDetailGalleryCloseTooltip => 'Закрыть просмотр (Esc)';

  @override
  String get patentDetailGalleryPrevTooltip => 'Предыдущий чертёж';

  @override
  String get patentDetailGalleryNextTooltip => 'Следующий чертёж';

  @override
  String patentDetailGalleryPageIndicator(int index, int total) {
    return 'Чертёж $index из $total';
  }

  @override
  String get homeSearchHintByNumber =>
      'Введите номер патента (напр. EP3910531A1, US11625641B2, RU2798412C1)...';

  @override
  String get homeSearchHintCopyright =>
      'Поиск статей, книг, программ ЭВМ и баз данных (DOI, ISBN, рег. номер)...';

  @override
  String get advancedSearchTitle => 'Параметры расширенного поиска';

  @override
  String get advancedSearchApplicantLabel => 'Заявитель';

  @override
  String get advancedSearchApplicantHint => 'Напр. ООО «Технологии», Bosch';

  @override
  String get advancedSearchInventorLabel => 'Автор / изобретатель';

  @override
  String get advancedSearchInventorHint => 'Напр. Иванов, Smith';

  @override
  String get advancedSearchIpcLabel => 'Коды МПК / CPC';

  @override
  String get advancedSearchIpcHint => 'Напр. G06N 3/08, H01M';

  @override
  String get advancedSearchCountriesLabel => 'Страны / ведомства';

  @override
  String get advancedSearchYearFromLabel => 'Год с';

  @override
  String get advancedSearchYearToLabel => 'Год по';

  @override
  String get advancedSearchStatusLabel => 'Правовой статус';

  @override
  String get advancedSearchStatusAny => 'Любой статус';

  @override
  String get advancedSearchFieldsLabel => 'Область поиска';

  @override
  String get advancedSearchFieldTitle => 'Название';

  @override
  String get advancedSearchFieldAbstract => 'Реферат';

  @override
  String get advancedSearchFieldClaims => 'Формула';

  @override
  String get advancedSearchApplyButton => 'Найти с фильтрами';

  @override
  String get advancedSearchResetButton => 'Сбросить';

  @override
  String get advancedSearchEditFiltersButton => 'Изменить фильтры';

  @override
  String get advancedSearchSummaryDefault => 'Расширенный фильтр';

  @override
  String get patentabilityTitle => 'Предварительная оценка патентоспособности';

  @override
  String get patentabilitySubtitle =>
      'Опишите техническое решение для выделения существенных признаков, поиска аналогов и формирования отчёта.';

  @override
  String get patentabilityIdeaLabel => 'Описание технического решения';

  @override
  String get patentabilityIdeaHint =>
      'Опишите решаемую задачу, основные узлы и отличительные признаки изобретения...';

  @override
  String get patentabilityAnalyzeButton => 'Анализировать';

  @override
  String get patentabilityAnalyzingLabel => 'Анализ уровня техники...';

  @override
  String get patentabilityErrorTitle => 'Ошибка анализа';

  @override
  String get patentabilityRiskLow => 'Низкий риск';

  @override
  String get patentabilityRiskMedium => 'Средний риск';

  @override
  String get patentabilityRiskHigh => 'Высокий риск';

  @override
  String patentabilityOverlapScore(String score) {
    return '$score% совпадение';
  }

  @override
  String patentabilityFeatureCounts(int covered, int total, int novel) {
    return 'Совпадает признаков: $covered из $total · Новых: $novel';
  }

  @override
  String get patentabilityDisclaimerHeading => 'Правовое уведомление';

  @override
  String get patentabilitySectionFeatures => 'Сравнение признаков';

  @override
  String get patentabilityColFeature => 'Выделенный признак';

  @override
  String get patentabilityColStatus => 'Статус';

  @override
  String get patentabilityColConfidence => 'Уверенность';

  @override
  String get patentabilityColMatchedFields => 'Поля';

  @override
  String get patentabilityColMatchingPatents => 'Совпавшие патенты';

  @override
  String get patentabilityStatusCovered => 'Известен';

  @override
  String get patentabilityStatusNovel => 'Новый';

  @override
  String get patentabilityNoFeatures =>
      'Не удалось выделить технические признаки из описания.';

  @override
  String get patentabilitySectionPriorArt =>
      'Ближайшие аналоги (уровень техники)';

  @override
  String get patentabilityNoPriorArt =>
      'Подходящие аналоги среди патентов не найдены.';

  @override
  String get patentabilitySectionRecommendations => 'Рекомендации';

  @override
  String get patentabilityExportPdfButton => 'Экспорт в PDF';

  @override
  String get patentabilityExportPdfDialogTitle =>
      'Сохранить отчёт о патентоспособности (PDF)';

  @override
  String patentabilityExportPdfSaved(String path) {
    return 'Отчёт сохранён: $path';
  }

  @override
  String patentabilityExportPdfError(String message) {
    return 'Ошибка экспорта PDF: $message';
  }

  @override
  String get copyrightResultsHeading =>
      'Результаты по авторскому праву и публикациям';

  @override
  String get copyrightEmptyTitle => 'Произведения не найдены';

  @override
  String copyrightEmptyDescription(String query) {
    return 'По запросу «$query» не найдено публикаций, книг, программ ЭВМ или баз данных.';
  }

  @override
  String get copyrightTypeArticle => 'Статья';

  @override
  String get copyrightTypeBook => 'Книга';

  @override
  String get copyrightTypeSoftware => 'Программа ЭВМ';

  @override
  String get copyrightTypeDatabase => 'База данных';

  @override
  String get copyrightTypeCreativeWork => 'Произведение';

  @override
  String get copyrightTypeUnknown => 'Объект';

  @override
  String get copyrightOpenUrlButton => 'Открыть URL';

  @override
  String get copyrightOpenUrlFailed => 'Не удалось открыть ссылку';

  @override
  String get copyrightNoAbstract => 'Описание отсутствует.';

  @override
  String copyrightRegNumberPrefix(String number) {
    return 'Рег. № $number';
  }

  @override
  String get homeOpenLibraryButton => 'Библиотека';

  @override
  String get homeSaveSearchButton => 'Сохранить поиск';

  @override
  String get saveSearchDialogTitle => 'Сохранить поисковый запрос';

  @override
  String get saveSearchNameLabel => 'Название';

  @override
  String get saveSearchNameHint => 'Напр. Твердотельные аккумуляторы';

  @override
  String get saveSearchConfirmButton => 'Сохранить';

  @override
  String get saveSearchCancelButton => 'Отмена';

  @override
  String saveSearchSavedMessage(String name) {
    return 'Поиск «$name» сохранён';
  }

  @override
  String get libraryTitle => 'Библиотека';

  @override
  String get libraryBackToHome => 'Назад';

  @override
  String get libraryTabFavorites => 'Избранное';

  @override
  String get libraryTabCollections => 'Коллекции';

  @override
  String get libraryTabSavedSearches => 'Сохранённые поиски';

  @override
  String get libraryFilterAllCollections => 'Все коллекции';

  @override
  String get libraryFilterUnassigned => 'Без коллекции';

  @override
  String get libraryMoveToCollectionLabel => 'Коллекция';

  @override
  String get libraryOpenPatentButton => 'Открыть';

  @override
  String get libraryRemoveFavoriteTooltip => 'Удалить из избранного';

  @override
  String get libraryFavoritesEmptyTitle => 'В избранном пока пусто';

  @override
  String get libraryFavoritesEmptyDescription =>
      'Добавляйте патенты в закладки на экране поиска или в карточке патента.';

  @override
  String get libraryFavoritesFilteredEmptyTitle =>
      'В этой коллекции пока нет патентов';

  @override
  String get libraryFavoritesFilteredEmptyDescription =>
      'Переместите избранный патент в эту коллекцию или выберите другой фильтр.';

  @override
  String get libraryCreateCollectionButton => 'Новая коллекция';

  @override
  String get libraryCreateCollectionDialogTitle => 'Создать коллекцию';

  @override
  String get libraryCollectionNameLabel => 'Название';

  @override
  String get libraryCollectionNameHint => 'Напр. Отслеживание аналогов';

  @override
  String get libraryCollectionDescriptionLabel => 'Описание (необязательно)';

  @override
  String get libraryCollectionDescriptionHint =>
      'Пояснение к составу коллекции';

  @override
  String get libraryCollectionColorLabel => 'Цвет';

  @override
  String get libraryCollectionCreateConfirm => 'Создать';

  @override
  String get libraryCollectionDeleteTooltip => 'Удалить коллекцию';

  @override
  String libraryCollectionItemCount(int count) {
    return 'Патентов: $count';
  }

  @override
  String get libraryCollectionsEmptyTitle => 'Коллекций пока нет';

  @override
  String get libraryCollectionsEmptyDescription =>
      'Создавайте коллекции, чтобы группировать избранные патенты по проектам и темам.';

  @override
  String get librarySavedSearchRunButton => 'Запустить';

  @override
  String get librarySavedSearchDeleteTooltip => 'Удалить сохранённый поиск';

  @override
  String librarySavedSearchLastRun(String date) {
    return 'Последний запуск: $date';
  }

  @override
  String get librarySavedSearchesEmptyTitle => 'Нет сохранённых поисков';

  @override
  String get librarySavedSearchesEmptyDescription =>
      'Выполните поиск на главном экране и нажмите «Сохранить поиск» для быстрого повторного запуска.';

  @override
  String get patentDetailSectionNotes => 'Личные заметки';

  @override
  String get patentDetailNoteAddHint =>
      'Добавьте личную заметку по этому патенту...';

  @override
  String get patentDetailNoteAddButton => 'Добавить заметку';

  @override
  String get patentDetailNoteEditTooltip => 'Редактировать заметку';

  @override
  String get patentDetailNoteDeleteTooltip => 'Удалить заметку';

  @override
  String get patentDetailNoteSaveButton => 'Сохранить';

  @override
  String get patentDetailNoteCancelButton => 'Отмена';

  @override
  String get patentDetailNoNotes =>
      'Личных заметок пока нет. Добавьте первую выше.';

  @override
  String patentDetailNoteUpdated(String date) {
    return 'Обновлено $date';
  }

  @override
  String get transferTitle => 'Перенос данных (.patdata)';

  @override
  String get transferBackButton => 'Назад';

  @override
  String get transferTabExport => 'Экспорт';

  @override
  String get transferTabImport => 'Импорт';

  @override
  String get transferExportSubtitle =>
      'Создайте зашифрованный архив .patdata для резервной копии или переноса на другое устройство.';

  @override
  String get transferExportCategoriesTitle => 'Категории данных для экспорта';

  @override
  String get transferCategoryHistory => 'История поиска';

  @override
  String get transferCategoryFavorites => 'Избранное';

  @override
  String get transferCategoryCollections => 'Коллекции';

  @override
  String get transferCategoryNotes => 'Личные заметки';

  @override
  String get transferCategorySavedSearches => 'Сохранённые поиски';

  @override
  String get transferCategorySettings => 'Настройки (без секретов)';

  @override
  String get transferCategoryTranslationCache => 'Кэш переводов';

  @override
  String get transferExportPasswordLabel => 'Пароль архива';

  @override
  String get transferExportPasswordHint => 'Введите надёжный пароль шифрования';

  @override
  String get transferExportConfirmPasswordLabel => 'Подтверждение пароля';

  @override
  String get transferExportConfirmPasswordHint => 'Повторите пароль';

  @override
  String get transferExportPathLabel => 'Путь к файлу .patdata';

  @override
  String get transferExportPathHint =>
      'Укажите полный путь с расширением .patdata';

  @override
  String get transferExportAction => 'Экспортировать .patdata';

  @override
  String transferExportSuccess(int bytes, String path) {
    return 'Зашифрованный архив сохранён ($bytes байт): $path';
  }

  @override
  String get transferImportSubtitle =>
      'Расшифруйте архив .patdata и объедините записи с локальной базой SQLite.';

  @override
  String get transferImportPathLabel => 'Путь к файлу .patdata';

  @override
  String get transferImportPathHint =>
      'Укажите путь к существующему файлу .patdata';

  @override
  String get transferImportPasswordLabel => 'Пароль архива';

  @override
  String get transferImportPasswordHint =>
      'Введите пароль, указанный при экспорте';

  @override
  String get transferImportStrategyTitle => 'Стратегия разрешения конфликтов';

  @override
  String get transferStrategyLastWriteWins => 'Последняя запись (LWW)';

  @override
  String get transferStrategyPreferIncoming => 'Приоритет архива';

  @override
  String get transferStrategyPreferLocal => 'Приоритет локальных';

  @override
  String get transferImportAction => 'Импортировать .patdata';

  @override
  String get transferImportSummaryTitle => 'Импорт завершён';

  @override
  String transferImportSummaryTotals(
      int imported, int updated, int skipped, int conflicts) {
    return 'Добавлено: $imported · Обновлено: $updated · Пропущено: $skipped · Конфликтов: $conflicts';
  }

  @override
  String get transferErrorNoCategory =>
      'Выберите хотя бы одну категорию данных для экспорта.';

  @override
  String get transferErrorEmptyPassword => 'Пароль не может быть пустым.';

  @override
  String get transferErrorPasswordMismatch => 'Пароли не совпадают.';

  @override
  String get transferErrorEmptyPath => 'Укажите путь к файлу.';

  @override
  String transferErrorFileNotFound(String path) {
    return 'Файл не найден: $path';
  }

  @override
  String get transferErrorInvalidPassword =>
      'Неверный пароль или повреждённый архив. Расшифровка не удалась.';

  @override
  String transferErrorCorrupted(String message) {
    return 'Архив повреждён или не поддерживается: $message';
  }

  @override
  String transferErrorGeneric(String message) {
    return 'Ошибка переноса: $message';
  }

  @override
  String get errorBoundaryTitle => 'Произошла ошибка интерфейса';

  @override
  String get errorBoundarySubtitle =>
      'Возникла непредвиденная ошибка отображения. Вы можете скопировать диагностические сведения или вернуться на главный экран.';

  @override
  String get errorBoundaryCopyDetails => 'Копировать детали';

  @override
  String get errorBoundaryCopied => 'Скопировано';

  @override
  String get errorBoundaryBackToHome => 'На главную';

  @override
  String settingsUpdatesCheckFailed(String message) {
    return 'Не удалось проверить обновления: $message';
  }

  @override
  String settingsUpdatesAvailableTitle(String version) {
    return 'Доступно обновление: v$version';
  }

  @override
  String settingsUpdatesReleaseDate(String date) {
    return 'Дата выпуска: $date';
  }

  @override
  String get settingsUpdatesMandatoryBadge => 'Обязательное';

  @override
  String get settingsUpdatesChangelogLabel => 'Что нового';

  @override
  String settingsUpdatesDownloadButton(String size) {
    return 'Скачать и проверить ($size)';
  }

  @override
  String settingsUpdatesDownloading(int percent) {
    return 'Загрузка обновления ($percent%)...';
  }

  @override
  String get settingsUpdatesVerifying =>
      'Проверка контрольной суммы SHA-256...';

  @override
  String get settingsUpdatesCancelButton => 'Отмена';

  @override
  String get settingsUpdatesCancelled => 'Загрузка обновления отменена.';

  @override
  String settingsUpdatesDownloadError(String message) {
    return 'Ошибка загрузки обновления: $message';
  }

  @override
  String settingsUpdatesReadyToInstall(String version) {
    return 'Обновление v$version проверено (SHA-256) и готово к установке.';
  }

  @override
  String get settingsUpdatesLaunchInstallerButton => 'Запустить установщик';

  @override
  String get settingsUpdatesInstallerLaunched => 'Установщик запущен.';

  @override
  String get settingsUpdatesLaunchError =>
      'Не удалось автоматически запустить установщик.';

  @override
  String get settingsPrivacyPolicyButton => 'Политика конфиденциальности';

  @override
  String get settingsPrivacyPolicyTitle => 'Политика конфиденциальности';

  @override
  String get settingsPrivacyPolicyBody =>
      '1. Принцип Local-First и хранение данных:\nPatent Search Desktop хранит профиль, историю поиска, избранное, коллекции, личные заметки, сохранённые поиски, кэш переводов и кэш патентов исключительно на вашем локальном устройстве (<appSupportDir>/patent_search_encrypted.sqlite). Разработчик не ведёт централизованных серверов хранения ваших данных.\n\n2. Шифрование и защита ключей:\nЛокальная база SQLite (drift) шифруется с помощью SQLite3MultipleCiphers (sqlite3mc). 256-битный ключ генерируется локально и хранится в системном хранилище Windows Credential Manager (запись PatentSearch.DbEncryptionKey). Ключ никогда не записывается в открытом виде в конфиги и не передаётся по сети.\n\n3. Нулевая телеметрия и локальные журналы:\nПриложение не собирает и не отправляет телеметрию, аналитику использования, отчёты о сбоях, cookie или рекламные идентификаторы. Журналы диагностики (RotatingFileLogger) сохраняются строго локально в <appSupportDir>/logs/patent_search.log (ротация по 5 МБ, до 3 архивов).\n\n4. Внешние сетевые запросы:\nСетевые обращения выполняются только по инициативе пользователя и направляются напрямую в соответствующий сервис:\n• Подключённые патентные и научные реестры (до 25 источников: Google Patents, Роспатент/ФИПС, OpenAlex, CrossRef, arXiv, Zenodo, EPO OPS, USPTO, PubMed, HAL, DataCite, CiNii и др.) — получают текст запроса и ваши опциональные API-ключи.\n• Встроенный переводчик запросов (публичные сервисы перевода с резервом MyMemory) — переводит поисковые запросы на языки зарубежных реестров без передачи учётных данных и API-ключей.\n• Опциональный ИИ-поиск (режим «Свой API-ключ») — при активации отправляет запрос и фрагменты кандидатов напрямую в указанный API.\n• Пользовательские сайты поиска — запросы идут только на добавленные вами URL.\n• Опциональная загрузка офлайн-пакетов перевода и проверка обновлений (с проверкой SHA-256).\n\n5. Права пользователя, экспорт и удаление (152-ФЗ РФ / GDPR):\n• Экспорт: создание зашифрованной резервной копии .patdata (AES-GCM) в разделе переноса данных; все API-ключи и токены принудительно исключаются из архива.\n• Очистка в приложении: удаление истории поиска и кэша в разделе «Настройки → Данные и кэш».\n• Полное удаление: удалите каталог <appSupportDir> (база данных, языковые пакеты, логи) и запись PatentSearch.DbEncryptionKey из «Диспетчера учётных данных Windows».\n\n6. Возрастные ограничения и обновления политики:\nПрограмма предназначена для исследователей, инженеров и специалистов по интеллектуальной собственности. Изменения политики публикуются вместе с новыми версиями приложения.\n\nДата обновления: 21.12.2026.';

  @override
  String get settingsLegalDisclaimerButton => 'Правовое уведомление';

  @override
  String get settingsLegalDisclaimerDialogTitle => 'Правовое уведомление';

  @override
  String get settingsLegalDisclaimerDialogBody =>
      '1. Только информационная цель: Patent Search предоставляет инструменты поиска, машинного перевода и предварительной оценки патентоспособности исключительно в справочных и исследовательских целях.\n\n2. Не является юридической консультацией: Результаты поиска, показатели релевантности, процент совпадения признаков и оценки рисков не являются юридическим заключением, официальной экспертизой патентоспособности или исследованием патентной чистоты (FTO).\n\n3. Точность и проверка: Офлайн-перевод и автоматическая классификация могут содержать неточности. Обязательно сверяйте библиографические данные, формулу изобретения и правовой статус в официальных реестрах и консультируйтесь с патентным поверенным перед принятием юридически значимых решений.';

  @override
  String get settingsDialogClose => 'Закрыть';

  @override
  String get settingsSourceRospatentApi => 'Роспатент / ФИПС (Онлайн)';

  @override
  String get settingsSourceRospatentApiDescription =>
      'Онлайн-поиск по российским и евразийским патентам (работает в РФ без API-ключа и VPN).';

  @override
  String get homeHistoryCurrentSession => 'Текущая сессия';

  @override
  String homeHistorySessionQueryCount(int count) {
    return 'Запросов: $count';
  }

  @override
  String get resultsFiltersButton => 'Фильтры';

  @override
  String get settingsLanguagePacksVpnHint =>
      'Если загрузка языковых пакетов не начинается или завершается ошибкой, попробуйте включить VPN.';

  @override
  String get homeHistoryDeleteSessionTooltip => 'Удалить сессию';

  @override
  String get settingsCustomSitesTitle => 'Пользовательские сайты поиска';

  @override
  String get settingsCustomSitesDescription =>
      'Добавьте внешние URL для поиска патентов или публикаций (например, https://example.com/search?q=).';

  @override
  String get settingsCustomSitesEmpty =>
      'Пользовательские сайты поиска ещё не добавлены.';

  @override
  String get settingsCustomSitesAddButton => 'Добавить сайт';

  @override
  String get settingsCustomSitesRemoveTooltip => 'Удалить сайт';

  @override
  String get settingsCustomSitesDialogTitle => 'Добавить сайт поиска';

  @override
  String get settingsCustomSitesNameLabel => 'Название сайта';

  @override
  String get settingsCustomSitesNameHint => 'Напр. Google Patents';

  @override
  String get settingsCustomSitesUrlLabel => 'Шаблон URL поиска';

  @override
  String get settingsCustomSitesUrlHint => 'https://example.com/search?q=';

  @override
  String get settingsCustomSitesSaveButton => 'Добавить';

  @override
  String get settingsCustomSitesValidationName => 'Введите название сайта.';

  @override
  String get settingsCustomSitesValidationUrl =>
      'Укажите корректный URL с http:// или https://.';

  @override
  String get settingsAccountSignInTitle => 'Облачный вход';

  @override
  String get settingsAccountSignInDescription =>
      'Синхронизация библиотеки и настроек между устройствами появится в будущей версии.';

  @override
  String get copyrightStatusProtected => 'Подлежит авторскому праву';

  @override
  String get copyrightStatusPublicDomain => 'Народное достояние';

  @override
  String get copyrightStatusOpenLicense => 'Открытая лицензия';

  @override
  String get copyrightStatusNoneFound => 'Авторское право не обнаружено';

  @override
  String get copyrightStatusMixed => 'Смешанный статус';

  @override
  String copyrightStatusSummaryCounts(
      int total, int protected, int openLicense, int publicDomain) {
    return 'Произведений: $total · Охраняемых: $protected · Открытая лицензия: $openLicense · Народное достояние: $publicDomain';
  }

  @override
  String get copyrightStatusDisclaimer =>
      'Предварительная автоматическая оценка статуса авторского права по метаданным лицензии и дате публикации. Не является юридической консультацией.';

  @override
  String get settingsShowVpnHintsTitle => 'Уведомления о VPN';

  @override
  String get settingsShowVpnHintsDescription =>
      'Показывать подсказку о включении VPN при недоступности части источников (можно закрыть на крестик до следующего дня).';

  @override
  String get vpnBannerDismissTooltip => 'Скрыть до завтра';

  @override
  String get settingsApiKeysGuideButton => 'Как получить ключи?';

  @override
  String get settingsApiKeysGuideTitle => 'Как получить API-ключи для реестров';

  @override
  String get settingsApiKeysGuideBody =>
      'Большинство встроенных источников работает без API-ключей. Ключи нужны только для официальных спецреестров и опционального ИИ-расширения:\n\n1. EPO OPS (Европейское патентное ведомство — Consumer Key и Secret):\n• Зарегистрируйтесь на developers.epo.org.\n• Перейдите в «My Apps» → «Add a new app» и подключите доступ к OPS.\n• Скопируйте Consumer Key и Consumer Secret в поля ниже.\n\n2. USPTO PatentsView:\n• Запросите бесплатный ключ на patentsview.org/apis/keyrequest.\n• Подтвердите email и вставьте полученный ключ.\n\n3. USPTO ODP (Open Data Portal):\n• Зарегистрируйтесь на data.uspto.gov (аккаунт MyUSPTO).\n• Создайте API-ключ в разделе настроек API личного кабинета.\n\n4. Роспатент / ФИПС API:\n• Зарегистрируйтесь на searchplatform.rospatent.gov.ru.\n• Скопируйте Bearer-токен доступа из личного кабинета.\n• Примечание: базовый поиск работает и без токена.\n\n5. Провайдер для ИИ-поиска (опционально):\n• В разделе «Настройки → ИИ → Свой API-ключ» укажите ссылку API любого совместимого провайдера (OpenAI-совместимый API, OpenRouter, DeepSeek, Anthropic или локальный Ollama/LM Studio), свой API-ключ и при желании название модели.\n\nВсе ключи хранятся строго локально и исключаются из экспорта .patdata.';

  @override
  String get settingsTermsOfUseButton => 'Условия использования';

  @override
  String get settingsTermsOfUseTitle => 'Условия использования';

  @override
  String get settingsTermsOfUseBody =>
      '1. Принятие условий и лицензия:\nУстанавливая или используя Patent Search Desktop, вы соглашаетесь с настоящими Условиями использования. Вам предоставляется неисключительная отзывная лицензия на использование приложения в законных исследовательских, инженерных, образовательных и справочных целях.\n\n2. Допустимое использование:\nПользователь обязуется соблюдать законодательство и правила/лимиты всех внешних патентных, научных и переводческих сервисов. Запрещается использовать приложение для злоупотребления запросами, атак отказа в обслуживании или обхода средств защиты доступа и CAPTCHA.\n\n3. Сторонние реестры и пользовательские сайты:\nПриложение обращается к открытым реестрам и добавленным пользователем URL. Разработчик не контролирует доступность, полноту, точность и лицензионные ограничения сторонних данных. Пользователь самостоятельно отвечает за сохранность своих API-ключей и соблюдение правил выбранных сайтов.\n\n4. Отказ от гарантий («КАК ЕСТЬ») и не является юр. консультацией:\nПриложение и все результаты (поисковая выдача, переводы, прогнозы МПК/СПК, оценки совпадения, статусы авторского права и PDF-отчёты о патентоспособности) предоставляются «КАК ЕСТЬ» без каких-либо гарантий. Данные не являются юридической консультацией, официальной экспертизой патентоспособности или заключением о патентной чистоте (FTO).\n\n5. Ограничение ответственности:\nВ максимальной степени, допустимой законом, разработчик не несёт ответственности за косвенные убытки, упущенную выгоду, пропущенные сроки подачи заявок, отказы ведомств или претензии третьих лиц, связанные с использованием приложения или внешних реестров.\n\nДата обновления: 21.12.2026.';

  @override
  String get settingsOpenSourceLicensesButton => 'Лицензии и источники данных';

  @override
  String get settingsOpenSourceLicensesTitle =>
      'Открытые лицензии и источники данных';

  @override
  String get settingsOpenSourceLicensesBody =>
      'Patent Search Desktop использует ПО с открытым исходным кодом и следующие открытые источники данных:\n\nОсновные библиотеки:\n• Flutter SDK (BSD-3-Clause)\n• Riverpod, GoRouter, http, archive, pdf (лицензии MIT / BSD)\n• Drift (MIT) и SQLite3MultipleCiphers / sqlite3mc (MIT / Public Domain)\n• Поддержка формата моделей CTranslate2 / OPUS-MT (MIT / CC-BY-4.0)\n\nАтрибуция открытых реестров и баз:\n• OpenAlex (CC0 1.0 Public Domain Dedication)\n• CrossRef, DataCite, OpenAIRE, DOAJ (метаданные по правилам провайдеров)\n• arXiv, Zenodo, HAL (Франция), PubMed / NCBI, Europe PMC, PLOS, NASA NTRS, OSTI.gov, ClinicalTrials.gov, EconBiz, UKRI Gateway to Research, CiNii (Япония), Open Government Canada, CSIRO (Австралия), Internet Archive\n• Google Patents (открытые патентные публикации)\n• Открытые данные Роспатента / ФИПС (Российская Федерация)\n\nВсе товарные знаки принадлежат их правообладателям. Полный список приведён в docs/OPEN_SOURCE_NOTICES.md.';
}

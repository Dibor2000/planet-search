import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru')
  ];

  /// Название приложения
  ///
  /// In ru, this message translates to:
  /// **'Поиск патентов'**
  String get appTitle;

  /// Заголовок пустого экрана
  ///
  /// In ru, this message translates to:
  /// **'Рабочее пространство готово'**
  String get emptyStateTitle;

  /// Описание пустого экрана
  ///
  /// In ru, this message translates to:
  /// **'Локальный поиск, анализ и перевод патентной документации.'**
  String get emptyStateMessage;

  /// Подпись переключателя темы
  ///
  /// In ru, this message translates to:
  /// **'Тема'**
  String get themeLabel;

  /// Системная тема
  ///
  /// In ru, this message translates to:
  /// **'Система'**
  String get themeSystem;

  /// Светлая тема
  ///
  /// In ru, this message translates to:
  /// **'Светлая'**
  String get themeLight;

  /// Тёмная тема
  ///
  /// In ru, this message translates to:
  /// **'Тёмная'**
  String get themeDark;

  /// Подсказка переключения на тёмную тему
  ///
  /// In ru, this message translates to:
  /// **'Переключить на тёмную тему'**
  String get themeToggleToDark;

  /// Подсказка переключения на светлую тему
  ///
  /// In ru, this message translates to:
  /// **'Переключить на светлую тему'**
  String get themeToggleToLight;

  /// Подпись переключателя языка
  ///
  /// In ru, this message translates to:
  /// **'Язык'**
  String get languageLabel;

  /// Русский язык
  ///
  /// In ru, this message translates to:
  /// **'RU'**
  String get languageRu;

  /// Английский язык
  ///
  /// In ru, this message translates to:
  /// **'EN'**
  String get languageEn;

  /// Кнопка перехода в галерею компонентов дизайн-системы
  ///
  /// In ru, this message translates to:
  /// **'Галерея компонентов'**
  String get openComponentGallery;

  /// Заголовок экрана галереи компонентов
  ///
  /// In ru, this message translates to:
  /// **'Галерея дизайн-системы'**
  String get galleryTitle;

  /// Подзаголовок экрана галереи компонентов
  ///
  /// In ru, this message translates to:
  /// **'Интерактивная витрина 10 базовых компонентов UI'**
  String get gallerySubtitle;

  /// Кнопка возврата на главный экран
  ///
  /// In ru, this message translates to:
  /// **'На главную'**
  String get galleryBackToHome;

  /// Заголовок секции кнопок
  ///
  /// In ru, this message translates to:
  /// **'Кнопки (AppButton)'**
  String get gallerySectionButtons;

  /// Заголовок секции поля поиска
  ///
  /// In ru, this message translates to:
  /// **'Поле поиска (AppSearchField)'**
  String get gallerySectionSearch;

  /// Заголовок секции чипов режимов
  ///
  /// In ru, this message translates to:
  /// **'Чипы режимов (ModeChip)'**
  String get gallerySectionModes;

  /// Заголовок секции бейджей статуса
  ///
  /// In ru, this message translates to:
  /// **'Статусы патентов (StatusBadge)'**
  String get gallerySectionStatuses;

  /// Заголовок секции индикаторов совпадения
  ///
  /// In ru, this message translates to:
  /// **'Оценка совпадения (MatchScoreIndicator)'**
  String get gallerySectionMatchScore;

  /// Заголовок секции карточки патента
  ///
  /// In ru, this message translates to:
  /// **'Карточка патента (PatentCardPlaceholder)'**
  String get gallerySectionPatentCard;

  /// Заголовок секции диалога
  ///
  /// In ru, this message translates to:
  /// **'Диалоговое окно (AppDialog)'**
  String get gallerySectionDialog;

  /// Заголовок секции подсказок
  ///
  /// In ru, this message translates to:
  /// **'Подсказки (AppTooltip)'**
  String get gallerySectionTooltips;

  /// Заголовок секции пустого состояния
  ///
  /// In ru, this message translates to:
  /// **'Пустое состояние (EmptyState)'**
  String get gallerySectionEmptyState;

  /// Заголовок секции скелетонов загрузки
  ///
  /// In ru, this message translates to:
  /// **'Скелетоны загрузки (SkeletonBox и PatentCardSkeleton)'**
  String get gallerySectionSkeletons;

  /// Основной вариант кнопки
  ///
  /// In ru, this message translates to:
  /// **'Основная'**
  String get galleryButtonPrimary;

  /// Вторичный вариант кнопки
  ///
  /// In ru, this message translates to:
  /// **'Вторичная'**
  String get galleryButtonSecondary;

  /// Прозрачный вариант кнопки
  ///
  /// In ru, this message translates to:
  /// **'Прозрачная'**
  String get galleryButtonGhost;

  /// Опасный вариант кнопки
  ///
  /// In ru, this message translates to:
  /// **'Опасная'**
  String get galleryButtonDanger;

  /// Маленький размер кнопки
  ///
  /// In ru, this message translates to:
  /// **'Маленькая'**
  String get galleryButtonSmall;

  /// Средний размер кнопки
  ///
  /// In ru, this message translates to:
  /// **'Средняя'**
  String get galleryButtonMedium;

  /// Большой размер кнопки
  ///
  /// In ru, this message translates to:
  /// **'Большая'**
  String get galleryButtonLarge;

  /// Кнопка в состоянии загрузки
  ///
  /// In ru, this message translates to:
  /// **'Загрузка'**
  String get galleryButtonLoading;

  /// Отключённая кнопка
  ///
  /// In ru, this message translates to:
  /// **'Неактивна'**
  String get galleryButtonDisabled;

  /// Кнопка на всю ширину
  ///
  /// In ru, this message translates to:
  /// **'Во всю ширину'**
  String get galleryButtonExpanded;

  /// Сообщение о нажатии кнопки
  ///
  /// In ru, this message translates to:
  /// **'Нажата кнопка: {label}'**
  String galleryButtonClicked(String label);

  /// Подсказка в поле поиска
  ///
  /// In ru, this message translates to:
  /// **'Поиск по номеру патента, МПК или ключевым словам...'**
  String get gallerySearchHint;

  /// Текущий текст запроса
  ///
  /// In ru, this message translates to:
  /// **'Текущий запрос: {query}'**
  String gallerySearchQueryLabel(String query);

  /// Метка пустого поискового запроса
  ///
  /// In ru, this message translates to:
  /// **'Запрос пуст'**
  String get gallerySearchEmptyQuery;

  /// Кнопка запуска поиска в поле поиска
  ///
  /// In ru, this message translates to:
  /// **'Найти'**
  String get gallerySearchActionLabel;

  /// Режим поиска по ключевым словам
  ///
  /// In ru, this message translates to:
  /// **'По ключевым словам'**
  String get modeKeywordSearch;

  /// Режим семантического поиска
  ///
  /// In ru, this message translates to:
  /// **'Семантический поиск'**
  String get modeSemanticSearch;

  /// Режим поиска по изображениям и чертежам
  ///
  /// In ru, this message translates to:
  /// **'Поиск по чертежам'**
  String get modeImageSearch;

  /// Бейдж для функций, которые появятся скоро
  ///
  /// In ru, this message translates to:
  /// **'Скоро'**
  String get modeSoonLabel;

  /// Подсказка для отключённого режима поиска по чертежам
  ///
  /// In ru, this message translates to:
  /// **'Поиск по изображениям появится в следующих версиях'**
  String get modeImageSoonTooltip;

  /// Выбранный режим поиска
  ///
  /// In ru, this message translates to:
  /// **'Выбран режим: {mode}'**
  String gallerySelectedMode(String mode);

  /// Статус действующего патента
  ///
  /// In ru, this message translates to:
  /// **'Действует'**
  String get statusActive;

  /// Статус патентной заявки
  ///
  /// In ru, this message translates to:
  /// **'Заявка'**
  String get statusPending;

  /// Статус истёкшего патента
  ///
  /// In ru, this message translates to:
  /// **'Истёк'**
  String get statusExpired;

  /// Статус отозванного патента
  ///
  /// In ru, this message translates to:
  /// **'Отозван'**
  String get statusRevoked;

  /// Неизвестный статус патента
  ///
  /// In ru, this message translates to:
  /// **'Неизвестно'**
  String get statusUnknown;

  /// Подпись индикатора совпадения
  ///
  /// In ru, this message translates to:
  /// **'Совпадение'**
  String get matchScoreLabel;

  /// Высокий уровень совпадения
  ///
  /// In ru, this message translates to:
  /// **'Высокое (92%)'**
  String get matchScoreHigh;

  /// Средний уровень совпадения
  ///
  /// In ru, this message translates to:
  /// **'Среднее (64%)'**
  String get matchScoreMedium;

  /// Низкий уровень совпадения
  ///
  /// In ru, this message translates to:
  /// **'Низкое (28%)'**
  String get matchScoreLow;

  /// Демонстрационный заголовок патента
  ///
  /// In ru, this message translates to:
  /// **'Способ локального векторного индексирования и поиска патентных формул с гибридным ранжированием'**
  String get galleryPatentSampleTitle;

  /// Демонстрационная аннотация патента
  ///
  /// In ru, this message translates to:
  /// **'Изобретение относится к системам информационного поиска и обеспечивает быстрый офлайн-поиск по формуле и описанию изобретения с объяснимым ранжированием совпадений и локальным кешированием чертежей.'**
  String get galleryPatentSampleSummary;

  /// Демонстрационная страна патента
  ///
  /// In ru, this message translates to:
  /// **'RU'**
  String get galleryPatentSampleCountry;

  /// Демонстрационный номер патента
  ///
  /// In ru, this message translates to:
  /// **'RU 2794102 C1'**
  String get galleryPatentSampleNumber;

  /// Демонстрационная дата публикации
  ///
  /// In ru, this message translates to:
  /// **'2024-03-18'**
  String get galleryPatentSampleDate;

  /// Сообщение при нажатии на карточку патента
  ///
  /// In ru, this message translates to:
  /// **'Открыта карточка: {number}'**
  String galleryPatentCardTapped(String number);

  /// Подпись слота изображения на карточке
  ///
  /// In ru, this message translates to:
  /// **'Чертёж 1'**
  String get galleryPatentImageLabel;

  /// Кнопка открытия обычного диалога
  ///
  /// In ru, this message translates to:
  /// **'Открыть диалог'**
  String get galleryDialogTrigger;

  /// Кнопка открытия опасного диалога
  ///
  /// In ru, this message translates to:
  /// **'Открыть опасный диалог'**
  String get galleryDialogDangerTrigger;

  /// Заголовок демонстрационного диалога
  ///
  /// In ru, this message translates to:
  /// **'Подтверждение действия'**
  String get galleryDialogTitle;

  /// Текст демонстрационного диалога
  ///
  /// In ru, this message translates to:
  /// **'Локальный индекс будет пересобран из сохранённых документов. Это не повлияет на исходные файлы патентов.'**
  String get galleryDialogContent;

  /// Заголовок опасного диалога
  ///
  /// In ru, this message translates to:
  /// **'Удалить локальный кэш?'**
  String get galleryDialogDangerTitle;

  /// Текст опасного диалога
  ///
  /// In ru, this message translates to:
  /// **'Все сохранённые фрагменты и векторные индексы будут удалены без возможности восстановления.'**
  String get galleryDialogDangerContent;

  /// Кнопка подтверждения в диалоге
  ///
  /// In ru, this message translates to:
  /// **'Подтвердить'**
  String get galleryDialogConfirm;

  /// Кнопка удаления в опасном диалоге
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get galleryDialogDelete;

  /// Кнопка отмены в диалоге
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get galleryDialogCancel;

  /// Результат подтверждения диалога
  ///
  /// In ru, this message translates to:
  /// **'Диалог подтверждён'**
  String get galleryDialogResultConfirmed;

  /// Результат отмены диалога
  ///
  /// In ru, this message translates to:
  /// **'Диалог отменён'**
  String get galleryDialogResultCancelled;

  /// Текст цели подсказки
  ///
  /// In ru, this message translates to:
  /// **'Наведите или сфокусируйтесь'**
  String get galleryTooltipTarget;

  /// Текст подсказки
  ///
  /// In ru, this message translates to:
  /// **'Компактная подсказка дизайн-системы с чётким контрастом'**
  String get galleryTooltipMessage;

  /// Текст второй цели подсказки
  ///
  /// In ru, this message translates to:
  /// **'Горячая клавиша'**
  String get galleryTooltipSecondaryTarget;

  /// Текст второй подсказки
  ///
  /// In ru, this message translates to:
  /// **'Нажмите Escape, чтобы очистить или снять фокус с поиска'**
  String get galleryTooltipSecondaryMessage;

  /// Заголовок пустого состояния
  ///
  /// In ru, this message translates to:
  /// **'Патенты не найдены'**
  String get galleryEmptyTitle;

  /// Описание пустого состояния
  ///
  /// In ru, this message translates to:
  /// **'Попробуйте изменить ключевые слова, снять фильтры по странам или расширить диапазон дат.'**
  String get galleryEmptyDescription;

  /// Кнопка действия пустого состояния
  ///
  /// In ru, this message translates to:
  /// **'Сбросить фильтры'**
  String get galleryEmptyAction;

  /// Статус после нажатия кнопки пустого состояния
  ///
  /// In ru, this message translates to:
  /// **'Фильтры сброшены'**
  String get galleryEmptyActionTriggered;

  /// Подпись базовых скелетонов
  ///
  /// In ru, this message translates to:
  /// **'Базовые блоки SkeletonBox'**
  String get gallerySkeletonBoxLabel;

  /// Подпись скелетона карточки
  ///
  /// In ru, this message translates to:
  /// **'Заглушка карточки PatentCardSkeleton'**
  String get gallerySkeletonCardLabel;

  /// Заголовок экрана приветствия
  ///
  /// In ru, this message translates to:
  /// **'Добро пожаловать в Поиск патентов'**
  String get welcomeTitle;

  /// Подзаголовок экрана приветствия
  ///
  /// In ru, this message translates to:
  /// **'Локальное рабочее пространство для поиска, анализа и перевода патентов. Ваши данные надёжно зашифрованы на этом устройстве.'**
  String get welcomeSubtitle;

  /// Основная кнопка входа без аккаунта
  ///
  /// In ru, this message translates to:
  /// **'Продолжить как гость'**
  String get welcomeContinueAsGuest;

  /// Пояснение локального гостевого режима
  ///
  /// In ru, this message translates to:
  /// **'Начните работу сразу без регистрации — поиск, избранное и заметки сохраняются локально.'**
  String get welcomeGuestHint;

  /// Разделитель перед облачными провайдерами входа
  ///
  /// In ru, this message translates to:
  /// **'Облачные аккаунты'**
  String get welcomeRemoteAuthDivider;

  /// Кнопка входа через Яндекс ID
  ///
  /// In ru, this message translates to:
  /// **'Войти через Яндекс ID'**
  String get welcomeAuthYandex;

  /// Кнопка входа по электронной почте
  ///
  /// In ru, this message translates to:
  /// **'Войти по Email'**
  String get welcomeAuthEmail;

  /// Подсказка для отключённых кнопок облачного входа
  ///
  /// In ru, this message translates to:
  /// **'Удалённый вход и облачная синхронизация появятся в версии v2'**
  String get welcomeRemoteAuthSoonTooltip;

  /// Бейдж локального гостевого профиля на главном экране
  ///
  /// In ru, this message translates to:
  /// **'Локальный гость'**
  String get homeGuestProfileLabel;

  /// Заголовок боковой панели истории поиска
  ///
  /// In ru, this message translates to:
  /// **'История поиска'**
  String get homeHistoryTitle;

  /// Подсказка фильтра истории поиска
  ///
  /// In ru, this message translates to:
  /// **'Поиск по истории...'**
  String get homeHistorySearchHint;

  /// Группа закреплённых запросов в истории
  ///
  /// In ru, this message translates to:
  /// **'Закреплённые'**
  String get homeHistoryGroupPinned;

  /// Группа запросов за сегодня
  ///
  /// In ru, this message translates to:
  /// **'Сегодня'**
  String get homeHistoryGroupToday;

  /// Группа запросов за вчера
  ///
  /// In ru, this message translates to:
  /// **'Вчера'**
  String get homeHistoryGroupYesterday;

  /// Группа более ранних запросов
  ///
  /// In ru, this message translates to:
  /// **'Раньше'**
  String get homeHistoryGroupEarlier;

  /// Текст при пустой истории поиска
  ///
  /// In ru, this message translates to:
  /// **'История поиска пуста'**
  String get homeHistoryEmptyTitle;

  /// Текст при отсутствии результатов фильтрации истории
  ///
  /// In ru, this message translates to:
  /// **'Совпадений в истории не найдено'**
  String get homeHistoryEmptyFilter;

  /// Подсказка кнопки сворачивания боковой панели
  ///
  /// In ru, this message translates to:
  /// **'Свернуть историю'**
  String get homeHistoryCollapseTooltip;

  /// Подсказка кнопки разворачивания боковой панели
  ///
  /// In ru, this message translates to:
  /// **'Развернуть историю'**
  String get homeHistoryExpandTooltip;

  /// Подсказка кнопки открытия выдвижной панели истории
  ///
  /// In ru, this message translates to:
  /// **'Открыть историю поиска'**
  String get homeHistoryMenuTooltip;

  /// Подсказка кнопки закрепления записи истории
  ///
  /// In ru, this message translates to:
  /// **'Закрепить'**
  String get homeHistoryPinTooltip;

  /// Подсказка кнопки открепления записи истории
  ///
  /// In ru, this message translates to:
  /// **'Открепить'**
  String get homeHistoryUnpinTooltip;

  /// Подсказка кнопки удаления записи истории
  ///
  /// In ru, this message translates to:
  /// **'Удалить запись'**
  String get homeHistoryDeleteTooltip;

  /// Количество найденных результатов в записи истории
  ///
  /// In ru, this message translates to:
  /// **'Результатов: {count}'**
  String homeHistoryResultCount(int count);

  /// Подсказка кнопки открытия настроек
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get homeSettingsTooltip;

  /// Кнопка закрытия информационного диалога
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get homeDialogClose;

  /// Подсказка в главном поле поиска
  ///
  /// In ru, this message translates to:
  /// **'Введите ключевые слова, номер патента или описание задачи...'**
  String get homeSearchHint;

  /// Подсказка кнопки очистки главного поля поиска
  ///
  /// In ru, this message translates to:
  /// **'Очистить запрос'**
  String get homeSearchClearTooltip;

  /// Текст кнопки запуска поиска
  ///
  /// In ru, this message translates to:
  /// **'Найти'**
  String get homeSearchSubmitLabel;

  /// Стандартный режим поиска
  ///
  /// In ru, this message translates to:
  /// **'Обычный'**
  String get searchModeStandard;

  /// Расширенный режим поиска
  ///
  /// In ru, this message translates to:
  /// **'Расширенный'**
  String get searchModeAdvanced;

  /// Режим оценки патентоспособности
  ///
  /// In ru, this message translates to:
  /// **'Патентоспособность'**
  String get searchModePatentability;

  /// Режим поиска по авторскому праву
  ///
  /// In ru, this message translates to:
  /// **'Авторское право'**
  String get searchModeCopyright;

  /// Режим поиска по номеру патента
  ///
  /// In ru, this message translates to:
  /// **'По номеру'**
  String get searchModeByNumber;

  /// Подсказка для временно недоступных режимов поиска
  ///
  /// In ru, this message translates to:
  /// **'Этот режим поиска появится в следующих версиях'**
  String get searchModeSoonTooltip;

  /// Заголовок секции предпросмотра результатов
  ///
  /// In ru, this message translates to:
  /// **'Предпросмотр результатов'**
  String get homeResultsPreviewHeading;

  /// Подзаголовок секции предпросмотра результатов
  ///
  /// In ru, this message translates to:
  /// **'Запрос: «{query}» · Режим: {mode} (демо-предпросмотр — поисковые провайдеры подключатся на этапе 7)'**
  String homeResultsPreviewSubtitle(String query, String mode);

  /// Кнопка сброса предпросмотра и возврата к новому поиску
  ///
  /// In ru, this message translates to:
  /// **'Новый поиск'**
  String get homeResultsBackButton;

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// No description provided for @settingsBackToHome.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get settingsBackToHome;

  /// No description provided for @settingsSectionGeneral.
  ///
  /// In ru, this message translates to:
  /// **'Основные'**
  String get settingsSectionGeneral;

  /// No description provided for @settingsSectionSearchSources.
  ///
  /// In ru, this message translates to:
  /// **'Поиск и источники'**
  String get settingsSectionSearchSources;

  /// No description provided for @settingsSectionAi.
  ///
  /// In ru, this message translates to:
  /// **'ИИ'**
  String get settingsSectionAi;

  /// No description provided for @settingsSectionDataCache.
  ///
  /// In ru, this message translates to:
  /// **'Данные и кэш'**
  String get settingsSectionDataCache;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In ru, this message translates to:
  /// **'Аккаунт'**
  String get settingsSectionAccount;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In ru, this message translates to:
  /// **'О программе'**
  String get settingsSectionAbout;

  /// No description provided for @settingsGeneralSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Внешний вид, язык интерфейса и параметры автоматического перевода.'**
  String get settingsGeneralSubtitle;

  /// No description provided for @settingsThemeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Выберите светлую, тёмную или системную тему оформления.'**
  String get settingsThemeDescription;

  /// No description provided for @settingsLanguageDescription.
  ///
  /// In ru, this message translates to:
  /// **'Переключение языка интерфейса между русским и английским.'**
  String get settingsLanguageDescription;

  /// No description provided for @settingsAutoTranslateTitle.
  ///
  /// In ru, this message translates to:
  /// **'Автоперевод результатов'**
  String get settingsAutoTranslateTitle;

  /// No description provided for @settingsAutoTranslateDescription.
  ///
  /// In ru, this message translates to:
  /// **'Автоматически переводить иностранные рефераты и формулы патентов на язык интерфейса.'**
  String get settingsAutoTranslateDescription;

  /// No description provided for @settingsSearchSourcesSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Языки поиска по умолчанию, патентные ведомства и активные источники данных.'**
  String get settingsSearchSourcesSubtitle;

  /// No description provided for @settingsSearchLanguagesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Языки поиска по умолчанию'**
  String get settingsSearchLanguagesTitle;

  /// No description provided for @settingsSearchLanguagesDescription.
  ///
  /// In ru, this message translates to:
  /// **'Языки, используемые для расширения запросов и двуязычного сопоставления.'**
  String get settingsSearchLanguagesDescription;

  /// No description provided for @settingsSearchCountriesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Страны и ведомства по умолчанию'**
  String get settingsSearchCountriesTitle;

  /// No description provided for @settingsSearchCountriesDescription.
  ///
  /// In ru, this message translates to:
  /// **'Юрисдикции, выбираемые по умолчанию при новом поиске.'**
  String get settingsSearchCountriesDescription;

  /// No description provided for @settingsEnabledSourcesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Источники данных'**
  String get settingsEnabledSourcesTitle;

  /// No description provided for @settingsEnabledSourcesDescription.
  ///
  /// In ru, this message translates to:
  /// **'Патентные базы, используемые при выполнении поиска.'**
  String get settingsEnabledSourcesDescription;

  /// No description provided for @settingsSourceGooglePatents.
  ///
  /// In ru, this message translates to:
  /// **'Google Patents (Весь мир)'**
  String get settingsSourceGooglePatents;

  /// No description provided for @settingsSourceGooglePatentsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный мировой поиск патентов (US, EP, WO, CN, JP, KR, DE) с полной формулой, чертежами и PDF со страницы без API-ключа.'**
  String get settingsSourceGooglePatentsDescription;

  /// No description provided for @settingsSourceCrossRef.
  ///
  /// In ru, this message translates to:
  /// **'CrossRef (Мировые DOI)'**
  String get settingsSourceCrossRef;

  /// No description provided for @settingsSourceCrossRefDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатная международная база научных статей, патентных цитирований и технических публикаций без API-ключа.'**
  String get settingsSourceCrossRefDescription;

  /// No description provided for @settingsSourceArxiv.
  ///
  /// In ru, this message translates to:
  /// **'arXiv (Препринты)'**
  String get settingsSourceArxiv;

  /// No description provided for @settingsSourceArxivDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный международный архив технических и научных препринтов с прямыми ссылками на PDF без API-ключа.'**
  String get settingsSourceArxivDescription;

  /// No description provided for @settingsSourceZenodo.
  ///
  /// In ru, this message translates to:
  /// **'CERN Zenodo (Европейский архив)'**
  String get settingsSourceZenodo;

  /// No description provided for @settingsSourceZenodoDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный европейский репозиторий исследований, отчётов и наборов данных с PDF без API-ключа.'**
  String get settingsSourceZenodoDescription;

  /// No description provided for @settingsSourceOstiUs.
  ///
  /// In ru, this message translates to:
  /// **'OSTI.GOV (Минэнерго США)'**
  String get settingsSourceOstiUs;

  /// No description provided for @settingsSourceOstiUsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный реестр НИОКР, патентов и технических отчётов Минэнерго США без API-ключа.'**
  String get settingsSourceOstiUsDescription;

  /// No description provided for @settingsSourceNasaNtrs.
  ///
  /// In ru, this message translates to:
  /// **'NASA NTRS (США)'**
  String get settingsSourceNasaNtrs;

  /// No description provided for @settingsSourceNasaNtrsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатная база аэрокосмических отчётов, разработок NASA и PDF без API-ключа.'**
  String get settingsSourceNasaNtrsDescription;

  /// No description provided for @settingsSourcePubmedUs.
  ///
  /// In ru, this message translates to:
  /// **'NIH PubMed (США)'**
  String get settingsSourcePubmedUs;

  /// No description provided for @settingsSourcePubmedUsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный медицинский и биотехнологический индекс США для поиска уровня техники без API-ключа.'**
  String get settingsSourcePubmedUsDescription;

  /// No description provided for @settingsSourceClinicalTrialsUs.
  ///
  /// In ru, this message translates to:
  /// **'ClinicalTrials.gov (США)'**
  String get settingsSourceClinicalTrialsUs;

  /// No description provided for @settingsSourceClinicalTrialsUsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный реестр клинических и фармацевтических исследований США без API-ключа.'**
  String get settingsSourceClinicalTrialsUsDescription;

  /// No description provided for @settingsSourceHalFr.
  ///
  /// In ru, this message translates to:
  /// **'HAL Archive (Франция)'**
  String get settingsSourceHalFr;

  /// No description provided for @settingsSourceHalFrDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный открытый архив CNRS/INRIA (Франция) с научными трудами и PDF без API-ключа.'**
  String get settingsSourceHalFrDescription;

  /// No description provided for @settingsSourceEconbizDe.
  ///
  /// In ru, this message translates to:
  /// **'EconBiz ZBW (Германия)'**
  String get settingsSourceEconbizDe;

  /// No description provided for @settingsSourceEconbizDeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный немецкий портал Лейбница (ZBW) с промышленными исследованиями и PDF без API-ключа.'**
  String get settingsSourceEconbizDeDescription;

  /// No description provided for @settingsSourceDataciteDe.
  ///
  /// In ru, this message translates to:
  /// **'DataCite TIB (Германия / Мир)'**
  String get settingsSourceDataciteDe;

  /// No description provided for @settingsSourceDataciteDeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный реестр DOI (TIB Ганновер) технических датасетов, ПО и отчётов без API-ключа.'**
  String get settingsSourceDataciteDeDescription;

  /// No description provided for @settingsSourceEuropePmc.
  ///
  /// In ru, this message translates to:
  /// **'Europe PMC (Великобритания / ЕС)'**
  String get settingsSourceEuropePmc;

  /// No description provided for @settingsSourceEuropePmcDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный европейский биотехнологический индекс с прямыми PDF без API-ключа.'**
  String get settingsSourceEuropePmcDescription;

  /// No description provided for @settingsSourceUkriUk.
  ///
  /// In ru, this message translates to:
  /// **'UKRI GtR (Великобритания)'**
  String get settingsSourceUkriUk;

  /// No description provided for @settingsSourceUkriUkDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный британский портал инновационных грантов и инженерных проектов без API-ключа.'**
  String get settingsSourceUkriUkDescription;

  /// No description provided for @settingsSourceOpenaireEu.
  ///
  /// In ru, this message translates to:
  /// **'OpenAIRE (Евросоюз)'**
  String get settingsSourceOpenaireEu;

  /// No description provided for @settingsSourceOpenaireEuDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный общеевропейский архив научных и технологических проектов Horizon EU без API-ключа.'**
  String get settingsSourceOpenaireEuDescription;

  /// No description provided for @settingsSourceDoaj.
  ///
  /// In ru, this message translates to:
  /// **'DOAJ (Швеция / 130+ стран)'**
  String get settingsSourceDoaj;

  /// No description provided for @settingsSourceDoajDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный шведский каталог рецензируемых журналов более чем из 130 стран без API-ключа.'**
  String get settingsSourceDoajDescription;

  /// No description provided for @settingsSourceCiniiJp.
  ///
  /// In ru, this message translates to:
  /// **'CiNii Research (Япония)'**
  String get settingsSourceCiniiJp;

  /// No description provided for @settingsSourceCiniiJpDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный японский реестр NII с техническими публикациями и проектами KAKEN без API-ключа.'**
  String get settingsSourceCiniiJpDescription;

  /// No description provided for @settingsSourceOpenCanada.
  ///
  /// In ru, this message translates to:
  /// **'Open Canada (Канада)'**
  String get settingsSourceOpenCanada;

  /// No description provided for @settingsSourceOpenCanadaDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный государственный портал технических отчётов и данных Канады без API-ключа.'**
  String get settingsSourceOpenCanadaDescription;

  /// No description provided for @settingsSourceCsiroAu.
  ///
  /// In ru, this message translates to:
  /// **'CSIRO Data Portal (Австралия)'**
  String get settingsSourceCsiroAu;

  /// No description provided for @settingsSourceCsiroAuDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный австралийский национальный архив научных и инженерных исследований без API-ключа.'**
  String get settingsSourceCsiroAuDescription;

  /// No description provided for @settingsSourceInternetArchive.
  ///
  /// In ru, this message translates to:
  /// **'Internet Archive (США / Мир)'**
  String get settingsSourceInternetArchive;

  /// No description provided for @settingsSourceInternetArchiveDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный архив исторических патентов USPTO, инженерных справочников и сканов без API-ключа.'**
  String get settingsSourceInternetArchiveDescription;

  /// No description provided for @settingsSourcePlos.
  ///
  /// In ru, this message translates to:
  /// **'PLOS (США / Мир)'**
  String get settingsSourcePlos;

  /// No description provided for @settingsSourcePlosDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный открытый реестр научных публикаций без API-ключа.'**
  String get settingsSourcePlosDescription;

  /// No description provided for @settingsSourceOpenAlex.
  ///
  /// In ru, this message translates to:
  /// **'OpenAlex (онлайн-поиск)'**
  String get settingsSourceOpenAlex;

  /// No description provided for @settingsSourceOpenAlexDescription.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный открытый индекс научных публикаций и технических документов без API-ключа.'**
  String get settingsSourceOpenAlexDescription;

  /// No description provided for @settingsSourceEpoOps.
  ///
  /// In ru, this message translates to:
  /// **'EPO Open Patent Services (OPS)'**
  String get settingsSourceEpoOps;

  /// No description provided for @settingsSourceEpoOpsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Европейские и PCT-документы, рефераты и патентные семейства (нужны бесплатные API-ключи ниже).'**
  String get settingsSourceEpoOpsDescription;

  /// No description provided for @settingsSourceUspto.
  ///
  /// In ru, this message translates to:
  /// **'USPTO PatentsView'**
  String get settingsSourceUspto;

  /// No description provided for @settingsSourceUsptoDescription.
  ///
  /// In ru, this message translates to:
  /// **'Выданные патенты и опубликованные заявки США (нужен бесплатный API-ключ ниже).'**
  String get settingsSourceUsptoDescription;

  /// No description provided for @settingsSourceRospatent.
  ///
  /// In ru, this message translates to:
  /// **'Открытые данные Роспатента'**
  String get settingsSourceRospatent;

  /// No description provided for @settingsSourceRospatentDescription.
  ///
  /// In ru, this message translates to:
  /// **'Реестр патентов Российской Федерации и евразийские документы.'**
  String get settingsSourceRospatentDescription;

  /// No description provided for @settingsApiKeysTitle.
  ///
  /// In ru, this message translates to:
  /// **'API-ключи источников'**
  String get settingsApiKeysTitle;

  /// No description provided for @settingsApiKeysDescription.
  ///
  /// In ru, this message translates to:
  /// **'Необязательные ключи для прямого поиска в реестрах EPO OPS, USPTO и Роспатента. Сохраняются локально и не включаются в экспорт .patdata.'**
  String get settingsApiKeysDescription;

  /// No description provided for @settingsApiKeyEpoConsumerKeyLabel.
  ///
  /// In ru, this message translates to:
  /// **'EPO OPS Consumer Key'**
  String get settingsApiKeyEpoConsumerKeyLabel;

  /// No description provided for @settingsApiKeyEpoConsumerSecretLabel.
  ///
  /// In ru, this message translates to:
  /// **'EPO OPS Consumer Secret'**
  String get settingsApiKeyEpoConsumerSecretLabel;

  /// No description provided for @settingsApiKeyUsptoPatentsViewLabel.
  ///
  /// In ru, this message translates to:
  /// **'USPTO PatentsView API Key'**
  String get settingsApiKeyUsptoPatentsViewLabel;

  /// No description provided for @settingsApiKeyUsptoOdpLabel.
  ///
  /// In ru, this message translates to:
  /// **'USPTO ODP API Key'**
  String get settingsApiKeyUsptoOdpLabel;

  /// No description provided for @settingsApiKeyRospatentTokenLabel.
  ///
  /// In ru, this message translates to:
  /// **'Роспатент API Bearer Token'**
  String get settingsApiKeyRospatentTokenLabel;

  /// No description provided for @settingsApiKeysSaveButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить ключи'**
  String get settingsApiKeysSaveButton;

  /// No description provided for @settingsApiKeysSavedMessage.
  ///
  /// In ru, this message translates to:
  /// **'API-ключи сохранены и применены к поиску.'**
  String get settingsApiKeysSavedMessage;

  /// No description provided for @settingsSearchLangEn.
  ///
  /// In ru, this message translates to:
  /// **'EN · Английский'**
  String get settingsSearchLangEn;

  /// No description provided for @settingsSearchLangRu.
  ///
  /// In ru, this message translates to:
  /// **'RU · Русский'**
  String get settingsSearchLangRu;

  /// No description provided for @settingsSearchLangZh.
  ///
  /// In ru, this message translates to:
  /// **'ZH · Китайский'**
  String get settingsSearchLangZh;

  /// No description provided for @settingsSearchLangJa.
  ///
  /// In ru, this message translates to:
  /// **'JA · Японский'**
  String get settingsSearchLangJa;

  /// No description provided for @settingsSearchLangKo.
  ///
  /// In ru, this message translates to:
  /// **'KO · Корейский'**
  String get settingsSearchLangKo;

  /// No description provided for @settingsSearchLangDe.
  ///
  /// In ru, this message translates to:
  /// **'DE · Немецкий'**
  String get settingsSearchLangDe;

  /// No description provided for @settingsSearchLangFr.
  ///
  /// In ru, this message translates to:
  /// **'FR · Французский'**
  String get settingsSearchLangFr;

  /// No description provided for @settingsSearchLangEs.
  ///
  /// In ru, this message translates to:
  /// **'ES · Испанский'**
  String get settingsSearchLangEs;

  /// No description provided for @settingsCountryWo.
  ///
  /// In ru, this message translates to:
  /// **'WO · ВОИС (PCT)'**
  String get settingsCountryWo;

  /// No description provided for @settingsCountryEp.
  ///
  /// In ru, this message translates to:
  /// **'EP · ЕПВ'**
  String get settingsCountryEp;

  /// No description provided for @settingsCountryUs.
  ///
  /// In ru, this message translates to:
  /// **'US · США'**
  String get settingsCountryUs;

  /// No description provided for @settingsCountryRu.
  ///
  /// In ru, this message translates to:
  /// **'RU · Россия'**
  String get settingsCountryRu;

  /// No description provided for @settingsCountryCn.
  ///
  /// In ru, this message translates to:
  /// **'CN · Китай'**
  String get settingsCountryCn;

  /// No description provided for @settingsCountryJp.
  ///
  /// In ru, this message translates to:
  /// **'JP · Япония'**
  String get settingsCountryJp;

  /// No description provided for @settingsCountryKr.
  ///
  /// In ru, this message translates to:
  /// **'KR · Корея'**
  String get settingsCountryKr;

  /// No description provided for @settingsCountryDe.
  ///
  /// In ru, this message translates to:
  /// **'DE · Германия'**
  String get settingsCountryDe;

  /// No description provided for @settingsCountryFr.
  ///
  /// In ru, this message translates to:
  /// **'FR · Франция'**
  String get settingsCountryFr;

  /// No description provided for @settingsCountryGb.
  ///
  /// In ru, this message translates to:
  /// **'GB · Великобритания'**
  String get settingsCountryGb;

  /// No description provided for @settingsCountryCa.
  ///
  /// In ru, this message translates to:
  /// **'CA · Канада'**
  String get settingsCountryCa;

  /// No description provided for @settingsCountryAu.
  ///
  /// In ru, this message translates to:
  /// **'AU · Австралия'**
  String get settingsCountryAu;

  /// No description provided for @settingsAiSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите режим работы ИИ и задачи, использующие локальные или облачные модели.'**
  String get settingsAiSubtitle;

  /// No description provided for @settingsAiModeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Режим ИИ'**
  String get settingsAiModeTitle;

  /// No description provided for @settingsAiModeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Локальный режим работает офлайн на устройстве. Свой API-ключ позволяет подключить любого совместимого ИИ-провайдера по ссылке и ключу для расширения запросов и переранжирования; облачная подписка появится позже.'**
  String get settingsAiModeDescription;

  /// No description provided for @settingsAiModeLocal.
  ///
  /// In ru, this message translates to:
  /// **'Локальный'**
  String get settingsAiModeLocal;

  /// No description provided for @settingsAiModeByok.
  ///
  /// In ru, this message translates to:
  /// **'Свой API-ключ'**
  String get settingsAiModeByok;

  /// No description provided for @settingsAiModeSubscription.
  ///
  /// In ru, this message translates to:
  /// **'Подписка'**
  String get settingsAiModeSubscription;

  /// No description provided for @settingsAiModeSoonTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Облачная подписка ИИ появится в следующих версиях'**
  String get settingsAiModeSoonTooltip;

  /// No description provided for @settingsAiProviderTitle.
  ///
  /// In ru, this message translates to:
  /// **'Свой ИИ-провайдер'**
  String get settingsAiProviderTitle;

  /// No description provided for @settingsAiProviderHint.
  ///
  /// In ru, this message translates to:
  /// **'Укажите ссылку API любого совместимого ИИ-провайдера (OpenAI-совместимый API, OpenRouter, DeepSeek, Anthropic, локальный Ollama/LM Studio и др.) и свой API-ключ. Ключ хранится локально и не включается в экспорт .patdata.'**
  String get settingsAiProviderHint;

  /// No description provided for @settingsAiProviderUrlLabel.
  ///
  /// In ru, this message translates to:
  /// **'Ссылка провайдера (URL)'**
  String get settingsAiProviderUrlLabel;

  /// No description provided for @settingsAiProviderUrlPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'https://api.openai.com/v1'**
  String get settingsAiProviderUrlPlaceholder;

  /// No description provided for @settingsAiProviderUrlInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Введите корректную ссылку провайдера с http:// или https://.'**
  String get settingsAiProviderUrlInvalid;

  /// No description provided for @settingsAiApiKeyLabel.
  ///
  /// In ru, this message translates to:
  /// **'API-ключ'**
  String get settingsAiApiKeyLabel;

  /// No description provided for @settingsAiModelLabel.
  ///
  /// In ru, this message translates to:
  /// **'Модель (необязательно)'**
  String get settingsAiModelLabel;

  /// No description provided for @settingsAiModelPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'например, gpt-4o-mini, deepseek-chat, claude-3-5-haiku-latest'**
  String get settingsAiModelPlaceholder;

  /// No description provided for @settingsAiFetchModelsButton.
  ///
  /// In ru, this message translates to:
  /// **'Найти модели'**
  String get settingsAiFetchModelsButton;

  /// No description provided for @settingsAiFetchingModels.
  ///
  /// In ru, this message translates to:
  /// **'Анализ моделей провайдера...'**
  String get settingsAiFetchingModels;

  /// No description provided for @settingsAiModelsFound.
  ///
  /// In ru, this message translates to:
  /// **'Найдено моделей: {count}'**
  String settingsAiModelsFound(int count);

  /// No description provided for @settingsAiModelsSelectLabel.
  ///
  /// In ru, this message translates to:
  /// **'Выберите найденную модель'**
  String get settingsAiModelsSelectLabel;

  /// No description provided for @settingsAiModelsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Провайдер не вернул подходящих текстовых моделей. Вы можете указать модель вручную ниже.'**
  String get settingsAiModelsEmpty;

  /// No description provided for @settingsAiModelsNeedCredentials.
  ///
  /// In ru, this message translates to:
  /// **'Сначала укажите корректную ссылку провайдера и API-ключ, чтобы найти доступные модели.'**
  String get settingsAiModelsNeedCredentials;

  /// No description provided for @settingsAiModelsError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось получить список моделей от провайдера ({error}). Вы можете указать модель вручную.'**
  String settingsAiModelsError(String error);

  /// No description provided for @settingsAiProviderSaveButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get settingsAiProviderSaveButton;

  /// No description provided for @settingsAiProviderSavedMessage.
  ///
  /// In ru, this message translates to:
  /// **'Настройки ИИ-провайдера сохранены и активны для поиска.'**
  String get settingsAiProviderSavedMessage;

  /// No description provided for @settingsAiTasksTitle.
  ///
  /// In ru, this message translates to:
  /// **'Задачи ИИ'**
  String get settingsAiTasksTitle;

  /// No description provided for @settingsAiTaskTranslationTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перевод'**
  String get settingsAiTaskTranslationTitle;

  /// No description provided for @settingsAiTaskTranslationDescription.
  ///
  /// In ru, this message translates to:
  /// **'Использовать согласование терминов с помощью ИИ при переводе формул и рефератов.'**
  String get settingsAiTaskTranslationDescription;

  /// No description provided for @settingsAiTaskSearchTitle.
  ///
  /// In ru, this message translates to:
  /// **'Поиск'**
  String get settingsAiTaskSearchTitle;

  /// No description provided for @settingsAiTaskSearchDescription.
  ///
  /// In ru, this message translates to:
  /// **'Подбор синонимов, подсказок МПК и семантическое расширение запросов.'**
  String get settingsAiTaskSearchDescription;

  /// No description provided for @settingsDataCacheSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Управление локальной историей поиска, памятью переводов и кэшем патентов.'**
  String get settingsDataCacheSubtitle;

  /// No description provided for @settingsClearHistoryTitle.
  ///
  /// In ru, this message translates to:
  /// **'История поиска'**
  String get settingsClearHistoryTitle;

  /// No description provided for @settingsClearHistoryDescription.
  ///
  /// In ru, this message translates to:
  /// **'Удалить все сохранённые поисковые запросы, включая закреплённые, из локальной базы данных.'**
  String get settingsClearHistoryDescription;

  /// No description provided for @settingsClearHistoryButton.
  ///
  /// In ru, this message translates to:
  /// **'Очистить историю поиска'**
  String get settingsClearHistoryButton;

  /// No description provided for @settingsClearHistoryDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить историю поиска?'**
  String get settingsClearHistoryDialogTitle;

  /// No description provided for @settingsClearHistoryDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'Все записи истории поиска, включая закреплённые запросы, будут безвозвратно удалены с этого устройства.'**
  String get settingsClearHistoryDialogBody;

  /// No description provided for @settingsClearHistorySuccess.
  ///
  /// In ru, this message translates to:
  /// **'История поиска очищена.'**
  String get settingsClearHistorySuccess;

  /// No description provided for @settingsClearCacheTitle.
  ///
  /// In ru, this message translates to:
  /// **'Кэш переводов и патентов'**
  String get settingsClearCacheTitle;

  /// No description provided for @settingsClearCacheDescription.
  ///
  /// In ru, this message translates to:
  /// **'Очистить сохранённые переводы и удалить устаревшие снимки патентных документов.'**
  String get settingsClearCacheDescription;

  /// No description provided for @settingsClearCacheButton.
  ///
  /// In ru, this message translates to:
  /// **'Очистить кэш'**
  String get settingsClearCacheButton;

  /// No description provided for @settingsClearCacheDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить локальный кэш?'**
  String get settingsClearCacheDialogTitle;

  /// No description provided for @settingsClearCacheDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'Все сохранённые переводы и устаревшие записи кэша патентов будут удалены.'**
  String get settingsClearCacheDialogBody;

  /// No description provided for @settingsClearCacheSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Локальный кэш очищен.'**
  String get settingsClearCacheSuccess;

  /// No description provided for @settingsDialogCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get settingsDialogCancel;

  /// No description provided for @settingsDialogConfirmClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get settingsDialogConfirmClear;

  /// No description provided for @settingsAccountSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Текущий локальный профиль и переносная резервная копия данных.'**
  String get settingsAccountSubtitle;

  /// No description provided for @settingsAccountProfileIdLabel.
  ///
  /// In ru, this message translates to:
  /// **'UUID профиля'**
  String get settingsAccountProfileIdLabel;

  /// No description provided for @settingsAccountBackupTitle.
  ///
  /// In ru, this message translates to:
  /// **'Резервная копия (.patdata)'**
  String get settingsAccountBackupTitle;

  /// No description provided for @settingsAccountBackupDescription.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт или импорт зашифрованных коллекций, заметок и настроек.'**
  String get settingsAccountBackupDescription;

  /// No description provided for @settingsAccountExportButton.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт .patdata'**
  String get settingsAccountExportButton;

  /// No description provided for @settingsAccountImportButton.
  ///
  /// In ru, this message translates to:
  /// **'Импорт .patdata'**
  String get settingsAccountImportButton;

  /// No description provided for @settingsAccountBackupSoonTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Зашифрованный экспорт и импорт .patdata появятся в следующих версиях'**
  String get settingsAccountBackupSoonTooltip;

  /// No description provided for @settingsAboutSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Версия приложения, правовое уведомление и статус обновлений.'**
  String get settingsAboutSubtitle;

  /// No description provided for @settingsAboutVersionLabel.
  ///
  /// In ru, this message translates to:
  /// **'Версия'**
  String get settingsAboutVersionLabel;

  /// No description provided for @settingsAboutDisclaimerTitle.
  ///
  /// In ru, this message translates to:
  /// **'Правовое уведомление'**
  String get settingsAboutDisclaimerTitle;

  /// No description provided for @settingsAboutDisclaimerBody.
  ///
  /// In ru, this message translates to:
  /// **'Приложение «Поиск патентов» предоставляет инструменты информационного поиска, перевода и анализа. Результаты поиска и переводы не являются юридической консультацией или официальным заключением о патентоспособности.'**
  String get settingsAboutDisclaimerBody;

  /// No description provided for @settingsCheckUpdatesButton.
  ///
  /// In ru, this message translates to:
  /// **'Проверить обновления'**
  String get settingsCheckUpdatesButton;

  /// No description provided for @settingsUpdatesUpToDate.
  ///
  /// In ru, this message translates to:
  /// **'Установлена актуальная версия ({version}).'**
  String settingsUpdatesUpToDate(Object version);

  /// No description provided for @searchStagePreparing.
  ///
  /// In ru, this message translates to:
  /// **'Анализ и нормализация запроса...'**
  String get searchStagePreparing;

  /// No description provided for @searchStageTranslating.
  ///
  /// In ru, this message translates to:
  /// **'Перевод патентных терминов и подбор синонимов...'**
  String get searchStageTranslating;

  /// No description provided for @searchStageClassifying.
  ///
  /// In ru, this message translates to:
  /// **'Определение классов МПК/CPC...'**
  String get searchStageClassifying;

  /// No description provided for @searchStageBuildingQueries.
  ///
  /// In ru, this message translates to:
  /// **'Построение запросов для источников...'**
  String get searchStageBuildingQueries;

  /// No description provided for @searchStageSearchingExact.
  ///
  /// In ru, this message translates to:
  /// **'Точный поиск по патентным базам...'**
  String get searchStageSearchingExact;

  /// No description provided for @searchStageSearchingExpanded.
  ///
  /// In ru, this message translates to:
  /// **'Расширенный поиск с учётом синонимов...'**
  String get searchStageSearchingExpanded;

  /// No description provided for @searchStageDeduplicating.
  ///
  /// In ru, this message translates to:
  /// **'Дедупликация патентных семейств...'**
  String get searchStageDeduplicating;

  /// No description provided for @searchStageRanking.
  ///
  /// In ru, this message translates to:
  /// **'Ранжирование результатов по релевантности...'**
  String get searchStageRanking;

  /// No description provided for @searchStageCompleted.
  ///
  /// In ru, this message translates to:
  /// **'Поиск завершён'**
  String get searchStageCompleted;

  /// No description provided for @searchStageFailed.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка поиска'**
  String get searchStageFailed;

  /// No description provided for @searchStageCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Поиск отменён'**
  String get searchStageCancelled;

  /// No description provided for @searchCancelButton.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get searchCancelButton;

  /// No description provided for @searchRetryButton.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get searchRetryButton;

  /// No description provided for @searchPredictedIpcLabel.
  ///
  /// In ru, this message translates to:
  /// **'Прогноз МПК/CPC'**
  String get searchPredictedIpcLabel;

  /// No description provided for @homeResultsHeading.
  ///
  /// In ru, this message translates to:
  /// **'Результаты поиска'**
  String get homeResultsHeading;

  /// No description provided for @homeResultsSummary.
  ///
  /// In ru, this message translates to:
  /// **'Найдено: {count} · Запрос: «{query}» · Режим: {mode}'**
  String homeResultsSummary(int count, String query, String mode);

  /// No description provided for @patentNoAbstract.
  ///
  /// In ru, this message translates to:
  /// **'Реферат отсутствует.'**
  String get patentNoAbstract;

  /// No description provided for @searchPartialErrorBanner.
  ///
  /// In ru, this message translates to:
  /// **'Некоторые источники вернули ошибку ({providers}), поэтому показаны не все результаты. Для получения полных результатов попробуйте включить VPN.'**
  String searchPartialErrorBanner(String providers);

  /// No description provided for @searchIntermediateResultsBanner.
  ///
  /// In ru, this message translates to:
  /// **'Идёт поиск… Показаны промежуточные результаты ({count})'**
  String searchIntermediateResultsBanner(int count);

  /// No description provided for @searchCachedResultsBanner.
  ///
  /// In ru, this message translates to:
  /// **'Показаны локально сохранённые результаты поиска'**
  String get searchCachedResultsBanner;

  /// No description provided for @searchRefreshCachedButton.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get searchRefreshCachedButton;

  /// No description provided for @searchEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Патенты не найдены'**
  String get searchEmptyTitle;

  /// No description provided for @searchEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'По запросу «{query}» ничего не найдено. Попробуйте изменить ключевые слова или проверить активные источники в настройках.'**
  String searchEmptyDescription(String query);

  /// No description provided for @searchErrorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка поиска'**
  String get searchErrorTitle;

  /// No description provided for @searchErrorDescription.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось выполнить поиск из-за ошибки источника данных или сети. Проверьте подключение или попробуйте включить VPN и повторите попытку.'**
  String get searchErrorDescription;

  /// No description provided for @searchCancelledTitle.
  ///
  /// In ru, this message translates to:
  /// **'Поиск отменён'**
  String get searchCancelledTitle;

  /// No description provided for @searchCancelledDescription.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по запросу «{query}» был остановлен до завершения.'**
  String searchCancelledDescription(String query);

  /// No description provided for @resultsShowingCount.
  ///
  /// In ru, this message translates to:
  /// **'Показано {shown} из {filtered}'**
  String resultsShowingCount(int shown, int filtered);

  /// No description provided for @resultsShowingFilteredCount.
  ///
  /// In ru, this message translates to:
  /// **'Показано {shown} из {filtered} (всего {total})'**
  String resultsShowingFilteredCount(int shown, int filtered, int total);

  /// No description provided for @resultsSortLabel.
  ///
  /// In ru, this message translates to:
  /// **'Сортировка'**
  String get resultsSortLabel;

  /// No description provided for @resultsSortRelevance.
  ///
  /// In ru, this message translates to:
  /// **'Релевантность'**
  String get resultsSortRelevance;

  /// No description provided for @resultsSortFilingDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата подачи'**
  String get resultsSortFilingDate;

  /// No description provided for @resultsSortPubDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата публикации'**
  String get resultsSortPubDate;

  /// No description provided for @resultsSortCountry.
  ///
  /// In ru, this message translates to:
  /// **'Страна'**
  String get resultsSortCountry;

  /// No description provided for @resultsSortStatus.
  ///
  /// In ru, this message translates to:
  /// **'Статус'**
  String get resultsSortStatus;

  /// No description provided for @resultsSortAscendingTooltip.
  ///
  /// In ru, this message translates to:
  /// **'По возрастанию'**
  String get resultsSortAscendingTooltip;

  /// No description provided for @resultsSortDescendingTooltip.
  ///
  /// In ru, this message translates to:
  /// **'По убыванию'**
  String get resultsSortDescendingTooltip;

  /// No description provided for @resultsFilterCountryLabel.
  ///
  /// In ru, this message translates to:
  /// **'Страна'**
  String get resultsFilterCountryLabel;

  /// No description provided for @resultsFilterStatusLabel.
  ///
  /// In ru, this message translates to:
  /// **'Статус'**
  String get resultsFilterStatusLabel;

  /// No description provided for @resultsFilterYearFromHint.
  ///
  /// In ru, this message translates to:
  /// **'Год с'**
  String get resultsFilterYearFromHint;

  /// No description provided for @resultsFilterYearToHint.
  ///
  /// In ru, this message translates to:
  /// **'Год по'**
  String get resultsFilterYearToHint;

  /// No description provided for @resultsFilterIpcHint.
  ///
  /// In ru, this message translates to:
  /// **'МПК (напр. H01M)'**
  String get resultsFilterIpcHint;

  /// No description provided for @resultsResetFiltersButton.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить фильтры'**
  String get resultsResetFiltersButton;

  /// No description provided for @resultsLoadMoreButton.
  ///
  /// In ru, this message translates to:
  /// **'Показать ещё (осталось {remaining})'**
  String resultsLoadMoreButton(int remaining);

  /// No description provided for @resultsFilteredEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нет подходящих патентов'**
  String get resultsFilteredEmptyTitle;

  /// No description provided for @resultsFilteredEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'По активным фильтрам ничего не найдено. Сбросьте фильтры, чтобы увидеть все результаты ({total}).'**
  String resultsFilteredEmptyDescription(int total);

  /// No description provided for @patentCardFilingDatePrefix.
  ///
  /// In ru, this message translates to:
  /// **'Подан {date}'**
  String patentCardFilingDatePrefix(String date);

  /// No description provided for @patentSliderNoImages.
  ///
  /// In ru, this message translates to:
  /// **'Нет чертежей'**
  String get patentSliderNoImages;

  /// No description provided for @patentSliderLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Изображение недоступно'**
  String get patentSliderLoadError;

  /// No description provided for @patentSliderImageSemantics.
  ///
  /// In ru, this message translates to:
  /// **'Чертёж {index} из {total}'**
  String patentSliderImageSemantics(int index, int total);

  /// No description provided for @settingsLanguagePacksTitle.
  ///
  /// In ru, this message translates to:
  /// **'Офлайн-пакеты перевода'**
  String get settingsLanguagePacksTitle;

  /// No description provided for @settingsLanguagePacksDescription.
  ///
  /// In ru, this message translates to:
  /// **'Квантованные модели int8 работают на CPU.'**
  String get settingsLanguagePacksDescription;

  /// No description provided for @settingsLanguagePacksLoading.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка списка языковых пакетов...'**
  String get settingsLanguagePacksLoading;

  /// No description provided for @settingsLanguagePacksLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить список языковых пакетов.'**
  String get settingsLanguagePacksLoadError;

  /// No description provided for @settingsLanguagePacksRetryButton.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get settingsLanguagePacksRetryButton;

  /// No description provided for @settingsLanguagePackStatusNotInstalled.
  ///
  /// In ru, this message translates to:
  /// **'Не установлен'**
  String get settingsLanguagePackStatusNotInstalled;

  /// No description provided for @settingsLanguagePackStatusInstalled.
  ///
  /// In ru, this message translates to:
  /// **'Установлен'**
  String get settingsLanguagePackStatusInstalled;

  /// No description provided for @settingsLanguagePackStatusDownloading.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка ({percent}%)'**
  String settingsLanguagePackStatusDownloading(int percent);

  /// No description provided for @settingsLanguagePackStatusVerifying.
  ///
  /// In ru, this message translates to:
  /// **'Проверка SHA-256...'**
  String get settingsLanguagePackStatusVerifying;

  /// No description provided for @settingsLanguagePackStatusExtracting.
  ///
  /// In ru, this message translates to:
  /// **'Распаковка...'**
  String get settingsLanguagePackStatusExtracting;

  /// No description provided for @settingsLanguagePackStatusCorrupted.
  ///
  /// In ru, this message translates to:
  /// **'Повреждён'**
  String get settingsLanguagePackStatusCorrupted;

  /// No description provided for @settingsLanguagePackStatusError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка'**
  String get settingsLanguagePackStatusError;

  /// No description provided for @settingsLanguagePackStatusCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Отменено'**
  String get settingsLanguagePackStatusCancelled;

  /// No description provided for @settingsLanguagePackDownloadButton.
  ///
  /// In ru, this message translates to:
  /// **'Скачать'**
  String get settingsLanguagePackDownloadButton;

  /// No description provided for @settingsLanguagePackCancelButton.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get settingsLanguagePackCancelButton;

  /// No description provided for @settingsLanguagePackDeleteButton.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get settingsLanguagePackDeleteButton;

  /// No description provided for @settingsLanguagePackDeleteDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить языковой пакет?'**
  String get settingsLanguagePackDeleteDialogTitle;

  /// No description provided for @settingsLanguagePackDeleteDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'Удалить офлайн-пакет {pair} с этого устройства? Его можно будет скачать повторно позже.'**
  String settingsLanguagePackDeleteDialogBody(String pair);

  /// No description provided for @settingsLanguagePackConfirmDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get settingsLanguagePackConfirmDelete;

  /// No description provided for @settingsLanguagePackErrorBanner.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка загрузки: {message}'**
  String settingsLanguagePackErrorBanner(String message);

  /// No description provided for @settingsLanguagePackSizeMb.
  ///
  /// In ru, this message translates to:
  /// **'{size} МБ'**
  String settingsLanguagePackSizeMb(String size);

  /// No description provided for @patentDetailBackTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Назад к результатам'**
  String get patentDetailBackTooltip;

  /// No description provided for @patentDetailFavoriteAdd.
  ///
  /// In ru, this message translates to:
  /// **'В избранное'**
  String get patentDetailFavoriteAdd;

  /// No description provided for @patentDetailFavoriteRemove.
  ///
  /// In ru, this message translates to:
  /// **'Удалить из избранного'**
  String get patentDetailFavoriteRemove;

  /// No description provided for @patentDetailCopyLink.
  ///
  /// In ru, this message translates to:
  /// **'Копировать ссылку'**
  String get patentDetailCopyLink;

  /// No description provided for @patentDetailLinkCopied.
  ///
  /// In ru, this message translates to:
  /// **'Ссылка скопирована'**
  String get patentDetailLinkCopied;

  /// No description provided for @patentDetailOpenSource.
  ///
  /// In ru, this message translates to:
  /// **'Открыть источник'**
  String get patentDetailOpenSource;

  /// No description provided for @patentDetailOpenSourceFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть ссылку'**
  String get patentDetailOpenSourceFailed;

  /// No description provided for @patentDetailDownloadPdf.
  ///
  /// In ru, this message translates to:
  /// **'Скачать PDF'**
  String get patentDetailDownloadPdf;

  /// No description provided for @patentDetailDownloadPdfTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить PDF патента'**
  String get patentDetailDownloadPdfTitle;

  /// No description provided for @patentDetailDownloadPdfPathLabel.
  ///
  /// In ru, this message translates to:
  /// **'Путь сохранения'**
  String get patentDetailDownloadPdfPathLabel;

  /// No description provided for @patentDetailDownloadPdfPathHint.
  ///
  /// In ru, this message translates to:
  /// **'Укажите полный путь к файлу (.pdf)'**
  String get patentDetailDownloadPdfPathHint;

  /// No description provided for @patentDetailDownloadPdfConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Скачать'**
  String get patentDetailDownloadPdfConfirm;

  /// No description provided for @patentDetailDownloadPdfCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get patentDetailDownloadPdfCancel;

  /// No description provided for @patentDetailDownloadPdfProgress.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка PDF ({percent}%)'**
  String patentDetailDownloadPdfProgress(int percent);

  /// No description provided for @patentDetailDownloadPdfSaved.
  ///
  /// In ru, this message translates to:
  /// **'PDF сохранён: {path}'**
  String patentDetailDownloadPdfSaved(String path);

  /// No description provided for @patentDetailDownloadPdfUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Ссылка на PDF недоступна для этого патента'**
  String get patentDetailDownloadPdfUnavailable;

  /// No description provided for @patentDetailDownloadPdfError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка загрузки PDF: {message}'**
  String patentDetailDownloadPdfError(String message);

  /// No description provided for @patentDetailTranslateToRu.
  ///
  /// In ru, this message translates to:
  /// **'Перевести на RU'**
  String get patentDetailTranslateToRu;

  /// No description provided for @patentDetailAiTranslate.
  ///
  /// In ru, this message translates to:
  /// **'ИИ-перевод'**
  String get patentDetailAiTranslate;

  /// No description provided for @patentDetailShowOriginal.
  ///
  /// In ru, this message translates to:
  /// **'Оригинал'**
  String get patentDetailShowOriginal;

  /// No description provided for @patentDetailMachineTranslationBadge.
  ///
  /// In ru, this message translates to:
  /// **'Машинный перевод'**
  String get patentDetailMachineTranslationBadge;

  /// No description provided for @patentDetailAiTranslationBadge.
  ///
  /// In ru, this message translates to:
  /// **'ИИ-перевод'**
  String get patentDetailAiTranslationBadge;

  /// No description provided for @patentDetailAiNotConfigured.
  ///
  /// In ru, this message translates to:
  /// **'Чтобы использовать ИИ-перевод, укажите ссылку провайдера и API-ключ в разделе «Настройки → ИИ → Свой API-ключ».'**
  String get patentDetailAiNotConfigured;

  /// No description provided for @patentDetailOpenSettingsAction.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get patentDetailOpenSettingsAction;

  /// No description provided for @patentDetailTranslatingBlock.
  ///
  /// In ru, this message translates to:
  /// **'Перевод...'**
  String get patentDetailTranslatingBlock;

  /// No description provided for @patentDetailTranslationError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка перевода: {message}'**
  String patentDetailTranslationError(String message);

  /// No description provided for @patentDetailLoadingDetails.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка полных сведений патента...'**
  String get patentDetailLoadingDetails;

  /// No description provided for @patentDetailMetaNumber.
  ///
  /// In ru, this message translates to:
  /// **'Номер публикации'**
  String get patentDetailMetaNumber;

  /// No description provided for @patentDetailMetaCountry.
  ///
  /// In ru, this message translates to:
  /// **'Страна / ведомство'**
  String get patentDetailMetaCountry;

  /// No description provided for @patentDetailMetaKind.
  ///
  /// In ru, this message translates to:
  /// **'Код вида'**
  String get patentDetailMetaKind;

  /// No description provided for @patentDetailMetaFilingDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата подачи'**
  String get patentDetailMetaFilingDate;

  /// No description provided for @patentDetailMetaPubDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата публикации'**
  String get patentDetailMetaPubDate;

  /// No description provided for @patentDetailMetaPriorityDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата приоритета'**
  String get patentDetailMetaPriorityDate;

  /// No description provided for @patentDetailMetaApplicants.
  ///
  /// In ru, this message translates to:
  /// **'Заявители'**
  String get patentDetailMetaApplicants;

  /// No description provided for @patentDetailMetaInventors.
  ///
  /// In ru, this message translates to:
  /// **'Авторы'**
  String get patentDetailMetaInventors;

  /// No description provided for @patentDetailMetaClassification.
  ///
  /// In ru, this message translates to:
  /// **'МПК / CPC'**
  String get patentDetailMetaClassification;

  /// No description provided for @patentDetailMetaFamilyId.
  ///
  /// In ru, this message translates to:
  /// **'ID семейства'**
  String get patentDetailMetaFamilyId;

  /// No description provided for @patentDetailMetaCitations.
  ///
  /// In ru, this message translates to:
  /// **'Цитирования'**
  String get patentDetailMetaCitations;

  /// No description provided for @patentDetailSectionAbstract.
  ///
  /// In ru, this message translates to:
  /// **'Реферат'**
  String get patentDetailSectionAbstract;

  /// No description provided for @patentDetailSectionClaims.
  ///
  /// In ru, this message translates to:
  /// **'Формула изобретения'**
  String get patentDetailSectionClaims;

  /// No description provided for @patentDetailSectionDescription.
  ///
  /// In ru, this message translates to:
  /// **'Описание'**
  String get patentDetailSectionDescription;

  /// No description provided for @patentDetailSectionGallery.
  ///
  /// In ru, this message translates to:
  /// **'Чертежи и рисунки'**
  String get patentDetailSectionGallery;

  /// No description provided for @patentDetailNoClaims.
  ///
  /// In ru, this message translates to:
  /// **'Формула изобретения отсутствует.'**
  String get patentDetailNoClaims;

  /// No description provided for @patentDetailNoDescription.
  ///
  /// In ru, this message translates to:
  /// **'Описание отсутствует.'**
  String get patentDetailNoDescription;

  /// No description provided for @patentDetailNoImages.
  ///
  /// In ru, this message translates to:
  /// **'Чертежи отсутствуют.'**
  String get patentDetailNoImages;

  /// No description provided for @patentDetailGalleryCloseTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть просмотр (Esc)'**
  String get patentDetailGalleryCloseTooltip;

  /// No description provided for @patentDetailGalleryPrevTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий чертёж'**
  String get patentDetailGalleryPrevTooltip;

  /// No description provided for @patentDetailGalleryNextTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Следующий чертёж'**
  String get patentDetailGalleryNextTooltip;

  /// No description provided for @patentDetailGalleryPageIndicator.
  ///
  /// In ru, this message translates to:
  /// **'Чертёж {index} из {total}'**
  String patentDetailGalleryPageIndicator(int index, int total);

  /// No description provided for @homeSearchHintByNumber.
  ///
  /// In ru, this message translates to:
  /// **'Введите номер патента (напр. EP3910531A1, US11625641B2, RU2798412C1)...'**
  String get homeSearchHintByNumber;

  /// No description provided for @homeSearchHintCopyright.
  ///
  /// In ru, this message translates to:
  /// **'Поиск статей, книг, программ ЭВМ и баз данных (DOI, ISBN, рег. номер)...'**
  String get homeSearchHintCopyright;

  /// No description provided for @advancedSearchTitle.
  ///
  /// In ru, this message translates to:
  /// **'Параметры расширенного поиска'**
  String get advancedSearchTitle;

  /// No description provided for @advancedSearchApplicantLabel.
  ///
  /// In ru, this message translates to:
  /// **'Заявитель'**
  String get advancedSearchApplicantLabel;

  /// No description provided for @advancedSearchApplicantHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. ООО «Технологии», Bosch'**
  String get advancedSearchApplicantHint;

  /// No description provided for @advancedSearchInventorLabel.
  ///
  /// In ru, this message translates to:
  /// **'Автор / изобретатель'**
  String get advancedSearchInventorLabel;

  /// No description provided for @advancedSearchInventorHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. Иванов, Smith'**
  String get advancedSearchInventorHint;

  /// No description provided for @advancedSearchIpcLabel.
  ///
  /// In ru, this message translates to:
  /// **'Коды МПК / CPC'**
  String get advancedSearchIpcLabel;

  /// No description provided for @advancedSearchIpcHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. G06N 3/08, H01M'**
  String get advancedSearchIpcHint;

  /// No description provided for @advancedSearchCountriesLabel.
  ///
  /// In ru, this message translates to:
  /// **'Страны / ведомства'**
  String get advancedSearchCountriesLabel;

  /// No description provided for @advancedSearchYearFromLabel.
  ///
  /// In ru, this message translates to:
  /// **'Год с'**
  String get advancedSearchYearFromLabel;

  /// No description provided for @advancedSearchYearToLabel.
  ///
  /// In ru, this message translates to:
  /// **'Год по'**
  String get advancedSearchYearToLabel;

  /// No description provided for @advancedSearchStatusLabel.
  ///
  /// In ru, this message translates to:
  /// **'Правовой статус'**
  String get advancedSearchStatusLabel;

  /// No description provided for @advancedSearchStatusAny.
  ///
  /// In ru, this message translates to:
  /// **'Любой статус'**
  String get advancedSearchStatusAny;

  /// No description provided for @advancedSearchFieldsLabel.
  ///
  /// In ru, this message translates to:
  /// **'Область поиска'**
  String get advancedSearchFieldsLabel;

  /// No description provided for @advancedSearchFieldTitle.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get advancedSearchFieldTitle;

  /// No description provided for @advancedSearchFieldAbstract.
  ///
  /// In ru, this message translates to:
  /// **'Реферат'**
  String get advancedSearchFieldAbstract;

  /// No description provided for @advancedSearchFieldClaims.
  ///
  /// In ru, this message translates to:
  /// **'Формула'**
  String get advancedSearchFieldClaims;

  /// No description provided for @advancedSearchApplyButton.
  ///
  /// In ru, this message translates to:
  /// **'Найти с фильтрами'**
  String get advancedSearchApplyButton;

  /// No description provided for @advancedSearchResetButton.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get advancedSearchResetButton;

  /// No description provided for @advancedSearchEditFiltersButton.
  ///
  /// In ru, this message translates to:
  /// **'Изменить фильтры'**
  String get advancedSearchEditFiltersButton;

  /// No description provided for @advancedSearchSummaryDefault.
  ///
  /// In ru, this message translates to:
  /// **'Расширенный фильтр'**
  String get advancedSearchSummaryDefault;

  /// No description provided for @patentabilityTitle.
  ///
  /// In ru, this message translates to:
  /// **'Предварительная оценка патентоспособности'**
  String get patentabilityTitle;

  /// No description provided for @patentabilitySubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Опишите техническое решение для выделения существенных признаков, поиска аналогов и формирования отчёта.'**
  String get patentabilitySubtitle;

  /// No description provided for @patentabilityIdeaLabel.
  ///
  /// In ru, this message translates to:
  /// **'Описание технического решения'**
  String get patentabilityIdeaLabel;

  /// No description provided for @patentabilityIdeaHint.
  ///
  /// In ru, this message translates to:
  /// **'Опишите решаемую задачу, основные узлы и отличительные признаки изобретения...'**
  String get patentabilityIdeaHint;

  /// No description provided for @patentabilityAnalyzeButton.
  ///
  /// In ru, this message translates to:
  /// **'Анализировать'**
  String get patentabilityAnalyzeButton;

  /// No description provided for @patentabilityAnalyzingLabel.
  ///
  /// In ru, this message translates to:
  /// **'Анализ уровня техники...'**
  String get patentabilityAnalyzingLabel;

  /// No description provided for @patentabilityErrorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка анализа'**
  String get patentabilityErrorTitle;

  /// No description provided for @patentabilityRiskLow.
  ///
  /// In ru, this message translates to:
  /// **'Низкий риск'**
  String get patentabilityRiskLow;

  /// No description provided for @patentabilityRiskMedium.
  ///
  /// In ru, this message translates to:
  /// **'Средний риск'**
  String get patentabilityRiskMedium;

  /// No description provided for @patentabilityRiskHigh.
  ///
  /// In ru, this message translates to:
  /// **'Высокий риск'**
  String get patentabilityRiskHigh;

  /// No description provided for @patentabilityOverlapScore.
  ///
  /// In ru, this message translates to:
  /// **'{score}% совпадение'**
  String patentabilityOverlapScore(String score);

  /// No description provided for @patentabilityFeatureCounts.
  ///
  /// In ru, this message translates to:
  /// **'Совпадает признаков: {covered} из {total} · Новых: {novel}'**
  String patentabilityFeatureCounts(int covered, int total, int novel);

  /// No description provided for @patentabilityDisclaimerHeading.
  ///
  /// In ru, this message translates to:
  /// **'Правовое уведомление'**
  String get patentabilityDisclaimerHeading;

  /// No description provided for @patentabilitySectionFeatures.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение признаков'**
  String get patentabilitySectionFeatures;

  /// No description provided for @patentabilityColFeature.
  ///
  /// In ru, this message translates to:
  /// **'Выделенный признак'**
  String get patentabilityColFeature;

  /// No description provided for @patentabilityColStatus.
  ///
  /// In ru, this message translates to:
  /// **'Статус'**
  String get patentabilityColStatus;

  /// No description provided for @patentabilityColConfidence.
  ///
  /// In ru, this message translates to:
  /// **'Уверенность'**
  String get patentabilityColConfidence;

  /// No description provided for @patentabilityColMatchedFields.
  ///
  /// In ru, this message translates to:
  /// **'Поля'**
  String get patentabilityColMatchedFields;

  /// No description provided for @patentabilityColMatchingPatents.
  ///
  /// In ru, this message translates to:
  /// **'Совпавшие патенты'**
  String get patentabilityColMatchingPatents;

  /// No description provided for @patentabilityStatusCovered.
  ///
  /// In ru, this message translates to:
  /// **'Известен'**
  String get patentabilityStatusCovered;

  /// No description provided for @patentabilityStatusNovel.
  ///
  /// In ru, this message translates to:
  /// **'Новый'**
  String get patentabilityStatusNovel;

  /// No description provided for @patentabilityNoFeatures.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось выделить технические признаки из описания.'**
  String get patentabilityNoFeatures;

  /// No description provided for @patentabilitySectionPriorArt.
  ///
  /// In ru, this message translates to:
  /// **'Ближайшие аналоги (уровень техники)'**
  String get patentabilitySectionPriorArt;

  /// No description provided for @patentabilityNoPriorArt.
  ///
  /// In ru, this message translates to:
  /// **'Подходящие аналоги среди патентов не найдены.'**
  String get patentabilityNoPriorArt;

  /// No description provided for @patentabilitySectionRecommendations.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации'**
  String get patentabilitySectionRecommendations;

  /// No description provided for @patentabilityExportPdfButton.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт в PDF'**
  String get patentabilityExportPdfButton;

  /// No description provided for @patentabilityExportPdfDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить отчёт о патентоспособности (PDF)'**
  String get patentabilityExportPdfDialogTitle;

  /// No description provided for @patentabilityExportPdfSaved.
  ///
  /// In ru, this message translates to:
  /// **'Отчёт сохранён: {path}'**
  String patentabilityExportPdfSaved(String path);

  /// No description provided for @patentabilityExportPdfError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка экспорта PDF: {message}'**
  String patentabilityExportPdfError(String message);

  /// No description provided for @copyrightResultsHeading.
  ///
  /// In ru, this message translates to:
  /// **'Результаты по авторскому праву и публикациям'**
  String get copyrightResultsHeading;

  /// No description provided for @copyrightEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Произведения не найдены'**
  String get copyrightEmptyTitle;

  /// No description provided for @copyrightEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'По запросу «{query}» не найдено публикаций, книг, программ ЭВМ или баз данных.'**
  String copyrightEmptyDescription(String query);

  /// No description provided for @copyrightTypeArticle.
  ///
  /// In ru, this message translates to:
  /// **'Статья'**
  String get copyrightTypeArticle;

  /// No description provided for @copyrightTypeBook.
  ///
  /// In ru, this message translates to:
  /// **'Книга'**
  String get copyrightTypeBook;

  /// No description provided for @copyrightTypeSoftware.
  ///
  /// In ru, this message translates to:
  /// **'Программа ЭВМ'**
  String get copyrightTypeSoftware;

  /// No description provided for @copyrightTypeDatabase.
  ///
  /// In ru, this message translates to:
  /// **'База данных'**
  String get copyrightTypeDatabase;

  /// No description provided for @copyrightTypeCreativeWork.
  ///
  /// In ru, this message translates to:
  /// **'Произведение'**
  String get copyrightTypeCreativeWork;

  /// No description provided for @copyrightTypeUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Объект'**
  String get copyrightTypeUnknown;

  /// No description provided for @copyrightOpenUrlButton.
  ///
  /// In ru, this message translates to:
  /// **'Открыть URL'**
  String get copyrightOpenUrlButton;

  /// No description provided for @copyrightOpenUrlFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть ссылку'**
  String get copyrightOpenUrlFailed;

  /// No description provided for @copyrightNoAbstract.
  ///
  /// In ru, this message translates to:
  /// **'Описание отсутствует.'**
  String get copyrightNoAbstract;

  /// No description provided for @copyrightRegNumberPrefix.
  ///
  /// In ru, this message translates to:
  /// **'Рег. № {number}'**
  String copyrightRegNumberPrefix(String number);

  /// No description provided for @homeOpenLibraryButton.
  ///
  /// In ru, this message translates to:
  /// **'Библиотека'**
  String get homeOpenLibraryButton;

  /// No description provided for @homeSaveSearchButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить поиск'**
  String get homeSaveSearchButton;

  /// No description provided for @saveSearchDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить поисковый запрос'**
  String get saveSearchDialogTitle;

  /// No description provided for @saveSearchNameLabel.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get saveSearchNameLabel;

  /// No description provided for @saveSearchNameHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. Твердотельные аккумуляторы'**
  String get saveSearchNameHint;

  /// No description provided for @saveSearchConfirmButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get saveSearchConfirmButton;

  /// No description provided for @saveSearchCancelButton.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get saveSearchCancelButton;

  /// No description provided for @saveSearchSavedMessage.
  ///
  /// In ru, this message translates to:
  /// **'Поиск «{name}» сохранён'**
  String saveSearchSavedMessage(String name);

  /// No description provided for @libraryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Библиотека'**
  String get libraryTitle;

  /// No description provided for @libraryBackToHome.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get libraryBackToHome;

  /// No description provided for @libraryTabFavorites.
  ///
  /// In ru, this message translates to:
  /// **'Избранное'**
  String get libraryTabFavorites;

  /// No description provided for @libraryTabCollections.
  ///
  /// In ru, this message translates to:
  /// **'Коллекции'**
  String get libraryTabCollections;

  /// No description provided for @libraryTabSavedSearches.
  ///
  /// In ru, this message translates to:
  /// **'Сохранённые поиски'**
  String get libraryTabSavedSearches;

  /// No description provided for @libraryFilterAllCollections.
  ///
  /// In ru, this message translates to:
  /// **'Все коллекции'**
  String get libraryFilterAllCollections;

  /// No description provided for @libraryFilterUnassigned.
  ///
  /// In ru, this message translates to:
  /// **'Без коллекции'**
  String get libraryFilterUnassigned;

  /// No description provided for @libraryMoveToCollectionLabel.
  ///
  /// In ru, this message translates to:
  /// **'Коллекция'**
  String get libraryMoveToCollectionLabel;

  /// No description provided for @libraryOpenPatentButton.
  ///
  /// In ru, this message translates to:
  /// **'Открыть'**
  String get libraryOpenPatentButton;

  /// No description provided for @libraryRemoveFavoriteTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить из избранного'**
  String get libraryRemoveFavoriteTooltip;

  /// No description provided for @libraryFavoritesEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'В избранном пока пусто'**
  String get libraryFavoritesEmptyTitle;

  /// No description provided for @libraryFavoritesEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'Добавляйте патенты в закладки на экране поиска или в карточке патента.'**
  String get libraryFavoritesEmptyDescription;

  /// No description provided for @libraryFavoritesFilteredEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'В этой коллекции пока нет патентов'**
  String get libraryFavoritesFilteredEmptyTitle;

  /// No description provided for @libraryFavoritesFilteredEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'Переместите избранный патент в эту коллекцию или выберите другой фильтр.'**
  String get libraryFavoritesFilteredEmptyDescription;

  /// No description provided for @libraryCreateCollectionButton.
  ///
  /// In ru, this message translates to:
  /// **'Новая коллекция'**
  String get libraryCreateCollectionButton;

  /// No description provided for @libraryCreateCollectionDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Создать коллекцию'**
  String get libraryCreateCollectionDialogTitle;

  /// No description provided for @libraryCollectionNameLabel.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get libraryCollectionNameLabel;

  /// No description provided for @libraryCollectionNameHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. Отслеживание аналогов'**
  String get libraryCollectionNameHint;

  /// No description provided for @libraryCollectionDescriptionLabel.
  ///
  /// In ru, this message translates to:
  /// **'Описание (необязательно)'**
  String get libraryCollectionDescriptionLabel;

  /// No description provided for @libraryCollectionDescriptionHint.
  ///
  /// In ru, this message translates to:
  /// **'Пояснение к составу коллекции'**
  String get libraryCollectionDescriptionHint;

  /// No description provided for @libraryCollectionColorLabel.
  ///
  /// In ru, this message translates to:
  /// **'Цвет'**
  String get libraryCollectionColorLabel;

  /// No description provided for @libraryCollectionCreateConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Создать'**
  String get libraryCollectionCreateConfirm;

  /// No description provided for @libraryCollectionDeleteTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить коллекцию'**
  String get libraryCollectionDeleteTooltip;

  /// No description provided for @libraryCollectionItemCount.
  ///
  /// In ru, this message translates to:
  /// **'Патентов: {count}'**
  String libraryCollectionItemCount(int count);

  /// No description provided for @libraryCollectionsEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Коллекций пока нет'**
  String get libraryCollectionsEmptyTitle;

  /// No description provided for @libraryCollectionsEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'Создавайте коллекции, чтобы группировать избранные патенты по проектам и темам.'**
  String get libraryCollectionsEmptyDescription;

  /// No description provided for @librarySavedSearchRunButton.
  ///
  /// In ru, this message translates to:
  /// **'Запустить'**
  String get librarySavedSearchRunButton;

  /// No description provided for @librarySavedSearchDeleteTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить сохранённый поиск'**
  String get librarySavedSearchDeleteTooltip;

  /// No description provided for @librarySavedSearchLastRun.
  ///
  /// In ru, this message translates to:
  /// **'Последний запуск: {date}'**
  String librarySavedSearchLastRun(String date);

  /// No description provided for @librarySavedSearchesEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нет сохранённых поисков'**
  String get librarySavedSearchesEmptyTitle;

  /// No description provided for @librarySavedSearchesEmptyDescription.
  ///
  /// In ru, this message translates to:
  /// **'Выполните поиск на главном экране и нажмите «Сохранить поиск» для быстрого повторного запуска.'**
  String get librarySavedSearchesEmptyDescription;

  /// No description provided for @patentDetailSectionNotes.
  ///
  /// In ru, this message translates to:
  /// **'Личные заметки'**
  String get patentDetailSectionNotes;

  /// No description provided for @patentDetailNoteAddHint.
  ///
  /// In ru, this message translates to:
  /// **'Добавьте личную заметку по этому патенту...'**
  String get patentDetailNoteAddHint;

  /// No description provided for @patentDetailNoteAddButton.
  ///
  /// In ru, this message translates to:
  /// **'Добавить заметку'**
  String get patentDetailNoteAddButton;

  /// No description provided for @patentDetailNoteEditTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Редактировать заметку'**
  String get patentDetailNoteEditTooltip;

  /// No description provided for @patentDetailNoteDeleteTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить заметку'**
  String get patentDetailNoteDeleteTooltip;

  /// No description provided for @patentDetailNoteSaveButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get patentDetailNoteSaveButton;

  /// No description provided for @patentDetailNoteCancelButton.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get patentDetailNoteCancelButton;

  /// No description provided for @patentDetailNoNotes.
  ///
  /// In ru, this message translates to:
  /// **'Личных заметок пока нет. Добавьте первую выше.'**
  String get patentDetailNoNotes;

  /// No description provided for @patentDetailNoteUpdated.
  ///
  /// In ru, this message translates to:
  /// **'Обновлено {date}'**
  String patentDetailNoteUpdated(String date);

  /// No description provided for @transferTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перенос данных (.patdata)'**
  String get transferTitle;

  /// No description provided for @transferBackButton.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get transferBackButton;

  /// No description provided for @transferTabExport.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт'**
  String get transferTabExport;

  /// No description provided for @transferTabImport.
  ///
  /// In ru, this message translates to:
  /// **'Импорт'**
  String get transferTabImport;

  /// No description provided for @transferExportSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Создайте зашифрованный архив .patdata для резервной копии или переноса на другое устройство.'**
  String get transferExportSubtitle;

  /// No description provided for @transferExportCategoriesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Категории данных для экспорта'**
  String get transferExportCategoriesTitle;

  /// No description provided for @transferCategoryHistory.
  ///
  /// In ru, this message translates to:
  /// **'История поиска'**
  String get transferCategoryHistory;

  /// No description provided for @transferCategoryFavorites.
  ///
  /// In ru, this message translates to:
  /// **'Избранное'**
  String get transferCategoryFavorites;

  /// No description provided for @transferCategoryCollections.
  ///
  /// In ru, this message translates to:
  /// **'Коллекции'**
  String get transferCategoryCollections;

  /// No description provided for @transferCategoryNotes.
  ///
  /// In ru, this message translates to:
  /// **'Личные заметки'**
  String get transferCategoryNotes;

  /// No description provided for @transferCategorySavedSearches.
  ///
  /// In ru, this message translates to:
  /// **'Сохранённые поиски'**
  String get transferCategorySavedSearches;

  /// No description provided for @transferCategorySettings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки (без секретов)'**
  String get transferCategorySettings;

  /// No description provided for @transferCategoryTranslationCache.
  ///
  /// In ru, this message translates to:
  /// **'Кэш переводов'**
  String get transferCategoryTranslationCache;

  /// No description provided for @transferExportPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Пароль архива'**
  String get transferExportPasswordLabel;

  /// No description provided for @transferExportPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Введите надёжный пароль шифрования'**
  String get transferExportPasswordHint;

  /// No description provided for @transferExportConfirmPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждение пароля'**
  String get transferExportConfirmPasswordLabel;

  /// No description provided for @transferExportConfirmPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Повторите пароль'**
  String get transferExportConfirmPasswordHint;

  /// No description provided for @transferExportPathLabel.
  ///
  /// In ru, this message translates to:
  /// **'Путь к файлу .patdata'**
  String get transferExportPathLabel;

  /// No description provided for @transferExportPathHint.
  ///
  /// In ru, this message translates to:
  /// **'Укажите полный путь с расширением .patdata'**
  String get transferExportPathHint;

  /// No description provided for @transferExportAction.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировать .patdata'**
  String get transferExportAction;

  /// No description provided for @transferExportSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Зашифрованный архив сохранён ({bytes} байт): {path}'**
  String transferExportSuccess(int bytes, String path);

  /// No description provided for @transferImportSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Расшифруйте архив .patdata и объедините записи с локальной базой SQLite.'**
  String get transferImportSubtitle;

  /// No description provided for @transferImportPathLabel.
  ///
  /// In ru, this message translates to:
  /// **'Путь к файлу .patdata'**
  String get transferImportPathLabel;

  /// No description provided for @transferImportPathHint.
  ///
  /// In ru, this message translates to:
  /// **'Укажите путь к существующему файлу .patdata'**
  String get transferImportPathHint;

  /// No description provided for @transferImportPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Пароль архива'**
  String get transferImportPasswordLabel;

  /// No description provided for @transferImportPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Введите пароль, указанный при экспорте'**
  String get transferImportPasswordHint;

  /// No description provided for @transferImportStrategyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Стратегия разрешения конфликтов'**
  String get transferImportStrategyTitle;

  /// No description provided for @transferStrategyLastWriteWins.
  ///
  /// In ru, this message translates to:
  /// **'Последняя запись (LWW)'**
  String get transferStrategyLastWriteWins;

  /// No description provided for @transferStrategyPreferIncoming.
  ///
  /// In ru, this message translates to:
  /// **'Приоритет архива'**
  String get transferStrategyPreferIncoming;

  /// No description provided for @transferStrategyPreferLocal.
  ///
  /// In ru, this message translates to:
  /// **'Приоритет локальных'**
  String get transferStrategyPreferLocal;

  /// No description provided for @transferImportAction.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать .patdata'**
  String get transferImportAction;

  /// No description provided for @transferImportSummaryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Импорт завершён'**
  String get transferImportSummaryTitle;

  /// No description provided for @transferImportSummaryTotals.
  ///
  /// In ru, this message translates to:
  /// **'Добавлено: {imported} · Обновлено: {updated} · Пропущено: {skipped} · Конфликтов: {conflicts}'**
  String transferImportSummaryTotals(
      int imported, int updated, int skipped, int conflicts);

  /// No description provided for @transferErrorNoCategory.
  ///
  /// In ru, this message translates to:
  /// **'Выберите хотя бы одну категорию данных для экспорта.'**
  String get transferErrorNoCategory;

  /// No description provided for @transferErrorEmptyPassword.
  ///
  /// In ru, this message translates to:
  /// **'Пароль не может быть пустым.'**
  String get transferErrorEmptyPassword;

  /// No description provided for @transferErrorPasswordMismatch.
  ///
  /// In ru, this message translates to:
  /// **'Пароли не совпадают.'**
  String get transferErrorPasswordMismatch;

  /// No description provided for @transferErrorEmptyPath.
  ///
  /// In ru, this message translates to:
  /// **'Укажите путь к файлу.'**
  String get transferErrorEmptyPath;

  /// No description provided for @transferErrorFileNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Файл не найден: {path}'**
  String transferErrorFileNotFound(String path);

  /// No description provided for @transferErrorInvalidPassword.
  ///
  /// In ru, this message translates to:
  /// **'Неверный пароль или повреждённый архив. Расшифровка не удалась.'**
  String get transferErrorInvalidPassword;

  /// No description provided for @transferErrorCorrupted.
  ///
  /// In ru, this message translates to:
  /// **'Архив повреждён или не поддерживается: {message}'**
  String transferErrorCorrupted(String message);

  /// No description provided for @transferErrorGeneric.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка переноса: {message}'**
  String transferErrorGeneric(String message);

  /// No description provided for @errorBoundaryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Произошла ошибка интерфейса'**
  String get errorBoundaryTitle;

  /// No description provided for @errorBoundarySubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Возникла непредвиденная ошибка отображения. Вы можете скопировать диагностические сведения или вернуться на главный экран.'**
  String get errorBoundarySubtitle;

  /// No description provided for @errorBoundaryCopyDetails.
  ///
  /// In ru, this message translates to:
  /// **'Копировать детали'**
  String get errorBoundaryCopyDetails;

  /// No description provided for @errorBoundaryCopied.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано'**
  String get errorBoundaryCopied;

  /// No description provided for @errorBoundaryBackToHome.
  ///
  /// In ru, this message translates to:
  /// **'На главную'**
  String get errorBoundaryBackToHome;

  /// No description provided for @settingsUpdatesCheckFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось проверить обновления: {message}'**
  String settingsUpdatesCheckFailed(String message);

  /// No description provided for @settingsUpdatesAvailableTitle.
  ///
  /// In ru, this message translates to:
  /// **'Доступно обновление: v{version}'**
  String settingsUpdatesAvailableTitle(String version);

  /// No description provided for @settingsUpdatesReleaseDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата выпуска: {date}'**
  String settingsUpdatesReleaseDate(String date);

  /// No description provided for @settingsUpdatesMandatoryBadge.
  ///
  /// In ru, this message translates to:
  /// **'Обязательное'**
  String get settingsUpdatesMandatoryBadge;

  /// No description provided for @settingsUpdatesChangelogLabel.
  ///
  /// In ru, this message translates to:
  /// **'Что нового'**
  String get settingsUpdatesChangelogLabel;

  /// No description provided for @settingsUpdatesDownloadButton.
  ///
  /// In ru, this message translates to:
  /// **'Скачать и проверить ({size})'**
  String settingsUpdatesDownloadButton(String size);

  /// No description provided for @settingsUpdatesDownloading.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка обновления ({percent}%)...'**
  String settingsUpdatesDownloading(int percent);

  /// No description provided for @settingsUpdatesVerifying.
  ///
  /// In ru, this message translates to:
  /// **'Проверка контрольной суммы SHA-256...'**
  String get settingsUpdatesVerifying;

  /// No description provided for @settingsUpdatesCancelButton.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get settingsUpdatesCancelButton;

  /// No description provided for @settingsUpdatesCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка обновления отменена.'**
  String get settingsUpdatesCancelled;

  /// No description provided for @settingsUpdatesDownloadError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка загрузки обновления: {message}'**
  String settingsUpdatesDownloadError(String message);

  /// No description provided for @settingsUpdatesReadyToInstall.
  ///
  /// In ru, this message translates to:
  /// **'Обновление v{version} проверено (SHA-256) и готово к установке.'**
  String settingsUpdatesReadyToInstall(String version);

  /// No description provided for @settingsUpdatesLaunchInstallerButton.
  ///
  /// In ru, this message translates to:
  /// **'Запустить установщик'**
  String get settingsUpdatesLaunchInstallerButton;

  /// No description provided for @settingsUpdatesInstallerLaunched.
  ///
  /// In ru, this message translates to:
  /// **'Установщик запущен.'**
  String get settingsUpdatesInstallerLaunched;

  /// No description provided for @settingsUpdatesLaunchError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось автоматически запустить установщик.'**
  String get settingsUpdatesLaunchError;

  /// No description provided for @settingsPrivacyPolicyButton.
  ///
  /// In ru, this message translates to:
  /// **'Политика конфиденциальности'**
  String get settingsPrivacyPolicyButton;

  /// No description provided for @settingsPrivacyPolicyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Политика конфиденциальности'**
  String get settingsPrivacyPolicyTitle;

  /// No description provided for @settingsPrivacyPolicyBody.
  ///
  /// In ru, this message translates to:
  /// **'1. Принцип Local-First и хранение данных:\nPatent Search Desktop хранит профиль, историю поиска, избранное, коллекции, личные заметки, сохранённые поиски, кэш переводов и кэш патентов исключительно на вашем локальном устройстве (<appSupportDir>/patent_search_encrypted.sqlite). Разработчик не ведёт централизованных серверов хранения ваших данных.\n\n2. Шифрование и защита ключей:\nЛокальная база SQLite (drift) шифруется с помощью SQLite3MultipleCiphers (sqlite3mc). 256-битный ключ генерируется локально и хранится в системном хранилище Windows Credential Manager (запись PatentSearch.DbEncryptionKey). Ключ никогда не записывается в открытом виде в конфиги и не передаётся по сети.\n\n3. Нулевая телеметрия и локальные журналы:\nПриложение не собирает и не отправляет телеметрию, аналитику использования, отчёты о сбоях, cookie или рекламные идентификаторы. Журналы диагностики (RotatingFileLogger) сохраняются строго локально в <appSupportDir>/logs/patent_search.log (ротация по 5 МБ, до 3 архивов).\n\n4. Внешние сетевые запросы:\nСетевые обращения выполняются только по инициативе пользователя и направляются напрямую в соответствующий сервис:\n• Подключённые патентные и научные реестры (до 25 источников: Google Patents, Роспатент/ФИПС, OpenAlex, CrossRef, arXiv, Zenodo, EPO OPS, USPTO, PubMed, HAL, DataCite, CiNii и др.) — получают текст запроса и ваши опциональные API-ключи.\n• Встроенный переводчик запросов (публичные сервисы перевода с резервом MyMemory) — переводит поисковые запросы на языки зарубежных реестров без передачи учётных данных и API-ключей.\n• Опциональный ИИ-поиск (режим «Свой API-ключ») — при активации отправляет запрос и фрагменты кандидатов напрямую в указанный API.\n• Пользовательские сайты поиска — запросы идут только на добавленные вами URL.\n• Опциональная загрузка офлайн-пакетов перевода и проверка обновлений (с проверкой SHA-256).\n\n5. Права пользователя, экспорт и удаление (152-ФЗ РФ / GDPR):\n• Экспорт: создание зашифрованной резервной копии .patdata (AES-GCM) в разделе переноса данных; все API-ключи и токены принудительно исключаются из архива.\n• Очистка в приложении: удаление истории поиска и кэша в разделе «Настройки → Данные и кэш».\n• Полное удаление: удалите каталог <appSupportDir> (база данных, языковые пакеты, логи) и запись PatentSearch.DbEncryptionKey из «Диспетчера учётных данных Windows».\n\n6. Возрастные ограничения и обновления политики:\nПрограмма предназначена для исследователей, инженеров и специалистов по интеллектуальной собственности. Изменения политики публикуются вместе с новыми версиями приложения.\n\nДата обновления: 21.12.2026.'**
  String get settingsPrivacyPolicyBody;

  /// No description provided for @settingsLegalDisclaimerButton.
  ///
  /// In ru, this message translates to:
  /// **'Правовое уведомление'**
  String get settingsLegalDisclaimerButton;

  /// No description provided for @settingsLegalDisclaimerDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Правовое уведомление'**
  String get settingsLegalDisclaimerDialogTitle;

  /// No description provided for @settingsLegalDisclaimerDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'1. Только информационная цель: Patent Search предоставляет инструменты поиска, машинного перевода и предварительной оценки патентоспособности исключительно в справочных и исследовательских целях.\n\n2. Не является юридической консультацией: Результаты поиска, показатели релевантности, процент совпадения признаков и оценки рисков не являются юридическим заключением, официальной экспертизой патентоспособности или исследованием патентной чистоты (FTO).\n\n3. Точность и проверка: Офлайн-перевод и автоматическая классификация могут содержать неточности. Обязательно сверяйте библиографические данные, формулу изобретения и правовой статус в официальных реестрах и консультируйтесь с патентным поверенным перед принятием юридически значимых решений.'**
  String get settingsLegalDisclaimerDialogBody;

  /// No description provided for @settingsDialogClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get settingsDialogClose;

  /// No description provided for @settingsSourceRospatentApi.
  ///
  /// In ru, this message translates to:
  /// **'Роспатент / ФИПС (Онлайн)'**
  String get settingsSourceRospatentApi;

  /// No description provided for @settingsSourceRospatentApiDescription.
  ///
  /// In ru, this message translates to:
  /// **'Онлайн-поиск по российским и евразийским патентам (работает в РФ без API-ключа и VPN).'**
  String get settingsSourceRospatentApiDescription;

  /// No description provided for @homeHistoryCurrentSession.
  ///
  /// In ru, this message translates to:
  /// **'Текущая сессия'**
  String get homeHistoryCurrentSession;

  /// No description provided for @homeHistorySessionQueryCount.
  ///
  /// In ru, this message translates to:
  /// **'Запросов: {count}'**
  String homeHistorySessionQueryCount(int count);

  /// No description provided for @resultsFiltersButton.
  ///
  /// In ru, this message translates to:
  /// **'Фильтры'**
  String get resultsFiltersButton;

  /// No description provided for @settingsLanguagePacksVpnHint.
  ///
  /// In ru, this message translates to:
  /// **'Если загрузка языковых пакетов не начинается или завершается ошибкой, попробуйте включить VPN.'**
  String get settingsLanguagePacksVpnHint;

  /// No description provided for @homeHistoryDeleteSessionTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить сессию'**
  String get homeHistoryDeleteSessionTooltip;

  /// No description provided for @settingsCustomSitesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Пользовательские сайты поиска'**
  String get settingsCustomSitesTitle;

  /// No description provided for @settingsCustomSitesDescription.
  ///
  /// In ru, this message translates to:
  /// **'Добавьте внешние URL для поиска патентов или публикаций (например, https://example.com/search?q=).'**
  String get settingsCustomSitesDescription;

  /// No description provided for @settingsCustomSitesEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Пользовательские сайты поиска ещё не добавлены.'**
  String get settingsCustomSitesEmpty;

  /// No description provided for @settingsCustomSitesAddButton.
  ///
  /// In ru, this message translates to:
  /// **'Добавить сайт'**
  String get settingsCustomSitesAddButton;

  /// No description provided for @settingsCustomSitesRemoveTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить сайт'**
  String get settingsCustomSitesRemoveTooltip;

  /// No description provided for @settingsCustomSitesDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Добавить сайт поиска'**
  String get settingsCustomSitesDialogTitle;

  /// No description provided for @settingsCustomSitesNameLabel.
  ///
  /// In ru, this message translates to:
  /// **'Название сайта'**
  String get settingsCustomSitesNameLabel;

  /// No description provided for @settingsCustomSitesNameHint.
  ///
  /// In ru, this message translates to:
  /// **'Напр. Google Patents'**
  String get settingsCustomSitesNameHint;

  /// No description provided for @settingsCustomSitesUrlLabel.
  ///
  /// In ru, this message translates to:
  /// **'Шаблон URL поиска'**
  String get settingsCustomSitesUrlLabel;

  /// No description provided for @settingsCustomSitesUrlHint.
  ///
  /// In ru, this message translates to:
  /// **'https://example.com/search?q='**
  String get settingsCustomSitesUrlHint;

  /// No description provided for @settingsCustomSitesSaveButton.
  ///
  /// In ru, this message translates to:
  /// **'Добавить'**
  String get settingsCustomSitesSaveButton;

  /// No description provided for @settingsCustomSitesValidationName.
  ///
  /// In ru, this message translates to:
  /// **'Введите название сайта.'**
  String get settingsCustomSitesValidationName;

  /// No description provided for @settingsCustomSitesValidationUrl.
  ///
  /// In ru, this message translates to:
  /// **'Укажите корректный URL с http:// или https://.'**
  String get settingsCustomSitesValidationUrl;

  /// No description provided for @settingsAccountSignInTitle.
  ///
  /// In ru, this message translates to:
  /// **'Облачный вход'**
  String get settingsAccountSignInTitle;

  /// No description provided for @settingsAccountSignInDescription.
  ///
  /// In ru, this message translates to:
  /// **'Синхронизация библиотеки и настроек между устройствами появится в будущей версии.'**
  String get settingsAccountSignInDescription;

  /// No description provided for @copyrightStatusProtected.
  ///
  /// In ru, this message translates to:
  /// **'Подлежит авторскому праву'**
  String get copyrightStatusProtected;

  /// No description provided for @copyrightStatusPublicDomain.
  ///
  /// In ru, this message translates to:
  /// **'Народное достояние'**
  String get copyrightStatusPublicDomain;

  /// No description provided for @copyrightStatusOpenLicense.
  ///
  /// In ru, this message translates to:
  /// **'Открытая лицензия'**
  String get copyrightStatusOpenLicense;

  /// No description provided for @copyrightStatusNoneFound.
  ///
  /// In ru, this message translates to:
  /// **'Авторское право не обнаружено'**
  String get copyrightStatusNoneFound;

  /// No description provided for @copyrightStatusMixed.
  ///
  /// In ru, this message translates to:
  /// **'Смешанный статус'**
  String get copyrightStatusMixed;

  /// No description provided for @copyrightStatusSummaryCounts.
  ///
  /// In ru, this message translates to:
  /// **'Произведений: {total} · Охраняемых: {protected} · Открытая лицензия: {openLicense} · Народное достояние: {publicDomain}'**
  String copyrightStatusSummaryCounts(
      int total, int protected, int openLicense, int publicDomain);

  /// No description provided for @copyrightStatusDisclaimer.
  ///
  /// In ru, this message translates to:
  /// **'Предварительная автоматическая оценка статуса авторского права по метаданным лицензии и дате публикации. Не является юридической консультацией.'**
  String get copyrightStatusDisclaimer;

  /// No description provided for @settingsShowVpnHintsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Уведомления о VPN'**
  String get settingsShowVpnHintsTitle;

  /// No description provided for @settingsShowVpnHintsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Показывать подсказку о включении VPN при недоступности части источников (можно закрыть на крестик до следующего дня).'**
  String get settingsShowVpnHintsDescription;

  /// No description provided for @vpnBannerDismissTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Скрыть до завтра'**
  String get vpnBannerDismissTooltip;

  /// No description provided for @settingsApiKeysGuideButton.
  ///
  /// In ru, this message translates to:
  /// **'Как получить ключи?'**
  String get settingsApiKeysGuideButton;

  /// No description provided for @settingsApiKeysGuideTitle.
  ///
  /// In ru, this message translates to:
  /// **'Как получить API-ключи для реестров'**
  String get settingsApiKeysGuideTitle;

  /// No description provided for @settingsApiKeysGuideBody.
  ///
  /// In ru, this message translates to:
  /// **'Большинство встроенных источников работает без API-ключей. Ключи нужны только для официальных спецреестров и опционального ИИ-расширения:\n\n1. EPO OPS (Европейское патентное ведомство — Consumer Key и Secret):\n• Зарегистрируйтесь на developers.epo.org.\n• Перейдите в «My Apps» → «Add a new app» и подключите доступ к OPS.\n• Скопируйте Consumer Key и Consumer Secret в поля ниже.\n\n2. USPTO PatentsView:\n• Запросите бесплатный ключ на patentsview.org/apis/keyrequest.\n• Подтвердите email и вставьте полученный ключ.\n\n3. USPTO ODP (Open Data Portal):\n• Зарегистрируйтесь на data.uspto.gov (аккаунт MyUSPTO).\n• Создайте API-ключ в разделе настроек API личного кабинета.\n\n4. Роспатент / ФИПС API:\n• Зарегистрируйтесь на searchplatform.rospatent.gov.ru.\n• Скопируйте Bearer-токен доступа из личного кабинета.\n• Примечание: базовый поиск работает и без токена.\n\n5. Провайдер для ИИ-поиска (опционально):\n• В разделе «Настройки → ИИ → Свой API-ключ» укажите ссылку API любого совместимого провайдера (OpenAI-совместимый API, OpenRouter, DeepSeek, Anthropic или локальный Ollama/LM Studio), свой API-ключ и при желании название модели.\n\nВсе ключи хранятся строго локально и исключаются из экспорта .patdata.'**
  String get settingsApiKeysGuideBody;

  /// No description provided for @settingsTermsOfUseButton.
  ///
  /// In ru, this message translates to:
  /// **'Условия использования'**
  String get settingsTermsOfUseButton;

  /// No description provided for @settingsTermsOfUseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Условия использования'**
  String get settingsTermsOfUseTitle;

  /// No description provided for @settingsTermsOfUseBody.
  ///
  /// In ru, this message translates to:
  /// **'1. Принятие условий и лицензия:\nУстанавливая или используя Patent Search Desktop, вы соглашаетесь с настоящими Условиями использования. Вам предоставляется неисключительная отзывная лицензия на использование приложения в законных исследовательских, инженерных, образовательных и справочных целях.\n\n2. Допустимое использование:\nПользователь обязуется соблюдать законодательство и правила/лимиты всех внешних патентных, научных и переводческих сервисов. Запрещается использовать приложение для злоупотребления запросами, атак отказа в обслуживании или обхода средств защиты доступа и CAPTCHA.\n\n3. Сторонние реестры и пользовательские сайты:\nПриложение обращается к открытым реестрам и добавленным пользователем URL. Разработчик не контролирует доступность, полноту, точность и лицензионные ограничения сторонних данных. Пользователь самостоятельно отвечает за сохранность своих API-ключей и соблюдение правил выбранных сайтов.\n\n4. Отказ от гарантий («КАК ЕСТЬ») и не является юр. консультацией:\nПриложение и все результаты (поисковая выдача, переводы, прогнозы МПК/СПК, оценки совпадения, статусы авторского права и PDF-отчёты о патентоспособности) предоставляются «КАК ЕСТЬ» без каких-либо гарантий. Данные не являются юридической консультацией, официальной экспертизой патентоспособности или заключением о патентной чистоте (FTO).\n\n5. Ограничение ответственности:\nВ максимальной степени, допустимой законом, разработчик не несёт ответственности за косвенные убытки, упущенную выгоду, пропущенные сроки подачи заявок, отказы ведомств или претензии третьих лиц, связанные с использованием приложения или внешних реестров.\n\nДата обновления: 21.12.2026.'**
  String get settingsTermsOfUseBody;

  /// No description provided for @settingsOpenSourceLicensesButton.
  ///
  /// In ru, this message translates to:
  /// **'Лицензии и источники данных'**
  String get settingsOpenSourceLicensesButton;

  /// No description provided for @settingsOpenSourceLicensesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Открытые лицензии и источники данных'**
  String get settingsOpenSourceLicensesTitle;

  /// No description provided for @settingsOpenSourceLicensesBody.
  ///
  /// In ru, this message translates to:
  /// **'Patent Search Desktop использует ПО с открытым исходным кодом и следующие открытые источники данных:\n\nОсновные библиотеки:\n• Flutter SDK (BSD-3-Clause)\n• Riverpod, GoRouter, http, archive, pdf (лицензии MIT / BSD)\n• Drift (MIT) и SQLite3MultipleCiphers / sqlite3mc (MIT / Public Domain)\n• Поддержка формата моделей CTranslate2 / OPUS-MT (MIT / CC-BY-4.0)\n\nАтрибуция открытых реестров и баз:\n• OpenAlex (CC0 1.0 Public Domain Dedication)\n• CrossRef, DataCite, OpenAIRE, DOAJ (метаданные по правилам провайдеров)\n• arXiv, Zenodo, HAL (Франция), PubMed / NCBI, Europe PMC, PLOS, NASA NTRS, OSTI.gov, ClinicalTrials.gov, EconBiz, UKRI Gateway to Research, CiNii (Япония), Open Government Canada, CSIRO (Австралия), Internet Archive\n• Google Patents (открытые патентные публикации)\n• Открытые данные Роспатента / ФИПС (Российская Федерация)\n\nВсе товарные знаки принадлежат их правообладателям. Полный список приведён в docs/OPEN_SOURCE_NOTICES.md.'**
  String get settingsOpenSourceLicensesBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}

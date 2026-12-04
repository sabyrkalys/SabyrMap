import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// No description provided for @targetTab.
  ///
  /// In ru, this message translates to:
  /// **'Цель и линия'**
  String get targetTab;

  /// No description provided for @unitsTab.
  ///
  /// In ru, this message translates to:
  /// **'Единицы'**
  String get unitsTab;

  /// No description provided for @displayTab.
  ///
  /// In ru, this message translates to:
  /// **'Отображение'**
  String get displayTab;

  /// No description provided for @advancedTab.
  ///
  /// In ru, this message translates to:
  /// **'Дополнительно'**
  String get advancedTab;

  /// No description provided for @search.
  ///
  /// In ru, this message translates to:
  /// **'Поиск настроек'**
  String get search;

  /// No description provided for @preview.
  ///
  /// In ru, this message translates to:
  /// **'Предпросмотр'**
  String get preview;

  /// No description provided for @lineVisible.
  ///
  /// In ru, this message translates to:
  /// **'Линия до цели'**
  String get lineVisible;

  /// No description provided for @lineColor.
  ///
  /// In ru, this message translates to:
  /// **'Цвет линии'**
  String get lineColor;

  /// No description provided for @lineWidth.
  ///
  /// In ru, this message translates to:
  /// **'Толщина линии'**
  String get lineWidth;

  /// No description provided for @linePattern.
  ///
  /// In ru, this message translates to:
  /// **'Стиль линии'**
  String get linePattern;

  /// No description provided for @solid.
  ///
  /// In ru, this message translates to:
  /// **'Сплошная'**
  String get solid;

  /// No description provided for @dashed.
  ///
  /// In ru, this message translates to:
  /// **'Штриховая'**
  String get dashed;

  /// No description provided for @dotted.
  ///
  /// In ru, this message translates to:
  /// **'Пунктир'**
  String get dotted;

  /// No description provided for @unitsDistance.
  ///
  /// In ru, this message translates to:
  /// **'Формат расстояния'**
  String get unitsDistance;

  /// No description provided for @metricAuto.
  ///
  /// In ru, this message translates to:
  /// **'Метры и километры'**
  String get metricAuto;

  /// No description provided for @meters.
  ///
  /// In ru, this message translates to:
  /// **'Метры'**
  String get meters;

  /// No description provided for @kilometers.
  ///
  /// In ru, this message translates to:
  /// **'Километры'**
  String get kilometers;

  /// No description provided for @feet.
  ///
  /// In ru, this message translates to:
  /// **'Футы'**
  String get feet;

  /// No description provided for @miles.
  ///
  /// In ru, this message translates to:
  /// **'Мили'**
  String get miles;

  /// No description provided for @shortPrecision.
  ///
  /// In ru, this message translates to:
  /// **'Знаков для метров и футов'**
  String get shortPrecision;

  /// No description provided for @longPrecision.
  ///
  /// In ru, this message translates to:
  /// **'Знаков для километров и миль'**
  String get longPrecision;

  /// No description provided for @bearingPrecision.
  ///
  /// In ru, this message translates to:
  /// **'Знаков азимута'**
  String get bearingPrecision;

  /// No description provided for @targetStatus.
  ///
  /// In ru, this message translates to:
  /// **'Статус цели'**
  String get targetStatus;

  /// No description provided for @labelPosition.
  ///
  /// In ru, this message translates to:
  /// **'Положение подписи у цели'**
  String get labelPosition;

  /// No description provided for @right.
  ///
  /// In ru, this message translates to:
  /// **'Справа'**
  String get right;

  /// No description provided for @left.
  ///
  /// In ru, this message translates to:
  /// **'Слева'**
  String get left;

  /// No description provided for @top.
  ///
  /// In ru, this message translates to:
  /// **'Сверху'**
  String get top;

  /// No description provided for @dashLength.
  ///
  /// In ru, this message translates to:
  /// **'Длина штриха'**
  String get dashLength;

  /// No description provided for @gapLength.
  ///
  /// In ru, this message translates to:
  /// **'Интервал штрихов'**
  String get gapLength;

  /// No description provided for @dotRadius.
  ///
  /// In ru, this message translates to:
  /// **'Радиус точки цели'**
  String get dotRadius;

  /// No description provided for @labelOffset.
  ///
  /// In ru, this message translates to:
  /// **'Отступ подписи'**
  String get labelOffset;

  /// No description provided for @earthRadius.
  ///
  /// In ru, this message translates to:
  /// **'Радиус Земли, м'**
  String get earthRadius;

  /// No description provided for @reset.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить к умолчаниям'**
  String get reset;

  /// No description provided for @resetConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить настройки линии и единиц к значениям по умолчанию?'**
  String get resetConfirm;

  /// No description provided for @cancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get cancel;

  /// No description provided for @confirmReset.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get confirmReset;

  /// No description provided for @export.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировать конфиг'**
  String get export;

  /// No description provided for @exported.
  ///
  /// In ru, this message translates to:
  /// **'Конфигурация экспортирована'**
  String get exported;

  /// No description provided for @exportCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт отменён'**
  String get exportCancelled;

  /// No description provided for @settingsError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить настройки'**
  String get settingsError;

  /// No description provided for @configFile.
  ///
  /// In ru, this message translates to:
  /// **'Файл конфигурации'**
  String get configFile;

  /// No description provided for @noResults.
  ///
  /// In ru, this message translates to:
  /// **'Настройки не найдены'**
  String get noResults;

  /// No description provided for @unknown.
  ///
  /// In ru, this message translates to:
  /// **'Неизвестная настройка'**
  String get unknown;

  /// No description provided for @mapPointInformation.
  ///
  /// In ru, this message translates to:
  /// **'Информация'**
  String get mapPointInformation;

  /// No description provided for @mapSetTarget.
  ///
  /// In ru, this message translates to:
  /// **'Задать цель'**
  String get mapSetTarget;

  /// No description provided for @close.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get close;

  /// No description provided for @saved.
  ///
  /// In ru, this message translates to:
  /// **'Настройки сохранены'**
  String get saved;

  /// No description provided for @chooseColor.
  ///
  /// In ru, this message translates to:
  /// **'Выберите цвет'**
  String get chooseColor;

  /// No description provided for @invalidValue.
  ///
  /// In ru, this message translates to:
  /// **'Недопустимое значение'**
  String get invalidValue;

  /// No description provided for @apply.
  ///
  /// In ru, this message translates to:
  /// **'Применить'**
  String get apply;

  /// No description provided for @restartNotRequired.
  ///
  /// In ru, this message translates to:
  /// **'Изменения применяются сразу'**
  String get restartNotRequired;

  /// No description provided for @openSettings.
  ///
  /// In ru, this message translates to:
  /// **'Открыть настройки'**
  String get openSettings;

  /// No description provided for @previewDistance.
  ///
  /// In ru, this message translates to:
  /// **'1,23 км'**
  String get previewDistance;

  /// No description provided for @centerCoordinates.
  ///
  /// In ru, this message translates to:
  /// **'Координаты центра экрана'**
  String get centerCoordinates;

  /// No description provided for @coordinateSystem.
  ///
  /// In ru, this message translates to:
  /// **'Система координат'**
  String get coordinateSystem;

  /// No description provided for @wgs84.
  ///
  /// In ru, this message translates to:
  /// **'WGS84'**
  String get wgs84;

  /// No description provided for @sk42.
  ///
  /// In ru, this message translates to:
  /// **'СК-42'**
  String get sk42;

  /// No description provided for @unitDp.
  ///
  /// In ru, this message translates to:
  /// **'dp'**
  String get unitDp;

  /// No description provided for @unitMeters.
  ///
  /// In ru, this message translates to:
  /// **'м'**
  String get unitMeters;

  /// No description provided for @defaultColor.
  ///
  /// In ru, this message translates to:
  /// **'Основной розовый'**
  String get defaultColor;

  /// No description provided for @circularScale.
  ///
  /// In ru, this message translates to:
  /// **'Круговая масштабная линейка'**
  String get circularScale;

  /// No description provided for @nightMode.
  ///
  /// In ru, this message translates to:
  /// **'Ночной режим'**
  String get nightMode;

  /// No description provided for @lineSection.
  ///
  /// In ru, this message translates to:
  /// **'Линия цели'**
  String get lineSection;

  /// No description provided for @labelSection.
  ///
  /// In ru, this message translates to:
  /// **'Подпись'**
  String get labelSection;

  /// No description provided for @configSection.
  ///
  /// In ru, this message translates to:
  /// **'Конфиг и сброс'**
  String get configSection;

  /// No description provided for @labelFontSize.
  ///
  /// In ru, this message translates to:
  /// **'Размер шрифта подписи'**
  String get labelFontSize;

  /// No description provided for @enabled.
  ///
  /// In ru, this message translates to:
  /// **'Включено'**
  String get enabled;

  /// No description provided for @disabled.
  ///
  /// In ru, this message translates to:
  /// **'Выключено'**
  String get disabled;

  /// No description provided for @bearingUnit.
  ///
  /// In ru, this message translates to:
  /// **'Азимут'**
  String get bearingUnit;

  /// No description provided for @bearingDegrees.
  ///
  /// In ru, this message translates to:
  /// **'Градусы (360°)'**
  String get bearingDegrees;

  /// No description provided for @bearingGradians.
  ///
  /// In ru, this message translates to:
  /// **'Грады (400 g)'**
  String get bearingGradians;

  /// No description provided for @bearingMils.
  ///
  /// In ru, this message translates to:
  /// **'Милы (6400)'**
  String get bearingMils;

  /// No description provided for @generalSection.
  ///
  /// In ru, this message translates to:
  /// **'Общие'**
  String get generalSection;

  /// No description provided for @mapSection.
  ///
  /// In ru, this message translates to:
  /// **'Экран'**
  String get mapSection;

  /// No description provided for @markersSection.
  ///
  /// In ru, this message translates to:
  /// **'Метки'**
  String get markersSection;

  /// No description provided for @locationSection.
  ///
  /// In ru, this message translates to:
  /// **'Местоположение'**
  String get locationSection;

  /// No description provided for @trackSection.
  ///
  /// In ru, this message translates to:
  /// **'Запись трека'**
  String get trackSection;

  /// No description provided for @orientationSection.
  ///
  /// In ru, this message translates to:
  /// **'Ориентирование'**
  String get orientationSection;

  /// No description provided for @locationSearchKeywords.
  ///
  /// In ru, this message translates to:
  /// **'местоположение дополнительный координаты utm mgrs ск-42'**
  String get locationSearchKeywords;

  /// No description provided for @formatLocation.
  ///
  /// In ru, this message translates to:
  /// **'Формат местоположения'**
  String get formatLocation;

  /// No description provided for @additionalLocation.
  ///
  /// In ru, this message translates to:
  /// **'Доп. формат местоположения'**
  String get additionalLocation;

  /// No description provided for @formatArea.
  ///
  /// In ru, this message translates to:
  /// **'Формат площади'**
  String get formatArea;

  /// No description provided for @slope.
  ///
  /// In ru, this message translates to:
  /// **'Уклон'**
  String get slope;

  /// No description provided for @pressure.
  ///
  /// In ru, this message translates to:
  /// **'Давление'**
  String get pressure;

  /// No description provided for @northReference.
  ///
  /// In ru, this message translates to:
  /// **'Направление на север'**
  String get northReference;

  /// No description provided for @cachePath.
  ///
  /// In ru, this message translates to:
  /// **'Путь к кэшу карт'**
  String get cachePath;

  /// No description provided for @hideStatusBarDescription.
  ///
  /// In ru, this message translates to:
  /// **'Для временного выхода из полноэкранного режима карты и отображения строки состояния коснитесь кнопки главного меню.'**
  String get hideStatusBarDescription;

  /// No description provided for @hideStatusBar.
  ///
  /// In ru, this message translates to:
  /// **'Скрыть строку состояния'**
  String get hideStatusBar;

  /// No description provided for @immersiveMode.
  ///
  /// In ru, this message translates to:
  /// **'Режим погружения'**
  String get immersiveMode;

  /// No description provided for @onLockScreenDescription.
  ///
  /// In ru, this message translates to:
  /// **'Для доступа к приложению разблокировка экрана не требуется.'**
  String get onLockScreenDescription;

  /// No description provided for @onLockScreen.
  ///
  /// In ru, this message translates to:
  /// **'На заблокированном экране'**
  String get onLockScreen;

  /// No description provided for @keepScreenOnDescription.
  ///
  /// In ru, this message translates to:
  /// **'Никогда не отключать экран в режиме просмотра карты.'**
  String get keepScreenOnDescription;

  /// No description provided for @keepScreenOn.
  ///
  /// In ru, this message translates to:
  /// **'Экран всегда включён'**
  String get keepScreenOn;

  /// No description provided for @confirmExitDescription.
  ///
  /// In ru, this message translates to:
  /// **'Запросить разрешение на выход.'**
  String get confirmExitDescription;

  /// No description provided for @exitQuestion.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из приложения?'**
  String get exitQuestion;

  /// No description provided for @exitNo.
  ///
  /// In ru, this message translates to:
  /// **'НЕТ'**
  String get exitNo;

  /// No description provided for @exitYes.
  ///
  /// In ru, this message translates to:
  /// **'ДА'**
  String get exitYes;

  /// No description provided for @confirmExit.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждать выход'**
  String get confirmExit;

  /// No description provided for @detailLevel.
  ///
  /// In ru, this message translates to:
  /// **'Уровень детализации'**
  String get detailLevel;

  /// No description provided for @menuBarAppearance.
  ///
  /// In ru, this message translates to:
  /// **'Вид панели меню'**
  String get menuBarAppearance;

  /// No description provided for @menuBarAppearanceDescription.
  ///
  /// In ru, this message translates to:
  /// **'Расположение, размер, прозрачность и скругление'**
  String get menuBarAppearanceDescription;

  /// No description provided for @menuBarPosition.
  ///
  /// In ru, this message translates to:
  /// **'Расположение'**
  String get menuBarPosition;

  /// No description provided for @menuBarTransparency.
  ///
  /// In ru, this message translates to:
  /// **'Прозрачность'**
  String get menuBarTransparency;

  /// No description provided for @menuBarRounding.
  ///
  /// In ru, this message translates to:
  /// **'Скругление'**
  String get menuBarRounding;

  /// No description provided for @menuBarNone.
  ///
  /// In ru, this message translates to:
  /// **'Нет'**
  String get menuBarNone;

  /// No description provided for @menuBarFull.
  ///
  /// In ru, this message translates to:
  /// **'Да'**
  String get menuBarFull;

  /// No description provided for @panelStatusStyle.
  ///
  /// In ru, this message translates to:
  /// **'Стиль статус-панелей'**
  String get panelStatusStyle;

  /// No description provided for @gridStyle.
  ///
  /// In ru, this message translates to:
  /// **'Вид координатных сеток'**
  String get gridStyle;

  /// No description provided for @gridStyleDescription.
  ///
  /// In ru, this message translates to:
  /// **'Плотность сетки и подписи вспомогательных линий'**
  String get gridStyleDescription;

  /// No description provided for @gridDensity.
  ///
  /// In ru, this message translates to:
  /// **'Уровень плотности'**
  String get gridDensity;

  /// No description provided for @gridDensityLow.
  ///
  /// In ru, this message translates to:
  /// **'Низкий'**
  String get gridDensityLow;

  /// No description provided for @gridDensityMedium.
  ///
  /// In ru, this message translates to:
  /// **'Средний'**
  String get gridDensityMedium;

  /// No description provided for @gridDensityHigh.
  ///
  /// In ru, this message translates to:
  /// **'Высокий'**
  String get gridDensityHigh;

  /// No description provided for @gridAuxiliaryLabels.
  ///
  /// In ru, this message translates to:
  /// **'Показывать подписи на вспомогательных линиях'**
  String get gridAuxiliaryLabels;

  /// No description provided for @longPressMap.
  ///
  /// In ru, this message translates to:
  /// **'Долгое нажатие на карту'**
  String get longPressMap;

  /// No description provided for @zoomControls.
  ///
  /// In ru, this message translates to:
  /// **'Управление масштабом'**
  String get zoomControls;

  /// No description provided for @zoomControlsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать инструменты управления масштабом карты.'**
  String get zoomControlsDescription;

  /// No description provided for @zoomButtons.
  ///
  /// In ru, this message translates to:
  /// **'Кнопки'**
  String get zoomButtons;

  /// No description provided for @zoomSlider.
  ///
  /// In ru, this message translates to:
  /// **'Слайдер'**
  String get zoomSlider;

  /// No description provided for @zoomTapHint.
  ///
  /// In ru, this message translates to:
  /// **'Дважды коснитесь одной точки карты, чтобы приблизить её. Два касания в разных точках уменьшают масштаб.'**
  String get zoomTapHint;

  /// No description provided for @zoomVolumeButtons.
  ///
  /// In ru, this message translates to:
  /// **'Масштабировать кнопками громкости'**
  String get zoomVolumeButtons;

  /// No description provided for @zoomSnap.
  ///
  /// In ru, this message translates to:
  /// **'Подгонять масштаб к ближайшему уровню после жеста или слайдера'**
  String get zoomSnap;

  /// No description provided for @zoomHoldDetail.
  ///
  /// In ru, this message translates to:
  /// **'Менять уровень детализации долгим нажатием кнопок +/−'**
  String get zoomHoldDetail;

  /// No description provided for @pinchZoom.
  ///
  /// In ru, this message translates to:
  /// **'Масштабирование жестом'**
  String get pinchZoom;

  /// No description provided for @pinchZoomDescription.
  ///
  /// In ru, this message translates to:
  /// **'Сводите и разводите два пальца, чтобы изменить масштаб карты.'**
  String get pinchZoomDescription;

  /// No description provided for @rotateGesture.
  ///
  /// In ru, this message translates to:
  /// **'Поворот карты жестом'**
  String get rotateGesture;

  /// No description provided for @rotateGestureDescription.
  ///
  /// In ru, this message translates to:
  /// **'Поворачивайте карту двумя пальцами.'**
  String get rotateGestureDescription;

  /// No description provided for @perspectiveMap.
  ///
  /// In ru, this message translates to:
  /// **'Перспективный вид карты'**
  String get perspectiveMap;

  /// No description provided for @perspectiveMapDescription.
  ///
  /// In ru, this message translates to:
  /// **'Проведите двумя пальцами вниз для наклона карты, вверх для вида сверху.'**
  String get perspectiveMapDescription;

  /// No description provided for @tripComputerAutostart.
  ///
  /// In ru, this message translates to:
  /// **'Автостарт путевого компьютера'**
  String get tripComputerAutostart;

  /// No description provided for @tripComputerAutostartDescription.
  ///
  /// In ru, this message translates to:
  /// **'Проведите двумя пальцами вниз по карте, чтобы открыть путевой компьютер.'**
  String get tripComputerAutostartDescription;

  /// No description provided for @tripComputer.
  ///
  /// In ru, this message translates to:
  /// **'Путевой компьютер'**
  String get tripComputer;

  /// No description provided for @tripLocation.
  ///
  /// In ru, this message translates to:
  /// **'Геолокация'**
  String get tripLocation;

  /// No description provided for @tripTravel.
  ///
  /// In ru, this message translates to:
  /// **'Пройдено'**
  String get tripTravel;

  /// No description provided for @tripProfile.
  ///
  /// In ru, this message translates to:
  /// **'Профиль'**
  String get tripProfile;

  /// No description provided for @tripLocationAccess.
  ///
  /// In ru, this message translates to:
  /// **'Разрешить геолокацию'**
  String get tripLocationAccess;

  /// No description provided for @tripLocationHint.
  ///
  /// In ru, this message translates to:
  /// **'Включите геолокацию для показа текущего положения.'**
  String get tripLocationHint;

  /// No description provided for @tripLocationWaiting.
  ///
  /// In ru, this message translates to:
  /// **'Ожидание координат…'**
  String get tripLocationWaiting;

  /// No description provided for @tripSpeed.
  ///
  /// In ru, this message translates to:
  /// **'Скорость'**
  String get tripSpeed;

  /// No description provided for @tripAccuracy.
  ///
  /// In ru, this message translates to:
  /// **'Точность'**
  String get tripAccuracy;

  /// No description provided for @tripAltitude.
  ///
  /// In ru, this message translates to:
  /// **'Высота'**
  String get tripAltitude;

  /// No description provided for @tripDistance.
  ///
  /// In ru, this message translates to:
  /// **'Расстояние'**
  String get tripDistance;

  /// No description provided for @tripDuration.
  ///
  /// In ru, this message translates to:
  /// **'Время в пути'**
  String get tripDuration;

  /// No description provided for @tripNoRecording.
  ///
  /// In ru, this message translates to:
  /// **'Запишите трек, чтобы увидеть данные о пути.'**
  String get tripNoRecording;

  /// No description provided for @tripRecord.
  ///
  /// In ru, this message translates to:
  /// **'Записать трек'**
  String get tripRecord;

  /// No description provided for @tripStopRecording.
  ///
  /// In ru, this message translates to:
  /// **'Остановить запись'**
  String get tripStopRecording;

  /// No description provided for @tripSpeedUnit.
  ///
  /// In ru, this message translates to:
  /// **'км/ч'**
  String get tripSpeedUnit;

  /// No description provided for @markerSize.
  ///
  /// In ru, this message translates to:
  /// **'Размер меток'**
  String get markerSize;

  /// No description provided for @markerSizeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Размер точек, значков, текста и линий треков на карте.'**
  String get markerSizeDescription;

  /// No description provided for @markerSizeVerySmall.
  ///
  /// In ru, this message translates to:
  /// **'Очень мелкий'**
  String get markerSizeVerySmall;

  /// No description provided for @markerSizeSmall.
  ///
  /// In ru, this message translates to:
  /// **'Мелкий'**
  String get markerSizeSmall;

  /// No description provided for @markerSizeMedium.
  ///
  /// In ru, this message translates to:
  /// **'Средний'**
  String get markerSizeMedium;

  /// No description provided for @markerSizeLarge.
  ///
  /// In ru, this message translates to:
  /// **'Крупный'**
  String get markerSizeLarge;

  /// No description provided for @markerSizeVeryLarge.
  ///
  /// In ru, this message translates to:
  /// **'Очень крупный'**
  String get markerSizeVeryLarge;

  /// No description provided for @markerColor.
  ///
  /// In ru, this message translates to:
  /// **'Цвет меток'**
  String get markerColor;

  /// No description provided for @markerColorDescription.
  ///
  /// In ru, this message translates to:
  /// **'Основной цвет и непрозрачность меток на карте.'**
  String get markerColorDescription;

  /// No description provided for @targetColor.
  ///
  /// In ru, this message translates to:
  /// **'Цвет цели'**
  String get targetColor;

  /// No description provided for @targetColorDescription.
  ///
  /// In ru, this message translates to:
  /// **'Цвет и непрозрачность линии, метки и подписи цели на карте.'**
  String get targetColorDescription;

  /// No description provided for @trackStyle.
  ///
  /// In ru, this message translates to:
  /// **'Стиль треков'**
  String get trackStyle;

  /// No description provided for @trackStyleDescription.
  ///
  /// In ru, this message translates to:
  /// **'Параметры отображения на карте записанных треков.'**
  String get trackStyleDescription;

  /// No description provided for @trackTimeBounds.
  ///
  /// In ru, this message translates to:
  /// **'Границы времени записи трека'**
  String get trackTimeBounds;

  /// No description provided for @trackShowEvents.
  ///
  /// In ru, this message translates to:
  /// **'Показать события'**
  String get trackShowEvents;

  /// No description provided for @trackMinimum.
  ///
  /// In ru, this message translates to:
  /// **'Мин.'**
  String get trackMinimum;

  /// No description provided for @trackMaximum.
  ///
  /// In ru, this message translates to:
  /// **'Макс.'**
  String get trackMaximum;

  /// No description provided for @trackPause.
  ///
  /// In ru, this message translates to:
  /// **'Остановка · {minutes} мин'**
  String trackPause(int minutes);

  /// No description provided for @markerOutlines.
  ///
  /// In ru, this message translates to:
  /// **'Контуры меток'**
  String get markerOutlines;

  /// No description provided for @markerOutlinesDescription.
  ///
  /// In ru, this message translates to:
  /// **'Очертить контуры меток, отображаемых на карте.'**
  String get markerOutlinesDescription;

  /// No description provided for @markerShadows.
  ///
  /// In ru, this message translates to:
  /// **'Тени от меток'**
  String get markerShadows;

  /// No description provided for @markerShadowsDescription.
  ///
  /// In ru, this message translates to:
  /// **'Добавить тени от меток, отображаемых на карте.'**
  String get markerShadowsDescription;

  /// No description provided for @directionOfTravel.
  ///
  /// In ru, this message translates to:
  /// **'Направление движения'**
  String get directionOfTravel;

  /// No description provided for @autoReturn.
  ///
  /// In ru, this message translates to:
  /// **'Автовозврат в центр экрана'**
  String get autoReturn;

  /// No description provided for @previousLocations.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущие местоположения'**
  String get previousLocations;

  /// No description provided for @backgroundDisable.
  ///
  /// In ru, this message translates to:
  /// **'Отключение в фоновом режиме'**
  String get backgroundDisable;

  /// No description provided for @egm96.
  ///
  /// In ru, this message translates to:
  /// **'EGM96 корректировка GNSS'**
  String get egm96;

  /// No description provided for @lossWarning.
  ///
  /// In ru, this message translates to:
  /// **'Предупреждение о потере сигнала'**
  String get lossWarning;

  /// No description provided for @movementMode.
  ///
  /// In ru, this message translates to:
  /// **'Режим движения'**
  String get movementMode;

  /// No description provided for @resetStatistics.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить статистику'**
  String get resetStatistics;

  /// No description provided for @console.
  ///
  /// In ru, this message translates to:
  /// **'Консоль'**
  String get console;

  /// No description provided for @compassHeading.
  ///
  /// In ru, this message translates to:
  /// **'Курс по компасу'**
  String get compassHeading;

  /// No description provided for @notImplemented.
  ///
  /// In ru, this message translates to:
  /// **'Пока не реализовано'**
  String get notImplemented;

  /// No description provided for @coordinatesGroup.
  ///
  /// In ru, this message translates to:
  /// **'Координаты'**
  String get coordinatesGroup;

  /// No description provided for @worldGroup.
  ///
  /// In ru, this message translates to:
  /// **'World'**
  String get worldGroup;

  /// No description provided for @russiaGroup.
  ///
  /// In ru, this message translates to:
  /// **'Russian'**
  String get russiaGroup;

  /// No description provided for @otherOptions.
  ///
  /// In ru, this message translates to:
  /// **'Другие варианты'**
  String get otherOptions;

  /// No description provided for @importLabel.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать…'**
  String get importLabel;

  /// No description provided for @latitudeDegrees.
  ///
  /// In ru, this message translates to:
  /// **'Широта/Долгота (Град.)'**
  String get latitudeDegrees;

  /// No description provided for @latitudeMinutes.
  ///
  /// In ru, this message translates to:
  /// **'Широта/Долгота (Град. Мин.)'**
  String get latitudeMinutes;

  /// No description provided for @latitudeSeconds.
  ///
  /// In ru, this message translates to:
  /// **'Широта/Долгота (Град. Мин. Сек.)'**
  String get latitudeSeconds;

  /// No description provided for @metricReference.
  ///
  /// In ru, this message translates to:
  /// **'Метрический (м, км)'**
  String get metricReference;

  /// No description provided for @metricFeetAltitude.
  ///
  /// In ru, this message translates to:
  /// **'Метрический (м, км, высота в футах)'**
  String get metricFeetAltitude;

  /// No description provided for @englishFeetMiles.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft, mi)'**
  String get englishFeetMiles;

  /// No description provided for @englishDecimalMiles.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft, десятичные мили)'**
  String get englishDecimalMiles;

  /// No description provided for @englishFeetYardsMiles.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft, yd, mi)'**
  String get englishFeetYardsMiles;

  /// No description provided for @englishChains.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft, yd, ch, mi)'**
  String get englishChains;

  /// No description provided for @englishMetricAltitude.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft, yd, mi, высота в метрах)'**
  String get englishMetricAltitude;

  /// No description provided for @nauticalMeters.
  ///
  /// In ru, this message translates to:
  /// **'Морской (м, nmi)'**
  String get nauticalMeters;

  /// No description provided for @nauticalFeet.
  ///
  /// In ru, this message translates to:
  /// **'Морской (ft, nmi)'**
  String get nauticalFeet;

  /// No description provided for @areaMetric.
  ///
  /// In ru, this message translates to:
  /// **'Метрический (м², км²)'**
  String get areaMetric;

  /// No description provided for @areaAres.
  ///
  /// In ru, this message translates to:
  /// **'Метрический (м², а, км²)'**
  String get areaAres;

  /// No description provided for @areaHectares.
  ///
  /// In ru, this message translates to:
  /// **'Метрический (м², а, га, км²)'**
  String get areaHectares;

  /// No description provided for @areaEnglish.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft², acre, mi²)'**
  String get areaEnglish;

  /// No description provided for @areaEnglishYards.
  ///
  /// In ru, this message translates to:
  /// **'Английский (ft², yd², acre, mi²)'**
  String get areaEnglishYards;

  /// No description provided for @areaNauticalMetric.
  ///
  /// In ru, this message translates to:
  /// **'Морской (м², nmi²)'**
  String get areaNauticalMetric;

  /// No description provided for @areaNauticalFeet.
  ///
  /// In ru, this message translates to:
  /// **'Морской (ft², nmi²)'**
  String get areaNauticalFeet;

  /// No description provided for @bearingSigned.
  ///
  /// In ru, this message translates to:
  /// **'Градусы (±180°)'**
  String get bearingSigned;

  /// No description provided for @bearingQuadrants.
  ///
  /// In ru, this message translates to:
  /// **'Градусы (Румбы)'**
  String get bearingQuadrants;

  /// No description provided for @gradiansSigned.
  ///
  /// In ru, this message translates to:
  /// **'Грады (±200 g)'**
  String get gradiansSigned;

  /// No description provided for @milsExact.
  ///
  /// In ru, this message translates to:
  /// **'Тысячные (Exact, 6283 m)'**
  String get milsExact;

  /// No description provided for @milsNato.
  ///
  /// In ru, this message translates to:
  /// **'Тысячные (NATO, 6400 m)'**
  String get milsNato;

  /// No description provided for @milsWarsaw.
  ///
  /// In ru, this message translates to:
  /// **'Тысячные (Warsaw Pact, 6000 m)'**
  String get milsWarsaw;

  /// No description provided for @milsSwedish.
  ///
  /// In ru, this message translates to:
  /// **'Тысячные (Swedish “Streck”, 6300 m)'**
  String get milsSwedish;

  /// No description provided for @slopeGlideRatio.
  ///
  /// In ru, this message translates to:
  /// **'Коэффициент планирования (LD)'**
  String get slopeGlideRatio;

  /// No description provided for @slopePercent.
  ///
  /// In ru, this message translates to:
  /// **'Проценты (%)'**
  String get slopePercent;

  /// No description provided for @slopeDegrees.
  ///
  /// In ru, this message translates to:
  /// **'Градусы (°)'**
  String get slopeDegrees;

  /// No description provided for @noneOption.
  ///
  /// In ru, this message translates to:
  /// **'Нет'**
  String get noneOption;

  /// No description provided for @coordinateGrid.
  ///
  /// In ru, this message translates to:
  /// **'Координатная сетка'**
  String get coordinateGrid;

  /// No description provided for @sk42Full.
  ///
  /// In ru, this message translates to:
  /// **'СК-42 (Gauss-Kruger zones)'**
  String get sk42Full;

  /// No description provided for @russiaPolar.
  ///
  /// In ru, this message translates to:
  /// **'Russia Polar Stereographic'**
  String get russiaPolar;

  /// No description provided for @mskStPetersburg.
  ///
  /// In ru, this message translates to:
  /// **'МСК-1964 СПб Санкт-Петербург'**
  String get mskStPetersburg;

  /// No description provided for @republicAdygea.
  ///
  /// In ru, this message translates to:
  /// **'Республика Адыгея'**
  String get republicAdygea;

  /// No description provided for @republicBashkortostan.
  ///
  /// In ru, this message translates to:
  /// **'Республика Башкортостан'**
  String get republicBashkortostan;

  /// No description provided for @republicBuryatia.
  ///
  /// In ru, this message translates to:
  /// **'Республика Бурятия'**
  String get republicBuryatia;

  /// No description provided for @republicAltai.
  ///
  /// In ru, this message translates to:
  /// **'Республика Алтай'**
  String get republicAltai;

  /// No description provided for @pressureHpa.
  ///
  /// In ru, this message translates to:
  /// **'Гектопаскали/Миллибары (гПа)'**
  String get pressureHpa;

  /// No description provided for @pressureMmhg.
  ///
  /// In ru, this message translates to:
  /// **'Миллиметры ртутного столба (мм рт. ст.)'**
  String get pressureMmhg;

  /// No description provided for @pressureInhg.
  ///
  /// In ru, this message translates to:
  /// **'Дюймы ртутного столба (дюйм рт. ст.)'**
  String get pressureInhg;

  /// No description provided for @northTrue.
  ///
  /// In ru, this message translates to:
  /// **'Истинный (географический) север'**
  String get northTrue;

  /// No description provided for @northGrid.
  ///
  /// In ru, this message translates to:
  /// **'Координатный север'**
  String get northGrid;

  /// No description provided for @northMagnetic.
  ///
  /// In ru, this message translates to:
  /// **'Магнитный север'**
  String get northMagnetic;

  /// No description provided for @detailVeryLow.
  ///
  /// In ru, this message translates to:
  /// **'Очень низкий (1:4)'**
  String get detailVeryLow;

  /// No description provided for @detailLow.
  ///
  /// In ru, this message translates to:
  /// **'Низкий (1:3)'**
  String get detailLow;

  /// No description provided for @detailMedium.
  ///
  /// In ru, this message translates to:
  /// **'Средний (1:2)'**
  String get detailMedium;

  /// No description provided for @detailHigh.
  ///
  /// In ru, this message translates to:
  /// **'Высокий (1:1.5, по умолчанию)'**
  String get detailHigh;

  /// No description provided for @detailVeryHigh.
  ///
  /// In ru, this message translates to:
  /// **'Очень высокий (1:1)'**
  String get detailVeryHigh;

  /// No description provided for @statusSize.
  ///
  /// In ru, this message translates to:
  /// **'Размер'**
  String get statusSize;

  /// No description provided for @sizeVerySmall.
  ///
  /// In ru, this message translates to:
  /// **'Очень мелкий'**
  String get sizeVerySmall;

  /// No description provided for @sizeSmall.
  ///
  /// In ru, this message translates to:
  /// **'Мелкий'**
  String get sizeSmall;

  /// No description provided for @sizeMedium.
  ///
  /// In ru, this message translates to:
  /// **'Средний'**
  String get sizeMedium;

  /// No description provided for @sizeLarge.
  ///
  /// In ru, this message translates to:
  /// **'Крупный'**
  String get sizeLarge;

  /// No description provided for @sizeVeryLarge.
  ///
  /// In ru, this message translates to:
  /// **'Очень крупный'**
  String get sizeVeryLarge;

  /// No description provided for @statusOptions.
  ///
  /// In ru, this message translates to:
  /// **'Опции'**
  String get statusOptions;

  /// No description provided for @colorLabel.
  ///
  /// In ru, this message translates to:
  /// **'Цвет'**
  String get colorLabel;

  /// No description provided for @colorBefore.
  ///
  /// In ru, this message translates to:
  /// **'Было'**
  String get colorBefore;

  /// No description provided for @colorAfter.
  ///
  /// In ru, this message translates to:
  /// **'Стало'**
  String get colorAfter;

  /// No description provided for @opacityLabel.
  ///
  /// In ru, this message translates to:
  /// **'Непрозрачность'**
  String get opacityLabel;

  /// No description provided for @resetAction.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get resetAction;

  /// No description provided for @okAction.
  ///
  /// In ru, this message translates to:
  /// **'ОК'**
  String get okAction;

  /// No description provided for @mapCopyCoordinates.
  ///
  /// In ru, this message translates to:
  /// **'Копировать координаты'**
  String get mapCopyCoordinates;

  /// No description provided for @mapCoordinatesCopied.
  ///
  /// In ru, this message translates to:
  /// **'Координаты скопированы'**
  String get mapCoordinatesCopied;

  /// No description provided for @mapCreateMarker.
  ///
  /// In ru, this message translates to:
  /// **'Создать метку'**
  String get mapCreateMarker;

  /// No description provided for @mapCenterHere.
  ///
  /// In ru, this message translates to:
  /// **'Центрировать сюда'**
  String get mapCenterHere;

  /// No description provided for @longPressMapOnly.
  ///
  /// In ru, this message translates to:
  /// **'Показать только карту'**
  String get longPressMapOnly;

  /// No description provided for @longPressTarget.
  ///
  /// In ru, this message translates to:
  /// **'Задать цель/Убрать цель'**
  String get longPressTarget;

  /// No description provided for @longPressScreensaver.
  ///
  /// In ru, this message translates to:
  /// **'Скринсейвер'**
  String get longPressScreensaver;

  /// No description provided for @longPressDetailUp.
  ///
  /// In ru, this message translates to:
  /// **'Уровень детализации (+)'**
  String get longPressDetailUp;

  /// No description provided for @longPressDetailDown.
  ///
  /// In ru, this message translates to:
  /// **'Уровень детализации (-)'**
  String get longPressDetailDown;

  /// No description provided for @longPressWaypoint.
  ///
  /// In ru, this message translates to:
  /// **'Быстрая путевая точка'**
  String get longPressWaypoint;

  /// No description provided for @longPressPhoto.
  ///
  /// In ru, this message translates to:
  /// **'Фототочка'**
  String get longPressPhoto;

  /// No description provided for @longPressAudio.
  ///
  /// In ru, this message translates to:
  /// **'Аудиоточка'**
  String get longPressAudio;

  /// No description provided for @waypointRecording.
  ///
  /// In ru, this message translates to:
  /// **'Запись аудио'**
  String get waypointRecording;

  /// No description provided for @waypointFinishRecording.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить запись'**
  String get waypointFinishRecording;

  /// No description provided for @waypointPlayAudio.
  ///
  /// In ru, this message translates to:
  /// **'Воспроизвести запись'**
  String get waypointPlayAudio;

  /// No description provided for @waypointStopAudio.
  ///
  /// In ru, this message translates to:
  /// **'Остановить воспроизведение'**
  String get waypointStopAudio;

  /// No description provided for @waypointCameraPermission.
  ///
  /// In ru, this message translates to:
  /// **'Разрешите доступ к камере, чтобы снять фото для точки.'**
  String get waypointCameraPermission;

  /// No description provided for @waypointMicrophonePermission.
  ///
  /// In ru, this message translates to:
  /// **'Разрешите доступ к микрофону, чтобы записать аудио для точки.'**
  String get waypointMicrophonePermission;

  /// No description provided for @waypointEditParameters.
  ///
  /// In ru, this message translates to:
  /// **'Редактировать параметры'**
  String get waypointEditParameters;

  /// No description provided for @waypointPickGallery.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать из галереи'**
  String get waypointPickGallery;

  /// No description provided for @waypointDetachPhoto.
  ///
  /// In ru, this message translates to:
  /// **'Убрать снимок из метки'**
  String get waypointDetachPhoto;

  /// No description provided for @waypointEditAudio.
  ///
  /// In ru, this message translates to:
  /// **'Аудиозапись'**
  String get waypointEditAudio;

  /// No description provided for @waypointRecordAgain.
  ///
  /// In ru, this message translates to:
  /// **'Записать аудио'**
  String get waypointRecordAgain;

  /// No description provided for @waypointDetachAudio.
  ///
  /// In ru, this message translates to:
  /// **'Убрать аудио из метки'**
  String get waypointDetachAudio;

  /// No description provided for @waypointEditCourse.
  ///
  /// In ru, this message translates to:
  /// **'Азимут (°)'**
  String get waypointEditCourse;

  /// No description provided for @waypointInvalidCourse.
  ///
  /// In ru, this message translates to:
  /// **'Введите угол от 0 до 360°.'**
  String get waypointInvalidCourse;

  /// No description provided for @waypointPhotoImage.
  ///
  /// In ru, this message translates to:
  /// **'Изображение'**
  String get waypointPhotoImage;

  /// No description provided for @waypointPhotoOpenFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть фотографию.'**
  String get waypointPhotoOpenFailed;

  /// No description provided for @waypointPhotoParent.
  ///
  /// In ru, this message translates to:
  /// **'Открыть родительский файл меток'**
  String get waypointPhotoParent;

  /// No description provided for @waypointPhotoFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось снять фото.'**
  String get waypointPhotoFailed;

  /// No description provided for @waypointPictureWriteFailed.
  ///
  /// In ru, this message translates to:
  /// **'Фото сохранено в метке. Не удалось записать отдельный JPEG в папку «Изображения».'**
  String get waypointPictureWriteFailed;

  /// No description provided for @waypointAudioWriteFailed.
  ///
  /// In ru, this message translates to:
  /// **'Аудиозапись сохранена в метке. Не удалось записать отдельный M4A в папку «Аудио».'**
  String get waypointAudioWriteFailed;

  /// No description provided for @waypointAudioFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить запись.'**
  String get waypointAudioFailed;

  /// No description provided for @waypointPlaybackFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось воспроизвести запись.'**
  String get waypointPlaybackFailed;

  /// No description provided for @screensaverExit.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из скринсейвера'**
  String get screensaverExit;

  /// No description provided for @englishMetersMiles.
  ///
  /// In ru, this message translates to:
  /// **'Английский (м, mi, высота в метрах)'**
  String get englishMetersMiles;

  /// No description provided for @distanceImperial.
  ///
  /// In ru, this message translates to:
  /// **'Имперский (фут, миля)'**
  String get distanceImperial;

  /// No description provided for @distanceNautical.
  ///
  /// In ru, this message translates to:
  /// **'Морской (м, мор. миля)'**
  String get distanceNautical;

  /// No description provided for @apexInboxTitle.
  ///
  /// In ru, this message translates to:
  /// **'Полученные файлы Apex'**
  String get apexInboxTitle;

  /// No description provided for @apexInboxBack.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get apexInboxBack;

  /// No description provided for @apexInboxRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get apexInboxRefresh;

  /// No description provided for @apexInboxNoProjects.
  ///
  /// In ru, this message translates to:
  /// **'Нет доступных личных проектов Apex.'**
  String get apexInboxNoProjects;

  /// No description provided for @apexInboxEmpty.
  ///
  /// In ru, this message translates to:
  /// **'В этом проекте пока нет полученных файлов.'**
  String get apexInboxEmpty;

  /// No description provided for @apexInboxPartial.
  ///
  /// In ru, this message translates to:
  /// **'Показана часть файлов проекта.'**
  String get apexInboxPartial;

  /// No description provided for @apexInboxReadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить список файлов Apex.'**
  String get apexInboxReadError;

  /// No description provided for @apexInboxImportError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось импортировать файл Apex.'**
  String get apexInboxImportError;

  /// No description provided for @apexInboxSessionError.
  ///
  /// In ru, this message translates to:
  /// **'Войдите в ту же учётную запись Apex.'**
  String get apexInboxSessionError;

  /// No description provided for @apexInboxImport.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать'**
  String get apexInboxImport;

  /// No description provided for @apexInboxImported.
  ///
  /// In ru, this message translates to:
  /// **'Импортирован'**
  String get apexInboxImported;

  /// No description provided for @apexInboxAlreadyImported.
  ///
  /// In ru, this message translates to:
  /// **'Уже импортирован'**
  String get apexInboxAlreadyImported;

  /// No description provided for @apexSendTitle.
  ///
  /// In ru, this message translates to:
  /// **'Отправить через Apex'**
  String get apexSendTitle;

  /// No description provided for @apexSendLogin.
  ///
  /// In ru, this message translates to:
  /// **'Войти через Apex'**
  String get apexSendLogin;

  /// No description provided for @apexSendProject.
  ///
  /// In ru, this message translates to:
  /// **'Личный проект'**
  String get apexSendProject;

  /// No description provided for @apexSendAction.
  ///
  /// In ru, this message translates to:
  /// **'Отправить'**
  String get apexSendAction;

  /// No description provided for @apexSendRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get apexSendRetry;

  /// No description provided for @apexSendQueued.
  ///
  /// In ru, this message translates to:
  /// **'Принят в очередь Apex'**
  String get apexSendQueued;

  /// No description provided for @apexSendQueuedHint.
  ///
  /// In ru, this message translates to:
  /// **'На втором устройстве откройте «Авторизация → Полученные файлы Apex» и импортируйте файл.'**
  String get apexSendQueuedHint;

  /// No description provided for @apexSendInProgress.
  ///
  /// In ru, this message translates to:
  /// **'Отправляется…'**
  String get apexSendInProgress;

  /// No description provided for @apexSendChecking.
  ///
  /// In ru, this message translates to:
  /// **'Проверка файла и входа…'**
  String get apexSendChecking;

  /// No description provided for @apexSendClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get apexSendClose;

  /// No description provided for @apexSendFileSize.
  ///
  /// In ru, this message translates to:
  /// **'{bytes} Б'**
  String apexSendFileSize(int bytes);

  /// No description provided for @apexSendFileTooLarge.
  ///
  /// In ru, this message translates to:
  /// **'Файл больше 1 МиБ. Уменьшите его и повторите экспорт.'**
  String get apexSendFileTooLarge;

  /// No description provided for @apexSendInvalidName.
  ///
  /// In ru, this message translates to:
  /// **'Apex принимает KML, KMZ, GPX и LDK. Имя файла — до 120 символов, без специальных знаков.'**
  String get apexSendInvalidName;

  /// No description provided for @apexSendFileUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать файл. Повторите экспорт или выберите другое место сохранения.'**
  String get apexSendFileUnavailable;

  /// No description provided for @apexSendSessionExpired.
  ///
  /// In ru, this message translates to:
  /// **'Вход истёк. Войдите через Apex и повторите отправку. Выбранный файл сохранён.'**
  String get apexSendSessionExpired;

  /// No description provided for @apexSendAccountChanged.
  ///
  /// In ru, this message translates to:
  /// **'Учётная запись изменилась. Выберите личный проект заново.'**
  String get apexSendAccountChanged;

  /// No description provided for @apexSendProjectUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Проект больше недоступен. Обновите список проектов.'**
  String get apexSendProjectUnavailable;

  /// No description provided for @apexSendNotConfigured.
  ///
  /// In ru, this message translates to:
  /// **'Отправка через Apex не настроена в этой сборке приложения.'**
  String get apexSendNotConfigured;

  /// No description provided for @apexSendTransportFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось отправить файл. Проверьте соединение и нажмите «Повторить».'**
  String get apexSendTransportFailed;

  /// No description provided for @apexSendInvalidAcknowledgement.
  ///
  /// In ru, this message translates to:
  /// **'Apex не подтвердил постановку файла в очередь. Можно повторить отправку.'**
  String get apexSendInvalidAcknowledgement;

  /// No description provided for @apexSendCertificateFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось проверить сертификат Apex. Обратитесь к администратору сервера.'**
  String get apexSendCertificateFailed;

  /// No description provided for @apexSendSignInCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Вход не выполнен. Выбранный файл сохранён.'**
  String get apexSendSignInCancelled;

  /// No description provided for @mapToolsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Инструменты'**
  String get mapToolsTitle;

  /// No description provided for @mapToolsCoordinatesSection.
  ///
  /// In ru, this message translates to:
  /// **'КООРДИНАТЫ ЦЕНТРА ЭКРАНА'**
  String get mapToolsCoordinatesSection;

  /// No description provided for @mapToolSearch.
  ///
  /// In ru, this message translates to:
  /// **'Поиск на карте'**
  String get mapToolSearch;

  /// No description provided for @mapToolSearchDescription.
  ///
  /// In ru, this message translates to:
  /// **'Искать названия, координаты и прочее.'**
  String get mapToolSearchDescription;

  /// No description provided for @mapToolNameSearch.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по имени'**
  String get mapToolNameSearch;

  /// No description provided for @mapToolProjectLocation.
  ///
  /// In ru, this message translates to:
  /// **'Спроектировать местоположение'**
  String get mapToolProjectLocation;

  /// No description provided for @mapToolAutoRouting.
  ///
  /// In ru, this message translates to:
  /// **'Автомаршрутизация'**
  String get mapToolAutoRouting;

  /// No description provided for @mapToolAutoRoutingDescription.
  ///
  /// In ru, this message translates to:
  /// **'Проложить маршрут по дорогам на карте в автоматическом режиме.'**
  String get mapToolAutoRoutingDescription;

  /// No description provided for @mapToolFastRouting.
  ///
  /// In ru, this message translates to:
  /// **'Быстрая маршрутизация'**
  String get mapToolFastRouting;

  /// No description provided for @mapToolMeasure.
  ///
  /// In ru, this message translates to:
  /// **'Измерение'**
  String get mapToolMeasure;

  /// No description provided for @mapToolMeasureDescription.
  ///
  /// In ru, this message translates to:
  /// **'Измерить расстояние и азимут между точками.'**
  String get mapToolMeasureDescription;

  /// No description provided for @mapToolSlope.
  ///
  /// In ru, this message translates to:
  /// **'Уклон'**
  String get mapToolSlope;

  /// No description provided for @mapToolSlopeDescription.
  ///
  /// In ru, this message translates to:
  /// **'Рассчитать уклоны между точками.'**
  String get mapToolSlopeDescription;

  /// No description provided for @mapToolProximityAlert.
  ///
  /// In ru, this message translates to:
  /// **'Оповещение о сближении'**
  String get mapToolProximityAlert;

  /// No description provided for @mapToolProximityAlertDescription.
  ///
  /// In ru, this message translates to:
  /// **'Получать звуковые уведомления о приближении к этому месту.'**
  String get mapToolProximityAlertDescription;

  /// No description provided for @mapToolInfo.
  ///
  /// In ru, this message translates to:
  /// **'Информация'**
  String get mapToolInfo;

  /// No description provided for @mapToolOpenWith.
  ///
  /// In ru, this message translates to:
  /// **'Открыть с помощью'**
  String get mapToolOpenWith;

  /// No description provided for @mapToolShare.
  ///
  /// In ru, this message translates to:
  /// **'Поделиться'**
  String get mapToolShare;

  /// No description provided for @mapToolCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get mapToolCopy;

  /// No description provided for @mapSearchWgs84.
  ///
  /// In ru, this message translates to:
  /// **'WGS 84'**
  String get mapSearchWgs84;

  /// No description provided for @mapSearchSk42.
  ///
  /// In ru, this message translates to:
  /// **'СК-42'**
  String get mapSearchSk42;

  /// No description provided for @mapSearchLandmarks.
  ///
  /// In ru, this message translates to:
  /// **'Мои метки'**
  String get mapSearchLandmarks;

  /// No description provided for @mapSearchCoordinates.
  ///
  /// In ru, this message translates to:
  /// **'Координаты'**
  String get mapSearchCoordinates;

  /// No description provided for @mapSearchInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Проверьте координаты и выбранную систему.'**
  String get mapSearchInvalid;

  /// No description provided for @mapSearchGo.
  ///
  /// In ru, this message translates to:
  /// **'Перейти'**
  String get mapSearchGo;

  /// No description provided for @mapSearchName.
  ///
  /// In ru, this message translates to:
  /// **'Название метки'**
  String get mapSearchName;

  /// No description provided for @mapSearchNoResults.
  ///
  /// In ru, this message translates to:
  /// **'Совпадений не найдено.'**
  String get mapSearchNoResults;

  /// No description provided for @mapSearchPrimaryResults.
  ///
  /// In ru, this message translates to:
  /// **'Основные результаты'**
  String get mapSearchPrimaryResults;

  /// No description provided for @mapSearchOtherResults.
  ///
  /// In ru, this message translates to:
  /// **'Другие результаты'**
  String get mapSearchOtherResults;

  /// No description provided for @mapSearchShowAll.
  ///
  /// In ru, this message translates to:
  /// **'Показать все'**
  String get mapSearchShowAll;

  /// No description provided for @mapSearchMapUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'В активных картах пока нет доступных имён.'**
  String get mapSearchMapUnavailable;

  /// No description provided for @mapSearchRefine.
  ///
  /// In ru, this message translates to:
  /// **'Показаны первые 20 результатов. Уточните название.'**
  String get mapSearchRefine;

  /// No description provided for @mapSearchObjects.
  ///
  /// In ru, this message translates to:
  /// **'Улицы и населённые пункты'**
  String get mapSearchObjects;

  /// No description provided for @mapSearchObjectsScope.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по активным скачанным картам и векторным тайлам в кэше. Введите от двух символов.'**
  String get mapSearchObjectsScope;

  /// No description provided for @mapSearchObjectsFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать данные карты. Повторите поиск.'**
  String get mapSearchObjectsFailed;

  /// No description provided for @mapSearchObjectsUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'У активных карт нет доступных векторных данных. Откройте скачанный регион или дождитесь загрузки карты.'**
  String get mapSearchObjectsUnavailable;

  /// No description provided for @mapSearchStreet.
  ///
  /// In ru, this message translates to:
  /// **'Улица'**
  String get mapSearchStreet;

  /// No description provided for @mapSearchSettlement.
  ///
  /// In ru, this message translates to:
  /// **'Населённый пункт'**
  String get mapSearchSettlement;

  /// No description provided for @mapSearchNearPlace.
  ///
  /// In ru, this message translates to:
  /// **'Рядом: {place}'**
  String mapSearchNearPlace(String place);

  /// No description provided for @crsImported.
  ///
  /// In ru, this message translates to:
  /// **'Импортированные системы'**
  String get crsImported;

  /// No description provided for @crsMeter.
  ///
  /// In ru, this message translates to:
  /// **'метр'**
  String get crsMeter;

  /// No description provided for @crsCatalogFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть каталог систем координат.'**
  String get crsCatalogFailed;

  /// No description provided for @crsUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Преобразование этой системы координат пока недоступно.'**
  String get crsUnavailable;

  /// No description provided for @crsImportTitle.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать'**
  String get crsImportTitle;

  /// No description provided for @crsImportDescription.
  ///
  /// In ru, this message translates to:
  /// **'Введите описание системы координат в формате WKT/PROJ или идентификатор EPSG/ESRI/SR-ORG из www.spatialreference.org.'**
  String get crsImportDescription;

  /// No description provided for @crsImportInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Введите описание WKT/PROJ или идентификатор системы координат.'**
  String get crsImportInvalid;

  /// No description provided for @crsImportNetwork.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить описание системы. Проверьте подключение или вставьте WKT/PROJ.'**
  String get crsImportNetwork;

  /// No description provided for @crsImportStorage.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить систему координат. Повторите попытку.'**
  String get crsImportStorage;

  /// No description provided for @crsRemoveMore.
  ///
  /// In ru, this message translates to:
  /// **'Удалить…'**
  String get crsRemoveMore;

  /// No description provided for @crsRemove.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get crsRemove;

  /// No description provided for @crsRemoveTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить импортированные системы'**
  String get crsRemoveTitle;

  /// No description provided for @crsNoImports.
  ///
  /// In ru, this message translates to:
  /// **'Нет импортированных систем координат.'**
  String get crsNoImports;

  /// No description provided for @mapSearchOnScreen.
  ///
  /// In ru, this message translates to:
  /// **'Метки на экране'**
  String get mapSearchOnScreen;

  /// No description provided for @mapSearchLocalOnly.
  ///
  /// In ru, this message translates to:
  /// **'Онлайн-поиск пока не реализован. Доступен поиск по сохранённым меткам.'**
  String get mapSearchLocalOnly;

  /// No description provided for @mapSearchClear.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get mapSearchClear;

  /// No description provided for @mapSearchSubmit.
  ///
  /// In ru, this message translates to:
  /// **'Поиск'**
  String get mapSearchSubmit;

  /// No description provided for @mapSearchNoLocation.
  ///
  /// In ru, this message translates to:
  /// **'У этой метки нет координат.'**
  String get mapSearchNoLocation;

  /// No description provided for @projectionMapNotReady.
  ///
  /// In ru, this message translates to:
  /// **'Карта ещё не готова'**
  String get projectionMapNotReady;

  /// No description provided for @projectionCriteria.
  ///
  /// In ru, this message translates to:
  /// **'Критерий поиска'**
  String get projectionCriteria;

  /// No description provided for @projectionDistance.
  ///
  /// In ru, this message translates to:
  /// **'Расстояние'**
  String get projectionDistance;

  /// No description provided for @projectionBearing.
  ///
  /// In ru, this message translates to:
  /// **'Азимут'**
  String get projectionBearing;

  /// No description provided for @projectionReverseBearing.
  ///
  /// In ru, this message translates to:
  /// **'Обратный азимут'**
  String get projectionReverseBearing;

  /// No description provided for @projectionSingleField.
  ///
  /// In ru, this message translates to:
  /// **'Единое поле (для копирования/вставки)'**
  String get projectionSingleField;

  /// No description provided for @projectionNorthHint.
  ///
  /// In ru, this message translates to:
  /// **'Азимут — от географического севера по часовой стрелке. Обратный азимут задаёт противоположное направление в исходной точке.'**
  String get projectionNorthHint;

  /// No description provided for @projectionGuideHint.
  ///
  /// In ru, this message translates to:
  /// **'Без расстояния создаётся направляющая длиной 100 км.'**
  String get projectionGuideHint;

  /// No description provided for @projectionInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Проверьте ввод: расстояние больше 0 и не больше 20 000 км, азимут от 0 до 360°.'**
  String get projectionInvalid;

  /// No description provided for @projectionSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить результат. Проверьте доступ к хранилищу и повторите.'**
  String get projectionSaveFailed;

  /// No description provided for @projectionSaving.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение…'**
  String get projectionSaving;

  /// No description provided for @projectionGo.
  ///
  /// In ru, this message translates to:
  /// **'Поиск'**
  String get projectionGo;

  /// No description provided for @routingCar.
  ///
  /// In ru, this message translates to:
  /// **'Автомобиль'**
  String get routingCar;

  /// No description provided for @routingBicycle.
  ///
  /// In ru, this message translates to:
  /// **'Велосипед'**
  String get routingBicycle;

  /// No description provided for @routingFoot.
  ///
  /// In ru, this message translates to:
  /// **'Пешеход'**
  String get routingFoot;

  /// No description provided for @routingManual.
  ///
  /// In ru, this message translates to:
  /// **'Начертить'**
  String get routingManual;

  /// No description provided for @routingPosition.
  ///
  /// In ru, this message translates to:
  /// **'Позиция'**
  String get routingPosition;

  /// No description provided for @routingPositions.
  ///
  /// In ru, this message translates to:
  /// **'Позиции маршрута'**
  String get routingPositions;

  /// No description provided for @routingDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get routingDelete;

  /// No description provided for @routingSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить маршрут'**
  String get routingSave;

  /// No description provided for @routingCalculating.
  ///
  /// In ru, this message translates to:
  /// **'Расчёт маршрута…'**
  String get routingCalculating;

  /// No description provided for @routingRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get routingRetry;

  /// No description provided for @routingMinutes.
  ///
  /// In ru, this message translates to:
  /// **'{minutes} мин'**
  String routingMinutes(int minutes);

  /// No description provided for @routingNoRoute.
  ///
  /// In ru, this message translates to:
  /// **'Маршрут по дорогам не найден. Выберите другую позицию или профиль.'**
  String get routingNoRoute;

  /// No description provided for @routingLimit.
  ///
  /// In ru, this message translates to:
  /// **'Достигнут предел запроса. Доступно до 25 позиций; повторите позже или сократите маршрут.'**
  String get routingLimit;

  /// No description provided for @routingInvalidResponse.
  ///
  /// In ru, this message translates to:
  /// **'Сервис вернул некорректный маршрут. Уже построенная часть сохранена в черновике.'**
  String get routingInvalidResponse;

  /// No description provided for @routingUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Расчёт не завершён. Проверьте интернет и повторите.'**
  String get routingUnavailable;

  /// No description provided for @routingManualHint.
  ///
  /// In ru, this message translates to:
  /// **'Позиции соединяются прямыми отрезками без интернета.'**
  String get routingManualHint;

  /// No description provided for @routingSource.
  ///
  /// In ru, this message translates to:
  /// **'Источник маршрутов'**
  String get routingSource;

  /// No description provided for @routingOnlineSource.
  ///
  /// In ru, this message translates to:
  /// **'Онлайн: OSRM / FOSSGIS · © OpenStreetMap'**
  String get routingOnlineSource;

  /// No description provided for @routingOnlineNotice.
  ///
  /// In ru, this message translates to:
  /// **'Расчёт по дорогам требует интернета. Координаты выбранных позиций передаются сервису FOSSGIS (OSRM), где запросы записываются в журнал. Карты и данные дорог: © OpenStreetMap contributors.'**
  String get routingOnlineNotice;

  /// No description provided for @routingFixMap.
  ///
  /// In ru, this message translates to:
  /// **'Исправить карту'**
  String get routingFixMap;

  /// No description provided for @routingLinkFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть ссылку.'**
  String get routingLinkFailed;

  /// No description provided for @routingDeferred.
  ///
  /// In ru, this message translates to:
  /// **'Автомаршрутизация пока не реализована.'**
  String get routingDeferred;

  /// No description provided for @measurementPositions.
  ///
  /// In ru, this message translates to:
  /// **'Позиции измерения'**
  String get measurementPositions;

  /// No description provided for @measurementSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить измерение'**
  String get measurementSave;

  /// No description provided for @measurementFinish.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить и закрыть'**
  String get measurementFinish;

  /// No description provided for @measurementHelpTitle.
  ///
  /// In ru, this message translates to:
  /// **'Помощь с измерением'**
  String get measurementHelpTitle;

  /// No description provided for @measurementHelpContent.
  ///
  /// In ru, this message translates to:
  /// **'Переместите карту. Расстояние и азимут считаются от последней точки до прицела. Нажмите «Позиция», чтобы добавить точку, или «Удалить», чтобы убрать последнюю. Кнопка поиска переносит прицел к найденному месту. Сохраните измерение, чтобы оставить линию на карте.'**
  String get measurementHelpContent;

  /// No description provided for @measurementSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить измерение. Черновик сохранён, повторите запись.'**
  String get measurementSaveFailed;

  /// No description provided for @measurementClear.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get measurementClear;

  /// No description provided for @measurementClearQuestion.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить текущее измерение?'**
  String get measurementClearQuestion;

  /// No description provided for @measurementNoElevation.
  ///
  /// In ru, this message translates to:
  /// **'Нет данных высоты'**
  String get measurementNoElevation;

  /// No description provided for @measurementEditHeight.
  ///
  /// In ru, this message translates to:
  /// **'Задать высоту'**
  String get measurementEditHeight;

  /// No description provided for @measurementHeightMeters.
  ///
  /// In ru, this message translates to:
  /// **'Высота, м'**
  String get measurementHeightMeters;

  /// No description provided for @measurementHeightManual.
  ///
  /// In ru, this message translates to:
  /// **'вручную'**
  String get measurementHeightManual;

  /// No description provided for @measurementHeightDem.
  ///
  /// In ru, this message translates to:
  /// **'DEM'**
  String get measurementHeightDem;

  /// No description provided for @measurementHeightInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Введите высоту от −12 000 до 100 000 м.'**
  String get measurementHeightInvalid;

  /// No description provided for @measurementPointCount.
  ///
  /// In ru, this message translates to:
  /// **'{count} точ.'**
  String measurementPointCount(int count);

  /// No description provided for @measurementRise.
  ///
  /// In ru, this message translates to:
  /// **'Перепад'**
  String get measurementRise;

  /// No description provided for @measurementLastLeg.
  ///
  /// In ru, this message translates to:
  /// **'Последний отрезок'**
  String get measurementLastLeg;

  /// No description provided for @measurementDemHint.
  ///
  /// In ru, this message translates to:
  /// **'Высоты: локальные DEM. Ввод вручную — через список позиций.'**
  String get measurementDemHint;

  /// No description provided for @measurementApply.
  ///
  /// In ru, this message translates to:
  /// **'Применить'**
  String get measurementApply;

  /// No description provided for @pointInfoCoordinates.
  ///
  /// In ru, this message translates to:
  /// **'Координаты'**
  String get pointInfoCoordinates;

  /// No description provided for @pointInfoDeclination.
  ///
  /// In ru, this message translates to:
  /// **'Склонен.'**
  String get pointInfoDeclination;

  /// No description provided for @pointInfoElevation.
  ///
  /// In ru, this message translates to:
  /// **'Высота'**
  String get pointInfoElevation;

  /// No description provided for @pointInfoCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get pointInfoCopy;

  /// No description provided for @copyLatitudeLongitude.
  ///
  /// In ru, this message translates to:
  /// **'Широта, Долгота'**
  String get copyLatitudeLongitude;

  /// No description provided for @copyLocationPreview.
  ///
  /// In ru, this message translates to:
  /// **'Предварительный просмотр'**
  String get copyLocationPreview;

  /// No description provided for @copyElementCopied.
  ///
  /// In ru, this message translates to:
  /// **'Элемент скопирован.'**
  String get copyElementCopied;

  /// No description provided for @copyClipboardFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось скопировать в буфер обмена.'**
  String get copyClipboardFailed;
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
    'that was used.',
  );
}

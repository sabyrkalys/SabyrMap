// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get targetTab => 'Цель и линия';

  @override
  String get unitsTab => 'Единицы';

  @override
  String get displayTab => 'Отображение';

  @override
  String get advancedTab => 'Дополнительно';

  @override
  String get search => 'Поиск настроек';

  @override
  String get preview => 'Предпросмотр';

  @override
  String get lineVisible => 'Линия до цели';

  @override
  String get lineColor => 'Цвет линии';

  @override
  String get lineWidth => 'Толщина линии';

  @override
  String get linePattern => 'Стиль линии';

  @override
  String get solid => 'Сплошная';

  @override
  String get dashed => 'Штриховая';

  @override
  String get dotted => 'Пунктир';

  @override
  String get unitsDistance => 'Формат расстояния';

  @override
  String get metricAuto => 'Метры и километры';

  @override
  String get meters => 'Метры';

  @override
  String get kilometers => 'Километры';

  @override
  String get feet => 'Футы';

  @override
  String get miles => 'Мили';

  @override
  String get shortPrecision => 'Знаков для метров и футов';

  @override
  String get longPrecision => 'Знаков для километров и миль';

  @override
  String get bearingPrecision => 'Знаков азимута';

  @override
  String get targetStatus => 'Статус цели';

  @override
  String get labelPosition => 'Положение подписи у цели';

  @override
  String get right => 'Справа';

  @override
  String get left => 'Слева';

  @override
  String get top => 'Сверху';

  @override
  String get dashLength => 'Длина штриха';

  @override
  String get gapLength => 'Интервал штрихов';

  @override
  String get dotRadius => 'Радиус точки цели';

  @override
  String get labelOffset => 'Отступ подписи';

  @override
  String get earthRadius => 'Радиус Земли, м';

  @override
  String get reset => 'Сбросить к умолчаниям';

  @override
  String get resetConfirm =>
      'Сбросить настройки линии и единиц к значениям по умолчанию?';

  @override
  String get cancel => 'Отмена';

  @override
  String get confirmReset => 'Сбросить';

  @override
  String get export => 'Экспортировать конфиг';

  @override
  String get exported => 'Конфигурация экспортирована';

  @override
  String get exportCancelled => 'Экспорт отменён';

  @override
  String get settingsError => 'Не удалось сохранить настройки';

  @override
  String get configFile => 'Файл конфигурации';

  @override
  String get noResults => 'Настройки не найдены';

  @override
  String get unknown => 'Неизвестная настройка';

  @override
  String get mapPointInformation => 'Информация';

  @override
  String get mapSetTarget => 'Задать цель';

  @override
  String get close => 'Закрыть';

  @override
  String get saved => 'Настройки сохранены';

  @override
  String get chooseColor => 'Выберите цвет';

  @override
  String get invalidValue => 'Недопустимое значение';

  @override
  String get apply => 'Применить';

  @override
  String get restartNotRequired => 'Изменения применяются сразу';

  @override
  String get openSettings => 'Открыть настройки';

  @override
  String get previewDistance => '1,23 км';

  @override
  String get centerCoordinates => 'Координаты центра экрана';

  @override
  String get coordinateSystem => 'Система координат';

  @override
  String get wgs84 => 'WGS84';

  @override
  String get sk42 => 'СК-42';

  @override
  String get unitDp => 'dp';

  @override
  String get unitMeters => 'м';

  @override
  String get defaultColor => 'Основной розовый';

  @override
  String get circularScale => 'Круговая масштабная линейка';

  @override
  String get nightMode => 'Ночной режим';

  @override
  String get lineSection => 'Линия цели';

  @override
  String get labelSection => 'Подпись';

  @override
  String get configSection => 'Конфиг и сброс';

  @override
  String get labelFontSize => 'Размер шрифта подписи';

  @override
  String get enabled => 'Включено';

  @override
  String get disabled => 'Выключено';

  @override
  String get bearingUnit => 'Азимут';

  @override
  String get bearingDegrees => 'Градусы (360°)';

  @override
  String get bearingGradians => 'Грады (400 g)';

  @override
  String get bearingMils => 'Милы (6400)';

  @override
  String get generalSection => 'Общие';

  @override
  String get mapSection => 'Экран';

  @override
  String get markersSection => 'Метки';

  @override
  String get locationSection => 'Местоположение';

  @override
  String get trackSection => 'Запись трека';

  @override
  String get orientationSection => 'Ориентирование';

  @override
  String get locationSearchKeywords =>
      'местоположение дополнительный координаты utm mgrs ск-42';

  @override
  String get formatLocation => 'Формат местоположения';

  @override
  String get additionalLocation => 'Доп. формат местоположения';

  @override
  String get formatArea => 'Формат площади';

  @override
  String get slope => 'Уклон';

  @override
  String get pressure => 'Давление';

  @override
  String get northReference => 'Направление на север';

  @override
  String get cachePath => 'Путь к кэшу карт';

  @override
  String get hideStatusBarDescription =>
      'Для временного выхода из полноэкранного режима карты и отображения строки состояния коснитесь кнопки главного меню.';

  @override
  String get hideStatusBar => 'Скрыть строку состояния';

  @override
  String get immersiveMode => 'Режим погружения';

  @override
  String get onLockScreenDescription =>
      'Для доступа к приложению разблокировка экрана не требуется.';

  @override
  String get onLockScreen => 'На заблокированном экране';

  @override
  String get keepScreenOnDescription =>
      'Никогда не отключать экран в режиме просмотра карты.';

  @override
  String get keepScreenOn => 'Экран всегда включён';

  @override
  String get confirmExitDescription => 'Запросить разрешение на выход.';

  @override
  String get exitQuestion => 'Выйти из приложения?';

  @override
  String get exitNo => 'НЕТ';

  @override
  String get exitYes => 'ДА';

  @override
  String get confirmExit => 'Подтверждать выход';

  @override
  String get detailLevel => 'Уровень детализации';

  @override
  String get menuBarAppearance => 'Вид панели меню';

  @override
  String get menuBarAppearanceDescription =>
      'Расположение, размер, прозрачность и скругление';

  @override
  String get menuBarPosition => 'Расположение';

  @override
  String get menuBarTransparency => 'Прозрачность';

  @override
  String get menuBarRounding => 'Скругление';

  @override
  String get menuBarNone => 'Нет';

  @override
  String get menuBarFull => 'Да';

  @override
  String get panelStatusStyle => 'Стиль статус-панелей';

  @override
  String get gridStyle => 'Вид координатных сеток';

  @override
  String get gridStyleDescription =>
      'Плотность сетки и подписи вспомогательных линий';

  @override
  String get gridDensity => 'Уровень плотности';

  @override
  String get gridDensityLow => 'Низкий';

  @override
  String get gridDensityMedium => 'Средний';

  @override
  String get gridDensityHigh => 'Высокий';

  @override
  String get gridAuxiliaryLabels =>
      'Показывать подписи на вспомогательных линиях';

  @override
  String get longPressMap => 'Долгое нажатие на карту';

  @override
  String get zoomControls => 'Управление масштабом';

  @override
  String get zoomControlsDescription =>
      'Выбрать инструменты управления масштабом карты.';

  @override
  String get zoomButtons => 'Кнопки';

  @override
  String get zoomSlider => 'Слайдер';

  @override
  String get zoomTapHint =>
      'Дважды коснитесь одной точки карты, чтобы приблизить её. Два касания в разных точках уменьшают масштаб.';

  @override
  String get zoomVolumeButtons => 'Масштабировать кнопками громкости';

  @override
  String get zoomSnap =>
      'Подгонять масштаб к ближайшему уровню после жеста или слайдера';

  @override
  String get zoomHoldDetail =>
      'Менять уровень детализации долгим нажатием кнопок +/−';

  @override
  String get pinchZoom => 'Масштабирование жестом';

  @override
  String get pinchZoomDescription =>
      'Сводите и разводите два пальца, чтобы изменить масштаб карты.';

  @override
  String get rotateGesture => 'Поворот карты жестом';

  @override
  String get rotateGestureDescription => 'Поворачивайте карту двумя пальцами.';

  @override
  String get perspectiveMap => 'Перспективный вид карты';

  @override
  String get perspectiveMapDescription =>
      'Проведите двумя пальцами вниз для наклона карты, вверх для вида сверху.';

  @override
  String get tripComputerAutostart => 'Автостарт путевого компьютера';

  @override
  String get tripComputerAutostartDescription =>
      'Проведите двумя пальцами вниз по карте, чтобы открыть путевой компьютер.';

  @override
  String get tripComputer => 'Путевой компьютер';

  @override
  String get tripLocation => 'Геолокация';

  @override
  String get tripTravel => 'Пройдено';

  @override
  String get tripProfile => 'Профиль';

  @override
  String get tripLocationAccess => 'Разрешить геолокацию';

  @override
  String get tripLocationHint =>
      'Включите геолокацию для показа текущего положения.';

  @override
  String get tripLocationWaiting => 'Ожидание координат…';

  @override
  String get tripSpeed => 'Скорость';

  @override
  String get tripAccuracy => 'Точность';

  @override
  String get tripAltitude => 'Высота';

  @override
  String get tripDistance => 'Расстояние';

  @override
  String get tripDuration => 'Время в пути';

  @override
  String get tripNoRecording => 'Запишите трек, чтобы увидеть данные о пути.';

  @override
  String get tripRecord => 'Записать трек';

  @override
  String get tripStopRecording => 'Остановить запись';

  @override
  String get tripSpeedUnit => 'км/ч';

  @override
  String get markerSize => 'Размер меток';

  @override
  String get markerSizeDescription =>
      'Размер точек, значков, текста и линий треков на карте.';

  @override
  String get markerSizeVerySmall => 'Очень мелкий';

  @override
  String get markerSizeSmall => 'Мелкий';

  @override
  String get markerSizeMedium => 'Средний';

  @override
  String get markerSizeLarge => 'Крупный';

  @override
  String get markerSizeVeryLarge => 'Очень крупный';

  @override
  String get markerColor => 'Цвет меток';

  @override
  String get markerColorDescription =>
      'Основной цвет и непрозрачность меток на карте.';

  @override
  String get targetColor => 'Цвет цели';

  @override
  String get targetColorDescription =>
      'Цвет и непрозрачность линии, метки и подписи цели на карте.';

  @override
  String get trackStyle => 'Стиль треков';

  @override
  String get trackStyleDescription =>
      'Параметры отображения на карте записанных треков.';

  @override
  String get trackTimeBounds => 'Границы времени записи трека';

  @override
  String get trackShowEvents => 'Показать события';

  @override
  String get trackMinimum => 'Мин.';

  @override
  String get trackMaximum => 'Макс.';

  @override
  String trackPause(int minutes) {
    return 'Остановка · $minutes мин';
  }

  @override
  String get markerOutlines => 'Контуры меток';

  @override
  String get markerOutlinesDescription =>
      'Очертить контуры меток, отображаемых на карте.';

  @override
  String get markerShadows => 'Тени от меток';

  @override
  String get markerShadowsDescription =>
      'Добавить тени от меток, отображаемых на карте.';

  @override
  String get directionOfTravel => 'Направление движения';

  @override
  String get autoReturn => 'Автовозврат в центр экрана';

  @override
  String get previousLocations => 'Предыдущие местоположения';

  @override
  String get backgroundDisable => 'Отключение в фоновом режиме';

  @override
  String get egm96 => 'EGM96 корректировка GNSS';

  @override
  String get lossWarning => 'Предупреждение о потере сигнала';

  @override
  String get movementMode => 'Режим движения';

  @override
  String get resetStatistics => 'Сбросить статистику';

  @override
  String get console => 'Консоль';

  @override
  String get compassHeading => 'Курс по компасу';

  @override
  String get notImplemented => 'Пока не реализовано';

  @override
  String get coordinatesGroup => 'Координаты';

  @override
  String get worldGroup => 'World';

  @override
  String get russiaGroup => 'Russian';

  @override
  String get otherOptions => 'Другие варианты';

  @override
  String get importLabel => 'Импортировать…';

  @override
  String get latitudeDegrees => 'Широта/Долгота (Град.)';

  @override
  String get latitudeMinutes => 'Широта/Долгота (Град. Мин.)';

  @override
  String get latitudeSeconds => 'Широта/Долгота (Град. Мин. Сек.)';

  @override
  String get metricReference => 'Метрический (м, км)';

  @override
  String get metricFeetAltitude => 'Метрический (м, км, высота в футах)';

  @override
  String get englishFeetMiles => 'Английский (ft, mi)';

  @override
  String get englishDecimalMiles => 'Английский (ft, десятичные мили)';

  @override
  String get englishFeetYardsMiles => 'Английский (ft, yd, mi)';

  @override
  String get englishChains => 'Английский (ft, yd, ch, mi)';

  @override
  String get englishMetricAltitude =>
      'Английский (ft, yd, mi, высота в метрах)';

  @override
  String get nauticalMeters => 'Морской (м, nmi)';

  @override
  String get nauticalFeet => 'Морской (ft, nmi)';

  @override
  String get areaMetric => 'Метрический (м², км²)';

  @override
  String get areaAres => 'Метрический (м², а, км²)';

  @override
  String get areaHectares => 'Метрический (м², а, га, км²)';

  @override
  String get areaEnglish => 'Английский (ft², acre, mi²)';

  @override
  String get areaEnglishYards => 'Английский (ft², yd², acre, mi²)';

  @override
  String get areaNauticalMetric => 'Морской (м², nmi²)';

  @override
  String get areaNauticalFeet => 'Морской (ft², nmi²)';

  @override
  String get bearingSigned => 'Градусы (±180°)';

  @override
  String get bearingQuadrants => 'Градусы (Румбы)';

  @override
  String get gradiansSigned => 'Грады (±200 g)';

  @override
  String get milsExact => 'Тысячные (Exact, 6283 m)';

  @override
  String get milsNato => 'Тысячные (NATO, 6400 m)';

  @override
  String get milsWarsaw => 'Тысячные (Warsaw Pact, 6000 m)';

  @override
  String get milsSwedish => 'Тысячные (Swedish “Streck”, 6300 m)';

  @override
  String get slopeGlideRatio => 'Коэффициент планирования (LD)';

  @override
  String get slopePercent => 'Проценты (%)';

  @override
  String get slopeDegrees => 'Градусы (°)';

  @override
  String get noneOption => 'Нет';

  @override
  String get coordinateGrid => 'Координатная сетка';

  @override
  String get sk42Full => 'СК-42 (Gauss-Kruger zones)';

  @override
  String get russiaPolar => 'Russia Polar Stereographic';

  @override
  String get mskStPetersburg => 'МСК-1964 СПб Санкт-Петербург';

  @override
  String get republicAdygea => 'Республика Адыгея';

  @override
  String get republicBashkortostan => 'Республика Башкортостан';

  @override
  String get republicBuryatia => 'Республика Бурятия';

  @override
  String get republicAltai => 'Республика Алтай';

  @override
  String get pressureHpa => 'Гектопаскали/Миллибары (гПа)';

  @override
  String get pressureMmhg => 'Миллиметры ртутного столба (мм рт. ст.)';

  @override
  String get pressureInhg => 'Дюймы ртутного столба (дюйм рт. ст.)';

  @override
  String get northTrue => 'Истинный (географический) север';

  @override
  String get northGrid => 'Координатный север';

  @override
  String get northMagnetic => 'Магнитный север';

  @override
  String get detailVeryLow => 'Очень низкий (1:4)';

  @override
  String get detailLow => 'Низкий (1:3)';

  @override
  String get detailMedium => 'Средний (1:2)';

  @override
  String get detailHigh => 'Высокий (1:1.5, по умолчанию)';

  @override
  String get detailVeryHigh => 'Очень высокий (1:1)';

  @override
  String get statusSize => 'Размер';

  @override
  String get sizeVerySmall => 'Очень мелкий';

  @override
  String get sizeSmall => 'Мелкий';

  @override
  String get sizeMedium => 'Средний';

  @override
  String get sizeLarge => 'Крупный';

  @override
  String get sizeVeryLarge => 'Очень крупный';

  @override
  String get statusOptions => 'Опции';

  @override
  String get colorLabel => 'Цвет';

  @override
  String get colorBefore => 'Было';

  @override
  String get colorAfter => 'Стало';

  @override
  String get opacityLabel => 'Непрозрачность';

  @override
  String get resetAction => 'Сбросить';

  @override
  String get okAction => 'ОК';

  @override
  String get mapCopyCoordinates => 'Копировать координаты';

  @override
  String get mapCoordinatesCopied => 'Координаты скопированы';

  @override
  String get mapCreateMarker => 'Создать метку';

  @override
  String get mapCenterHere => 'Центрировать сюда';

  @override
  String get longPressMapOnly => 'Показать только карту';

  @override
  String get longPressTarget => 'Задать цель/Убрать цель';

  @override
  String get longPressScreensaver => 'Скринсейвер';

  @override
  String get longPressDetailUp => 'Уровень детализации (+)';

  @override
  String get longPressDetailDown => 'Уровень детализации (-)';

  @override
  String get longPressWaypoint => 'Быстрая путевая точка';

  @override
  String get longPressPhoto => 'Фототочка';

  @override
  String get longPressAudio => 'Аудиоточка';

  @override
  String get waypointRecording => 'Запись аудио';

  @override
  String get waypointFinishRecording => 'Сохранить запись';

  @override
  String get waypointPlayAudio => 'Воспроизвести запись';

  @override
  String get waypointStopAudio => 'Остановить воспроизведение';

  @override
  String get waypointCameraPermission =>
      'Разрешите доступ к камере, чтобы снять фото для точки.';

  @override
  String get waypointMicrophonePermission =>
      'Разрешите доступ к микрофону, чтобы записать аудио для точки.';

  @override
  String get waypointEditParameters => 'Редактировать параметры';

  @override
  String get waypointPickGallery => 'Выбрать из галереи';

  @override
  String get waypointDetachPhoto => 'Убрать снимок из метки';

  @override
  String get waypointEditAudio => 'Аудиозапись';

  @override
  String get waypointRecordAgain => 'Записать аудио';

  @override
  String get waypointDetachAudio => 'Убрать аудио из метки';

  @override
  String get waypointEditCourse => 'Азимут (°)';

  @override
  String get waypointInvalidCourse => 'Введите угол от 0 до 360°.';

  @override
  String get waypointPhotoImage => 'Изображение';

  @override
  String get waypointPhotoOpenFailed => 'Не удалось открыть фотографию.';

  @override
  String get waypointPhotoParent => 'Открыть родительский файл меток';

  @override
  String get waypointPhotoFailed => 'Не удалось снять фото.';

  @override
  String get waypointPictureWriteFailed =>
      'Фото сохранено в метке. Не удалось записать отдельный JPEG в папку «Изображения».';

  @override
  String get waypointAudioWriteFailed =>
      'Аудиозапись сохранена в метке. Не удалось записать отдельный M4A в папку «Аудио».';

  @override
  String get waypointAudioFailed => 'Не удалось сохранить запись.';

  @override
  String get waypointPlaybackFailed => 'Не удалось воспроизвести запись.';

  @override
  String get screensaverExit => 'Выйти из скринсейвера';

  @override
  String get englishMetersMiles => 'Английский (м, mi, высота в метрах)';

  @override
  String get distanceImperial => 'Имперский (фут, миля)';

  @override
  String get distanceNautical => 'Морской (м, мор. миля)';

  @override
  String get apexInboxTitle => 'Полученные файлы Apex';

  @override
  String get apexInboxBack => 'Назад';

  @override
  String get apexInboxRefresh => 'Обновить';

  @override
  String get apexInboxNoProjects => 'Нет доступных личных проектов Apex.';

  @override
  String get apexInboxEmpty => 'В этом проекте пока нет полученных файлов.';

  @override
  String get apexInboxPartial => 'Показана часть файлов проекта.';

  @override
  String get apexInboxReadError => 'Не удалось загрузить список файлов Apex.';

  @override
  String get apexInboxImportError => 'Не удалось импортировать файл Apex.';

  @override
  String get apexInboxSessionError => 'Войдите в ту же учётную запись Apex.';

  @override
  String get apexInboxImport => 'Импортировать';

  @override
  String get apexInboxImported => 'Импортирован';

  @override
  String get apexInboxAlreadyImported => 'Уже импортирован';

  @override
  String get apexSendTitle => 'Отправить через Apex';

  @override
  String get apexSendLogin => 'Войти через Apex';

  @override
  String get apexSendProject => 'Личный проект';

  @override
  String get apexSendAction => 'Отправить';

  @override
  String get apexSendRetry => 'Повторить';

  @override
  String get apexSendQueued => 'Принят в очередь Apex';

  @override
  String get apexSendQueuedHint =>
      'На втором устройстве откройте «Авторизация → Полученные файлы Apex» и импортируйте файл.';

  @override
  String get apexSendInProgress => 'Отправляется…';

  @override
  String get apexSendChecking => 'Проверка файла и входа…';

  @override
  String get apexSendClose => 'Закрыть';

  @override
  String apexSendFileSize(int bytes) {
    return '$bytes Б';
  }

  @override
  String get apexSendFileTooLarge =>
      'Файл больше 1 МиБ. Уменьшите его и повторите экспорт.';

  @override
  String get apexSendInvalidName =>
      'Apex принимает KML, KMZ, GPX и LDK. Имя файла — до 120 символов, без специальных знаков.';

  @override
  String get apexSendFileUnavailable =>
      'Не удалось прочитать файл. Повторите экспорт или выберите другое место сохранения.';

  @override
  String get apexSendSessionExpired =>
      'Вход истёк. Войдите через Apex и повторите отправку. Выбранный файл сохранён.';

  @override
  String get apexSendAccountChanged =>
      'Учётная запись изменилась. Выберите личный проект заново.';

  @override
  String get apexSendProjectUnavailable =>
      'Проект больше недоступен. Обновите список проектов.';

  @override
  String get apexSendNotConfigured =>
      'Отправка через Apex не настроена в этой сборке приложения.';

  @override
  String get apexSendTransportFailed =>
      'Не удалось отправить файл. Проверьте соединение и нажмите «Повторить».';

  @override
  String get apexSendInvalidAcknowledgement =>
      'Apex не подтвердил постановку файла в очередь. Можно повторить отправку.';

  @override
  String get apexSendCertificateFailed =>
      'Не удалось проверить сертификат Apex. Обратитесь к администратору сервера.';

  @override
  String get apexSendSignInCancelled =>
      'Вход не выполнен. Выбранный файл сохранён.';

  @override
  String get mapToolsTitle => 'Инструменты';

  @override
  String get mapToolsCoordinatesSection => 'КООРДИНАТЫ ЦЕНТРА ЭКРАНА';

  @override
  String get mapToolSearch => 'Поиск на карте';

  @override
  String get mapToolSearchDescription =>
      'Искать названия, координаты и прочее.';

  @override
  String get mapToolNameSearch => 'Поиск по имени';

  @override
  String get mapToolProjectLocation => 'Спроектировать местоположение';

  @override
  String get mapToolAutoRouting => 'Автомаршрутизация';

  @override
  String get mapToolAutoRoutingDescription =>
      'Проложить маршрут по дорогам на карте в автоматическом режиме.';

  @override
  String get mapToolFastRouting => 'Быстрая маршрутизация';

  @override
  String get mapToolMeasure => 'Измерение';

  @override
  String get mapToolMeasureDescription =>
      'Измерить расстояние и азимут между точками.';

  @override
  String get mapToolSlope => 'Уклон';

  @override
  String get mapToolSlopeDescription => 'Рассчитать уклоны между точками.';

  @override
  String get mapToolProximityAlert => 'Оповещение о сближении';

  @override
  String get mapToolProximityAlertDescription =>
      'Получать звуковые уведомления о приближении к этому месту.';

  @override
  String get mapToolInfo => 'Информация';

  @override
  String get mapToolOpenWith => 'Открыть с помощью';

  @override
  String get mapToolShare => 'Поделиться';

  @override
  String get mapToolCopy => 'Копировать';

  @override
  String get mapSearchWgs84 => 'WGS 84';

  @override
  String get mapSearchSk42 => 'СК-42';

  @override
  String get mapSearchLandmarks => 'Мои метки';

  @override
  String get mapSearchCoordinates => 'Координаты';

  @override
  String get mapSearchInvalid => 'Проверьте координаты и выбранную систему.';

  @override
  String get mapSearchGo => 'Перейти';

  @override
  String get mapSearchName => 'Название метки';

  @override
  String get mapSearchNoResults => 'Совпадений не найдено.';

  @override
  String get mapSearchPrimaryResults => 'Основные результаты';

  @override
  String get mapSearchOtherResults => 'Другие результаты';

  @override
  String get mapSearchShowAll => 'Показать все';

  @override
  String get mapSearchMapUnavailable =>
      'В активных картах пока нет доступных имён.';

  @override
  String get mapSearchRefine =>
      'Показаны первые 20 результатов. Уточните название.';

  @override
  String get mapSearchObjects => 'Улицы и населённые пункты';

  @override
  String get mapSearchObjectsScope =>
      'Поиск по активным скачанным картам и векторным тайлам в кэше. Введите от двух символов.';

  @override
  String get mapSearchObjectsFailed =>
      'Не удалось прочитать данные карты. Повторите поиск.';

  @override
  String get mapSearchObjectsUnavailable =>
      'У активных карт нет доступных векторных данных. Откройте скачанный регион или дождитесь загрузки карты.';

  @override
  String get mapSearchStreet => 'Улица';

  @override
  String get mapSearchSettlement => 'Населённый пункт';

  @override
  String mapSearchNearPlace(String place) {
    return 'Рядом: $place';
  }

  @override
  String get crsImported => 'Импортированные системы';

  @override
  String get crsMeter => 'метр';

  @override
  String get crsCatalogFailed => 'Не удалось открыть каталог систем координат.';

  @override
  String get crsUnavailable =>
      'Преобразование этой системы координат пока недоступно.';

  @override
  String get crsImportTitle => 'Импортировать';

  @override
  String get crsImportDescription =>
      'Введите описание системы координат в формате WKT/PROJ или идентификатор EPSG/ESRI/SR-ORG из www.spatialreference.org.';

  @override
  String get crsImportInvalid =>
      'Введите описание WKT/PROJ или идентификатор системы координат.';

  @override
  String get crsImportNetwork =>
      'Не удалось загрузить описание системы. Проверьте подключение или вставьте WKT/PROJ.';

  @override
  String get crsImportStorage =>
      'Не удалось сохранить систему координат. Повторите попытку.';

  @override
  String get crsRemoveMore => 'Удалить…';

  @override
  String get crsRemove => 'Удалить';

  @override
  String get crsRemoveTitle => 'Удалить импортированные системы';

  @override
  String get crsNoImports => 'Нет импортированных систем координат.';

  @override
  String get mapSearchOnScreen => 'Метки на экране';

  @override
  String get mapSearchLocalOnly =>
      'Онлайн-поиск пока не реализован. Доступен поиск по сохранённым меткам.';

  @override
  String get mapSearchClear => 'Удалить';

  @override
  String get mapSearchSubmit => 'Поиск';

  @override
  String get mapSearchNoLocation => 'У этой метки нет координат.';

  @override
  String get projectionMapNotReady => 'Карта ещё не готова';

  @override
  String get projectionCriteria => 'Критерий поиска';

  @override
  String get projectionDistance => 'Расстояние';

  @override
  String get projectionBearing => 'Азимут';

  @override
  String get projectionReverseBearing => 'Обратный азимут';

  @override
  String get projectionSingleField => 'Единое поле (для копирования/вставки)';

  @override
  String get projectionNorthHint =>
      'Азимут — от географического севера по часовой стрелке. Обратный азимут задаёт противоположное направление в исходной точке.';

  @override
  String get projectionGuideHint =>
      'Без расстояния создаётся направляющая длиной 100 км.';

  @override
  String get projectionInvalid =>
      'Проверьте ввод: расстояние больше 0 и не больше 20 000 км, азимут от 0 до 360°.';

  @override
  String get projectionSaveFailed =>
      'Не удалось сохранить результат. Проверьте доступ к хранилищу и повторите.';

  @override
  String get projectionSaving => 'Сохранение…';

  @override
  String get projectionGo => 'Поиск';

  @override
  String get routingCar => 'Автомобиль';

  @override
  String get routingBicycle => 'Велосипед';

  @override
  String get routingFoot => 'Пешеход';

  @override
  String get routingManual => 'Начертить';

  @override
  String get routingPosition => 'Позиция';

  @override
  String get routingPositions => 'Позиции маршрута';

  @override
  String get routingDelete => 'Удалить';

  @override
  String get routingSave => 'Сохранить маршрут';

  @override
  String get routingCalculating => 'Расчёт маршрута…';

  @override
  String get routingRetry => 'Повторить';

  @override
  String routingMinutes(int minutes) {
    return '$minutes мин';
  }

  @override
  String get routingNoRoute =>
      'Маршрут по дорогам не найден. Выберите другую позицию или профиль.';

  @override
  String get routingLimit =>
      'Достигнут предел запроса. Доступно до 25 позиций; повторите позже или сократите маршрут.';

  @override
  String get routingInvalidResponse =>
      'Сервис вернул некорректный маршрут. Уже построенная часть сохранена в черновике.';

  @override
  String get routingUnavailable =>
      'Расчёт не завершён. Проверьте интернет и повторите.';

  @override
  String get routingManualHint =>
      'Позиции соединяются прямыми отрезками без интернета.';

  @override
  String get routingSource => 'Источник маршрутов';

  @override
  String get routingOnlineSource => 'Онлайн: OSRM / FOSSGIS · © OpenStreetMap';

  @override
  String get routingOnlineNotice =>
      'Расчёт по дорогам требует интернета. Координаты выбранных позиций передаются сервису FOSSGIS (OSRM), где запросы записываются в журнал. Карты и данные дорог: © OpenStreetMap contributors.';

  @override
  String get routingFixMap => 'Исправить карту';

  @override
  String get routingLinkFailed => 'Не удалось открыть ссылку.';

  @override
  String get routingDeferred => 'Автомаршрутизация пока не реализована.';

  @override
  String get measurementPositions => 'Позиции измерения';

  @override
  String get measurementSave => 'Сохранить измерение';

  @override
  String get measurementFinish => 'Сохранить и закрыть';

  @override
  String get measurementHelpTitle => 'Помощь с измерением';

  @override
  String get measurementHelpContent =>
      'Переместите карту. Расстояние и азимут считаются от последней точки до прицела. Нажмите «Позиция», чтобы добавить точку, или «Удалить», чтобы убрать последнюю. Кнопка поиска переносит прицел к найденному месту. Сохраните измерение, чтобы оставить линию на карте.';

  @override
  String get measurementSaveFailed =>
      'Не удалось сохранить измерение. Черновик сохранён, повторите запись.';

  @override
  String get measurementClear => 'Сбросить';

  @override
  String get measurementClearQuestion => 'Сбросить текущее измерение?';

  @override
  String get measurementNoElevation => 'Нет данных высоты';

  @override
  String get measurementEditHeight => 'Задать высоту';

  @override
  String get measurementHeightMeters => 'Высота, м';

  @override
  String get measurementHeightManual => 'вручную';

  @override
  String get measurementHeightDem => 'DEM';

  @override
  String get measurementHeightInvalid =>
      'Введите высоту от −12 000 до 100 000 м.';

  @override
  String measurementPointCount(int count) {
    return '$count точ.';
  }

  @override
  String get measurementRise => 'Перепад';

  @override
  String get measurementLastLeg => 'Последний отрезок';

  @override
  String get measurementDemHint =>
      'Высоты: локальные DEM. Ввод вручную — через список позиций.';

  @override
  String get measurementApply => 'Применить';

  @override
  String get pointInfoCoordinates => 'Координаты';

  @override
  String get pointInfoDeclination => 'Склонен.';

  @override
  String get pointInfoElevation => 'Высота';

  @override
  String get pointInfoCopy => 'Копировать';

  @override
  String get copyLatitudeLongitude => 'Широта, Долгота';

  @override
  String get copyLocationPreview => 'Предварительный просмотр';

  @override
  String get copyElementCopied => 'Элемент скопирован.';

  @override
  String get copyClipboardFailed => 'Не удалось скопировать в буфер обмена.';
}

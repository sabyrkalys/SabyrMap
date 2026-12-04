// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsTitle => 'Settings';

  @override
  String get targetTab => 'Target and line';

  @override
  String get unitsTab => 'Units';

  @override
  String get displayTab => 'Display';

  @override
  String get advancedTab => 'Advanced';

  @override
  String get search => 'Search settings';

  @override
  String get preview => 'Preview';

  @override
  String get lineVisible => 'Line to target';

  @override
  String get lineColor => 'Line color';

  @override
  String get lineWidth => 'Line width';

  @override
  String get linePattern => 'Line style';

  @override
  String get solid => 'Solid';

  @override
  String get dashed => 'Dashed';

  @override
  String get dotted => 'Dotted';

  @override
  String get unitsDistance => 'Distance format';

  @override
  String get metricAuto => 'Meters and kilometers';

  @override
  String get meters => 'Meters';

  @override
  String get kilometers => 'Kilometers';

  @override
  String get feet => 'Feet';

  @override
  String get miles => 'Miles';

  @override
  String get shortPrecision => 'Decimals for meters and feet';

  @override
  String get longPrecision => 'Decimals for kilometers and miles';

  @override
  String get bearingPrecision => 'Bearing decimals';

  @override
  String get targetStatus => 'Target status';

  @override
  String get labelPosition => 'Label position at target';

  @override
  String get right => 'Right';

  @override
  String get left => 'Left';

  @override
  String get top => 'Above';

  @override
  String get dashLength => 'Dash length';

  @override
  String get gapLength => 'Dash gap';

  @override
  String get dotRadius => 'Target dot radius';

  @override
  String get labelOffset => 'Label offset';

  @override
  String get earthRadius => 'Earth radius, m';

  @override
  String get reset => 'Reset to defaults';

  @override
  String get resetConfirm => 'Reset target line and unit settings to defaults?';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirmReset => 'Reset';

  @override
  String get export => 'Export config';

  @override
  String get exported => 'Config exported';

  @override
  String get exportCancelled => 'Export canceled';

  @override
  String get settingsError => 'Could not save settings';

  @override
  String get configFile => 'Configuration file';

  @override
  String get noResults => 'No matching settings';

  @override
  String get unknown => 'Unknown setting';

  @override
  String get mapPointInformation => 'Information';

  @override
  String get mapSetTarget => 'Set target';

  @override
  String get close => 'Close';

  @override
  String get saved => 'Settings saved';

  @override
  String get chooseColor => 'Choose color';

  @override
  String get invalidValue => 'Invalid value';

  @override
  String get apply => 'Apply';

  @override
  String get restartNotRequired => 'Changes apply immediately';

  @override
  String get openSettings => 'Open settings';

  @override
  String get previewDistance => '1.23 km';

  @override
  String get centerCoordinates => 'Center coordinates';

  @override
  String get coordinateSystem => 'Coordinate system';

  @override
  String get wgs84 => 'WGS84';

  @override
  String get sk42 => 'SK-42';

  @override
  String get unitDp => 'dp';

  @override
  String get unitMeters => 'm';

  @override
  String get defaultColor => 'Default pink';

  @override
  String get circularScale => 'Circular scale';

  @override
  String get nightMode => 'Night mode';

  @override
  String get lineSection => 'Target line';

  @override
  String get labelSection => 'Label';

  @override
  String get configSection => 'Config and reset';

  @override
  String get labelFontSize => 'Label font size';

  @override
  String get enabled => 'On';

  @override
  String get disabled => 'Off';

  @override
  String get bearingUnit => 'Azimuth';

  @override
  String get bearingDegrees => 'Degrees (360°)';

  @override
  String get bearingGradians => 'Gradians (400 g)';

  @override
  String get bearingMils => 'Mils (6400)';

  @override
  String get generalSection => 'General';

  @override
  String get mapSection => 'Display';

  @override
  String get markersSection => 'Landmarks';

  @override
  String get locationSection => 'Location';

  @override
  String get trackSection => 'Track recording';

  @override
  String get orientationSection => 'Orientation';

  @override
  String get locationSearchKeywords =>
      'location additional coordinates utm mgrs sk-42';

  @override
  String get formatLocation => 'Location format';

  @override
  String get additionalLocation => 'Additional location format';

  @override
  String get formatArea => 'Area format';

  @override
  String get slope => 'Slope';

  @override
  String get pressure => 'Pressure';

  @override
  String get northReference => 'North reference';

  @override
  String get cachePath => 'Map cache location';

  @override
  String get hideStatusBarDescription =>
      'Tap the main menu button to temporarily show the status bar over the map.';

  @override
  String get hideStatusBar => 'Hide status bar';

  @override
  String get immersiveMode => 'Immersive mode';

  @override
  String get onLockScreenDescription =>
      'Access the app without unlocking the screen.';

  @override
  String get onLockScreen => 'Show on lock screen';

  @override
  String get keepScreenOnDescription =>
      'Never turn off the screen while viewing the map.';

  @override
  String get keepScreenOn => 'Keep screen on';

  @override
  String get confirmExitDescription => 'Ask for confirmation before exiting.';

  @override
  String get exitQuestion => 'Exit the application?';

  @override
  String get exitNo => 'NO';

  @override
  String get exitYes => 'YES';

  @override
  String get confirmExit => 'Confirm exit';

  @override
  String get detailLevel => 'Level of detail';

  @override
  String get menuBarAppearance => 'Menu bar appearance';

  @override
  String get menuBarAppearanceDescription =>
      'Position, size, transparency, and rounding';

  @override
  String get menuBarPosition => 'Position';

  @override
  String get menuBarTransparency => 'Transparency';

  @override
  String get menuBarRounding => 'Rounding';

  @override
  String get menuBarNone => 'No';

  @override
  String get menuBarFull => 'Yes';

  @override
  String get panelStatusStyle => 'Status panel style';

  @override
  String get gridStyle => 'Coordinate grid style';

  @override
  String get gridStyleDescription => 'Grid density and auxiliary line labels';

  @override
  String get gridDensity => 'Density';

  @override
  String get gridDensityLow => 'Low';

  @override
  String get gridDensityMedium => 'Medium';

  @override
  String get gridDensityHigh => 'High';

  @override
  String get gridAuxiliaryLabels => 'Show labels on auxiliary lines';

  @override
  String get longPressMap => 'Long press on map';

  @override
  String get zoomControls => 'Zoom controls';

  @override
  String get zoomControlsDescription => 'Choose how to control map zoom.';

  @override
  String get zoomButtons => 'Buttons';

  @override
  String get zoomSlider => 'Slider';

  @override
  String get zoomTapHint =>
      'Tap the same spot twice to zoom in. Tap two different spots to zoom out.';

  @override
  String get zoomVolumeButtons => 'Zoom with the volume buttons';

  @override
  String get zoomSnap =>
      'Snap to the nearest zoom level after using a gesture or the slider';

  @override
  String get zoomHoldDetail =>
      'Change detail level by holding the +/− zoom buttons';

  @override
  String get pinchZoom => 'Pinch to zoom';

  @override
  String get pinchZoomDescription =>
      'Move two fingers together or apart to zoom the map.';

  @override
  String get rotateGesture => 'Rotate map by gesture';

  @override
  String get rotateGestureDescription => 'Turn two fingers to rotate the map.';

  @override
  String get perspectiveMap => 'Perspective map view';

  @override
  String get perspectiveMapDescription =>
      'Slide two fingers down to tilt the map and up to return to top view.';

  @override
  String get tripComputerAutostart => 'Automatic trip computer';

  @override
  String get tripComputerAutostartDescription =>
      'Slide two fingers down on the map to open the trip computer.';

  @override
  String get tripComputer => 'Trip computer';

  @override
  String get tripLocation => 'Position';

  @override
  String get tripTravel => 'Trip';

  @override
  String get tripProfile => 'Profile';

  @override
  String get tripLocationAccess => 'Allow location access';

  @override
  String get tripLocationHint =>
      'Enable location to display your live position.';

  @override
  String get tripLocationWaiting => 'Waiting for position…';

  @override
  String get tripSpeed => 'Speed';

  @override
  String get tripAccuracy => 'Accuracy';

  @override
  String get tripAltitude => 'Elevation';

  @override
  String get tripDistance => 'Distance';

  @override
  String get tripDuration => 'Elapsed time';

  @override
  String get tripNoRecording => 'Record a track to see trip data.';

  @override
  String get tripRecord => 'Record track';

  @override
  String get tripStopRecording => 'Stop recording';

  @override
  String get tripSpeedUnit => 'km/h';

  @override
  String get markerSize => 'Landmark size';

  @override
  String get markerSizeDescription =>
      'Size of points, icons, text and track lines on the map.';

  @override
  String get markerSizeVerySmall => 'Very small';

  @override
  String get markerSizeSmall => 'Small';

  @override
  String get markerSizeMedium => 'Medium';

  @override
  String get markerSizeLarge => 'Large';

  @override
  String get markerSizeVeryLarge => 'Very large';

  @override
  String get markerColor => 'Landmark color';

  @override
  String get markerColorDescription =>
      'Default color and opacity of placemarks on the map.';

  @override
  String get targetColor => 'Target color';

  @override
  String get targetColorDescription =>
      'Color and opacity of the target line, marker and label on the map.';

  @override
  String get trackStyle => 'Track style';

  @override
  String get trackStyleDescription =>
      'Display options for recorded tracks on the map.';

  @override
  String get trackTimeBounds => 'Track recording time bounds';

  @override
  String get trackShowEvents => 'Show events';

  @override
  String get trackMinimum => 'Min.';

  @override
  String get trackMaximum => 'Max.';

  @override
  String trackPause(int minutes) {
    return 'Pause · $minutes min';
  }

  @override
  String get markerOutlines => 'Landmark outlines';

  @override
  String get markerOutlinesDescription =>
      'Draw outlines around landmarks displayed on the map.';

  @override
  String get markerShadows => 'Landmark shadows';

  @override
  String get markerShadowsDescription =>
      'Add shadows to landmarks displayed on the map.';

  @override
  String get directionOfTravel => 'Direction of travel';

  @override
  String get autoReturn => 'Auto return to screen center';

  @override
  String get previousLocations => 'Previous locations';

  @override
  String get backgroundDisable => 'Disable in background';

  @override
  String get egm96 => 'EGM96 GNSS correction';

  @override
  String get lossWarning => 'Signal loss warning';

  @override
  String get movementMode => 'Movement mode';

  @override
  String get resetStatistics => 'Reset statistics';

  @override
  String get console => 'Console';

  @override
  String get compassHeading => 'Compass heading';

  @override
  String get notImplemented => 'Not yet implemented';

  @override
  String get coordinatesGroup => 'Coordinates';

  @override
  String get worldGroup => 'World';

  @override
  String get russiaGroup => 'Russian';

  @override
  String get otherOptions => 'Other options';

  @override
  String get importLabel => 'Import…';

  @override
  String get latitudeDegrees => 'Latitude/Longitude (degrees)';

  @override
  String get latitudeMinutes => 'Latitude/Longitude (degrees, minutes)';

  @override
  String get latitudeSeconds =>
      'Latitude/Longitude (degrees, minutes, seconds)';

  @override
  String get metricReference => 'Metric (m, km)';

  @override
  String get metricFeetAltitude => 'Metric (m, km, altitude in feet)';

  @override
  String get englishFeetMiles => 'English (ft, mi)';

  @override
  String get englishDecimalMiles => 'English (ft, decimal miles)';

  @override
  String get englishFeetYardsMiles => 'English (ft, yd, mi)';

  @override
  String get englishChains => 'English (ft, yd, ch, mi)';

  @override
  String get englishMetricAltitude =>
      'English (ft, yd, mi, altitude in meters)';

  @override
  String get nauticalMeters => 'Nautical (m, nmi)';

  @override
  String get nauticalFeet => 'Nautical (ft, nmi)';

  @override
  String get areaMetric => 'Metric (m², km²)';

  @override
  String get areaAres => 'Metric (m², a, km²)';

  @override
  String get areaHectares => 'Metric (m², a, ha, km²)';

  @override
  String get areaEnglish => 'English (ft², acre, mi²)';

  @override
  String get areaEnglishYards => 'English (ft², yd², acre, mi²)';

  @override
  String get areaNauticalMetric => 'Nautical (m², nmi²)';

  @override
  String get areaNauticalFeet => 'Nautical (ft², nmi²)';

  @override
  String get bearingSigned => 'Degrees (±180°)';

  @override
  String get bearingQuadrants => 'Degrees (quadrants)';

  @override
  String get gradiansSigned => 'Gradians (±200 g)';

  @override
  String get milsExact => 'Mils (Exact, 6283 m)';

  @override
  String get milsNato => 'Mils (NATO, 6400 m)';

  @override
  String get milsWarsaw => 'Mils (Warsaw Pact, 6000 m)';

  @override
  String get milsSwedish => 'Mils (Swedish “Streck”, 6300 m)';

  @override
  String get slopeGlideRatio => 'Glide ratio (LD)';

  @override
  String get slopePercent => 'Percent (%)';

  @override
  String get slopeDegrees => 'Degrees (°)';

  @override
  String get noneOption => 'None';

  @override
  String get coordinateGrid => 'Coordinate grid';

  @override
  String get sk42Full => 'SK-42 (Gauss-Kruger zones)';

  @override
  String get russiaPolar => 'Russia Polar Stereographic';

  @override
  String get mskStPetersburg => 'MSK-1964 Saint Petersburg';

  @override
  String get republicAdygea => 'Republic of Adygea';

  @override
  String get republicBashkortostan => 'Republic of Bashkortostan';

  @override
  String get republicBuryatia => 'Republic of Buryatia';

  @override
  String get republicAltai => 'Altai Republic';

  @override
  String get pressureHpa => 'Hectopascals/Millibars (hPa)';

  @override
  String get pressureMmhg => 'Millimeters of mercury (mmHg)';

  @override
  String get pressureInhg => 'Inches of mercury (inHg)';

  @override
  String get northTrue => 'True (geographic) north';

  @override
  String get northGrid => 'Grid north';

  @override
  String get northMagnetic => 'Magnetic north';

  @override
  String get detailVeryLow => 'Very low (1:4)';

  @override
  String get detailLow => 'Low (1:3)';

  @override
  String get detailMedium => 'Medium (1:2)';

  @override
  String get detailHigh => 'High (1:1.5, default)';

  @override
  String get detailVeryHigh => 'Very high (1:1)';

  @override
  String get statusSize => 'Size';

  @override
  String get sizeVerySmall => 'Very small';

  @override
  String get sizeSmall => 'Small';

  @override
  String get sizeMedium => 'Medium';

  @override
  String get sizeLarge => 'Large';

  @override
  String get sizeVeryLarge => 'Very large';

  @override
  String get statusOptions => 'Options';

  @override
  String get colorLabel => 'Color';

  @override
  String get colorBefore => 'Before';

  @override
  String get colorAfter => 'After';

  @override
  String get opacityLabel => 'Opacity';

  @override
  String get resetAction => 'Reset';

  @override
  String get okAction => 'OK';

  @override
  String get mapCopyCoordinates => 'Copy coordinates';

  @override
  String get mapCoordinatesCopied => 'Coordinates copied';

  @override
  String get mapCreateMarker => 'Create marker';

  @override
  String get mapCenterHere => 'Center here';

  @override
  String get longPressMapOnly => 'Show map only';

  @override
  String get longPressTarget => 'Set/remove target';

  @override
  String get longPressScreensaver => 'Screensaver';

  @override
  String get longPressDetailUp => 'Detail level (+)';

  @override
  String get longPressDetailDown => 'Detail level (-)';

  @override
  String get longPressWaypoint => 'Quick waypoint';

  @override
  String get longPressPhoto => 'Photo point';

  @override
  String get longPressAudio => 'Audio point';

  @override
  String get waypointRecording => 'Recording audio';

  @override
  String get waypointFinishRecording => 'Save recording';

  @override
  String get waypointPlayAudio => 'Play recording';

  @override
  String get waypointStopAudio => 'Stop playback';

  @override
  String get waypointCameraPermission =>
      'Allow camera access to take a photo for the waypoint.';

  @override
  String get waypointMicrophonePermission =>
      'Allow microphone access to record audio for the waypoint.';

  @override
  String get waypointEditParameters => 'Edit parameters';

  @override
  String get waypointPickGallery => 'Choose from gallery';

  @override
  String get waypointDetachPhoto => 'Detach photo';

  @override
  String get waypointEditAudio => 'Audio recording';

  @override
  String get waypointRecordAgain => 'Record audio';

  @override
  String get waypointDetachAudio => 'Detach audio';

  @override
  String get waypointEditCourse => 'Bearing (°)';

  @override
  String get waypointInvalidCourse => 'Enter an angle from 0 up to 360°.';

  @override
  String get waypointPhotoImage => 'Image';

  @override
  String get waypointPhotoOpenFailed => 'Could not open the photo.';

  @override
  String get waypointPhotoParent => 'Open the parent landmark file';

  @override
  String get waypointPhotoFailed => 'Could not capture the photo.';

  @override
  String get waypointPictureWriteFailed =>
      'The photo was saved in the waypoint. Could not write a separate JPEG to the Pictures folder.';

  @override
  String get waypointAudioWriteFailed =>
      'The recording was saved in the waypoint. Could not write a separate M4A to the Audio folder.';

  @override
  String get waypointAudioFailed => 'Could not save the recording.';

  @override
  String get waypointPlaybackFailed => 'Could not play the recording.';

  @override
  String get screensaverExit => 'Close screensaver';

  @override
  String get englishMetersMiles => 'English (m, mi, elevation in meters)';

  @override
  String get distanceImperial => 'Imperial (feet, miles)';

  @override
  String get distanceNautical => 'Nautical (m, nautical miles)';

  @override
  String get apexInboxTitle => 'Received Apex files';

  @override
  String get apexInboxBack => 'Back';

  @override
  String get apexInboxRefresh => 'Refresh';

  @override
  String get apexInboxNoProjects => 'No personal Apex projects are available.';

  @override
  String get apexInboxEmpty => 'This project has no received files yet.';

  @override
  String get apexInboxPartial => 'Only some files in this project are shown.';

  @override
  String get apexInboxReadError => 'Could not load the list of Apex files.';

  @override
  String get apexInboxImportError => 'Could not import the Apex file.';

  @override
  String get apexInboxSessionError => 'Sign in to the same Apex account.';

  @override
  String get apexInboxImport => 'Import';

  @override
  String get apexInboxImported => 'Imported';

  @override
  String get apexInboxAlreadyImported => 'Already imported';

  @override
  String get apexSendTitle => 'Send via Apex';

  @override
  String get apexSendLogin => 'Sign in with Apex';

  @override
  String get apexSendProject => 'Personal project';

  @override
  String get apexSendAction => 'Send';

  @override
  String get apexSendRetry => 'Retry';

  @override
  String get apexSendQueued => 'Queued by Apex';

  @override
  String get apexSendQueuedHint =>
      'On the other device, open Sign in → Received Apex files and import the file.';

  @override
  String get apexSendInProgress => 'Sending…';

  @override
  String get apexSendChecking => 'Checking file and session…';

  @override
  String get apexSendClose => 'Close';

  @override
  String apexSendFileSize(int bytes) {
    return '$bytes bytes';
  }

  @override
  String get apexSendFileTooLarge =>
      'The file exceeds 1 MiB. Reduce its size and export again.';

  @override
  String get apexSendInvalidName =>
      'Apex accepts KML, KMZ, GPX and LDK. Use a file name up to 120 characters without special symbols.';

  @override
  String get apexSendFileUnavailable =>
      'Cannot read the file. Export again or choose another save location.';

  @override
  String get apexSendSessionExpired =>
      'Your session expired. Sign in with Apex and retry. The selected file is retained.';

  @override
  String get apexSendAccountChanged =>
      'The account changed. Select a personal project again.';

  @override
  String get apexSendProjectUnavailable =>
      'The project is no longer available. Refresh the project list.';

  @override
  String get apexSendNotConfigured =>
      'Sending via Apex is not configured in this build.';

  @override
  String get apexSendTransportFailed =>
      'Could not send the file. Check your connection and tap Retry.';

  @override
  String get apexSendInvalidAcknowledgement =>
      'Apex did not confirm the file was queued. You can retry.';

  @override
  String get apexSendCertificateFailed =>
      'Cannot verify the Apex certificate. Contact the server administrator.';

  @override
  String get apexSendSignInCancelled =>
      'Sign-in was not completed. The selected file is retained.';

  @override
  String get mapToolsTitle => 'Tools';

  @override
  String get mapToolsCoordinatesSection => 'SCREEN CENTER COORDINATES';

  @override
  String get mapToolSearch => 'Search on map';

  @override
  String get mapToolSearchDescription =>
      'Search for names, coordinates and more.';

  @override
  String get mapToolNameSearch => 'Search by name';

  @override
  String get mapToolProjectLocation => 'Project a location';

  @override
  String get mapToolAutoRouting => 'Auto-routing';

  @override
  String get mapToolAutoRoutingDescription =>
      'Automatically plan a route along roads on the map.';

  @override
  String get mapToolFastRouting => 'Quick routing';

  @override
  String get mapToolMeasure => 'Measure';

  @override
  String get mapToolMeasureDescription =>
      'Measure distance and bearing between points.';

  @override
  String get mapToolSlope => 'Slope';

  @override
  String get mapToolSlopeDescription => 'Calculate slopes between points.';

  @override
  String get mapToolProximityAlert => 'Proximity alert';

  @override
  String get mapToolProximityAlertDescription =>
      'Receive sound notifications when approaching this location.';

  @override
  String get mapToolInfo => 'Information';

  @override
  String get mapToolOpenWith => 'Open with';

  @override
  String get mapToolShare => 'Share';

  @override
  String get mapToolCopy => 'Copy';

  @override
  String get mapSearchWgs84 => 'WGS 84';

  @override
  String get mapSearchSk42 => 'SK-42';

  @override
  String get mapSearchLandmarks => 'My landmarks';

  @override
  String get mapSearchCoordinates => 'Coordinates';

  @override
  String get mapSearchInvalid =>
      'Check the coordinates and the selected system.';

  @override
  String get mapSearchGo => 'Go to location';

  @override
  String get mapSearchName => 'Landmark name';

  @override
  String get mapSearchNoResults => 'No matches found.';

  @override
  String get mapSearchPrimaryResults => 'Top results';

  @override
  String get mapSearchOtherResults => 'Other results';

  @override
  String get mapSearchShowAll => 'Show all';

  @override
  String get mapSearchMapUnavailable =>
      'Name data is unavailable for the active maps.';

  @override
  String get mapSearchRefine =>
      'The first 20 results are shown. Refine the name.';

  @override
  String get mapSearchObjects => 'Streets and settlements';

  @override
  String get mapSearchObjectsScope =>
      'Searches active downloaded maps and cached vector tiles. Enter at least two characters.';

  @override
  String get mapSearchObjectsFailed =>
      'Could not read the map data. Try searching again.';

  @override
  String get mapSearchObjectsUnavailable =>
      'No active vector map data is available. Open a downloaded region or wait for the map to load.';

  @override
  String get mapSearchStreet => 'Street';

  @override
  String get mapSearchSettlement => 'Settlement';

  @override
  String mapSearchNearPlace(String place) {
    return 'Near $place';
  }

  @override
  String get crsImported => 'Imported systems';

  @override
  String get crsMeter => 'metre';

  @override
  String get crsCatalogFailed =>
      'Could not load the coordinate-system catalog.';

  @override
  String get crsUnavailable =>
      'This coordinate-system transformation is not available yet.';

  @override
  String get crsImportTitle => 'Import';

  @override
  String get crsImportDescription =>
      'Enter a WKT/PROJ coordinate-system description or an EPSG/ESRI/SR-ORG identifier from www.spatialreference.org.';

  @override
  String get crsImportInvalid =>
      'Enter a WKT/PROJ description or a coordinate-system identifier.';

  @override
  String get crsImportNetwork =>
      'Could not load the description. Check the connection or paste WKT/PROJ.';

  @override
  String get crsImportStorage =>
      'Could not save the coordinate system. Please try again.';

  @override
  String get crsRemoveMore => 'Delete…';

  @override
  String get crsRemove => 'Delete';

  @override
  String get crsRemoveTitle => 'Delete imported systems';

  @override
  String get crsNoImports => 'No imported coordinate systems.';

  @override
  String get mapSearchOnScreen => 'On-screen landmarks';

  @override
  String get mapSearchLocalOnly =>
      'Online search is not implemented yet. Saved landmarks can be searched.';

  @override
  String get mapSearchClear => 'Clear';

  @override
  String get mapSearchSubmit => 'Search';

  @override
  String get mapSearchNoLocation => 'This landmark has no location.';

  @override
  String get projectionMapNotReady => 'The map is not ready yet';

  @override
  String get projectionCriteria => 'Search criterion';

  @override
  String get projectionDistance => 'Distance';

  @override
  String get projectionBearing => 'Bearing';

  @override
  String get projectionReverseBearing => 'Back bearing';

  @override
  String get projectionSingleField => 'Single field (for copying/pasting)';

  @override
  String get projectionNorthHint =>
      'Bearing is clockwise from geographic north. Back bearing selects the opposite direction at the starting point.';

  @override
  String get projectionGuideHint =>
      'Without a distance, a 100 km guide is created.';

  @override
  String get projectionInvalid =>
      'Check the input: distance above 0 and up to 20,000 km, bearing from 0 to 360°.';

  @override
  String get projectionSaveFailed =>
      'Could not save the result. Check storage access and try again.';

  @override
  String get projectionSaving => 'Saving…';

  @override
  String get projectionGo => 'Search';

  @override
  String get routingCar => 'Car';

  @override
  String get routingBicycle => 'Bicycle';

  @override
  String get routingFoot => 'Walking';

  @override
  String get routingManual => 'Draw';

  @override
  String get routingPosition => 'Position';

  @override
  String get routingPositions => 'Route positions';

  @override
  String get routingDelete => 'Delete';

  @override
  String get routingSave => 'Save route';

  @override
  String get routingCalculating => 'Calculating route…';

  @override
  String get routingRetry => 'Retry';

  @override
  String routingMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get routingNoRoute =>
      'No road route found. Choose another position or profile.';

  @override
  String get routingLimit =>
      'Request limit reached. Up to 25 positions are supported; try later or shorten the route.';

  @override
  String get routingInvalidResponse =>
      'The service returned an invalid route. The previous draft is retained.';

  @override
  String get routingUnavailable =>
      'Calculation did not finish. Check your connection and retry.';

  @override
  String get routingManualHint =>
      'Positions are joined by straight segments without internet.';

  @override
  String get routingSource => 'Routing source';

  @override
  String get routingOnlineSource => 'Online: OSRM / FOSSGIS · © OpenStreetMap';

  @override
  String get routingOnlineNotice =>
      'Road routing requires internet. Selected positions are sent to FOSSGIS (OSRM), which logs requests. Map and road data: © OpenStreetMap contributors.';

  @override
  String get routingFixMap => 'Fix the map';

  @override
  String get routingLinkFailed => 'Could not open the link.';

  @override
  String get routingDeferred => 'Auto-routing is not implemented yet.';

  @override
  String get measurementPositions => 'Measurement positions';

  @override
  String get measurementSave => 'Save measurement';

  @override
  String get measurementFinish => 'Save and close';

  @override
  String get measurementHelpTitle => 'Measurement help';

  @override
  String get measurementHelpContent =>
      'Move the map to see the distance and bearing from the last point to the crosshair. Use Position to add a point or Delete to remove the last point. Search moves the crosshair to a result. Save the measurement to keep the line on the map.';

  @override
  String get measurementSaveFailed =>
      'Could not save the measurement. The draft is retained; try again.';

  @override
  String get measurementClear => 'Reset';

  @override
  String get measurementClearQuestion => 'Reset the current measurement?';

  @override
  String get measurementNoElevation => 'No elevation data';

  @override
  String get measurementEditHeight => 'Set elevation';

  @override
  String get measurementHeightMeters => 'Elevation, m';

  @override
  String get measurementHeightManual => 'manual';

  @override
  String get measurementHeightDem => 'DEM';

  @override
  String get measurementHeightInvalid =>
      'Enter an elevation from −12,000 to 100,000 m.';

  @override
  String measurementPointCount(int count) {
    return '$count pts';
  }

  @override
  String get measurementRise => 'Rise';

  @override
  String get measurementLastLeg => 'Last segment';

  @override
  String get measurementDemHint =>
      'Elevations: local DEM. Enter heights manually in the position list.';

  @override
  String get measurementApply => 'Apply';

  @override
  String get pointInfoCoordinates => 'Coordinates';

  @override
  String get pointInfoDeclination => 'Declin.';

  @override
  String get pointInfoElevation => 'Elevation';

  @override
  String get pointInfoCopy => 'Copy';

  @override
  String get copyLatitudeLongitude => 'Latitude, Longitude';

  @override
  String get copyLocationPreview => 'Preview';

  @override
  String get copyElementCopied => 'Item copied.';

  @override
  String get copyClipboardFailed => 'Could not copy to the clipboard.';
}

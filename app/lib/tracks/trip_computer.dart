import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explorer/details/landmark_previews.dart';
import '../l10n/app_localizations.dart';
import '../landmarks/composite/distance/haversine.dart';
import '../map/geo_utils.dart';
import '../settings/settings_model.dart';
import '../settings/settings_service.dart';
import 'location_source.dart';
import 'track_models.dart';
import 'track_recording_actions.dart';
import 'track_recording_controller.dart';

final tripComputerOpenProvider = NotifierProvider<TripComputerOpen, bool>(TripComputerOpen.new);

class TripComputerOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool open) => state = open;
}

enum _TripPage { location, travel, profile }

class TripComputerPanel extends ConsumerStatefulWidget {
  const TripComputerPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<TripComputerPanel> createState() => _TripComputerPanelState();
}

class _TripComputerPanelState extends ConsumerState<TripComputerPanel> {
  _TripPage _page = _TripPage.location;
  late final LocationSource _location = ref.read(locationSourceProvider);
  StreamSubscription<TrackPoint>? _positions;
  TrackPoint? _position;
  bool? _hasLocation;
  bool _requesting = false;
  final _clock = ValueNotifier(DateTime.now());
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _clock.value = DateTime.now());
    unawaited(_connectLocation());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock.dispose();
    unawaited(_positions?.cancel());
    super.dispose();
  }

  Future<void> _connectLocation({bool request = false}) async {
    if (_requesting) return;
    _requesting = true;
    try {
      final allowed = await (request ? _location.ensurePermission() : _location.hasPermission());
      if (!mounted) return;
      setState(() => _hasLocation = allowed);
      if (allowed) {
        _positions ??= _location
            .positionStream(distanceFilterMeters: 0)
            .listen(
              (point) {
                if (mounted) setState(() => _position = point);
              },
              onError: (Object _) {
                if (mounted) setState(() => _position = null);
              },
            );
      }
    } on Exception {
      if (mounted) setState(() => _hasLocation = false);
    } finally {
      _requesting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final theme = Theme.of(context);
    final settings = ref.watch(settingsServiceProvider);
    final recording = ref.watch(trackRecordingControllerProvider);
    final pages = [
      (_TripPage.location, Icons.my_location, t.tripLocation),
      (_TripPage.travel, Icons.route_outlined, t.tripTravel),
      (_TripPage.profile, Icons.show_chart, t.tripProfile),
    ];
    return Material(
      key: const Key('trip_computer_panel'),
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 4),
              child: Row(
                children: [
                  Expanded(child: Text(t.tripComputer, style: theme.textTheme.titleMedium, maxLines: 2)),
                  ValueListenableBuilder(
                    valueListenable: _clock,
                    builder: (context, now, _) =>
                        Text(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(now))),
                  ),
                  IconButton(onPressed: widget.onClose, tooltip: t.close, icon: const Icon(Icons.close)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListenableBuilder(
                listenable: settings,
                builder: (context, _) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: switch (_page) {
                    _TripPage.location => _locationPage(t, settings.value),
                    _TripPage.travel => _travelPage(t, settings.value.units, recording),
                    _TripPage.profile => _profilePage(t, recording),
                  },
                ),
              ),
            ),
            const Divider(height: 1),
            Row(
              children: [
                for (final (page, icon, label) in pages)
                  Expanded(
                    child: Semantics(
                      selected: _page == page,
                      child: InkWell(
                        onTap: () => setState(() => _page = page),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 20, color: _page == page ? theme.colorScheme.primary : null),
                              Text(label, style: theme.textTheme.labelSmall, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _locationPage(AppLocalizations t, SettingsConfig settings) {
    if (_hasLocation == false) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.tripLocationHint),
          TextButton(onPressed: () => _connectLocation(request: true), child: Text(t.tripLocationAccess)),
        ],
      );
    }
    final point = _position;
    if (point == null) return Text(t.tripLocationWaiting);
    final languageCode = t.localeName;
    final coordinates = formatMapCoordinates(
      point.lat,
      point.lng,
      settings.display.coordinateSystem,
      precision: settings.display.coordinatePrecision,
      crs: settings.display.coordinateCrs,
    );
    final speed = point.speedMetersPerSecond;
    final accuracy = point.accuracyMeters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(coordinates, style: Theme.of(context).textTheme.titleSmall),
        if (speed != null && speed.isFinite && speed >= 0)
          _value(t.tripSpeed, '${(speed * 3.6).toStringAsFixed(1)} ${t.tripSpeedUnit}'),
        if (accuracy != null && accuracy.isFinite && accuracy >= 0)
          _value(t.tripAccuracy, formatDistance(accuracy, settings.units, languageCode: languageCode)),
        if (point.elevationMeters.isFinite)
          _value(t.tripAltitude, formatElevation(point.elevationMeters, settings.units, languageCode: languageCode)),
      ],
    );
  }

  Widget _travelPage(AppLocalizations t, UnitSettings units, TrackRecordingState recording) {
    if (recording is! TrackRecordingActive) return _recordingPrompt(t, recording);
    var meters = 0.0;
    final points = recording.points;
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      meters += Haversine.distanceDegrees(previous.lat, previous.lng, current.lat, current.lng);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _value(t.tripDistance, formatDistance(meters, units, languageCode: t.localeName)),
        ValueListenableBuilder(
          valueListenable: _clock,
          builder: (_, now, _) {
            final elapsed = now.difference(recording.startedAt);
            final hours = elapsed.inHours.toString().padLeft(2, '0');
            final minutes = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
            final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
            return _value(t.tripDuration, '$hours:$minutes:$seconds');
          },
        ),
        TextButton(onPressed: () => toggleTrackRecording(context, ref, recording), child: Text(t.tripStopRecording)),
      ],
    );
  }

  Widget _profilePage(AppLocalizations t, TrackRecordingState recording) => recording is TrackRecordingActive
      ? ElevationProfilePreview(locations: [for (final point in recording.points) point.toLocation()])
      : _recordingPrompt(t, recording);

  Widget _recordingPrompt(AppLocalizations t, TrackRecordingState recording) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(t.tripNoRecording),
      TextButton(onPressed: () => toggleTrackRecording(context, ref, recording), child: Text(t.tripRecord)),
    ],
  );

  Widget _value(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ],
    ),
  );
}

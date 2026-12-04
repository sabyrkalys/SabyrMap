import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../app_icons.dart';
import '../home/home_nav_scope.dart';
import '../l10n/app_localizations.dart';
import '../maps/dem/dem_manager.dart';
import '../settings/settings_model.dart';
import '../theme/app_text_scaler.dart';
import '../widgets/app_icon.dart';
import 'geo_utils.dart';
import 'point_info_data.dart';
import 'services/open_meteo_service.dart';
import 'tools/crs_definition.dart';

String formatAngleEw(double degrees) {
  final text = degrees.abs().toStringAsFixed(1);
  return text == '0.0' ? '0.0°' : '$text° ${degrees > 0 ? 'В' : 'З'}';
}

String formatUtcOffset(Duration offset) {
  final minutes = offset.inMinutes;
  final sign = minutes < 0 ? '−' : '+';
  final value = minutes.abs();
  return value % 60 == 0
      ? 'UTC$sign${value ~/ 60}'
      : 'UTC$sign${value ~/ 60}:${(value % 60).toString().padLeft(2, '0')}';
}

String formatClock(DateTime? local) =>
    local == null ? '—' : '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

String formatInfoSunTime(DateTime? local, {String languageCode = 'ru'}) => local == null
    ? '—'
    : '~${local.hour.toString().padLeft(2, '0')}${languageCode == 'ru' ? 'ч' : ':'}${local.minute.toString().padLeft(2, '0')}';

Future<void> showPointInfoSheet(
  BuildContext context, {
  required LatLng point,
  required bool sk42,
  String? coordinateSystem,
  CrsDefinition? coordinateCrs,
  int? coordinatePrecision,
  String additionalCoordinateSystem = 'none',
  CrsDefinition? additionalCoordinateCrs,
  UnitSettings units = const UnitSettings(),
  ValueListenable<LatLng?>? pointSource,
  Future<TerrainSample> Function(LatLng point)? terrainAt,
  Future<WeatherInfo?> Function(double lat, double lng)? fetchWeather,
}) {
  final weather = fetchWeather ?? OpenMeteoService().fetchCurrent;
  return HomeNavScope.showInformation(
    context,
    (sheetContext) => _LivePointInfoSheet(
      initialPoint: point,
      pointSource: pointSource,
      load: (current) => PointInfoEnvironment.load(
        current,
        DateTime.now(),
        terrainAt: terrainAt == null ? null : () => terrainAt(current),
      ),
      builder: (current, environment) => PointInfoSheet(
        key: ValueKey(current),
        point: current,
        sk42: sk42,
        coordinateSystem: coordinateSystem,
        coordinateCrs: coordinateCrs,
        coordinatePrecision: coordinatePrecision,
        additionalCoordinateSystem: additionalCoordinateSystem,
        additionalCoordinateCrs: additionalCoordinateCrs,
        units: units,
        now: DateTime.now(),
        environmentFuture: environment,
        fetchWeather: weather,
        onClose: () => Navigator.of(sheetContext).maybePop(),
      ),
    ),
  );
}

class _LivePointInfoSheet extends StatefulWidget {
  const _LivePointInfoSheet({required this.initialPoint, this.pointSource, required this.load, required this.builder});
  final LatLng initialPoint;
  final ValueListenable<LatLng?>? pointSource;
  final Future<PointInfoEnvironment> Function(LatLng point) load;
  final Widget Function(LatLng point, Future<PointInfoEnvironment> environment) builder;
  @override
  State<_LivePointInfoSheet> createState() => _LivePointInfoSheetState();
}

class _LivePointInfoSheetState extends State<_LivePointInfoSheet> {
  late LatLng _point;
  late Future<PointInfoEnvironment> _environment;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _point = widget.pointSource?.value ?? widget.initialPoint;
    _environment = widget.load(_point);
    widget.pointSource?.addListener(_moved);
  }

  void _moved() {
    if (_timer != null) return;
    _timer = Timer(const Duration(milliseconds: 120), () {
      _timer = null;
      final point = widget.pointSource?.value;
      if (!mounted || point == null || point == _point) return;
      setState(() {
        _point = point;
        _environment = widget.load(point);
      });
    });
  }

  @override
  void didUpdateWidget(_LivePointInfoSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pointSource != widget.pointSource) {
      oldWidget.pointSource?.removeListener(_moved);
      widget.pointSource?.addListener(_moved);
      _moved();
    }
  }

  @override
  void dispose() {
    widget.pointSource?.removeListener(_moved);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_point, _environment);
}

/// One current map reading; the live host replaces stale asynchronous readings.
class PointInfoSheet extends StatelessWidget {
  const PointInfoSheet({
    super.key,
    required this.point,
    required this.sk42,
    required this.now,
    this.coordinateSystem,
    this.coordinateCrs,
    this.coordinatePrecision,
    this.additionalCoordinateSystem = 'none',
    this.additionalCoordinateCrs,
    this.units = const UnitSettings(),
    this.environment,
    this.environmentFuture,
    this.fetchWeather,
    this.deviceOffset,
    this.onClose,
  });

  final LatLng point;
  final bool sk42;
  final DateTime now;
  final String? coordinateSystem;
  final CrsDefinition? coordinateCrs, additionalCoordinateCrs;
  final int? coordinatePrecision;
  final String additionalCoordinateSystem;
  final UnitSettings units;
  final PointInfoEnvironment? environment;
  final Future<PointInfoEnvironment>? environmentFuture;
  final Future<WeatherInfo?> Function(double lat, double lng)? fetchWeather;
  final Duration? deviceOffset;
  final VoidCallback? onClose;

  static const _ink = Color(0xFF212121), _gray = Color(0xFF757575), _north = Color(0xFF00C000);
  static const _value = TextStyle(fontSize: 16 / AppTextScaler.factor, color: _ink, height: 1.175, letterSpacing: 0);
  static const _label = TextStyle(
    fontSize: 13 / AppTextScaler.factor,
    fontStyle: FontStyle.italic,
    color: _gray,
    height: 1.2,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<PointInfoEnvironment>(
    future: environmentFuture,
    initialData: environment ?? PointInfoEnvironment.fallback(point, now),
    builder: (context, snapshot) => _panel(context, snapshot.data!),
  );

  Widget _panel(BuildContext context, PointInfoEnvironment data) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final coordinates = formatMapCoordinates(
      point.latitude,
      point.longitude,
      coordinateSystem ?? (sk42 ? 'sk42' : 'wgs84'),
      precision: coordinatePrecision,
      crs: coordinateCrs,
    );
    final additional = additionalCoordinateSystem == 'none' && additionalCoordinateCrs == null
        ? null
        : formatMapCoordinates(
            point.latitude,
            point.longitude,
            additionalCoordinateSystem,
            precision: coordinatePrecision,
            crs: additionalCoordinateCrs,
          );
    final declination = '${data.declination >= 0 ? '+' : '−'}${data.declination.abs().toStringAsFixed(1)}°';
    final strength = '${data.fieldStrength.toInt()}\u202fnT';
    final elevation = data.terrain.elevationMeters;
    final height = elevation == null
        ? '—'
        : '↑${formatElevation(elevation, units.copyWith(shortPrecision: 0), languageCode: t.localeName).replaceAll(' ', '\u202f')}';
    final slope = data.terrain.slopePercent;
    final grade = slope == null
        ? '—'
        : formatSlope(
            slope,
            units.slope,
            precision: units.slope == SlopeUnit.percent ? 0 : units.shortPrecision,
          ).replaceAll(' ', '\u202f');
    final sunRows = pointInfoSunRows(point, now, deviceOffset: deviceOffset);
    final copyText = [
      '${t.pointInfoCoordinates}: $coordinates',
      if (additional != null) additional,
      '${t.pointInfoDeclination}: $declination  $strength',
      '${t.pointInfoElevation}: $height',
      '${t.slope}: $grade',
      for (final row in sunRows)
        '${formatInfoSunTime(row.sunrise, languageCode: t.localeName)} / '
            '${formatInfoSunTime(row.sunset, languageCode: t.localeName)}  ${formatUtcOffset(row.offset)}',
    ].join('\n');
    Widget value(String value, {Key? key, bool bold = false}) => Text(
      value,
      key: key,
      style: bold ? _value.copyWith(fontWeight: FontWeight.w500) : _value,
    );
    Widget detail(String label, Widget content) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 20.8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 87.2,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: 6),
              child: Text('$label ', style: _label, textAlign: TextAlign.right),
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
    Widget action(String name, String tooltip, IconData icon, VoidCallback? callback) => SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        key: Key(name),
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        onPressed: callback,
        icon: Icon(icon, size: 22, color: _gray),
      ),
    );
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 2, 3.2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 50),
                child: Column(
                  children: [
                    detail(
                      t.pointInfoCoordinates,
                      value(coordinates, key: const Key('point_info_coordinates'), bold: true),
                    ),
                    if (additional != null)
                      detail('', value(additional, key: const Key('point_info_additional_coordinates'), bold: true)),
                    detail(
                      t.pointInfoDeclination,
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const SizedBox(width: 21.2, child: Icon(Icons.circle, size: 12, color: _north)),
                          value(declination, key: const Key('point_info_declination')),
                          const SizedBox(width: 8),
                          Text(
                            strength,
                            key: const Key('point_info_field_strength'),
                            style: _value.copyWith(fontSize: 14 / AppTextScaler.factor, height: 1.142857143),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6.4),
                child: SizedBox(width: 48, height: 48, child: CustomPaint(painter: _NorthPainter(data.declination))),
              ),
            ],
          ),
          const SizedBox(height: 2.4),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 87.2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text('${t.pointInfoElevation} ', style: _label, textAlign: TextAlign.right),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48),
                  child: elevation == null
                      ? value('—', key: const Key('point_info_elevation'))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 8, height: 16, child: CustomPaint(painter: _HeightPainter())),
                            value(height.substring(1), key: const Key('point_info_elevation')),
                          ],
                        ),
                ),
                SizedBox(
                  width: 87.2,
                  child: Text('${t.slope} ', style: _label, textAlign: TextAlign.right),
                ),
                SizedBox(
                  width: 21.2,
                  child: Text(slope == null ? '' : '•', style: _value, textAlign: TextAlign.center),
                ),
                Expanded(child: value(grade, key: const Key('point_info_slope'))),
              ],
            ),
          ),
          for (final row in sunRows)
            SizedBox(
              height: 30,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(
                        AppIcons.sunrise,
                        key: identical(row, sunRows.first) ? const Key('point_info_sunrise_icon') : null,
                        size: 20,
                        color: _ink,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        formatInfoSunTime(row.sunrise, languageCode: t.localeName),
                        style: _value.copyWith(fontSize: 18 / AppTextScaler.factor, height: 4 / 3),
                      ),
                      const SizedBox(width: 12),
                      AppIcon(
                        AppIcons.sunset,
                        key: identical(row, sunRows.first) ? const Key('point_info_sunset_icon') : null,
                        size: 20,
                        color: _ink,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${formatInfoSunTime(row.sunset, languageCode: t.localeName)}  ${formatUtcOffset(row.offset)}',
                        style: _value.copyWith(fontSize: 18 / AppTextScaler.factor, height: 4 / 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (fetchWeather != null)
            _PointInfoWeather(
              point: point,
              fetchWeather: fetchWeather!,
              row: (label, text, key) => detail(label, value(text, key: key)),
            ),
        ],
      ),
    );
    return Material(
      key: const Key('point_info_panel'),
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final landscape =
                MediaQuery.orientationOf(context) == Orientation.landscape && constraints.hasBoundedHeight;
            return Column(
              mainAxisSize: landscape ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Material(
                  color: const Color(0xFFCCCCCC),
                  elevation: 2,
                  shadowColor: const Color(0x60000000),
                  child: SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        const SizedBox(width: 36, child: Icon(Icons.info, size: 18, color: _ink)),
                        Expanded(
                          child: Text(
                            t.mapToolInfo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18 / AppTextScaler.factor,
                              fontStyle: FontStyle.italic,
                              color: _ink,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        action(
                          'point_info_copy',
                          t.pointInfoCopy,
                          Icons.content_paste_outlined,
                          () => Clipboard.setData(ClipboardData(text: copyText)),
                        ),
                        const SizedBox(
                          height: 24,
                          child: VerticalDivider(width: 2, thickness: 1, color: Color(0xFFAAAAAA)),
                        ),
                        action('point_info_close', t.close, Icons.close, onClose),
                      ],
                    ),
                  ),
                ),
                Flexible(
                  fit: landscape ? FlexFit.tight : FlexFit.loose,
                  child: SingleChildScrollView(child: body),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Weather follows the same current point without replacing the panel host.
class _PointInfoWeather extends StatefulWidget {
  const _PointInfoWeather({required this.point, required this.fetchWeather, required this.row});
  final LatLng point;
  final Future<WeatherInfo?> Function(double lat, double lng) fetchWeather;
  final Widget Function(String label, String value, Key? key) row;

  @override
  State<_PointInfoWeather> createState() => _PointInfoWeatherState();
}

class _PointInfoWeatherState extends State<_PointInfoWeather> {
  late Future<WeatherInfo?> _future;

  Future<WeatherInfo?> _load() => Future.sync(() => widget.fetchWeather(widget.point.latitude, widget.point.longitude));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(_PointInfoWeather oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.point != widget.point || oldWidget.fetchWeather != widget.fetchWeather) _future = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WeatherInfo?>(
    future: _future,
    builder: (context, snapshot) {
      final weather = snapshot.data;
      String temp(double c) => '${c > 0 ? '+' : ''}${c.toStringAsFixed(1)} °C';
      Widget row(String label, String text, String key) => widget.row(label, text, Key(key));
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text('ПОГОДА', style: PointInfoSheet._value.copyWith(fontWeight: FontWeight.w500)),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            widget.row('Состояние', 'Загрузка…', null)
          else if (weather == null)
            widget.row('Состояние', 'Нет данных', null)
          else ...[
            row(
              'Температура',
              weather.apparentTemperatureC == null
                  ? temp(weather.temperatureC)
                  : '${temp(weather.temperatureC)} (ощущ. ${temp(weather.apparentTemperatureC!)})',
              'point_info_weather_temp',
            ),
            row(
              'Осадки и облачность',
              '${(weather.precipitationMm ?? 0).toStringAsFixed(1)} мм · ${weather.cloudCoverPercent ?? 0}%',
              'point_info_weather_precip',
            ),
            row(
              'Ветер',
              weather.windSpeedMs == null
                  ? '—'
                  : '${weather.windSpeedMs!.toStringAsFixed(1)} м/с${weather.windDirectionLabel.isEmpty ? '' : ', ${weather.windDirectionLabel}'}',
              'point_info_weather_wind',
            ),
            if (weather.pressureMmHg != null || weather.humidityPercent != null)
              row(
                'Давление и влажность',
                [
                  if (weather.pressureMmHg != null) '${weather.pressureMmHg} мм рт. ст.',
                  if (weather.humidityPercent != null) '${weather.humidityPercent}%',
                ].join(' · '),
                'point_info_weather_pressure',
              ),
          ],
        ],
      );
    },
  );
}

class _NorthPainter extends CustomPainter {
  const _NorthPainter(this.declination);
  final double declination;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    final outline = Paint()
      ..color = const Color(0xFF212121)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    canvas.drawCircle(const Offset(24, 24), 22.8, outline);
    canvas.drawLine(const Offset(24, 8), const Offset(24, 32), outline);
    final north = Path()
      ..moveTo(24, 2)
      ..lineTo(20, 15)
      ..lineTo(28, 15)
      ..close();
    canvas.drawPath(north, Paint()..color = const Color(0xFFFF0000));
    canvas.drawPath(north, outline);
    canvas.save();
    canvas.translate(24, 24);
    canvas.rotate(declination * math.pi / 180);
    canvas.translate(-24, -24);
    final magnetic = Path()
      ..moveTo(24, 8)
      ..lineTo(20, 20)
      ..lineTo(28, 20)
      ..close();
    canvas.drawPath(magnetic, Paint()..color = const Color(0xFF00C000));
    canvas.drawPath(magnetic, outline);
    canvas.restore();
    canvas.drawCircle(const Offset(24, 30), 1.2, Paint()..color = const Color(0xFF212121));
  }

  @override
  bool shouldRepaint(_NorthPainter oldDelegate) => oldDelegate.declination != declination;
}

class _HeightPainter extends CustomPainter {
  const _HeightPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF212121)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(0, 6)
        ..lineTo(4, 2)
        ..lineTo(8, 6)
        ..moveTo(4, 2)
        ..lineTo(4, 15),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HeightPainter oldDelegate) => false;
}

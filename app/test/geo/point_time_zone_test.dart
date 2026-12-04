import 'package:app/geo/point_time_zone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  Duration offset(double lat, double lon, DateTime date) =>
      tz.TZDateTime.from(date, pointTimeZone(lat, lon)).timeZoneOffset;
  test('geographic zone follows civil boundaries, fractional offsets and daylight saving', () {
    final winter = DateTime.utc(2026, 12, 4), summer = DateTime.utc(2026, 7, 4);
    expect(offset(52.52, 13.405, winter), const Duration(hours: 1));
    expect(offset(52.52, 13.405, summer), const Duration(hours: 2));
    expect(offset(27.7172, 85.3240, winter), const Duration(hours: 5, minutes: 45));
    expect(offset(40, 75, winter), const Duration(hours: 8), reason: 'China cannot be approximated by longitude / 15');
  });
  test('legacy Ukrainian zone names from the coordinate database remain resolvable', () {
    expect(offset(50.45, 30.52, DateTime.utc(2026, 12, 4)), const Duration(hours: 2));
    expect(offset(50.45, 30.52, DateTime.utc(2026, 7, 4)), const Duration(hours: 3));
  });
  test('date-line zones resolve without crashing', () {
    final location = pointTimeZone(0, 180);
    expect(tz.TZDateTime.from(DateTime.utc(2026, 12, 4), location).timeZoneOffset, const Duration(hours: 12));
  });
}

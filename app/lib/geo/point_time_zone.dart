import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart';
import 'package:timezone/data/latest_all.dart' as database;
import 'package:timezone/timezone.dart' as tz;

bool _initialized = false;

/// Geographic time zone, including civil boundaries and daylight saving time.
/// This is independent of the device's current time zone.
tz.Location pointTimeZone(double latitude, double longitude) {
  if (!_initialized) {
    database.initializeTimeZones();
    _initialized = true;
  }
  return tz.getLocation(latLngToTimezoneString(latitude, longitude));
}

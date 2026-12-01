import 'package:geolocator/geolocator.dart';

import 'track_models.dart';

abstract class LocationSource {
  /// Checks for a usable location permission without prompting the user.
  Future<bool> hasPermission();

  /// Requests location permission if not already granted, and confirms the
  /// device's location service is enabled. Returns false if recording
  /// cannot proceed for any reason (permission denied, denied forever, or
  /// location services disabled).
  Future<bool> ensurePermission();

  /// A stream of positions, filtered so a new event only fires once the
  /// device has moved at least [distanceFilterMeters] from the last
  /// reported position.
  Stream<TrackPoint> positionStream({required int distanceFilterMeters});

  /// A one-shot read of the device's current position, for centering the
  /// map on open (not a live feed). Returns null if permission isn't
  /// granted or location services are unavailable, rather than throwing --
  /// callers should treat "no position" as a normal, silent outcome.
  Future<TrackPoint?> getCurrentPosition();
}

class GeolocatorLocationSource implements LocationSource {
  @override
  Future<bool> hasPermission() async {
    final permission = await Geolocator.checkPermission();
    return (permission == LocationPermission.always || permission == LocationPermission.whileInUse) &&
        await Geolocator.isLocationServiceEnabled();
  }

  @override
  Future<bool> ensurePermission() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      return false;
    }
    return Geolocator.isLocationServiceEnabled();
  }

  @override
  Stream<TrackPoint> positionStream({required int distanceFilterMeters}) {
    return Geolocator.getPositionStream(locationSettings: LocationSettings(distanceFilter: distanceFilterMeters)).map(
      (position) => TrackPoint(
        lat: position.latitude,
        lng: position.longitude,
        elevationMeters: position.altitude,
        time: position.timestamp,
        accuracyMeters: position.accuracy,
        speedMetersPerSecond: position.speed,
      ),
    );
  }

  @override
  Future<TrackPoint?> getCurrentPosition() async {
    final granted = await ensurePermission();
    if (!granted) return null;
    final position = await Geolocator.getCurrentPosition();
    return TrackPoint(lat: position.latitude, lng: position.longitude, elevationMeters: position.altitude);
  }
}

import 'dart:math' as math;

typedef MeasurementInverse = ({double distanceMeters, double azimuthDegrees});

/// WGS84 surface distance and initial azimuth. Heights do not change the
/// horizontal measurement. Vincenty's direct/inverse series are evaluated
/// locally; an inverse which does not converge is solved with the direct
/// problem, never replaced with a spherical distance.
abstract final class Wgs84Geodesic {
  static const a = 6378137.0, f = 1 / 298.257223563, b = a * (1 - f);
  static double _angle(double x) => (x + math.pi) % (2 * math.pi) - math.pi;
  static double _degrees(double x) => (x * 180 / math.pi) % 360;

  static MeasurementInverse inverse(double lat1, double lon1, double lat2, double lon2) {
    if (![lat1, lon1, lat2, lon2].every((v) => v.isFinite) || lat1.abs() > 90 || lat2.abs() > 90) {
      throw ArgumentError('Invalid geodesic coordinates');
    }
    final p1 = lat1 * math.pi / 180, p2 = lat2 * math.pi / 180;
    final l = _angle((lon2 - lon1) * math.pi / 180);
    if ((p1 - p2).abs() < 1e-15 && (l.abs() < 1e-15 || lat1.abs() == 90)) {
      return (distanceMeters: 0, azimuthDegrees: 0);
    }
    final u1 = math.atan((1 - f) * math.tan(p1)), u2 = math.atan((1 - f) * math.tan(p2));
    final s1 = math.sin(u1), c1 = math.cos(u1), s2 = math.sin(u2), c2 = math.cos(u2);
    var lambda = l;
    for (var iteration = 0; iteration < 200; iteration++) {
      final sl = math.sin(lambda), cl = math.cos(lambda);
      final x = c2 * sl, y = c1 * s2 - s1 * c2 * cl;
      final sinSigma = math.sqrt(x * x + y * y), cosSigma = s1 * s2 + c1 * c2 * cl;
      if (sinSigma < 1e-15) break;
      final sigma = math.atan2(sinSigma, cosSigma), sinAlpha = c1 * c2 * sl / sinSigma;
      final cos2Alpha = math.max(0.0, 1 - sinAlpha * sinAlpha);
      final cos2SigmaM = cos2Alpha < 1e-24 ? 0.0 : cosSigma - 2 * s1 * s2 / cos2Alpha;
      final c = f / 16 * cos2Alpha * (4 + f * (4 - 3 * cos2Alpha));
      final next =
          l +
          (1 - c) *
              f *
              sinAlpha *
              (sigma + c * sinSigma * (cos2SigmaM + c * cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM)));
      if ((next - lambda).abs() < 1e-13) {
        final u2 = cos2Alpha * (a * a - b * b) / (b * b);
        final aa = 1 + u2 / 16384 * (4096 + u2 * (-768 + u2 * (320 - 175 * u2)));
        final bb = u2 / 1024 * (256 + u2 * (-128 + u2 * (74 - 47 * u2)));
        final delta =
            bb *
            sinSigma *
            (cos2SigmaM +
                bb /
                    4 *
                    (cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM) -
                        bb / 6 * cos2SigmaM * (-3 + 4 * sinSigma * sinSigma) * (-3 + 4 * cos2SigmaM * cos2SigmaM)));
        return (distanceMeters: b * aa * (sigma - delta), azimuthDegrees: _degrees(math.atan2(x, y)));
      }
      lambda = next;
    }
    return _shoot(p1, lon1 * math.pi / 180, p2, lon2 * math.pi / 180);
  }

  /// Direct Vincenty solution, also used to resolve the antipodal inverse.
  static (double, double) _direct(double latitude, double longitude, double azimuth, double distance) {
    final u1 = math.atan((1 - f) * math.tan(latitude));
    final sinU = math.sin(u1), cosU = math.cos(u1), sa = math.sin(azimuth), ca = math.cos(azimuth);
    final sigma1 = math.atan2(math.tan(u1), ca), sinAlpha = cosU * sa;
    final cos2Alpha = 1 - sinAlpha * sinAlpha;
    final u2 = cos2Alpha * (a * a - b * b) / (b * b);
    final aa = 1 + u2 / 16384 * (4096 + u2 * (-768 + u2 * (320 - 175 * u2)));
    final bb = u2 / 1024 * (256 + u2 * (-128 + u2 * (74 - 47 * u2)));
    final initial = distance / (b * aa);
    var sigma = initial;
    for (var i = 0; i < 30; i++) {
      final ss = math.sin(sigma), cs = math.cos(sigma), cm = math.cos(2 * sigma1 + sigma);
      final delta =
          bb * ss * (cm + bb / 4 * (cs * (-1 + 2 * cm * cm) - bb / 6 * cm * (-3 + 4 * ss * ss) * (-3 + 4 * cm * cm)));
      final next = initial + delta;
      if ((next - sigma).abs() < 1e-14) {
        sigma = next;
        break;
      }
      sigma = next;
    }
    final ss = math.sin(sigma), cs = math.cos(sigma), cm = math.cos(2 * sigma1 + sigma);
    final tmp = sinU * ss - cosU * cs * ca;
    final lat = math.atan2(sinU * cs + cosU * ss * ca, (1 - f) * math.sqrt(sinAlpha * sinAlpha + tmp * tmp));
    final lambda = math.atan2(ss * sa, cosU * cs - sinU * ss * ca);
    final c = f / 16 * cos2Alpha * (4 + f * (4 - 3 * cos2Alpha));
    final l = lambda - (1 - c) * f * sinAlpha * (sigma + c * ss * (cm + c * cs * (-1 + 2 * cm * cm)));
    return (lat, _angle(longitude + l));
  }

  static MeasurementInverse _shoot(double p1, double l1, double p2, double l2) {
    final weight = math.max(1e-8, math.cos(p2).abs());
    (double, double) residual(double angle, double distance) {
      final end = _direct(p1, l1, angle, distance);
      return (end.$1 - p2, _angle(end.$2 - l2) * weight);
    }

    double norm((double, double) r) => math.sqrt(r.$1 * r.$1 + r.$2 * r.$2);
    MeasurementInverse? best;
    // Both polar routes and oblique routes are needed near antipodes. Choose
    // the shortest converged positive geodesic, with a deterministic tie.
    final start = p1 < 0 ? math.pi : 0.0;
    for (var seed = 0; seed < 12; seed++) {
      var alpha = start + seed * math.pi / 6, distance = 20003931.458625;
      for (var iteration = 0; iteration < 60; iteration++) {
        final r = residual(alpha, distance), error = norm(r);
        if (error < 2e-13) {
          if (best == null || distance < best.distanceMeters - 1e-5) {
            best = (distanceMeters: distance, azimuthDegrees: _degrees(alpha));
          }
          break;
        }
        const da = 1e-6, ds = 1.0;
        final ra = residual(alpha + da, distance), rd = residual(alpha, distance + ds);
        final j11 = (ra.$1 - r.$1) / da, j21 = (ra.$2 - r.$2) / da;
        final j12 = rd.$1 - r.$1, j22 = rd.$2 - r.$2;
        final determinant = j11 * j22 - j12 * j21;
        if (!determinant.isFinite || determinant.abs() < 1e-24) break;
        final angleStep = ((-r.$1 * j22 + j12 * r.$2) / determinant).clamp(-.5, .5);
        final distanceStep = ((j21 * r.$1 - j11 * r.$2) / determinant).clamp(-2000000.0, 2000000.0);
        var accepted = false;
        for (var scale = 1.0; scale >= 1 / 1024; scale /= 2) {
          final nextDistance = distance + scale * distanceStep;
          if (nextDistance <= 0 || nextDistance > 20100000) continue;
          final nextAlpha = alpha + scale * angleStep;
          if (norm(residual(nextAlpha, nextDistance)) < error) {
            alpha = nextAlpha;
            distance = nextDistance;
            accepted = true;
            break;
          }
        }
        if (!accepted) break;
      }
    }
    if (best != null) return best;
    throw StateError('WGS84 geodesic did not converge');
  }
}

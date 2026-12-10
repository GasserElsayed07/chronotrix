import 'dart:math' as math;

/// Fold [angle] into -pi..pi so a step across the seam stays small.
double wrapAngle(double angle) {
  var value = angle % (2 * math.pi);
  if (value > math.pi) value -= 2 * math.pi;
  if (value < -math.pi) value += 2 * math.pi;
  return value;
}

/// Scale a finger's angle step down when the finger is inside the icon ring.
///
/// Angle is measured around the hub, so a few pixels near the center is a
/// large turn. At [minRadius] and beyond the step is left alone.
double dampedAngleDelta({
  required double rawDelta,
  required double radius,
  required double minRadius,
}) {
  if (minRadius <= 0) return rawDelta;
  final r2 = radius * radius;
  final floor = minRadius * minRadius;
  return rawDelta * (r2 / math.max(r2, floor));
}

/// The face closest to the marker at the top.
int selectedIndex({required double rotation, required int count}) {
  final slice = 2 * math.pi / count;
  var best = 0;
  var bestDistance = double.infinity;
  for (var i = 0; i < count; i++) {
    final distance = wrapAngle(i * slice + rotation).abs();
    if (distance < bestDistance) {
      bestDistance = distance;
      best = i;
    }
  }
  return best;
}

/// The short turn from [rotation] onto the face already under the marker.
double snapDelta({required double rotation, required int count}) {
  final slice = 2 * math.pi / count;
  final selected = selectedIndex(rotation: rotation, count: count);
  return wrapAngle(-selected * slice - rotation);
}

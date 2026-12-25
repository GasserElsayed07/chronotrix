import 'dart:math' as math;

import 'package:chronotrix/dial_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const count = 11;
  final slice = 2 * math.pi / count;

  test('a drag on the ring keeps its angle, a drag near the hub does not', () {
    const raw = 0.4;
    const minRadius = 80.0;

    final onRing = dampedAngleDelta(
      rawDelta: raw,
      radius: minRadius,
      minRadius: minRadius,
    );
    final outside = dampedAngleDelta(
      rawDelta: raw,
      radius: 200,
      minRadius: minRadius,
    );
    final nearHub = dampedAngleDelta(
      rawDelta: raw,
      radius: 20,
      minRadius: minRadius,
    );

    expect(onRing, raw);
    expect(outside, raw);
    expect(nearHub, closeTo(raw * (20 * 20) / (minRadius * minRadius), 1e-9));
    expect(nearHub.abs(), lessThan(onRing.abs()));
  });

  test('a missing ring radius leaves the step alone', () {
    expect(dampedAngleDelta(rawDelta: 0.3, radius: 4, minRadius: 0), 0.3);
  });

  test('snap takes the short step onto the face under the marker', () {
    final rotation = -2 * slice + 0.05;
    final delta = snapDelta(rotation: rotation, count: count);

    expect(delta.abs(), lessThan(math.pi));
    expect(wrapAngle(rotation + delta), closeTo(wrapAngle(-2 * slice), 1e-9));
  });

  test('snap crosses to the next face once the marker is past halfway', () {
    final rotation = -0.5 * slice - 0.01;
    final delta = snapDelta(rotation: rotation, count: count);

    expect(selectedIndex(rotation: rotation, count: count), 1);
    expect(wrapAngle(rotation + delta), closeTo(wrapAngle(-slice), 1e-9));
    expect(delta.abs(), lessThan(slice));
  });

  test('a rotation past a full turn still snaps by the short step', () {
    final rotation = -2 * math.pi + 0.2;
    final delta = snapDelta(rotation: rotation, count: count);

    expect(delta, closeTo(-0.2, 1e-9));
    expect(wrapAngle(rotation + delta), closeTo(0, 1e-9));
  });

  test('a tapped face turns anti-clockwise onto the marker', () {
    final delta = antiClockwiseDelta(rotation: 0, index: 1, count: count);

    expect(delta, closeTo(-slice, 1e-9));
    expect(selectedIndex(rotation: delta, count: count), 1);
  });

  test('a face one step clockwise still turns the long way anti-clockwise', () {
    final delta = antiClockwiseDelta(
      rotation: 0,
      index: count - 1,
      count: count,
    );

    expect(delta, lessThan(0));
    expect(delta, closeTo(-(count - 1) * slice, 1e-9));
    expect(delta.abs(), greaterThan(math.pi));
    expect(selectedIndex(rotation: delta, count: count), count - 1);
  });

  test('the face already under the marker does not turn', () {
    final rotation = -3 * slice;
    expect(
      antiClockwiseDelta(rotation: rotation, index: 3, count: count),
      closeTo(0, 1e-9),
    );
  });
}

import 'package:chronotrix/time_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('timestamps always use 3 millisecond digits so text sorting works', () {
    final earlier = formatTimestamp(DateTime.utc(2026, 1, 1, 0, 0, 0, 9));
    final later = formatTimestamp(DateTime.utc(2026, 1, 1, 0, 0, 0, 10));

    expect(earlier, '2026-01-01T00:00:00.009Z');
    expect(later, '2026-01-01T00:00:00.010Z');
    expect(earlier.compareTo(later) < 0, isTrue);
    expect(DateTime.parse(earlier).toUtc().millisecond, 9);
  });

  test('durations match the Mind Extension status line', () {
    expect(formatDuration(Duration.zero), '0m');
    expect(formatDuration(const Duration(minutes: 23)), '23m');
    expect(formatDuration(const Duration(minutes: 60)), '1h');
    expect(formatDuration(const Duration(minutes: 125)), '2h 5m');
    expect(formatDuration(const Duration(seconds: -5)), '0m');
  });

  test('clocks are 12-hour with am and pm', () {
    expect(format12Hour(0, 5), '12:05 am');
    expect(format12Hour(12, 15), '12:15 pm');
    expect(format12Hour(15, 0), '3:00 pm');
    expect(format12Hour(9, 7), '9:07 am');
  });
}

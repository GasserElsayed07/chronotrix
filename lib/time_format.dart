/// How times are shown.
///
/// The notification text is built again in Kotlin (`StatusNotification.kt`)
/// because the phone must update it while Flutter is not running. Keep the
/// duration rules the same in both places:
///   0 minutes  -> 0m
///   23 minutes -> 23m
///   60 minutes -> 1h
///   125 minutes -> 2h 5m
library;

/// UTC timestamp stored in SQLite and sent to the server.
///
/// Always 3 millisecond digits. Mixed lengths would sort in the wrong order
/// when compared as plain text, which is how the database orders events.
String formatTimestamp(DateTime time) {
  final utc = time.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  String three(int value) => value.toString().padLeft(3, '0');
  final year = utc.year.toString().padLeft(4, '0');
  return '$year-${two(utc.month)}-${two(utc.day)}'
      'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}'
      '.${three(utc.millisecond)}Z';
}

/// Elapsed time for the big number and the notification.
String formatDuration(Duration elapsed) {
  final minutes = elapsed.isNegative ? 0 : elapsed.inMinutes;
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (remainder == 0) return '${hours}h';
  return '${hours}h ${remainder}m';
}

/// 12-hour clock, for example `12:15 pm`. Never 24-hour.
String format12Hour(int hour24, int minute) {
  final suffix = hour24 >= 12 ? 'pm' : 'am';
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minutes = minute.toString().padLeft(2, '0');
  return '$hour12:$minutes $suffix';
}

/// [time] is shown in the phone's local timezone.
String formatClock(DateTime time) {
  final local = time.toLocal();
  return format12Hour(local.hour, local.minute);
}

/// One state switch, stored on the phone.
///
/// [timestamp] is the moment the switch actually happened, in UTC.
/// It stays the original string so we can send it back unchanged.
/// [synced] is false until Mind Extension has accepted it.
library;

class ActivityEvent {
  const ActivityEvent({
    required this.id,
    required this.state,
    required this.timestamp,
    required this.synced,
    required this.createdAt,
    this.detail,
  });

  final String id;
  final String state;
  final String timestamp;
  final bool synced;
  final String createdAt;

  /// The custom title when [state] is `other`. Null for every other state.
  final String? detail;

  DateTime get time => DateTime.parse(timestamp);

  ActivityEvent copyWith({bool? synced}) {
    return ActivityEvent(
      id: id,
      state: state,
      timestamp: timestamp,
      synced: synced ?? this.synced,
      createdAt: createdAt,
      detail: detail,
    );
  }
}

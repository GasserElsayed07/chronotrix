import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/activity_event.dart';
import '../data/settings_store.dart';
import '../states.dart';

/// HTTP calls to Mind Extension.
///
/// Two routes matter:
///
/// * `GET /api/activity/status?format=json` — what the server thinks is current.
/// * `POST /api/activity/toggle` — the route that exists today. Body is
///   `{ state }`. Extra fields are ignored. The server stamps the switch
///   with its own clock, so an offline event is recorded when it arrives,
///   not when it was tapped.
///
/// `POST /api/activity/sync` is tried first. On 404 we fall back to toggle.
/// The body is `{ events: [{ eventId, state, timestamp, detail }] }`.
/// [detail] is the custom title when state is `other`.
class MeApi {
  MeApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 15);

  Future<StatusPull> fetchStatus(AppSettings settings) async {
    final response = await _send(
      () => _client.get(
        _uri(settings, '/api/activity/status?format=json'),
        headers: _headers(settings),
      ),
    );
    if (response.statusCode != 200) {
      return StatusPull.failed(response.statusCode);
    }
    final json = _decodeMap(response.body);
    if (json == null) return StatusPull.failed(response.statusCode);
    final state = json['state'];
    final since = json['since'];
    if (state is! String || since is! String) {
      return StatusPull.failed(response.statusCode);
    }
    final detail = json['detail'];
    return StatusPull.ok(
      state: state,
      since: since,
      detail: detail is String ? detail : null,
    );
  }

  /// Uploads [events] oldest-first. Returns which ids the server accepted.
  ///
  /// On the current server only the latest state is sent, and every pending
  /// id is returned so we stop retrying. Replaying the older ones through
  /// toggle would invent a pile of one-second sessions "right now".
  Future<UploadResult> upload(
    AppSettings settings,
    List<ActivityEvent> events,
  ) async {
    if (events.isEmpty) return UploadResult.accepted(const []);

    final syncResponse = await _send(
      () => _client.post(
        _uri(settings, '/api/activity/sync'),
        headers: _headers(settings),
        body: jsonEncode({
          'events': [
            for (final event in events)
              {
                'eventId': event.id,
                'state': event.state,
                'timestamp': event.timestamp,
                if (event.detail != null) 'detail': event.detail,
              },
          ],
        }),
      ),
    );

    if (syncResponse.statusCode == 200) {
      return UploadResult.accepted(
        _acceptedIds(syncResponse.body, events),
        note: 'Server answered 200 on sync.',
      );
    }
    if (syncResponse.statusCode != 404) {
      return UploadResult.failed(
        syncResponse.statusCode,
        note: 'sync route answered ${syncResponse.statusCode}',
      );
    }

    final latest = events.last;
    final toggleResponse = await _send(
      () => _client.post(
        _uri(settings, '/api/activity/toggle'),
        headers: _headers(settings),
        body: jsonEncode({
          'state': latest.state,
          'timestamp': latest.timestamp,
          'eventId': latest.id,
          if (latest.detail != null) 'detail': latest.detail,
        }),
      ),
    );
    if (toggleResponse.statusCode >= 200 && toggleResponse.statusCode < 300) {
      return UploadResult.accepted(
        events.map((event) => event.id).toList(),
        note:
            'Sync route missing. Toggle answered ${toggleResponse.statusCode}.',
      );
    }
    return UploadResult.failed(
      toggleResponse.statusCode,
      note: 'Sync route missing. Toggle answered ${toggleResponse.statusCode}.',
    );
  }

  /// Used by the settings sheet. Returns a short sentence, never a stack trace.
  Future<String> testConnection(AppSettings settings) async {
    if (!settings.baseUrl.startsWith('https://') &&
        !settings.baseUrl.startsWith('http://')) {
      return 'The URL needs to start with https://';
    }
    try {
      final pull = await fetchStatus(settings);
      if (pull.state != null) {
        final label = ActivityStates.displayLabel(pull.state!, pull.detail);
        return 'Connected. Server says $label.';
      }
      if (pull.statusCode == 401) return 'The API key was rejected.';
      if (pull.statusCode == 404) {
        return "That URL doesn't have the activity API.";
      }
      return "Couldn't reach Mind Extension.";
    } on TimeoutException {
      return 'Mind Extension did not answer in time.';
    } catch (_) {
      return "Couldn't reach Mind Extension.";
    }
  }

  Uri _uri(AppSettings settings, String path) {
    return Uri.parse('${settings.baseUrl}$path');
  }

  Map<String, String> _headers(AppSettings settings) {
    return {
      'content-type': 'application/json',
      'x-api-key': settings.apiKey,
      'cache-control': 'no-cache',
    };
  }

  Future<http.Response> _send(Future<http.Response> Function() request) {
    return request().timeout(_timeout);
  }

  List<String> _acceptedIds(String body, List<ActivityEvent> events) {
    final json = _decodeMap(body);
    final raw = json?['syncedIds'];
    if (raw is List) {
      return raw.map((id) => id.toString()).toList();
    }
    return events.map((event) => event.id).toList();
  }

  Map<String, dynamic>? _decodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {
      // The live status route can also answer with plain text. Ignore that.
    }
    return null;
  }
}

class StatusPull {
  const StatusPull._({this.state, this.since, this.detail, this.statusCode});

  final String? state;
  final String? since;
  final String? detail;
  final int? statusCode;

  factory StatusPull.ok({
    required String state,
    required String since,
    String? detail,
  }) {
    return StatusPull._(
      state: state,
      since: since,
      detail: detail,
      statusCode: 200,
    );
  }

  factory StatusPull.failed(int statusCode) {
    return StatusPull._(statusCode: statusCode);
  }
}

class UploadResult {
  const UploadResult._({
    required this.acceptedIds,
    required this.statusCode,
    this.note,
  });

  final List<String>? acceptedIds;
  final int statusCode;

  /// Short description for the on-phone sync log. Never includes the API key.
  final String? note;

  bool get ok => acceptedIds != null;

  /// 401 and 400 will not start working just by retrying.
  bool get shouldRetry => statusCode == 0 || statusCode >= 500;

  factory UploadResult.accepted(List<String> ids, {String? note}) {
    return UploadResult._(acceptedIds: ids, statusCode: 200, note: note);
  }

  factory UploadResult.failed(int statusCode, {String? note}) {
    return UploadResult._(
      acceptedIds: null,
      statusCode: statusCode,
      note: note,
    );
  }
}

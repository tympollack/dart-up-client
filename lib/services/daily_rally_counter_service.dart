// =============================================================================
// daily_rally_counter_service.dart
//
// Client integration for the atomic Upstash Redis daily rally match counter
// exposed via SunShade Hub (`/api/dartup/rally-counter` and `/api/matches/ingest`).
// Fails soft on network/server outages so match completion is never blocked.
// =============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Formats a [DateTime] as UTC `YYYY-MM-DD`.
String formatUtcDate(DateTime dt) {
  final utc = dt.toUtc();
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Builds the canonical Upstash Redis rally counter key:
/// `dartup:rally:{utc_date}:{user_id}`.
String buildRallyCounterKey(String utcDate, String userId) =>
    'dartup:rally:$utcDate:$userId';

/// Returns the next UTC midnight strictly after [now].
DateTime nextUtcMidnight(DateTime now) {
  final utc = now.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day + 1);
}

/// Daily rally participation status returned on match completion.
class DailyRallyStatus {
  static const int defaultDailyCap = 5;

  final int matchesToday;
  final bool rewardEligible;
  final int remainingForCap;
  final String utcDate;
  final int dailyCap;
  final String key;
  final bool degraded;

  const DailyRallyStatus({
    required this.matchesToday,
    required this.rewardEligible,
    required this.remainingForCap,
    required this.utcDate,
    this.dailyCap = defaultDailyCap,
    required this.key,
    this.degraded = false,
  });

  factory DailyRallyStatus.degradedFallback({
    required String userId,
    DateTime? now,
    int dailyCap = defaultDailyCap,
  }) {
    final dateStr = formatUtcDate(now ?? DateTime.now().toUtc());
    return DailyRallyStatus(
      matchesToday: 0,
      rewardEligible: false,
      remainingForCap: dailyCap,
      utcDate: dateStr,
      dailyCap: dailyCap,
      key: buildRallyCounterKey(dateStr, userId),
      degraded: true,
    );
  }

  static DailyRallyStatus? tryParse(Map<String, dynamic>? json) {
    if (json == null) return null;
    if (!json.containsKey('matches_today') ||
        !json.containsKey('reward_eligible') ||
        !json.containsKey('remaining_for_cap')) {
      return null;
    }

    final int matches = json['matches_today'] is num
        ? (json['matches_today'] as num).toInt()
        : 0;
    final int remaining = json['remaining_for_cap'] is num
        ? (json['remaining_for_cap'] as num).toInt()
        : 0;
    final int cap = json['daily_cap'] is num
        ? (json['daily_cap'] as num).toInt()
        : defaultDailyCap;
    final String utcDate = json['utc_date'] is String
        ? json['utc_date'] as String
        : formatUtcDate(DateTime.now().toUtc());
    final String key = json['key'] is String
        ? json['key'] as String
        : buildRallyCounterKey(utcDate, 'unknown');

    return DailyRallyStatus(
      matchesToday: matches < 0 ? 0 : matches,
      rewardEligible: json['reward_eligible'] == true,
      remainingForCap: remaining < 0 ? 0 : remaining,
      utcDate: utcDate,
      dailyCap: cap > 0 ? cap : defaultDailyCap,
      key: key,
      degraded: json['degraded'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'matches_today': matchesToday,
        'reward_eligible': rewardEligible,
        'remaining_for_cap': remainingForCap,
        'utc_date': utcDate,
        'daily_cap': dailyCap,
        'key': key,
        if (degraded) 'degraded': true,
      };
}

/// Fail-soft client for the Hub Upstash Redis daily rally match counter.
class DailyRallyCounterService {
  static const String defaultBaseUrl = String.fromEnvironment(
    'HUB_API_URL',
    defaultValue: String.fromEnvironment(
      'SUNSHADE_HUB_URL',
      defaultValue: 'https://hub-stag.sunshade.icu',
    ),
  );

  DailyRallyCounterService({
    this.baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 5),
    this.dailyCap = DailyRallyStatus.defaultDailyCap,
  })  : _ownsHttpClient = httpClient == null,
        _httpClient = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Duration timeout;
  final int dailyCap;

  /// Increments the authenticated pilot's daily match count via the Hub API.
  /// Always fails soft so match completion is never blocked when unreachable.
  Future<DailyRallyStatus> recordMatchCompletion({
    required String accessToken,
    required String userId,
    DateTime? now,
  }) async {
    return _request(
      method: 'POST',
      accessToken: accessToken,
      userId: userId,
      now: now,
    );
  }

  /// Reads the authenticated pilot's current daily match count without incrementing.
  /// Always fails soft when unreachable.
  Future<DailyRallyStatus> fetchDailyStatus({
    required String accessToken,
    required String userId,
    DateTime? now,
  }) async {
    return _request(
      method: 'GET',
      accessToken: accessToken,
      userId: userId,
      now: now,
    );
  }

  Future<DailyRallyStatus> _request({
    required String method,
    required String accessToken,
    required String userId,
    DateTime? now,
  }) async {
    final fallback = DailyRallyStatus.degradedFallback(
      userId: userId,
      now: now,
      dailyCap: dailyCap,
    );

    if (accessToken.trim().isEmpty || userId.trim().isEmpty) {
      return fallback;
    }

    final uri = Uri.parse('$baseUrl/api/dartup/rally-counter');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    try {
      final http.Response response = method == 'POST'
          ? await _httpClient.post(uri, headers: headers).timeout(timeout)
          : await _httpClient.get(uri, headers: headers).timeout(timeout);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          response.body.isEmpty) {
        return fallback;
      }

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['error'] != null) {
        return fallback;
      }

      return DailyRallyStatus.tryParse(decoded) ?? fallback;
    } catch (e) {
      debugPrint('[DailyRallyCounterService] failing soft: $e');
      return fallback;
    }
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}

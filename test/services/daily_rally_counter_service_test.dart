import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sd_client/services/daily_rally_counter_service.dart';

void main() {
  group('TASK-API-RALLY-COUNTER: DailyRallyCounterService', () {
    test('builds canonical key dartup:rally:{utc_date}:{user_id} and UTC midnight boundary', () {
      final now = DateTime.utc(2027, 1, 2, 23, 59, 30);
      expect(formatUtcDate(now), equals('2027-01-02'));
      expect(
        buildRallyCounterKey(formatUtcDate(now), 'pilot-42'),
        equals('dartup:rally:2027-01-02:pilot-42'),
      );
      expect(nextUtcMidnight(now), equals(DateTime.utc(2027, 1, 3, 0, 0, 0)));
    });

    test('recordMatchCompletion parses matches_today, reward_eligible, and remaining_for_cap', () async {
      String? capturedAuth;
      String? capturedMethod;
      final mockClient = MockClient((http.Request request) async {
        capturedAuth = request.headers['Authorization'];
        capturedMethod = request.method;
        return http.Response(
          jsonEncode({
            'matches_today': 3,
            'reward_eligible': true,
            'remaining_for_cap': 2,
            'utc_date': '2027-01-02',
            'daily_cap': 5,
            'key': 'dartup:rally:2027-01-02:pilot-42',
          }),
          200,
        );
      });

      final service = DailyRallyCounterService(
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: mockClient,
      );
      final status = await service.recordMatchCompletion(
        accessToken: 'jwt_token',
        userId: 'pilot-42',
      );

      expect(capturedMethod, equals('POST'));
      expect(capturedAuth, equals('Bearer jwt_token'));
      expect(status.matchesToday, equals(3));
      expect(status.rewardEligible, isTrue);
      expect(status.remainingForCap, equals(2));
      expect(status.degraded, isFalse);
      expect(status.key, equals('dartup:rally:2027-01-02:pilot-42'));
      service.dispose();
    });

    test('fails soft on HTTP 5xx, error body, and network timeout', () async {
      int call = 0;
      final mockClient = MockClient((http.Request request) async {
        call++;
        if (call == 1) {
          return http.Response('Service Unavailable', 503);
        }
        if (call == 2) {
          return http.Response(jsonEncode({'error': 'Redis unreachable'}), 200);
        }
        throw TimeoutException('request timed out');
      });

      final service = DailyRallyCounterService(
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: mockClient,
      );

      for (int i = 0; i < 3; i++) {
        final status = await service.recordMatchCompletion(
          accessToken: 'jwt_token',
          userId: 'pilot-42',
          now: DateTime.utc(2027, 1, 2, 12),
        );
        expect(status.degraded, isTrue);
        expect(status.matchesToday, equals(0));
        expect(status.rewardEligible, isFalse);
        expect(status.remainingForCap, equals(5));
        expect(status.key, equals('dartup:rally:2027-01-02:pilot-42'));
      }
      service.dispose();
    });
  });
}

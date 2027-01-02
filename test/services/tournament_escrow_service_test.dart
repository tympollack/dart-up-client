import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sd_client/services/tournament_escrow_service.dart';

void main() {
  const matchId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';

  group('TASK-TOURNAMENT-ESCROW-SERVICE: TournamentEscrowService', () {
    test('lockEntry sends Idempotency-Key, retries transient 503 safely, and handles already_locked', () async {
      int attempts = 0;
      final seenKeys = <String?>[];
      final lockedKeys = <String>{};
      int wallet = 500;

      final mockClient = MockClient((http.Request request) async {
        attempts++;
        final key = request.headers['Idempotency-Key'];
        seenKeys.add(key);
        if (attempts == 1) {
          return http.Response(jsonEncode({'error': 'Transient outage'}), 503);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['action'], equals('lock_entry'));
        expect(body['idempotency_key'], equals(key));

        if (lockedKeys.contains(key)) {
          return http.Response(
            jsonEncode({
              'success': true,
              'status': 'already_locked',
              'match_id': matchId,
              'user_id': userId,
              'amount': body['amount_sht'],
              'total_escrow_amount': 100,
              'current_balance': wallet,
            }),
            200,
          );
        }
        lockedKeys.add(key!);
        wallet -= body['amount_sht'] as int;
        return http.Response(
          jsonEncode({
            'success': true,
            'status': 'entry_locked',
            'entry_id': 'entry_1',
            'match_id': matchId,
            'user_id': userId,
            'amount': body['amount_sht'],
            'total_escrow_amount': 100,
            'new_balance': wallet,
          }),
          200,
        );
      });

      final service = TournamentEscrowService(
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: mockClient,
        accessTokenProvider: () => 'jwt_p1',
        retryDelay: Duration.zero,
      );

      final first = await service.lockEntry(matchId, userId, 100, 'idemp_lock_1');
      expect(first.ok, isTrue);
      expect(first.attempts, equals(2));
      expect(first.wasAlreadyLocked, isFalse);
      expect(first.balanceAfter, equals(400));
      expect(seenKeys, equals(['idemp_lock_1', 'idemp_lock_1']));

      final replay = await service.lockEntry(matchId, userId, 100, 'idemp_lock_1');
      expect(replay.ok, isTrue);
      expect(replay.wasAlreadyLocked, isTrue);
      expect(replay.balanceAfter, equals(400));
      expect(wallet, equals(400));
      service.dispose();
    });

    test('settleMatch and refundMatch handle idempotent replay and validation guards', () async {
      bool settled = false;
      bool refunded = false;
      final mockClient = MockClient((http.Request request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['action'] == 'settle') {
          if (settled) {
            return http.Response(
              jsonEncode({
                'success': true,
                'status': 'already_settled',
                'match_id': matchId,
                'winner_id': userId,
                'payout': 200,
                'winner_current_balance': 600,
              }),
              200,
            );
          }
          settled = true;
          return http.Response(
            jsonEncode({
              'success': true,
              'status': 'escrow_settled',
              'match_id': matchId,
              'winner_id': userId,
              'payout': 200,
              'winner_balance': 600,
            }),
            200,
          );
        }

        if (body['action'] == 'refund') {
          if (refunded) {
            return http.Response(
              jsonEncode({
                'success': true,
                'status': 'already_refunded',
                'match_id': matchId,
                'refunded_amount': 100,
                'entries_refunded': 2,
              }),
              200,
            );
          }
          refunded = true;
          return http.Response(
            jsonEncode({
              'success': true,
              'status': 'escrow_refunded',
              'match_id': matchId,
              'refunded_amount': 100,
              'entries_refunded': 2,
            }),
            200,
          );
        }

        return http.Response(jsonEncode({'error': 'Conflict'}), 409);
      });

      final service = TournamentEscrowService(
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: mockClient,
        serviceKey: 'svc_key',
        retryDelay: Duration.zero,
      );

      final badAmt = await service.lockEntry(matchId, userId, 0, 'bad');
      expect(badAmt.ok, isFalse);
      expect(badAmt.statusCode, equals(400));

      final settle1 = await service.settleMatch(matchId, userId, 'idemp_settle_1');
      expect(settle1.ok, isTrue);
      expect(settle1.wasAlreadySettled, isFalse);
      expect(settle1.payoutSht, equals(200));

      final settle2 = await service.settleMatch(matchId, userId, 'idemp_settle_1');
      expect(settle2.ok, isTrue);
      expect(settle2.wasAlreadySettled, isTrue);

      final refund1 = await service.refundMatch(
        matchId,
        'idemp_refund_1',
        reason: 'aborted_before_start',
      );
      expect(refund1.ok, isTrue);
      expect(refund1.wasAlreadyRefunded, isFalse);
      expect(refund1.entriesRefunded, equals(2));

      final refund2 = await service.refundMatch(matchId, 'idemp_refund_1');
      expect(refund2.ok, isTrue);
      expect(refund2.wasAlreadyRefunded, isTrue);
      service.dispose();
    });

    test('does not retry 409 conflict responses', () async {
      int attempts = 0;
      final mockClient = MockClient((http.Request request) async {
        attempts++;
        return http.Response(jsonEncode({'error': 'Conflict: idempotency key mismatch'}), 409);
      });

      final service = TournamentEscrowService(
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: mockClient,
        accessTokenProvider: () => 'jwt_p1',
        maxRetries: 3,
        retryDelay: Duration.zero,
      );

      final res = await service.lockEntry(matchId, userId, 100, 'dup_key');
      expect(res.ok, isFalse);
      expect(res.statusCode, equals(409));
      expect(res.attempts, equals(1));
      expect(attempts, equals(1));
      service.dispose();
    });
  });
}

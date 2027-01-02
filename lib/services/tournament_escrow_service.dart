// =============================================================================
// tournament_escrow_service.dart
//
// Client service for P2P tournament entry locking, idempotent settlement, and
// pre-start abort/refund backed by SunShade Hub `/api/dartup/escrow` and the
// atomic `dart_up` PostgreSQL RPCs.
// =============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Result of locking a player's P2P tournament entry stake.
class EscrowLockResult {
  final bool ok;
  final int statusCode;
  final int attempts;
  final String idempotencyKey;
  final String? status; // 'entry_locked' | 'already_locked'
  final String? entryId;
  final String? matchId;
  final String? userId;
  final int? amountSht;
  final int? totalEscrowAmount;
  final int? balanceAfter;
  final String? error;

  const EscrowLockResult({
    required this.ok,
    required this.statusCode,
    required this.attempts,
    required this.idempotencyKey,
    this.status,
    this.entryId,
    this.matchId,
    this.userId,
    this.amountSht,
    this.totalEscrowAmount,
    this.balanceAfter,
    this.error,
  });

  bool get wasAlreadyLocked => status == 'already_locked';
}

/// Result of settling a completed P2P tournament match escrow.
class EscrowSettlementResult {
  final bool ok;
  final int statusCode;
  final int attempts;
  final String idempotencyKey;
  final String? status; // 'escrow_settled' | 'already_settled'
  final String? matchId;
  final String? winnerId;
  final int? payoutSht;
  final int? winnerBalanceAfter;
  final String? error;

  const EscrowSettlementResult({
    required this.ok,
    required this.statusCode,
    required this.attempts,
    required this.idempotencyKey,
    this.status,
    this.matchId,
    this.winnerId,
    this.payoutSht,
    this.winnerBalanceAfter,
    this.error,
  });

  bool get wasAlreadySettled => status == 'already_settled';
}

/// Result of refunding/releasing locked entries for a match aborted before start.
class EscrowRefundResult {
  final bool ok;
  final int statusCode;
  final int attempts;
  final String idempotencyKey;
  final String? status; // 'escrow_refunded' | 'already_refunded'
  final String? matchId;
  final int? refundedAmountSht;
  final int? entriesRefunded;
  final String? error;

  const EscrowRefundResult({
    required this.ok,
    required this.statusCode,
    required this.attempts,
    required this.idempotencyKey,
    this.status,
    this.matchId,
    this.refundedAmountSht,
    this.entriesRefunded,
    this.error,
  });

  bool get wasAlreadyRefunded => status == 'already_refunded';
}

/// Financial client for P2P tournament escrow operations against SunShade Hub.
///
/// Always forwards `Idempotency-Key` both in the HTTP header and request body,
/// retrying transient 5xx/network errors with the **same** idempotency key so
/// duplicate calls never double-charge, double-settle, or double-refund.
class TournamentEscrowService {
  static const String defaultBaseUrl = String.fromEnvironment(
    'HUB_API_URL',
    defaultValue: String.fromEnvironment(
      'SUNSHADE_HUB_URL',
      defaultValue: 'https://hub-stag.sunshade.icu',
    ),
  );

  TournamentEscrowService({
    this.baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    this.maxRetries = 3,
    this.retryDelay = const Duration(milliseconds: 20),
    this.accessTokenProvider,
    this.serviceKey,
  })  : _ownsHttpClient = httpClient == null,
        _httpClient = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final int maxRetries;
  final Duration retryDelay;
  final String? Function()? accessTokenProvider;
  final String? serviceKey;

  /// Locks [amountSht] SHT utility tokens for [userId] entering [matchId].
  /// Duplicate calls sharing [idempotencyKey] are idempotent and will not
  /// double-charge the player.
  Future<EscrowLockResult> lockEntry(
    String matchId,
    String userId,
    int amountSht,
    String idempotencyKey, {
    Map<String, dynamic>? metadata,
  }) async {
    final cleanMatchId = matchId.trim();
    final cleanUserId = userId.trim();
    final cleanKey = idempotencyKey.trim();

    if (cleanMatchId.isEmpty || cleanUserId.isEmpty || cleanKey.isEmpty) {
      return EscrowLockResult(
        ok: false,
        statusCode: 400,
        attempts: 0,
        idempotencyKey: cleanKey,
        error: 'matchId, userId, and idempotencyKey are required.',
      );
    }
    if (amountSht <= 0) {
      return EscrowLockResult(
        ok: false,
        statusCode: 400,
        attempts: 0,
        idempotencyKey: cleanKey,
        error: 'amountSht must be a positive whole-token integer.',
      );
    }

    final resp = await _postEscrow(
      idempotencyKey: cleanKey,
      body: {
        'action': 'lock_entry',
        'match_id': cleanMatchId,
        'user_id': cleanUserId,
        'amount_sht': amountSht,
        'idempotency_key': cleanKey,
        if (metadata != null && metadata.isNotEmpty) 'metadata': metadata,
      },
    );

    if (!resp.ok) {
      return EscrowLockResult(
        ok: false,
        statusCode: resp.statusCode,
        attempts: resp.attempts,
        idempotencyKey: cleanKey,
        error: resp.error,
      );
    }

    final data = resp.data ?? const {};
    return EscrowLockResult(
      ok: true,
      statusCode: resp.statusCode,
      attempts: resp.attempts,
      idempotencyKey: cleanKey,
      status: data['status']?.toString(),
      entryId: data['entry_id']?.toString(),
      matchId: data['match_id']?.toString() ?? cleanMatchId,
      userId: data['user_id']?.toString() ?? cleanUserId,
      amountSht: data['amount'] is num ? (data['amount'] as num).toInt() : amountSht,
      totalEscrowAmount: data['total_escrow_amount'] is num
          ? (data['total_escrow_amount'] as num).toInt()
          : null,
      balanceAfter: (data['new_balance'] ?? data['current_balance']) is num
          ? ((data['new_balance'] ?? data['current_balance']) as num).toInt()
          : null,
    );
  }

  /// Deterministically settles [matchId] escrow to [winnerId].
  /// Duplicate calls sharing [idempotencyKey] are idempotent and will not
  /// double-settle.
  Future<EscrowSettlementResult> settleMatch(
    String matchId,
    String winnerId,
    String idempotencyKey,
  ) async {
    final cleanMatchId = matchId.trim();
    final cleanWinnerId = winnerId.trim();
    final cleanKey = idempotencyKey.trim();

    if (cleanMatchId.isEmpty || cleanWinnerId.isEmpty || cleanKey.isEmpty) {
      return EscrowSettlementResult(
        ok: false,
        statusCode: 400,
        attempts: 0,
        idempotencyKey: cleanKey,
        error: 'matchId, winnerId, and idempotencyKey are required.',
      );
    }

    final resp = await _postEscrow(
      idempotencyKey: cleanKey,
      body: {
        'action': 'settle',
        'match_id': cleanMatchId,
        'winner_id': cleanWinnerId,
        'idempotency_key': cleanKey,
      },
    );

    if (!resp.ok) {
      return EscrowSettlementResult(
        ok: false,
        statusCode: resp.statusCode,
        attempts: resp.attempts,
        idempotencyKey: cleanKey,
        error: resp.error,
      );
    }

    final data = resp.data ?? const {};
    return EscrowSettlementResult(
      ok: true,
      statusCode: resp.statusCode,
      attempts: resp.attempts,
      idempotencyKey: cleanKey,
      status: data['status']?.toString(),
      matchId: data['match_id']?.toString() ?? cleanMatchId,
      winnerId: data['winner_id']?.toString() ?? cleanWinnerId,
      payoutSht: data['payout'] is num ? (data['payout'] as num).toInt() : null,
      winnerBalanceAfter:
          (data['winner_balance'] ?? data['winner_current_balance']) is num
              ? ((data['winner_balance'] ?? data['winner_current_balance']) as num)
                  .toInt()
              : null,
    );
  }

  /// Cleanly refunds/releases all locked entries when [matchId] aborts before start.
  Future<EscrowRefundResult> refundMatch(
    String matchId,
    String idempotencyKey, {
    String? reason,
  }) async {
    final cleanMatchId = matchId.trim();
    final cleanKey = idempotencyKey.trim();

    if (cleanMatchId.isEmpty || cleanKey.isEmpty) {
      return EscrowRefundResult(
        ok: false,
        statusCode: 400,
        attempts: 0,
        idempotencyKey: cleanKey,
        error: 'matchId and idempotencyKey are required.',
      );
    }

    final resp = await _postEscrow(
      idempotencyKey: cleanKey,
      body: {
        'action': 'refund',
        'match_id': cleanMatchId,
        'idempotency_key': cleanKey,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );

    if (!resp.ok) {
      return EscrowRefundResult(
        ok: false,
        statusCode: resp.statusCode,
        attempts: resp.attempts,
        idempotencyKey: cleanKey,
        error: resp.error,
      );
    }

    final data = resp.data ?? const {};
    return EscrowRefundResult(
      ok: true,
      statusCode: resp.statusCode,
      attempts: resp.attempts,
      idempotencyKey: cleanKey,
      status: data['status']?.toString(),
      matchId: data['match_id']?.toString() ?? cleanMatchId,
      refundedAmountSht: data['refunded_amount'] is num
          ? (data['refunded_amount'] as num).toInt()
          : null,
      entriesRefunded: data['entries_refunded'] is num
          ? (data['entries_refunded'] as num).toInt()
          : null,
    );
  }

  Future<_EscrowHttpResponse> _postEscrow({
    required String idempotencyKey,
    required Map<String, dynamic> body,
  }) async {
    final String? token = accessTokenProvider?.call();
    final bool hasAuth = (token != null && token.trim().isNotEmpty) ||
        (serviceKey != null && serviceKey!.trim().isNotEmpty);

    if (!hasAuth) {
      return const _EscrowHttpResponse(
        ok: false,
        statusCode: 401,
        attempts: 0,
        error: 'Unauthenticated: missing Hub session token or escrow service key.',
      );
    }

    final uri = Uri.parse('$baseUrl/api/dartup/escrow');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Idempotency-Key': idempotencyKey,
      if (token != null && token.trim().isNotEmpty)
        'Authorization': 'Bearer ${token.trim()}',
      if (serviceKey != null && serviceKey!.trim().isNotEmpty)
        'x-escrow-service-key': serviceKey!.trim(),
    };
    final encodedBody = jsonEncode(body);

    int attempts = 0;
    int lastStatus = 0;
    String? lastError;

    while (attempts < maxRetries) {
      attempts++;
      try {
        final response = await _httpClient.post(
          uri,
          headers: headers,
          body: encodedBody,
        );
        lastStatus = response.statusCode;

        Map<String, dynamic>? parsed;
        if (response.body.isNotEmpty) {
          try {
            final decoded = jsonDecode(response.body);
            if (decoded is Map<String, dynamic>) {
              parsed = decoded;
            }
          } catch (_) {}
        }

        final dynamic bodyError = parsed?['error'];
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            bodyError == null) {
          return _EscrowHttpResponse(
            ok: true,
            statusCode: response.statusCode,
            attempts: attempts,
            data: parsed,
          );
        }

        lastError = bodyError?.toString() ??
            'HTTP ${response.statusCode}: ${response.body}';

        // Never retry client errors except 429
        if (response.statusCode >= 400 &&
            response.statusCode < 500 &&
            response.statusCode != 429) {
          break;
        }
      } catch (e) {
        lastError = e.toString();
      }

      if (attempts < maxRetries && retryDelay > Duration.zero) {
        await Future<void>.delayed(retryDelay);
      }
    }

    debugPrint('[TournamentEscrowService] escrow call failed: $lastError');
    return _EscrowHttpResponse(
      ok: false,
      statusCode: lastStatus,
      attempts: attempts,
      error: lastError,
    );
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}

class _EscrowHttpResponse {
  final bool ok;
  final int statusCode;
  final int attempts;
  final Map<String, dynamic>? data;
  final String? error;

  const _EscrowHttpResponse({
    required this.ok,
    required this.statusCode,
    required this.attempts,
    this.data,
    this.error,
  });
}

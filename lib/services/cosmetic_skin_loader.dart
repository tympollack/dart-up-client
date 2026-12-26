// =============================================================================
// cosmetic_skin_loader.dart
//
// Hydrates equipped Hub cabinet `Smuggler Hull` and drone swarm trail
// manifests via `@digitalcanopy/assets` CDN URLs with bundled local fallback
// sprites whenever CDN/profile resolution fails or returns non-200.
// =============================================================================

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sd_client/services/gladiator_and_cosmetics_service.dart';
import 'package:sd_client/services/hub_api_service.dart';

export 'package:sd_client/services/gladiator_and_cosmetics_service.dart'
    show CosmeticSpriteManifest;

/// Loads `@digitalcanopy/assets` cosmetic manifests with offline fallback.
class CosmeticSkinLoader {
  CosmeticSkinLoader({
    required this.hubApiService,
    http.Client? httpClient,
    this.cdnBaseUrl = CosmeticSpriteManifest.defaultCdnBaseUrl,
  })  : _ownsHttpClient = httpClient == null,
        _httpClient = httpClient ?? http.Client();

  final HubApiService hubApiService;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final String cdnBaseUrl;

  /// Resolves the equipped cosmetic manifest from Hub profile and validates
  /// CDN accessibility; falls back gracefully to local bundled sprites when
  /// offline, unauthenticated, or when CDN manifests are missing/404.
  Future<CosmeticSpriteManifest> loadEquippedManifest() async {
    if (hubApiService.isAuthenticated) {
      final Uri profileUrl =
          Uri.parse('${hubApiService.baseUrl}/api/profile/cosmetics');
      try {
        final response = await _httpClient.get(
          profileUrl,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer ${hubApiService.accessToken}',
          },
        );
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            response.body.isNotEmpty) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> && decoded['error'] == null) {
            return CosmeticSpriteManifest.fromProfileJson(
              decoded,
              cdnBaseUrl: cdnBaseUrl,
              usingLocalFallback: false,
            );
          }
        }
      } catch (e) {
        debugPrint('[CosmeticSkinLoader] Profile cosmetic fetch failed: $e');
      }
    }

    return CosmeticSpriteManifest.localFallback(cdnBaseUrl: cdnBaseUrl);
  }

  /// Checks whether [cdnUrl] responds with HTTP 2xx; returns `false` on any
  /// error or missing manifest so callers fall back to bundled local sprites.
  Future<bool> isCdnManifestAvailable(String cdnUrl) async {
    try {
      final response = await _httpClient.get(Uri.parse(cdnUrl));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}

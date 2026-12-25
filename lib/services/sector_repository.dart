// =============================================================================
// sector_repository.dart
//
// Sector data repository routing through deterministic in-memory fixtures when
// `DARTUP_MOCK_MODE=true` (zero network calls) and live Hub endpoints otherwise.
// Never silently falls back to mock data in live mode.
// =============================================================================

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sd_client/celestial/celestial_node_manager.dart';
import 'package:sd_client/mock/mock_dartup_fixtures.dart';

/// Immutable snapshot describing a sector's celestial layout and metadata.
class SectorSnapshot {
  const SectorSnapshot({
    required this.sectorId,
    required this.nodes,
    this.eraSeed,
    this.bossState,
    this.isMockData = false,
  });

  /// Empty sector state rendered when live queries return no rows or fail.
  factory SectorSnapshot.empty(String sectorId) => SectorSnapshot(
        sectorId: sectorId,
        nodes: const [],
        isMockData: false,
      );

  final String sectorId;
  final List<CelestialNode> nodes;
  final int? eraSeed;
  final String? bossState;
  final bool isMockData;

  bool get isEmpty => nodes.isEmpty;

  /// Populates a fresh [CelestialNodeManager] from this snapshot's nodes.
  CelestialNodeManager toNodeManager() {
    final manager = CelestialNodeManager();
    for (final node in nodes) {
      manager.registerNode(node);
    }
    return manager;
  }

  factory SectorSnapshot.fromJson(Map<String, dynamic> json) {
    final sectorId = (json['sector_id'] ?? '').toString();
    final rawNodes = json['nodes'];
    final parsedNodes = <CelestialNode>[];

    if (rawNodes is List) {
      for (final entry in rawNodes) {
        if (entry is! Map) continue;
        final map = entry.cast<String, dynamic>();
        final type = (map['type'] ?? '').toString();
        final id = (map['id'] ?? '').toString();
        final x = (map['x'] is num) ? (map['x'] as num).toDouble() : 0.0;
        final y = (map['y'] is num) ? (map['y'] as num).toDouble() : 0.0;
        final radius = (map['interaction_radius'] is num)
            ? (map['interaction_radius'] as num).toDouble()
            : 200.0;

        if (type == 'nebula') {
          final obscurity = (map['obscurity_multiplier'] is num)
              ? (map['obscurity_multiplier'] as num).toDouble()
              : 0.5;
          parsedNodes.add(NebulaNode(
            id: id,
            x: x,
            y: y,
            interactionRadius: radius,
            obscurityMultiplier: obscurity,
          ));
        } else if (type == 'planet') {
          final faction = (map['faction_alignment'] ?? 'neutral').toString();
          final richness = (map['richness_multiplier'] is num)
              ? (map['richness_multiplier'] as num).toDouble()
              : 1.0;
          parsedNodes.add(PlanetNode(
            id: id,
            x: x,
            y: y,
            interactionRadius: radius,
            factionAlignment: faction,
            richnessMultiplier: richness,
          ));
        }
      }
    }

    return SectorSnapshot(
      sectorId: sectorId,
      nodes: List.unmodifiable(parsedNodes),
      eraSeed: json['era_seed'] is int ? json['era_seed'] as int : null,
      bossState: json['boss_state']?.toString(),
      isMockData: false,
    );
  }
}

/// Repository providing star sector snapshots from either the offline
/// in-memory fixture provider (`DARTUP_MOCK_MODE=true`) or a live API endpoint.
class SectorRepository {
  SectorRepository({
    bool? mockMode,
    this.baseUrl = const String.fromEnvironment('HUB_API_URL'),
    http.Client? httpClient,
    this.accessTokenProvider,
    MockDartUpFixtures? mockFixtures,
  })  : mockMode = mockMode ?? kDartUpMockMode,
        _ownsHttpClient = httpClient == null && !(mockMode ?? kDartUpMockMode),
        _httpClient = httpClient,
        _injectedMockFixtures = mockFixtures;

  final bool mockMode;
  final String baseUrl;
  final http.Client? _httpClient;
  final bool _ownsHttpClient;
  final String? Function()? accessTokenProvider;
  final MockDartUpFixtures? _injectedMockFixtures;

  http.Client? _lazyClient;

  MockDartUpFixtures? _cachedMockFixtures;

  /// Loads [sectorId]. Routes through the in-memory fixture provider with zero
  /// network calls when [mockMode] is `true`. Returns an empty [SectorSnapshot]
  /// when [mockMode] is `false` and no live data can be retrieved.
  Future<SectorSnapshot> fetchSector({
    String sectorId = MockDartUpFixtures.defaultSectorId,
  }) async {
    if (mockMode) {
      final fixtures = _cachedMockFixtures ??= _injectedMockFixtures ??
          MockDartUpFixtures.buildDeterministic(
            allowInTool: true,
            sectorId: sectorId,
          );
      return SectorSnapshot(
        sectorId: fixtures.sectorId,
        nodes: List.unmodifiable(fixtures.nodeManager.nodes),
        eraSeed: fixtures.eraSeed,
        bossState: fixtures.bossStateMachine.state.name,
        isMockData: true,
      );
    }

    final trimmedBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmedBase.isEmpty) {
      return SectorSnapshot.empty(sectorId);
    }

    final client = _httpClient ?? (_lazyClient ??= http.Client());
    final uri = Uri.parse('$trimmedBase/api/sectors/$sectorId');
    final token = accessTokenProvider?.call();
    final headers = <String, String>{
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    try {
      final response = await client.get(uri, headers: headers);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          response.body.isEmpty) {
        return SectorSnapshot.empty(sectorId);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['error'] != null) {
        return SectorSnapshot.empty(sectorId);
      }

      return SectorSnapshot.fromJson(decoded);
    } catch (_) {
      // Production hygiene: return empty state instead of fake mock data.
      return SectorSnapshot.empty(sectorId);
    }
  }

  void dispose() {
    _lazyClient?.close();
    _lazyClient = null;
    if (_ownsHttpClient) {
      _httpClient?.close();
    }
  }
}

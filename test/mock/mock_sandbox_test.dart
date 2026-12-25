import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sd_client/celestial/celestial_node_manager.dart';
import 'package:sd_client/mock/mock_dartup_fixtures.dart';
import 'package:sd_client/services/sector_repository.dart';
import 'package:sd_client/simulation/boss/star_dart_state_machine.dart';
import 'package:sd_client/simulation/macro/procedural_era_tech_tree.dart';

void main() {
  group('TASK-DARTUP-SANDBOX-SEED-MOCK: Offline Mock Sector Sandbox', () {
    test('MockDartUpFixtures builds all 5 deterministic domains and passes validation', () {
      final a = MockDartUpFixtures.buildDeterministic(allowInTool: true);
      final b = MockDartUpFixtures.buildDeterministic(allowInTool: true);

      final validationA = a.validate();
      expect(validationA.isValid, isTrue, reason: validationA.errors.join('; '));

      // Populated star sector with planets and nebulae
      expect(a.nodeManager.nodes.whereType<PlanetNode>().length, greaterThanOrEqualTo(2));
      expect(a.nodeManager.nodes.whereType<NebulaNode>().length, greaterThanOrEqualTo(2));

      // 200-entity Boids swarm
      expect(a.swarmSolver.unitCount, equals(200));
      expect(a.swarmSolver.posX[0], equals(b.swarmSolver.posX[0]));
      expect(a.swarmSolver.posY[0], equals(b.swarmSolver.posY[0]));

      // Crippled Star Dart boss encounter
      expect(a.bossStateMachine.state, equals(StarDartBossState.crippledDerelict));

      // Deterministic 5-discipline Era tech tree
      expect(TechDiscipline.values.length, equals(5));
      expect(a.eraTechTree.isAcyclic(), isTrue);
      expect(a.eraTechTree.equalsTree(b.eraTechTree), isTrue);

      // Recorded 60-second 20Hz telemetry stream (1,200 ticks)
      expect(a.telemetryBuffer.totalTicksRecorded, equals(1200));
      expect(a.telemetryBuffer.sampleRateHz, equals(20));
      expect(a.telemetryBuffer.retainedEventCount, greaterThan(0));
    });

    test('MockDartUpFixtures throws StateError when DARTUP_MOCK_MODE is false', () {
      expect(
        () => MockDartUpFixtures.buildDeterministic(),
        throwsA(isA<StateError>()),
      );
    });

    test('SectorRepository(mockMode: true) serves fixtures with zero network calls', () async {
      var httpCalls = 0;
      final failingClient = MockClient((http.Request _) async {
        httpCalls++;
        throw StateError('Network access must not occur in mock mode');
      });

      final repo = SectorRepository(
        mockMode: true,
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: failingClient,
      );

      final snapshot = await repo.fetchSector();
      expect(httpCalls, equals(0));
      expect(snapshot.isMockData, isTrue);
      expect(snapshot.nodes.whereType<PlanetNode>().length, greaterThanOrEqualTo(1));
      expect(snapshot.nodes.whereType<NebulaNode>().length, greaterThanOrEqualTo(1));
      expect(snapshot.bossState, equals('crippledDerelict'));
      repo.dispose();
    });

    test('SectorRepository(mockMode: false) returns empty state instead of mock data on failure or empty baseUrl', () async {
      final noBaseRepo = SectorRepository(mockMode: false, baseUrl: '');
      final emptySnap = await noBaseRepo.fetchSector();
      expect(emptySnap.isMockData, isFalse);
      expect(emptySnap.isEmpty, isTrue);
      noBaseRepo.dispose();

      final errorClient = MockClient((http.Request _) async {
        return http.Response('{"error":"service unavailable"}', 503);
      });
      final liveRepo = SectorRepository(
        mockMode: false,
        baseUrl: 'https://hub-stag.sunshade.icu',
        httpClient: errorClient,
      );
      final liveSnap = await liveRepo.fetchSector();
      expect(liveSnap.isMockData, isFalse);
      expect(liveSnap.isEmpty, isTrue);
      liveRepo.dispose();
    });
  });
}

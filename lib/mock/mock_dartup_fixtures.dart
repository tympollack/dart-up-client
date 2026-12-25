// =============================================================================
// mock_dartup_fixtures.dart
//
// Deterministic offline sandbox fixtures for Dart Up!.
// Strictly pure-Dart (zero Flutter, Flame, or dart:ui imports) so CLI tools
// (`dart run tool/seed_mock.dart`) and headless tests run offline.
//
// SECURITY INVARIANT: Runtime production callers must only use these fixtures
// when `DARTUP_MOCK_MODE=true`.
// =============================================================================

import 'dart:math' as math;

import 'package:sd_client/celestial/celestial_node_manager.dart';
import 'package:sd_client/simulation/boss/star_dart_state_machine.dart';
import 'package:sd_client/simulation/macro/procedural_era_tech_tree.dart';
import 'package:sd_client/simulation/swarm/boids_flocking_solver.dart';
import 'package:sd_client/simulation/telemetry/telemetry_ring_buffer.dart';

/// Compile-time flag sourced from `--dart-define=DARTUP_MOCK_MODE=true`.
const bool kDartUpMockMode = bool.fromEnvironment(
  'DARTUP_MOCK_MODE',
  defaultValue: false,
);

/// Result of validating deterministic mock fixture integrity.
class MockFixtureValidationResult {
  const MockFixtureValidationResult({
    required this.isValid,
    required this.errors,
  });

  final bool isValid;
  final List<String> errors;
}

/// Container holding all deterministic offline sandbox fixtures for Dart Up!.
class MockDartUpFixtures {
  MockDartUpFixtures._({
    required this.sectorId,
    required this.eraSeed,
    required this.nodeManager,
    required this.swarmSolver,
    required this.bossStateMachine,
    required this.eraTechTree,
    required this.telemetryBuffer,
  });

  /// Canonical default sector ID for offline mock play.
  static const String defaultSectorId = 'sector_mock_alpha_01';

  /// Canonical Era seed for reproducible tech DAG generation.
  static const int defaultEraSeed = 20270101;

  /// Canonical Boids entity count for the offline sandbox swarm.
  static const int defaultSwarmEntityCount = 200;

  /// Canonical 60-second recording length at 20Hz (`60 * 20 = 1,200` ticks).
  static const int defaultTelemetryTicks = 1200;

  final String sectorId;
  final int eraSeed;
  final CelestialNodeManager nodeManager;
  final BoidsFlockingSolver swarmSolver;
  final StarDartStateMachine bossStateMachine;
  final ProceduralEraTechTree eraTechTree;
  final TelemetryRingBuffer telemetryBuffer;

  /// Guards runtime callers so mock fixtures are never loaded unless
  /// `DARTUP_MOCK_MODE=true` is explicitly enabled.
  static bool isMockModeEnabled({bool? override}) => override ?? kDartUpMockMode;

  /// Builds the full deterministic fixture bundle in memory with zero network
  /// calls. Throws [StateError] if called when mock mode is disabled unless
  /// [allowInTool] is explicitly set `true` (for CLI seeders and unit tests).
  factory MockDartUpFixtures.buildDeterministic({
    bool allowInTool = false,
    String sectorId = defaultSectorId,
    int eraSeed = defaultEraSeed,
    int swarmEntityCount = defaultSwarmEntityCount,
    int telemetryTicks = defaultTelemetryTicks,
  }) {
    if (!allowInTool && !kDartUpMockMode) {
      throw StateError(
        'MockDartUpFixtures is disabled when DARTUP_MOCK_MODE != true.',
      );
    }

    // 1. Populated star sector with PlanetNode and NebulaNode obscurity zones
    final nodeManager = CelestialNodeManager();
    nodeManager.registerNode(const PlanetNode(
      id: 'planet_veridian_prime',
      x: 480.0,
      y: 320.0,
      interactionRadius: 240.0,
      factionAlignment: 'syndicate',
      richnessMultiplier: 1.35,
    ));
    nodeManager.registerNode(const PlanetNode(
      id: 'planet_cinder_relay',
      x: -620.0,
      y: 410.0,
      interactionRadius: 200.0,
      factionAlignment: 'neutral',
      richnessMultiplier: 1.0,
    ));
    nodeManager.registerNode(const PlanetNode(
      id: 'planet_helios_depot',
      x: 1120.0,
      y: -540.0,
      interactionRadius: 260.0,
      factionAlignment: 'federation',
      richnessMultiplier: 1.6,
    ));
    nodeManager.registerNode(const NebulaNode(
      id: 'nebula_crimson_veil',
      x: -420.0,
      y: -280.0,
      interactionRadius: 380.0,
      obscurityMultiplier: 0.25,
    ));
    nodeManager.registerNode(const NebulaNode(
      id: 'nebula_ghost_drift',
      x: 780.0,
      y: 620.0,
      interactionRadius: 320.0,
      obscurityMultiplier: 0.35,
    ));

    // 2. Deterministic 200-entity Boids swarm stepped briefly so velocities settle
    const bounds = ArenaBounds(left: -1000, top: -1000, width: 2000, height: 2000);
    final swarmSolver = BoidsFlockingSolver(
      unitCount: swarmEntityCount,
      bounds: bounds,
      initialTargetX: 0.0,
      initialTargetY: 0.0,
      seed: eraSeed,
    );
    for (int step = 0; step < 5; step++) {
      swarmSolver.update(1.0 / 60.0);
    }

    // 3. Crippled Star Dart boss encounter ready for repair/capture & ambush
    final boss = StarDartStateMachine(
      bossId: 'star-dart-mock-prime',
      config: const StarDartConfig(
        maxShields: 500.0,
        maxHull: 1000.0,
        captureDurationSeconds: 15.0,
        derelictEscapeTimeoutSeconds: 45.0,
        ambushCooldownSeconds: 2.0,
        deepSectorBreachRadius: 5000.0,
      ),
      initialX: 350.0,
      initialY: -220.0,
    );
    boss.applyDamage(1500.0); // Deplete shields (500) + hull (1000) -> crippledDerelict

    // 4. Deterministic 5-discipline Era tech tree DAG
    final eraTechTree = ProceduralEraTechTree.generate(
      eraSeed: eraSeed,
      tiersPerDiscipline: 4,
    );

    // 5. Recorded 60-second 20Hz telemetry stream (1,200 ticks)
    final telemetryBuffer = TelemetryRingBuffer(
      capacityTicks: telemetryTicks,
      maxEntitiesPerTick: 4,
      sampleRateHz: TelemetryRingBuffer.defaultSampleRateHz,
      eventCapacity: 4096,
    );
    for (int tick = 0; tick < telemetryTicks; tick++) {
      final double t = tick * telemetryBuffer.sampleIntervalSeconds;
      telemetryBuffer.beginTick(tickNumber: tick, timestamp: t);

      // Player ship orbiting the sector center
      final double px = math.cos(t * 0.25) * 420.0;
      final double py = math.sin(t * 0.25) * 280.0;
      final double pvx = -math.sin(t * 0.25) * 105.0;
      final double pvy = math.cos(t * 0.25) * 70.0;
      final double playerHull = math.max(
        15.0,
        100.0 - (tick * 0.03) - (tick >= 600 ? 18.5 : 0.0),
      );

      telemetryBuffer.recordEntityState(
        entityId: 1,
        x: px,
        y: py,
        vx: pvx,
        vy: pvy,
        hull: playerHull,
      );

      // Crippled Star Dart boss drifting near (350, -220)
      telemetryBuffer.recordEntityState(
        entityId: 2,
        x: 350.0 + math.sin(t * 0.1) * 12.0,
        y: -220.0 + math.cos(t * 0.1) * 8.0,
        vx: math.cos(t * 0.1) * 1.2,
        vy: -math.sin(t * 0.1) * 0.8,
        hull: 0.0,
      );

      // Periodic discrete combat, warp wake, hull delta, and Cast Ledger events
      if (tick % 40 == 0) {
        telemetryBuffer.recordWeaponEvent(
          attackerId: 1,
          targetId: 2,
          sourceX: px,
          sourceY: py,
          targetX: 350.0,
          targetY: -220.0,
          damage: 24.0,
        );
      }
      if (tick == 300 || tick == 900) {
        telemetryBuffer.recordWarpWakeEmission(
          shipEntityId: 1,
          originX: px,
          originY: py,
          targetX: -px,
          targetY: -py,
          energySignature: tick == 300 ? 0.92 : 0.68,
          driveTypeCode: tick == 300 ? 1 : 0,
        );
      }
      if (tick == 600) {
        telemetryBuffer.recordHullDelta(
          entityId: 1,
          sourceEntityId: 3,
          x: px,
          y: py,
          deltaHull: -18.5,
          remainingHull: playerHull,
          isCriticalSave: false,
        );
      }
      if (tick == 720) {
        telemetryBuffer.recordAllianceToggle(
          actorPlayerId: 1,
          targetPlayerId: 4,
          sectorX: px,
          sectorY: py,
          intentTypeCode: 1,
          magnitude: 1.0,
        );
      }
    }

    return MockDartUpFixtures._(
      sectorId: sectorId,
      eraSeed: eraSeed,
      nodeManager: nodeManager,
      swarmSolver: swarmSolver,
      bossStateMachine: boss,
      eraTechTree: eraTechTree,
      telemetryBuffer: telemetryBuffer,
    );
  }

  /// Validates fixture integrity across all 5 sandbox domains.
  MockFixtureValidationResult validate() {
    final errors = <String>[];

    final planetCount = nodeManager.nodes.whereType<PlanetNode>().length;
    final nebulaCount = nodeManager.nodes.whereType<NebulaNode>().length;
    if (planetCount < 1) {
      errors.add('Expected at least 1 PlanetNode, found $planetCount.');
    }
    if (nebulaCount < 1) {
      errors.add('Expected at least 1 NebulaNode, found $nebulaCount.');
    }

    if (swarmSolver.unitCount != defaultSwarmEntityCount) {
      errors.add(
        'Expected $defaultSwarmEntityCount Boids units, found ${swarmSolver.unitCount}.',
      );
    }
    for (int i = 0; i < swarmSolver.unitCount; i++) {
      final x = swarmSolver.posX[i];
      final y = swarmSolver.posY[i];
      if (!x.isFinite || !y.isFinite || !swarmSolver.bounds.contains(x, y)) {
        errors.add('Boids unit $i out of bounds or non-finite: ($x, $y).');
        break;
      }
    }

    if (bossStateMachine.state != StarDartBossState.crippledDerelict) {
      errors.add(
        'Expected crippledDerelict Star Dart boss, found ${bossStateMachine.state.name}.',
      );
    }

    if (TechDiscipline.values.length != 5) {
      errors.add('Expected 5 Era tech disciplines.');
    }
    if (!eraTechTree.isAcyclic()) {
      errors.add('Era tech tree contains a cycle.');
    }
    for (final discipline in TechDiscipline.values) {
      if (eraTechTree.nodesForDiscipline(discipline).isEmpty) {
        errors.add('Discipline ${discipline.label} has no tech nodes.');
      }
    }

    if (telemetryBuffer.totalTicksRecorded != defaultTelemetryTicks) {
      errors.add(
        'Expected $defaultTelemetryTicks telemetry ticks, found ${telemetryBuffer.totalTicksRecorded}.',
      );
    }
    if (telemetryBuffer.retainedEventCount < 1) {
      errors.add('Expected at least 1 telemetry event in the 60s stream.');
    }

    return MockFixtureValidationResult(
      isValid: errors.isEmpty,
      errors: List.unmodifiable(errors),
    );
  }

  /// Serializes the populated star sector nodes to JSON-compatible map.
  Map<String, Object?> sectorJson() => {
        'sector_id': sectorId,
        'era_seed': eraSeed,
        'is_mock_data': true,
        'nodes': nodeManager.nodes.map((node) {
          if (node is PlanetNode) {
            return {
              'type': 'planet',
              'id': node.id,
              'x': node.x,
              'y': node.y,
              'interaction_radius': node.interactionRadius,
              'faction_alignment': node.factionAlignment,
              'richness_multiplier': node.richnessMultiplier,
            };
          }
          final nebula = node as NebulaNode;
          return {
            'type': 'nebula',
            'id': nebula.id,
            'x': nebula.x,
            'y': nebula.y,
            'interaction_radius': nebula.interactionRadius,
            'obscurity_multiplier': nebula.obscurityMultiplier,
          };
        }).toList(growable: false),
      };

  /// Serializes Boids swarm metadata and unit states to JSON-compatible map.
  Map<String, Object?> swarmJson() => {
        'unit_count': swarmSolver.unitCount,
        'bounds': {
          'left': swarmSolver.bounds.left,
          'top': swarmSolver.bounds.top,
          'width': swarmSolver.bounds.width,
          'height': swarmSolver.bounds.height,
        },
        'units': List.generate(
          swarmSolver.unitCount,
          (i) => {
            'id': i,
            'x': double.parse(swarmSolver.posX[i].toStringAsFixed(3)),
            'y': double.parse(swarmSolver.posY[i].toStringAsFixed(3)),
            'vx': double.parse(swarmSolver.velX[i].toStringAsFixed(3)),
            'vy': double.parse(swarmSolver.velY[i].toStringAsFixed(3)),
          },
          growable: false,
        ),
      };

  /// Serializes the crippled Star Dart boss encounter snapshot.
  Map<String, Object?> bossJson() => {
        'boss_id': bossStateMachine.bossId,
        'state': bossStateMachine.state.name,
        'x': bossStateMachine.x,
        'y': bossStateMachine.y,
        'shields': bossStateMachine.shields,
        'hull': bossStateMachine.hull,
        'capture_duration_seconds': bossStateMachine.config.captureDurationSeconds,
        'derelict_escape_remaining_seconds':
            bossStateMachine.derelictEscapeRemainingSeconds,
      };

  /// Serializes the deterministic 5-discipline Era tech tree DAG.
  Map<String, Object?> techTreeJson() => {
        'era_seed': eraTechTree.eraSeed,
        'tiers_per_discipline': eraTechTree.tiersPerDiscipline,
        'is_acyclic': eraTechTree.isAcyclic(),
        'disciplines': TechDiscipline.values
            .map((d) => d.label)
            .toList(growable: false),
        'nodes': eraTechTree.nodes
            .map((n) => {
                  'id': n.id,
                  'name': n.name,
                  'discipline': n.discipline.label,
                  'tier': n.tier,
                  'research_cost': n.researchCost,
                  'prerequisite_ids': n.prerequisiteIds,
                  'stat_modifiers': n.statModifiers,
                })
            .toList(growable: false),
      };

  /// Serializes a compact JSON summary + sampled frames of the 60s 20Hz stream.
  Map<String, Object?> telemetryJson({int sampleStride = 20}) {
    final entityCursor = TelemetryEntityCursor();
    final eventCursor = TelemetryEventCursor();
    final sampledTicks = <Map<String, Object?>>[];

    for (int i = 0; i < telemetryBuffer.length; i += sampleStride) {
      final entities = <Map<String, Object?>>[];
      for (int s = 0; s < telemetryBuffer.maxEntitiesPerTick; s++) {
        if (telemetryBuffer.readEntityAt(
          chronologicalTickIndex: i,
          entitySlot: s,
          outCursor: entityCursor,
        )) {
          entities.add({
            'entity_id': entityCursor.entityId,
            'x': entityCursor.x,
            'y': entityCursor.y,
            'vx': entityCursor.vx,
            'vy': entityCursor.vy,
            'hull': entityCursor.hull,
          });
        }
      }
      sampledTicks.add({
        'tick': entityCursor.tickNumber,
        'timestamp': double.parse(entityCursor.timestamp.toStringAsFixed(3)),
        'entities': entities,
      });
    }

    final events = <Map<String, Object?>>[];
    for (int e = 0; e < telemetryBuffer.retainedEventCount; e++) {
      if (telemetryBuffer.readRetainedEventAt(
        chronologicalEventIndex: e,
        outCursor: eventCursor,
      )) {
        events.add({
          'tick': eventCursor.tickNumber,
          'timestamp': double.parse(eventCursor.timestamp.toStringAsFixed(3)),
          'type': eventCursor.type.name,
          'actor_id': eventCursor.actorEntityId,
          'target_id': eventCursor.targetEntityId,
          'magnitude': eventCursor.magnitude,
        });
      }
    }

    return {
      'sample_rate_hz': telemetryBuffer.sampleRateHz,
      'total_ticks_recorded': telemetryBuffer.totalTicksRecorded,
      'duration_seconds':
          telemetryBuffer.totalTicksRecorded / telemetryBuffer.sampleRateHz,
      'retained_event_count': telemetryBuffer.retainedEventCount,
      'sample_stride': sampleStride,
      'sampled_ticks': sampledTicks,
      'events': events,
    };
  }

  /// Combined JSON fixture bundle.
  Map<String, Object?> toJson() => {
        'sector': sectorJson(),
        'swarm': swarmJson(),
        'star_dart_boss': bossJson(),
        'era_tech_tree': techTreeJson(),
        'telemetry': telemetryJson(),
      };
}

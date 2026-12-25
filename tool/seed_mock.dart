// =============================================================================
// tool/seed_mock.dart
//
// Zero-network pure-Dart CLI validating offline sandbox fixtures and writing
// deterministic JSON fixture files to `build/mock_fixtures/` for local runs
// and automated tests.
//
// Usage:
//   dart run tool/seed_mock.dart
// =============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:sd_client/mock/mock_dartup_fixtures.dart';

void main(List<String> args) {
  final outputDirPath = args.isNotEmpty ? args.first : 'build/mock_fixtures';
  final fixtures = MockDartUpFixtures.buildDeterministic(allowInTool: true);
  final validation = fixtures.validate();

  if (!validation.isValid) {
    stderr.writeln('[seed_mock] Fixture validation FAILED:');
    for (final error in validation.errors) {
      stderr.writeln('  - $error');
    }
    exitCode = 1;
    return;
  }

  final outDir = Directory(outputDirPath);
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  const encoder = JsonEncoder.withIndent('  ');
  final files = <String, Map<String, Object?>>{
    'sector.json': fixtures.sectorJson(),
    'swarm.json': fixtures.swarmJson(),
    'star_dart_boss.json': fixtures.bossJson(),
    'era_tech_tree.json': fixtures.techTreeJson(),
    'telemetry_60s_20hz.json': fixtures.telemetryJson(),
    'manifest.json': {
      'sector_id': fixtures.sectorId,
      'era_seed': fixtures.eraSeed,
      'node_count': fixtures.nodeManager.nodes.length,
      'swarm_entity_count': fixtures.swarmSolver.unitCount,
      'boss_state': fixtures.bossStateMachine.state.name,
      'tech_node_count': fixtures.eraTechTree.nodes.length,
      'telemetry_ticks': fixtures.telemetryBuffer.totalTicksRecorded,
      'telemetry_events': fixtures.telemetryBuffer.retainedEventCount,
      'files': [
        'sector.json',
        'swarm.json',
        'star_dart_boss.json',
        'era_tech_tree.json',
        'telemetry_60s_20hz.json',
      ],
    },
  };

  for (final entry in files.entries) {
    final target = File('${outDir.path}/${entry.key}');
    target.writeAsStringSync('${encoder.convert(entry.value)}\n');
  }

  stdout.writeln(
    '[seed_mock] OK: wrote ${files.length} fixture files to $outputDirPath '
    '(nodes=${fixtures.nodeManager.nodes.length}, '
    'boids=${fixtures.swarmSolver.unitCount}, '
    'boss=${fixtures.bossStateMachine.state.name}, '
    'techNodes=${fixtures.eraTechTree.nodes.length}, '
    'telemetryTicks=${fixtures.telemetryBuffer.totalTicksRecorded}).',
  );
}

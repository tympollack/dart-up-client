import 'package:flutter_test/flutter_test.dart';
import 'package:sd_client/celestial/celestial_node_manager.dart';
import 'package:sd_client/combat/fighter_roster.dart';
import 'package:sd_client/simulation/warp/ship_warp_controller.dart';
import 'package:sd_client/simulation/warp/tracking_spectrum.dart';
import 'package:sd_client/swarm/drone_swarm_economy.dart';

void main() {
  group('TASK-DARTUP-UNIT-TEST-SUITE: Warp & Information Spectrum', () {
    const dest = PlanetNode(
      id: 'planet-alpha',
      x: 1000.0,
      y: 0.0,
      interactionRadius: 150.0,
      factionAlignment: 'neutral',
    );

    test('Emergency FTL abort sets computedAccuracy to 0.0 with maximum scatter', () {
      final controller = ShipWarpController(
        economy: DroneSwarmEconomy(maxFleetSize: 12),
        fighterRoster: FighterRoster(maxFighterCount: 6),
        seed: 19,
      );

      WarpCompleteResult? completed;
      final subController = ShipWarpController(
        economy: DroneSwarmEconomy(maxFleetSize: 12),
        fighterRoster: FighterRoster(maxFighterCount: 6),
        seed: 19,
        onWarpComplete: (res) => completed = res,
      );

      controller.resetToIdle();
      subController.commandWarp(
        targetNode: dest,
        shipX: 0.0,
        shipY: 0.0,
        driveType: WarpDriveType.ftl,
      );
      subController.update(2.0);
      expect(subController.microJump(), isTrue);
      expect(completed, isNotNull);
      expect(completed!.arrival.computedAccuracy, equals(0.0));
      expect(
        completed!.arrival.scatterDistance,
        closeTo(subController.navConfig.emergencyScatterRadius, 1e-4),
      );
    });

    test('NebulaNode obscurity degrades TrackingResult into ZoneOfProbability', () {
      const nebula = NebulaNode(
        id: 'nebula-test',
        x: 200.0,
        y: 200.0,
        interactionRadius: 300.0,
        obscurityMultiplier: 0.50,
      );
      const wake = WarpWake(
        x: 200.0,
        y: 200.0,
        timestamp: 0.0,
        shipEcm: 0.25,
        driveType: WarpDriveType.subwarp,
        baseEnergySignature: 0.85,
        decayRate: 0.05,
        vectorX: 1.0,
        vectorY: 0.0,
        targetX: 900.0,
        targetY: 200.0,
      );

      final degraded = evaluateWakeTrace(
        wake: wake,
        hunterDetectionTech: 0.40,
        timeSinceJump: 3.0,
        readerX: 0.0,
        readerY: 0.0,
        obscurityMultiplier: nebula.obscurityMultiplier,
      );
      expect(degraded, isNotNull);
      expect(degraded!.outcome, equals(TrackingOutcome.zone));
      expect(degraded.zoneOfProbability, isNotNull);
      expect(degraded.zoneOfProbability!.uncertaintyRadius, greaterThan(0.0));
    });

    test('SpoofedWarpWake decoys decay over time and are pruned by ShipWarpController', () {
      final controller = ShipWarpController(
        economy: DroneSwarmEconomy(maxFleetSize: 10),
        fighterRoster: FighterRoster(maxFighterCount: 4),
      );
      final decoy = controller.emitSpoofedWake(
        x: 100.0,
        y: 50.0,
        fakeTargetX: 700.0,
        fakeTargetY: 300.0,
        initialConfidenceWeight: 0.80,
        confidenceDecayRate: 0.35,
      );
      expect(decoy, isNotNull);
      expect(decoy!.confidenceAt(5.0), lessThan(decoy.confidenceAt(0.0)));
      expect(controller.spoofedWakeCount, equals(1));

      controller.update(20.0);
      expect(controller.spoofedWakeCount, equals(0));
    });

    test('Covers SpatialAnomaly.intersects, energy/hull controls, and WarpController telemetry getters', () {
      const anomaly = SpatialAnomaly(
        id: 'a1',
        x: 100.0,
        y: 100.0,
        radius: 50.0,
      );
      expect(anomaly.intersects(120.0, 110.0), isTrue);
      expect(anomaly.intersects(200.0, 200.0), isFalse);

      final economy = DroneSwarmEconomy(maxFleetSize: 10);
      final roster = FighterRoster(maxFighterCount: 4);
      final controller = ShipWarpController(
        economy: economy,
        fighterRoster: roster,
      );
      controller.registerAnomaly(anomaly);
      expect(controller.anomalies.length, equals(1));
      expect(controller.spoofedWakes, isEmpty);
      expect(controller.currentDockedNode, isNull);
      expect(controller.dronesAtRisk, equals(0));
      expect(controller.fightersAwaitingRendezvous, isEmpty);
      expect(controller.fightersScrambling, isEmpty);
      expect(controller.fightersInLastStand, isEmpty);

      controller.consumeEnergyForWeapons(20.0);
      controller.consumeEnergyForShields(60.0);
      expect(controller.isPowerTaxed, isTrue);
      expect(controller.effectiveSpoolRateMultiplier, lessThan(1.0));
      controller.setHullCritical(true);
      expect(controller.isHullCritical, isTrue);

      controller.commandWarp(
        targetNode: dest,
        shipX: 0.0,
        shipY: 0.0,
        driveType: WarpDriveType.ftl,
      );
      expect(controller.isSpooling, isTrue);
      expect(controller.isWarping, isFalse);
      expect(controller.currentSpoolTime, greaterThan(0.0));
      expect(controller.spoolTimer, equals(controller.currentSpoolTime));
      expect(controller.transitTimeRemaining, equals(0.0));

      controller.update(100.0);
      expect(controller.arrivalTimeRemaining, greaterThanOrEqualTo(0.0));
    });
  });
}

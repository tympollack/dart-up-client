import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sd_client/game/grid_layer.dart';
import 'package:sd_client/game/entities/entities.dart';
import 'package:sd_client/game/tactical_rts_component.dart';
import 'package:sd_client/services/asset_registry_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('Tactical Hex Grid & Coordinates', () {
    test('HexCoord distance and neighbor calculations', () {
      const a = HexCoord(0, 0);
      const b = HexCoord(2, -1);
      expect(a.distanceTo(b), 2);

      final neighbors = a.neighbors;
      expect(neighbors.length, 6);
      expect(neighbors, contains(const HexCoord(1, 0)));
      expect(neighbors, contains(const HexCoord(0, 1)));
      expect(neighbors, contains(const HexCoord(-1, 0)));
    });

    test('HexCoord world coordinate conversion round-trip', () {
      const radius = 40.0;
      const original = HexCoord(3, -2);
      final worldPos = original.toWorld(radius);

      final recovered = HexCoord.fromWorld(worldPos, radius);
      expect(recovered, original);
    });

    test('Terrain properties and passability', () {
      expect(HexTerrainType.plains.isPassable, isTrue);
      expect(HexTerrainType.voidChasm.isPassable, isFalse);
      expect(HexTerrainType.crystalCrater.movementCost, greaterThan(1.0));
    });

    test('A* Pathfinding navigates around void chasm obstacles', () {
      final grid = TacticalHexGrid(hexRadius: 40.0);

      // Create a 3x3 line of tiles with a void chasm block in the middle
      grid.tiles[const HexCoord(0, 0)] = const HexTile(
        coord: HexCoord(0, 0),
        terrain: HexTerrainType.plains,
      );
      grid.tiles[const HexCoord(1, 0)] = const HexTile(
        coord: HexCoord(1, 0),
        terrain: HexTerrainType.voidChasm, // Obstacle
      );
      grid.tiles[const HexCoord(0, 1)] = const HexTile(
        coord: HexCoord(0, 1),
        terrain: HexTerrainType.plains,
      );
      grid.tiles[const HexCoord(1, 1)] = const HexTile(
        coord: HexCoord(1, 1),
        terrain: HexTerrainType.plains,
      );
      grid.tiles[const HexCoord(2, 0)] = const HexTile(
        coord: HexCoord(2, 0),
        terrain: HexTerrainType.plains,
      );

      final path = grid.findPath(const HexCoord(0, 0), const HexCoord(2, 0));
      expect(path.isNotEmpty, isTrue);
      expect(path.first, const HexCoord(0, 0));
      expect(path.last, const HexCoord(2, 0));
      // Ensure obstacle tile is NOT traversed
      expect(path, isNot(contains(const HexCoord(1, 0))));

      // Waypoints match path length
      final waypoints = grid.findWaypoints(const HexCoord(0, 0), const HexCoord(2, 0));
      expect(waypoints.length, path.length);
    });

    test('Power nodes and logistics network registration', () {
      final grid = TacticalHexGrid.createDefaultMap();
      expect(grid.powerNodes.length, greaterThanOrEqualTo(4));

      final alpha = grid.powerNodes['node-alpha'];
      expect(alpha, isNotNull);
      expect(alpha!.isActive, isTrue);
      expect(alpha.connectedNodeIds, contains('node-beta'));
    });

    test('Same-tile path returns empty if tile is impassable or off-map', () {
      final grid = TacticalHexGrid(hexRadius: 40.0);
      grid.tiles[const HexCoord(0, 0)] = const HexTile(
        coord: HexCoord(0, 0),
        terrain: HexTerrainType.voidChasm,
      );

      // Same tile but impassable
      expect(grid.findPath(const HexCoord(0, 0), const HexCoord(0, 0)), isEmpty);
      // Off-map tile
      expect(grid.findPath(const HexCoord(99, 99), const HexCoord(99, 99)), isEmpty);
      // Valid passable tile
      grid.tiles[const HexCoord(1, 1)] = const HexTile(
        coord: HexCoord(1, 1),
        terrain: HexTerrainType.plains,
      );
      expect(grid.findPath(const HexCoord(1, 1), const HexCoord(1, 1)), equals([const HexCoord(1, 1)]));
    });
  });

  group('Combat Entities (Kenney Sci-Fi RTS)', () {
    test('DefensiveTurretComponent dynamically rotates toward target heading', () {
      final turret = DefensiveTurretComponent(
        position: Vector2(100, 100),
        range: 300.0,
        rotationSpeed: 10.0, // fast rotation for test
      );

      expect(turret.currentHeading, 0.0);

      // Place target directly below turret (desired heading: pi / 2)
      turret.setTarget(Vector2(100, 200));

      // Tick update
      turret.update(0.1);
      expect(turret.isAcquiringTarget, isTrue);
      expect(turret.currentHeading, greaterThan(0.0));

      // Advance time enough to fully align
      turret.update(0.5);
      expect((turret.currentHeading - (pi / 2.0)).abs(), lessThan(0.05));
    });

    test('DefensiveTurretComponent ignores targets beyond range', () {
      final turret = DefensiveTurretComponent(
        position: Vector2(0, 0),
        range: 100.0,
      );

      // Target far beyond range
      turret.setTarget(Vector2(500, 500));
      turret.update(0.1);

      expect(turret.isAcquiringTarget, isFalse);
    });

    test('SquadUnitComponent navigates sequential waypoints cleanly', () {
      final unit = SquadUnitComponent(
        position: Vector2(0, 0),
        speed: 100.0,
      );

      final waypoints = [
        Vector2(50, 0),
        Vector2(100, 0),
        Vector2(100, 50),
      ];

      unit.setWaypoints(waypoints);
      expect(unit.isMoving, isTrue);

      // Update 0.3s -> advances 30px towards (50, 0)
      unit.update(0.3);
      expect(unit.position.x, closeTo(30.0, 1.0));
      expect(unit.isMoving, isTrue);

      // Update 0.3s -> reaches waypoint (50, 0) and switches to next waypoint
      unit.update(0.3);
      expect(unit.position.x, greaterThanOrEqualTo(50.0));
      expect(unit.isMoving, isTrue);

      // Update 0.2s -> advances towards (100, 0)
      unit.update(0.2);
      expect(unit.position.x, greaterThan(50.0));

      // Step until all waypoints are reached
      for (int i = 0; i < 30 && unit.isMoving; i++) {
        unit.update(0.1);
      }
      expect(unit.position.x, closeTo(100.0, 2.0));
      expect(unit.position.y, closeTo(50.0, 2.0));
      expect(unit.isMoving, isFalse);
    });

    test('SquadUnitComponent does not snap heading when receiving mid-movement orders', () {
      final unit = SquadUnitComponent(
        position: Vector2(0, 0),
        speed: 100.0,
        turnRate: 1.0, // 1 rad/s
      );

      // Initial command while stationary initializes heading to east (0.0 rad)
      unit.setWaypoints([Vector2(100, 0)]);
      expect(unit.heading, closeTo(0.0, 0.001));

      // Advance 0.5s so unit is actively moving
      unit.update(0.5);
      expect(unit.isMoving, isTrue);

      // Mid-movement order in opposite direction must NOT snap heading instantly to pi
      unit.setWaypoints([Vector2(-100, 0)]);
      expect(unit.heading, closeTo(0.0, 0.001));

      // Update 0.1s -> turns smoothly by turnRate * dt = 0.1 rad
      unit.update(0.1);
      expect(unit.heading.abs(), closeTo(0.1, 0.05));
    });

    test('ResourceHarvesterComponent accumulates cargo over time', () {
      final harvester = ResourceHarvesterComponent(
        position: Vector2(200, 200),
        cargoCapacity: 50.0,
        currentCargo: 10.0,
        isHarvesting: true,
      );

      expect(harvester.currentCargo, 10.0);
      harvester.update(1.0);
      expect(harvester.currentCargo, greaterThan(10.0));

      // Harvest until capacity reached
      harvester.update(20.0);
      expect(harvester.currentCargo, equals(50.0));
    });
  });

  group('TacticalRTSComponent Integration', () {
    test('Loads hex grid, turrets, harvesters, and squad units', () async {
      final rtsComponent = TacticalRTSComponent();
      await rtsComponent.onLoad();

      expect(rtsComponent.turrets.length, equals(2));
      expect(rtsComponent.harvesters.length, equals(1));
      expect(rtsComponent.squadUnits.length, equals(2)); // friendly + hostile

      // Friendly squad is at index 0 (cyan), hostile squad is at index 1 (crimson)
      final friendly = rtsComponent.squadUnits[0];
      final hostile = rtsComponent.squadUnits[1];
      expect(friendly.factionColor, equals(const Color(0xFF00E5FF)));
      expect(hostile.factionColor, equals(const Color(0xFFEF4444)));

      // Check turret tracking: turrets only target hostile units, NEVER friendly units
      rtsComponent.update(0.1);
      for (final turret in rtsComponent.turrets) {
        expect(turret.targetPosition, isNot(equals(friendly.position)));
        if (turret.targetPosition != null) {
          expect(turret.targetPosition, equals(hostile.position));
        }
      }
    });

    test('Translates tap events and moves friendly squad', () async {
      final rtsComponent = TacticalRTSComponent();
      await rtsComponent.onLoad();

      final friendly = rtsComponent.squadUnits[0];
      final originalWaypoints = List<Vector2>.from(friendly.waypoints);

      // Command move to a different hex
      rtsComponent.commandMoveTo(const HexCoord(0, 0));
      expect(friendly.waypoints, isNot(equals(originalWaypoints)));
      expect(friendly.isMoving, isTrue);
    });

    test('Has non-zero hit test bounds and initializes custom radius maps safely', () async {
      final customGrid = TacticalHexGrid.createDefaultMap(radius: 2);
      final rtsComponent = TacticalRTSComponent(grid: customGrid);
      expect(rtsComponent.size.x, greaterThan(0.0));
      expect(rtsComponent.size.y, greaterThan(0.0));

      await rtsComponent.onLoad();
      expect(rtsComponent.squadUnits.isNotEmpty, isTrue);
      // Ensure all spawned entities are located on valid grid tiles
      for (final squad in rtsComponent.squadUnits) {
        final hex = HexCoord.fromWorld(squad.position, customGrid.hexRadius);
        expect(customGrid.tiles.containsKey(hex), isTrue);
      }
    });

    test('Loads grid and accepts squad movement order when catalog request never completes', () async {
      AssetRegistryService.instance.reset();
      final neverCompletes = Completer<http.Response>();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'dummy_anon_key',
        httpClient: MockClient((_) => neverCompletes.future),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(() {
        AssetRegistryService.instance.reset();
        client.dispose();
      });

      final rtsComponent = TacticalRTSComponent(
        supabaseClient: client,
        catalogTimeout: const Duration(milliseconds: 300),
      );

      final stopwatch = Stopwatch()..start();
      await rtsComponent.onLoad();
      stopwatch.stop();

      // Tactical initialization must not block waiting for the stalled catalog request or timeout.
      expect(stopwatch.elapsedMilliseconds, lessThan(250));
      expect(AssetRegistryService.instance.isHydrated, isTrue);
      expect(rtsComponent.gridComponent.grid.tiles.isNotEmpty, isTrue);
      expect(rtsComponent.turrets.length, equals(2));
      expect(rtsComponent.harvesters.length, equals(1));
      expect(rtsComponent.squadUnits.length, equals(2));

      final friendly = rtsComponent.squadUnits.first;
      final originalWaypoints = List<Vector2>.from(friendly.waypoints);

      rtsComponent.commandMoveTo(const HexCoord(0, 0));
      expect(friendly.waypoints, isNot(equals(originalWaypoints)));
      expect(friendly.isMoving, isTrue);

      // Let the bounded catalog timeout finish cleanly without disrupting gameplay.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(AssetRegistryService.instance.isHydrated, isTrue);
    });

    test('Applies delayed remote catalog via swapRevision after tactical grid has loaded', () async {
      AssetRegistryService.instance.reset();
      final delayedCatalog = Completer<String>();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'dummy_anon_key',
        httpClient: MockClient((request) async {
          final body = await delayedCatalog.future;
          return http.Response(
            body,
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(() {
        AssetRegistryService.instance.reset();
        client.dispose();
      });

      final rtsComponent = TacticalRTSComponent(
        supabaseClient: client,
        catalogTimeout: const Duration(seconds: 2),
      );
      await rtsComponent.onLoad();

      final revisionBeforeRemote = AssetRegistryService.instance.swapRevision.value;
      final revisionCompleter = Completer<int>();
      void onRevision() {
        if (!revisionCompleter.isCompleted) {
          revisionCompleter.complete(AssetRegistryService.instance.swapRevision.value);
        }
      }

      AssetRegistryService.instance.swapRevision.addListener(onRevision);
      addTearDown(() => AssetRegistryService.instance.swapRevision.removeListener(onRevision));

      delayedCatalog.complete(
        jsonEncode([
          {
            'app_scope': 'dart-up',
            'category': 'rts_unit',
            'asset_key': 'squad-vanguard-raider',
            'cdn_url': 'https://cdn.example.com/remote/vanguard_v2.png',
            'metadata': {'format': 'png'},
          },
        ]),
      );

      final updatedRevision = await revisionCompleter.future.timeout(const Duration(seconds: 1));
      expect(updatedRevision, greaterThan(revisionBeforeRemote));
      expect(
        AssetRegistryService.instance.resolveEntityAssetUrl('squad-vanguard-raider'),
        'https://cdn.example.com/remote/vanguard_v2.png',
      );
    });
  });
}

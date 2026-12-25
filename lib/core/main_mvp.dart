import 'dart:async';
import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flame/particles.dart';

import 'package:sd_client/celestial/celestial_node_component.dart';
import 'package:sd_client/swarm/swarm_manager.dart'; // NEW: Import our Boids engine
import 'package:sd_client/hub/hub_client.dart'; // Hub integration
import 'package:sd_client/game/grid_layer.dart';
import 'package:sd_client/game/tactical_rts_component.dart';
import 'package:sd_client/mock/mock_dartup_fixtures.dart';
import 'package:sd_client/services/sector_repository.dart';
import 'package:sd_client/services/telemetry/telemetry_dispatch_hook.dart';
import 'package:sd_client/simulation/telemetry/telemetry_ring_buffer.dart';

void main() {
  HubClient.initializeFromUrl(Uri.base);
  
  runApp(GameWidget(
    game: StarDartMVP(),
    overlayBuilderMap: {
      'EndMatch': (BuildContext context, StarDartMVP game) {
        return Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ElevatedButton(
              onPressed: () {
                game.endMatch();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: const Text('End Match', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        );
      },
    },
    initialActiveOverlays: const ['EndMatch'],
  ));
}

class StarDartMVP extends FlameGame with TapCallbacks {
  StarDartMVP({
    String? matchId,
    this.enableRealtimePolling = true,
    this.mockMode = kDartUpMockMode,
    SectorRepository? sectorRepository,
    TelemetryRingBuffer? telemetryRingBuffer,
    TelemetryDispatchHook? telemetryDispatchHook,
  })  : matchId = matchId ?? HubClient.generateMatchId(),
        _injectedSectorRepository = sectorRepository,
        _injectedTelemetryRingBuffer = telemetryRingBuffer,
        _injectedTelemetryDispatchHook = telemetryDispatchHook;

  final String matchId;
  final bool enableRealtimePolling;
  final bool mockMode;
  final SectorRepository? _injectedSectorRepository;
  final TelemetryRingBuffer? _injectedTelemetryRingBuffer;
  final TelemetryDispatchHook? _injectedTelemetryDispatchHook;
  SectorRepository? _ownedSectorRepository;
  SectorSnapshot? loadedSectorSnapshot;
  late final TelemetryRingBuffer telemetryRingBuffer;
  late final TelemetryDispatchHook telemetryDispatchHook;
  double _simulationTime = 0.0;
  double _prevSampledShipX = 0.0;
  double _prevSampledShipY = 0.0;
  double _prevSampledShipTime = 0.0;
  bool _hasSampledInitialShipPosition = false;
  final Map<int, ({double x, double y})> _prevSquadPositions =
      <int, ({double x, double y})>{};
  late Ship playerShip;
  late SwarmManager droneSwarm; // NEW: The Swarm!
  late TacticalRTSComponent tacticalRTS; // NEW: Kenney RTS Tactical Subsystem!
  
  late final World gameWorld;
  late final CameraComponent gameCamera;

  @override
  Color backgroundColor() => const Color(0xFF0F0F1A);

  @override
  Future<void> onLoad() async {
    telemetryRingBuffer = _injectedTelemetryRingBuffer ?? TelemetryRingBuffer();
    telemetryDispatchHook = _injectedTelemetryDispatchHook ??
        TelemetryDispatchHook(
          baseUrl: HubClient.sharedService.baseUrl,
          accessTokenProvider: () => HubClient.sharedService.accessToken,
        );
    if (!mockMode) {
      unawaited(telemetryDispatchHook.flushPendingQueue());

      HubClient.sharedService.subscribeToMatchChannel(
        matchId,
        pollInterval: enableRealtimePolling ? null : Duration.zero,
      );
    }
    gameWorld = World();
    add(gameWorld);

    // 1. GENERATE THE STARFIELD
    final starfield = Starfield(starCount: 500, fieldRadius: 3000);
    gameWorld.add(starfield);

    // 1b. LOAD OFFLINE SANDBOX SECTOR WHEN DARTUP_MOCK_MODE=true
    if (mockMode) {
      final repo = _injectedSectorRepository ??
          (_ownedSectorRepository = SectorRepository(mockMode: true));
      final snapshot = await repo.fetchSector();
      loadedSectorSnapshot = snapshot;
      gameWorld.add(CelestialNodeComponent(nodeManager: snapshot.toNodeManager()));
    }

    // 2. SPAWN THE TACTICAL RTS SUBSYSTEM (Kenney hex grid, turrets, harvesters, squad units)
    tacticalRTS = TacticalRTSComponent();
    gameWorld.add(tacticalRTS);

    // 3. SPAWN THE SHIP
    playerShip = Ship()
      ..position = Vector2.zero() 
      ..size = Vector2(40, 50)
      ..anchor = Anchor.center;
    _prevSampledShipX = playerShip.position.x;
    _prevSampledShipY = playerShip.position.y;
    _prevSampledShipTime = _simulationTime;
    _hasSampledInitialShipPosition = true;
    gameWorld.add(playerShip);

    // 4. SPAWN THE SWARM
    droneSwarm = SwarmManager(
      unitCount: 300, // 300 drones protecting your ship!
      targetCoordinate: playerShip.position, 
      // We set the bounds to match the 6000x6000 starfield
      worldBounds: const Rect.fromLTWH(-3000, -3000, 6000, 6000), 
    );
    gameWorld.add(droneSwarm); // Add it to the infinite world

    // 5. SET UP THE CAMERA
    gameCamera = CameraComponent(world: gameWorld)
      ..follow(playerShip); 
    add(gameCamera);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _simulationTime += dt;
    
    // NEW: The core integration!
    // Every single frame, we tell the swarm exactly where the ship is.
    // If the ship is moving, the drones will chase it. If it's still, they will orbit.
    droneSwarm.setTarget(playerShip.position);

    if (telemetryRingBuffer.advanceSampleClock(dt)) {
      final double elapsedSampleDt = _simulationTime - _prevSampledShipTime;
      final double divisor = elapsedSampleDt > 1e-6
          ? elapsedSampleDt
          : telemetryRingBuffer.sampleIntervalSeconds;
      final double shipX = playerShip.position.x;
      final double shipY = playerShip.position.y;
      final double vx = _hasSampledInitialShipPosition
          ? (shipX - _prevSampledShipX) / divisor
          : 0.0;
      final double vy = _hasSampledInitialShipPosition
          ? (shipY - _prevSampledShipY) / divisor
          : 0.0;
      _prevSampledShipX = shipX;
      _prevSampledShipY = shipY;
      _prevSampledShipTime = _simulationTime;
      _hasSampledInitialShipPosition = true;

      telemetryRingBuffer.beginTick(timestamp: _simulationTime);
      telemetryRingBuffer.recordEntityState(
        entityId: 1,
        x: shipX,
        y: shipY,
        vx: vx,
        vy: vy,
        hull: playerShip.hull,
      );

      // Record tactical RTS squad units in world coordinate space
      for (int i = 0; i < tacticalRTS.squadUnits.length; i++) {
        final unit = tacticalRTS.squadUnits[i];
        final int unitEntityId = i + 2;
        final Vector2 worldPos = tacticalRTS.positionOf(unit.position);
        final prevPos = _prevSquadPositions[unitEntityId];
        final double uVx =
            prevPos != null ? (worldPos.x - prevPos.x) / divisor : 0.0;
        final double uVy =
            prevPos != null ? (worldPos.y - prevPos.y) / divisor : 0.0;
        _prevSquadPositions[unitEntityId] = (
          x: worldPos.x,
          y: worldPos.y,
        );
        telemetryRingBuffer.recordEntityState(
          entityId: unitEntityId,
          x: worldPos.x,
          y: worldPos.y,
          vx: uVx,
          vy: uVy,
          hull: 100.0,
        );
      }
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    final worldTapCoordinate = gameCamera.globalToLocal(event.canvasPosition);
    playerShip.setTarget(worldTapCoordinate);

    // Only forward squad movement orders if the tap coordinate falls on the tactical hex grid
    final hexCoord =
        HexCoord.fromWorld(worldTapCoordinate, tacticalRTS.grid.hexRadius);
    if (tacticalRTS.grid.tiles.containsKey(hexCoord)) {
      tacticalRTS.commandMoveTo(hexCoord);
    }
  }

  Future<TelemetryDispatchResult> endMatch() async {
    if (mockMode) {
      debugPrint("Ending mock sandbox match (network disabled).");
      return TelemetryDispatchResult(
        matchId: matchId,
        uploaded: false,
        cachedOffline: true,
        savedInMemoryOnly: true,
        payloadSizeBytes: 0,
      );
    }
    debugPrint("Ending match and syncing to Hub...");
    unawaited(
      HubClient.postMatchResult(
        matchId: matchId,
        gameName: 'Star Dart',
        opponentName: 'Swarm Director',
        result: 'victory', // Mocking a victory for now
        matchType: 'sandbox',
        moves: droneSwarm.unitCount, // Arbitrary "moves" score based on active drones
      ),
    );
    return telemetryDispatchHook.dispatchMatchTelemetry(
      matchId: matchId,
      ringBuffer: telemetryRingBuffer,
    );
  }

  @override
  void onRemove() {
    _ownedSectorRepository?.dispose();
    _ownedSectorRepository = null;
    if (!mockMode) {
      HubClient.sharedService.activeMatchChannel?.unsubscribe();
    }
    super.onRemove();
  }
}

/// A component that procedurally places random stars on the world map.
class Starfield extends Component {
  final int starCount;
  final double fieldRadius;
  
  final List<Vector2> _starPositions = [];
  final List<double> _starSizes = [];
  final Random _random = Random();

  Starfield({required this.starCount, required this.fieldRadius});

  @override
  void onLoad() {
    super.onLoad();
    for (int i = 0; i < starCount; i++) {
      double x = (_random.nextDouble() * fieldRadius * 2) - fieldRadius;
      double y = (_random.nextDouble() * fieldRadius * 2) - fieldRadius;
      _starPositions.add(Vector2(x, y));
      _starSizes.add(_random.nextDouble() * 2.0 + 0.5);
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < _starPositions.length; i++) {
      final position = _starPositions[i];
      final radius = _starSizes[i];
      canvas.drawCircle(Offset(position.x, position.y), radius, paint);
    }
  }
}

class Ship extends PositionComponent {
  Vector2? targetPosition;
  final double speed = 300.0; 
  double hull = 100.0;
  double _particleTimer = 0.0;

  @override
  void render(Canvas canvas) {
    final paint = Paint()
      ..color = const Color(0xFF00FFCC) 
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(size.x / 2, 0) 
      ..lineTo(size.x, size.y) 
      ..lineTo(size.x / 2, size.y * 0.75) 
      ..lineTo(0, size.y) 
      ..close();

    canvas.drawPath(path, paint);
  }

  void setTarget(Vector2 target) {
    targetPosition = target;
  }

  @override
  void update(double dt) {
    super.update(dt); 

    if (targetPosition != null) {
      Vector2 direction = targetPosition! - position;

      if (direction.length > 5.0) {
        angle = atan2(direction.y, direction.x) + (pi / 2);
        direction.normalize();
        position += direction * speed * dt;

        _particleTimer += dt;
        if (_particleTimer > 0.03) { 
          _particleTimer = 0.0; 
          _spawnParticle();
        }
      } else {
        targetPosition = null;
      }
    }
  }

  void _spawnParticle() {
    final backOffset = Vector2(0, size.y / 2)..rotate(angle);

    final particleComponent = ParticleSystemComponent(
      position: position + backOffset,
      particle: Particle.generate(
        count: 1, 
        lifespan: 0.4, 
        generator: (i) => ComputedParticle(
          renderer: (canvas, particle) {
            final opacity = (1.0 - particle.progress).clamp(0.0, 1.0);
            final paint = Paint()
              ..color = const Color(0xFF00FFCC).withValues(alpha: opacity)
              ..style = PaintingStyle.fill;
            canvas.drawCircle(Offset.zero, 3.0, paint);
          },
        ),
      ),
    );

    parent?.add(particleComponent);
  }
}
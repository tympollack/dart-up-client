import 'package:flutter_test/flutter_test.dart';
import 'package:sd_client/simulation/swarm/boids_flocking_solver.dart';

void main() {
  group('TASK-DARTUP-UNIT-TEST-SUITE: Boids Flocking (500 entities)', () {
    test('500 entities remain contained within ArenaBounds and update in <2ms per tick', () {
      const bounds = ArenaBounds(left: 0, top: 0, width: 2000, height: 2000);
      final solver = BoidsFlockingSolver(
        unitCount: 500,
        bounds: bounds,
        seed: 2027,
      );

      for (int i = 0; i < 20; i++) {
        solver.update(1 / 60);
      }

      const measuredTicks = 60;
      final sw = Stopwatch()..start();
      for (int i = 0; i < measuredTicks; i++) {
        solver.update(1 / 60);
      }
      sw.stop();

      final avgMs = sw.elapsedMicroseconds / 1000.0 / measuredTicks;
      expect(avgMs, lessThan(2.0));

      for (int i = 0; i < solver.unitCount; i++) {
        expect(bounds.contains(solver.posX[i], solver.posY[i]), isTrue);
        expect(solver.velX[i].isFinite, isTrue);
        expect(solver.velY[i].isFinite, isTrue);
      }
    });

    test('Separation, alignment, cohesion, and boundary avoidance act in expected directions', () {
      const bounds = ArenaBounds(left: 0, top: 0, width: 1000, height: 1000);
      final solver = BoidsFlockingSolver(
        unitCount: 3,
        bounds: bounds,
        config: BoidsConfig(
          perceptionRadius: 90.0,
          separationRadius: 24.0,
          boundaryMargin: 80.0,
        ),
      )..clearTarget();

      // Separation check
      solver.setUnitState(0, x: 500, y: 500, vx: 0, vy: 0);
      solver.setUnitState(1, x: 510, y: 500, vx: 0, vy: 0);
      solver.setUnitState(2, x: 900, y: 900, vx: 0, vy: 0);
      solver.rebuildSpatialGrid();
      expect(solver.computeSteeringFor(0).x, lessThan(0));
      expect(solver.computeSteeringFor(1).x, greaterThan(0));

      // Alignment + cohesion check
      solver.setUnitState(0, x: 400, y: 400, vx: 0, vy: 10);
      solver.setUnitState(1, x: 455, y: 400, vx: 0, vy: 110);
      solver.setUnitState(2, x: 900, y: 900, vx: 0, vy: 0);
      solver.rebuildSpatialGrid();
      final steer = solver.computeSteeringFor(0);
      expect(steer.x, greaterThan(0));
      expect(steer.y, greaterThan(0));

      // Boundary containment steering check
      final edgeSteer = solver.computeBoundaryAvoidance(10, 10, -40, -40);
      expect(edgeSteer.x, greaterThan(0));
      expect(edgeSteer.y, greaterThan(0));
    });

    test('Covers SteeringVector helpers, target setters, and out-of-bounds reflection', () {
      const a = SteeringVector(3, 4);
      const b = SteeringVector(1, -2);
      expect(a.magnitude, closeTo(5.0, 1e-6));
      expect((a + b).x, equals(4));
      expect((a * 2).y, equals(8));
      expect(a.toString(), contains('SteeringVector'));

      const bounds = ArenaBounds(left: 0, top: 0, width: 400, height: 400);
      final solver = BoidsFlockingSolver(unitCount: 2, bounds: bounds);
      solver.setTarget(250, 180);
      expect(solver.targetX, equals(250));
      expect(solver.targetY, equals(180));
      solver.clearTarget();

      solver.setUnitState(0, x: -20, y: -10, vx: -50, vy: -50);
      solver.setUnitState(1, x: 420, y: 410, vx: 50, vy: 50);
      solver.update(0.1);
      expect(bounds.contains(solver.posX[0], solver.posY[0]), isTrue);
      expect(bounds.contains(solver.posX[1], solver.posY[1]), isTrue);
    });
  });
}

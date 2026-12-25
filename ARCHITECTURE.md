# Architecture

*Dart Up!* enforces a strict boundary between its engine-agnostic pure-Dart simulation layer and its decoupled Flame rendering components.

## Layer Separation

```text
+-------------------------------------------------------------------+
|                      Flame Rendering Layer                        |
|  lib/core/dart_up_game.dart   lib/game/**   lib/celestial/*comp*  |
|  - Calls update(dt) on controllers in deterministic order         |
|  - Reads final positions, energies, and visual states only        |
|  - Zero physics, timers, or state-mutation inside render(Canvas)  |
+---------------------------------+---------------------------------+
                                  | reads state / dispatches inputs
                                  v
+-------------------------------------------------------------------+
|                 Pure-Dart Simulation Layer                        |
|  lib/simulation/**  (ZERO flutter, flame, or dart:ui imports)     |
|  - swarm/     BoidsFlockingSolver, PlayerInteractionModel         |
|  - economy/   DroneSwarmEconomy (needsRefit extraction timers)    |
|  - warp/      ShipWarpController, TrackingSpectrum, WarpWake      |
|  - boss/      StarDartStateMachine, DartUpChaseAlert              |
|  - macro/     AntiTurtlingEconomy, ProceduralEraTechTree,         |
|               DynamicPveThreatScaler, CastLedgerEmitter           |
|  - telemetry/ TelemetryRingBuffer (pre-allocated 20Hz ring)       |
+-------------------------------------------------------------------+
                                  | offline fixtures when
                                  | DARTUP_MOCK_MODE=true
                                  v
+-------------------------------------------------------------------+
|               Services, Auth & Offline Sandbox                    |
|  lib/services/**   lib/hub/**   lib/mock/**   tool/seed_mock.dart |
+-------------------------------------------------------------------+
```

Every file under `lib/simulation/` must compile on the standalone Dart VM with zero `package:flutter`, `package:flame`, or `dart:ui` imports.

## 20Hz Cyclic Telemetry Ring Buffer

[telemetry_ring_buffer.dart](lib/simulation/telemetry/telemetry_ring_buffer.dart) pre-allocates typed `Int32List` and `Float32List` buffers once at initialization to achieve `0 KB/frame` heap allocation during match recording.

- **Capacity:** 18,000 ticks at 20Hz (15-minute rolling window) with 8 entity slots per tick and a 32,768-slot discrete event sub-buffer.
- **Quantization:** Positions, velocities, and hull values are stored as fixed-point centi-units (`round(value * 100)`).
- **Zero-copy readback:** Callers reuse `TelemetryEntityCursor` and `TelemetryEventCursor` objects instead of allocating per-tick snapshots.
- **Packing & offline cache:** [telemetry_event_packer.dart](lib/services/telemetry/telemetry_event_packer.dart) delta-encodes and compresses snapshots to `< 120 KB`, storing pending uploads in platform-specific offline storage until `TelemetryDispatchHook` flushes them.

## Director AI & 9:16 Highlight Reel Pipeline

1. **Telemetry capture:** `DartUpGame` and `StarDartMVP` sample state into `TelemetryRingBuffer` at 20Hz and log weapon, warp-wake, hull-delta, and alliance events.
2. **Automated Director:** [director_state_machine.dart](lib/game/director/director_state_machine.dart) selects camera targets using a 4.0s anti-whip cooldown guard while allowing `critical_climax` events to override immediately with slow motion.
3. **Apex window isolation:** [vertical_apex_reel_exporter.dart](lib/game/reels/vertical_apex_reel_exporter.dart) extracts the highest-scoring 20–30s peak Drama Index window centered on the player ship.
4. **Client-side export:** Frames render into a 9:16 vertical viewport with screen-edge threat chevrons and a Pilot Callsign outro card, then export to MP4 via native or web share adapters.

## Founder-Only Off-Limits Directories

External contributors and bounty PRs must not modify these security-sensitive paths without explicit founder approval:

- `supabase/migrations/*` — Central database authority lives exclusively in `sunshade-db-platform`.
- `lib/auth/*` — Authentication primitives and session boundaries.
- `lib/services/hub_*` — SunShade Hub API gateway, idempotency, and JWT integration (e.g., [hub_api_service.dart](lib/services/hub_api_service.dart)).
- `.github/workflows/*` — CI/CD pipelines, secrets, and release automation.

## Offline Mock Sandbox

When `DARTUP_MOCK_MODE=true`, `SectorRepository` serves deterministic fixtures from `lib/mock/mock_dartup_fixtures.dart` with zero external network calls. When `DARTUP_MOCK_MODE` is false or unset, live repositories never silently fall back to mock data.

# Dart Up!

*Dart Up!* is a competitive multiplayer space chase built with Flutter, Flame, and a pure-Dart simulation core.

Players balance an anti-turtling Era macro strategy layer against volatile RTS dogfights, drone hacking, dual-drive warp pursuit, and Star Dart boss capture.

## Core Gameplay Loop

- **Anti-turtling Era macro:** Players earn progression from active play and facilities while idle camping triggers steep yield decay.
- **Swarm & drone hacking:** Players deploy Boids-flocked drones, hijack stranded enemy drones (`needsRefit = true`), and wait out docking refit timers before stolen units fire or harvest.
- **Dual-drive pursuit:** Ships choose between interceptable Subwarp flight vectors and instantaneous FTL blind jumps whose scatter scales with hull decay and nav-computer integrity.
- **Information Spectrum tracking:** Fleeing wakes decay into `ZoneOfProbability` sensor rings inside nebulae, and ships can expend ECM charge to lay decoy trails.
- **Star Dart boss capture:** Crippling the Star Dart unlocks a vulnerable field-repair tether that broadcasts a sector-wide "Dart Up!" alert so rival hunters can ambush.

## Local Setup (Offline Mock Mode)

Run these commands from the repository root with no live credentials or external network access:

```bash
flutter pub get
cp .env.example .env
dart run tool/seed_mock.dart
flutter test
flutter run -d chrome --dart-define=DARTUP_MOCK_MODE=true
```

Note: The current test suites import `package:flutter_test/flutter_test.dart`, so run `flutter test` as the primary test runner (`dart test` applies only to standalone pure-Dart tests when `package:test` is configured).

For PowerShell on Windows, replace `cp` with `Copy-Item .env.example .env`.

## SunShade Ecosystem Packages

*Dart Up!* integrates with the `@digitalcanopy/*` package suite:

- **`@digitalcanopy/assets`:** Resolves R2 CDN manifests for isometric tiles, hull skins, and swarm trails with local fallback assets.
- **`@digitalcanopy/achievements`:** Receives milestone triggers such as `star_dart_siege_survivor`, `three_way_ambush`, and `smuggler_ring_crack`.
- **`@digitalcanopy/logging`:** Captures structured match lifecycle and telemetry diagnostics.
- **`@digitalcanopy/cadence`:** Provides healthy session-pacing and rest prompt guardrails.
- **`@digitalcanopy/dramacast`:** Consumes Cast Ledger `ActionIntentDelta` records and highlight reel outputs for spectator broadcasts.

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md) — Pure-Dart simulation boundary, telemetry ring buffer, 9:16 highlight pipeline, and founder-only directories.
- [CONTRIBUTING.md](CONTRIBUTING.md) — 20-hour sovereign baseline, bounty claim lifecycle, DCO rules, and pre-PR checks.

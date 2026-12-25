# Contributing to Dart Up!

Thank you for contributing to *Dart Up!*. Read these rules before opening a pull request.

## 20-Hour Sovereign Baseline

All contributions follow an asynchronous, self-scheduled, **20-hour weekly cap**.

- Work in focused async sessions on your own schedule.
- Do not sacrifice rest or quality to hit arbitrary sprints.
- Scope tasks cleanly so each pull request ships a verifiable slice.

## Bounty Claim Lifecycle (`track.sunshade.icu`)

1. Browse open `bounty-candidate` items on `track.sunshade.icu`.
2. Claim an item before writing code to lock its lease:
   - **Micro-chore:** **4-hour** lease.
   - **Standard task:** **24-hour** lease.
3. Branch off the latest `staging` branch using `feat/<TASK-REF-ID>` (or `fix/<TASK-REF-ID>` for defects).
4. Push your branch and open a pull request targeting `staging` — never commit directly to `main` or `staging`.
5. Include the task's `external_ref_id` in your commit messages and PR description (for example: `feat(dart-up): [TASK-DARTUP-DOCS-CONTRIBUTING] add CONTRIBUTING.md`).
6. If a lease expires with no draft PR or status update, the item returns to the open pool.

## Code & Security Boundaries

- **Pure-Dart simulation:** Keep `lib/simulation/` strictly free of `package:flutter`, `package:flame`, and `dart:ui` imports.
- **Pure-render components:** Keep Flame components in `lib/game/` free of physics logic and state mutation inside `render(Canvas)`.
- **Package naming:** Use `@digitalcanopy/*` prefixes everywhere (`@digitalcanopy/assets`, `@digitalcanopy/achievements`, `@digitalcanopy/logging`, `@digitalcanopy/cadence`, `@digitalcanopy/dramacast`).
- **Zero fake data in production:** Never hardcode mock stats, players, or leaderboards outside `DARTUP_MOCK_MODE=true`. Empty queries must render empty states.
- **Founder-only paths:** Do not edit `supabase/migrations/*`, `lib/auth/*`, `lib/services/hub_*`, or `.github/workflows/*` without founder approval.

## Developer Certificate of Origin (DCO)

Every commit must include a `Signed-off-by` trailer affirming you have the right to submit the work under the project's terms:

```bash
git commit -s -m "feat(dart-up): [TASK-REF-ID] concise summary"
```

## Pre-PR Verification Checklist

Run all checks locally before requesting review:

```bash
dart run tool/seed_mock.dart
flutter analyze
flutter test
```

- Run `dart test` for standalone pure-Dart test packages where configured; run `flutter test` for the full repository suite.
- Confirm zero analyzer errors or warnings (`flutter analyze`).
- Confirm zero secrets, `.env` files, or generated local build artifacts are staged.
- Reference the item's `external_ref_id` in your PR description so tracker sync links your PR and commits automatically.

See [ARCHITECTURE.md](ARCHITECTURE.md) for system boundaries and [README.md](README.md) for offline mock setup.

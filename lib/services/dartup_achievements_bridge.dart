// =============================================================================
// dartup_achievements_bridge.dart
//
// Facade connecting Dart Up! gameplay feats, match completion submissions,
// `@digitalcanopy/achievements` toasts, `@digitalcanopy/cadence` session rest
// prompts, and `@digitalcanopy/logging` diagnostics.
// =============================================================================

import 'package:sd_client/services/hub_api_service.dart';

export 'package:sd_client/services/hub_api_service.dart'
    show
        AchievementToastNotification,
        CadenceRestPrompt,
        DartUpCadenceGuard,
        DartUpLogEvent,
        DartUpMilestoneFeat,
        MatchSubmissionResult,
        MatchSummary;

/// High-level ecosystem bridge wrapping [HubApiService] and [DartUpCadenceGuard].
class DartUpAchievementsBridge {
  DartUpAchievementsBridge({
    required this.hubApiService,
    DartUpCadenceGuard? cadenceGuard,
  })  : _ownsCadenceGuard = cadenceGuard == null,
        cadenceGuard = cadenceGuard ?? DartUpCadenceGuard();

  final HubApiService hubApiService;
  final DartUpCadenceGuard cadenceGuard;
  final bool _ownsCadenceGuard;

  Stream<AchievementToastNotification> get toastStream =>
      hubApiService.achievementToasts;
  Stream<CadenceRestPrompt> get restPromptStream => cadenceGuard.restPrompts;
  Stream<DartUpLogEvent> get logStream => hubApiService.logEvents;

  /// Records the `star_dart_siege_survivor` milestone feat.
  Future<AchievementToastNotification?> recordStarDartSiegeSurvivor({
    required String matchId,
  }) {
    return hubApiService.triggerMilestoneAchievement(
      DartUpMilestoneFeat.starDartSiegeSurvivor,
      matchId: matchId,
    );
  }

  /// Records the `three_way_ambush` milestone feat.
  Future<AchievementToastNotification?> recordThreeWayAmbush({
    required String matchId,
  }) {
    return hubApiService.triggerMilestoneAchievement(
      DartUpMilestoneFeat.threeWayAmbush,
      matchId: matchId,
    );
  }

  /// Records the `smuggler_ring_crack` milestone feat.
  Future<AchievementToastNotification?> recordSmugglerRingCrack({
    required String matchId,
  }) {
    return hubApiService.triggerMilestoneAchievement(
      DartUpMilestoneFeat.smugglerRingCrack,
      matchId: matchId,
    );
  }

  /// Submits a completed [MatchSummary] and updates the session cadence clock.
  Future<MatchSubmissionResult> submitCompletedMatch(MatchSummary summary) async {
    if (summary.durationSeconds > 0) {
      cadenceGuard.recordActivePlay(Duration(seconds: summary.durationSeconds));
    }
    return hubApiService.submitMatchResult(summary);
  }

  void dispose() {
    if (_ownsCadenceGuard) {
      cadenceGuard.dispose();
    }
  }
}

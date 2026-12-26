import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sd_client/services/dartup_audio_controller.dart';
import 'package:sd_client/services/hub_api_service.dart';
import 'package:sd_client/simulation/boss/star_dart_state_machine.dart';
import 'package:sd_client/simulation/warp/tracking_spectrum.dart';
import 'package:sd_client/widgets/hud/cockpit_hud_overlay.dart';

void main() {
  group('TASK-DARTUP-COCKPIT-HUD-AUDIO: DartUpAudioController', () {
    test('Triggers velocity-pitched thruster hums and all SFX cues safely', () {
      final received = <String>[];
      final audio = DartUpAudioController(
        onPlayCue: (cue, {required volume, required pitch}) {
          received.add(cue);
        },
      );

      audio.updateThrusterHum(0.0);
      final lowPitch = audio.currentThrusterPitch;
      audio.updateThrusterHum(1200.0);
      final highPitch = audio.currentThrusterPitch;
      expect(highPitch, greaterThan(lowPitch));

      audio.playLaserDischarge();
      audio.playFtlJumpBoom();
      audio.playHackingLock();
      audio.playStarDartAlarm();

      expect(
        received,
        containsAll([
          'thruster_hum',
          'laser_discharge',
          'ftl_jump_boom',
          'hacking_lock',
          'star_dart_alarm',
        ]),
      );

      audio.toggleMute();
      expect(audio.isMuted, isTrue);
      final countWhileMuted = audio.playedCues.length;
      audio.playLaserDischarge();
      expect(audio.playedCues.length, equals(countWhileMuted));
      audio.dispose();
    });

    test('Swallows synchronous and asynchronous audio backend errors safely', () {
      final throwingAudio = DartUpAudioController(
        onPlayCue: (cue, {required volume, required pitch}) {
          if (cue == 'laser_discharge') {
            throw StateError('Autoplay blocked');
          }
          return Future<void>.error(StateError('Async platform channel error'));
        },
      );

      expect(() => throwingAudio.playLaserDischarge(), returnsNormally);
      expect(() => throwingAudio.playFtlJumpBoom(), returnsNormally);
      throwingAudio.dispose();
    });
  });

  group('TASK-DARTUP-COCKPIT-HUD-AUDIO: CockpitHudOverlay', () {
    testWidgets('Renders HUD telemetry, drive selector, chase alert, cheers, and >=44x44 mute button', (tester) async {
      final audio = DartUpAudioController();
      WarpDriveType? selectedDrive;
      var ecmDeployed = 0;

      final alert = const DartUpChaseAlert(
        bossId: 'star-dart-1',
        capturingPlayerId: 'pilot-alpha',
        x: 300,
        y: -150,
        captureDurationSeconds: 15,
        timestamp: 42,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CockpitHudOverlay(
              hullFraction: 0.72,
              shieldFraction: 0.45,
              selectedDriveType: WarpDriveType.subwarp,
              navAccuracy: 0.84,
              ecmChargeFraction: 0.6,
              audioController: audio,
              onDriveTypeChanged: (drive) => selectedDrive = drive,
              onDeployEcmDecoy: () => ecmDeployed++,
              activeTraceResult: TrackingResult.zone(
                signalStrength: 0.52,
                zoneOfProbabilityRadius: 180.0,
                pulseIntensity: 0.35,
              ),
              chaseAlert: alert,
              spectatorCheers: [
                SpectatorCheerEvent(
                  cheerId: 'c1',
                  matchId: 'm1',
                  spectatorHandle: 'OrbitFan',
                  message: 'Dodge that flare!',
                  timestamp: DateTime.utc(2026, 12, 25),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('HULL'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('SHIELD'), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('NAV ACCURACY: 84%'), findsOneWidget);
      expect(find.byKey(const Key('hud_chase_alert_banner')), findsOneWidget);
      expect(find.byKey(const Key('hud_trace_scanner_badge')), findsOneWidget);
      expect(find.textContaining('OrbitFan: Dodge that flare!'), findsOneWidget);

      final muteSize = tester.getSize(find.byKey(const Key('hud_audio_mute_button')));
      expect(muteSize.width, greaterThanOrEqualTo(44.0));
      expect(muteSize.height, greaterThanOrEqualTo(44.0));

      await tester.tap(find.byKey(const Key('hud_drive_ftl')));
      await tester.pump();
      expect(selectedDrive, equals(WarpDriveType.ftl));

      await tester.tap(find.byKey(const Key('hud_deploy_ecm_button')));
      await tester.pump();
      expect(ecmDeployed, equals(1));

      await tester.tap(find.byKey(const Key('hud_audio_mute_button')));
      await tester.pump();
      expect(audio.isMuted, isTrue);

      audio.dispose();
    });
  });
}

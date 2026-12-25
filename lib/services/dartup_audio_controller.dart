// =============================================================================
// dartup_audio_controller.dart
//
// Non-blocking reactive SFX & thruster hum audio controller for Dart Up!.
// Every playback call is wrapped in safe try/catch guards so headless
// `flutter test` runners and browser autoplay policies never throw exceptions.
// =============================================================================

import 'dart:async';

/// Immutable record of an audio cue dispatch for diagnostics and headless tests.
class DartUpAudioCueEvent {
  const DartUpAudioCueEvent({
    required this.cue,
    required this.assetPath,
    required this.volume,
    required this.pitch,
    required this.timestamp,
  });

  final String cue;
  final String assetPath;
  final double volume;
  final double pitch;
  final DateTime timestamp;
}

/// Callback signature invoked by [DartUpAudioController] when triggering audio.
typedef AudioCueHandler = FutureOr<void> Function(
  String cue, {
  required double volume,
  required double pitch,
});

/// Velocity- and warp-reactive audio controller with safe headless guards.
class DartUpAudioController {
  DartUpAudioController({
    bool initiallyMuted = false,
    this.onPlayCue,
  }) : _isMuted = initiallyMuted;

  static const String thrusterHumAsset = 'assets/audio/thruster_hum.wav';
  static const String laserDischargeAsset = 'assets/audio/laser_discharge.wav';
  static const String ftlJumpBoomAsset = 'assets/audio/ftl_jump_boom.wav';
  static const String hackingLockAsset = 'assets/audio/hacking_lock.wav';
  static const String starDartAlarmAsset = 'assets/audio/star_dart_alarm.wav';

  /// Optional audio backend hook (useful for platform audio plugins or tests).
  final AudioCueHandler? onPlayCue;

  bool _isMuted;
  bool _disposed = false;
  double _currentThrusterPitch = 0.8;
  double _currentThrusterVolume = 0.15;
  final List<DartUpAudioCueEvent> _playedCues = [];

  bool get isMuted => _isMuted;
  bool get isDisposed => _disposed;
  double get currentThrusterPitch => _currentThrusterPitch;
  double get currentThrusterVolume => _currentThrusterVolume;
  List<DartUpAudioCueEvent> get playedCues => List.unmodifiable(_playedCues);

  /// Toggles mute state and returns the new muted value.
  bool toggleMute() {
    _isMuted = !_isMuted;
    return _isMuted;
  }

  /// Explicitly sets mute state.
  void setMuted(bool muted) {
    _isMuted = muted;
  }

  /// Updates thruster hum pitch and volume proportionally to ship [speed].
  void updateThrusterHum(double speed, {double maxSpeed = 1200.0}) {
    if (_disposed) return;
    final double normalized =
        maxSpeed > 0 ? (speed.abs() / maxSpeed).clamp(0.0, 1.0) : 0.0;
    _currentThrusterPitch = 0.8 + (normalized * 0.9);
    _currentThrusterVolume = 0.15 + (normalized * 0.55);

    _dispatchCue(
      cue: 'thruster_hum',
      assetPath: thrusterHumAsset,
      volume: _currentThrusterVolume,
      pitch: _currentThrusterPitch,
    );
  }

  /// Triggers a laser discharge SFX burst.
  void playLaserDischarge({double volume = 1.0}) {
    _dispatchCue(
      cue: 'laser_discharge',
      assetPath: laserDischargeAsset,
      volume: volume.clamp(0.0, 1.0),
      pitch: 1.0,
    );
  }

  /// Triggers the FTL blind jump boom SFX.
  void playFtlJumpBoom({double volume = 1.0}) {
    _dispatchCue(
      cue: 'ftl_jump_boom',
      assetPath: ftlJumpBoomAsset,
      volume: volume.clamp(0.0, 1.0),
      pitch: 1.0,
    );
  }

  /// Triggers the drone hacking lock-on SFX.
  void playHackingLock({double volume = 1.0}) {
    _dispatchCue(
      cue: 'hacking_lock',
      assetPath: hackingLockAsset,
      volume: volume.clamp(0.0, 1.0),
      pitch: 1.0,
    );
  }

  /// Triggers the sector-wide Star Dart ambush alarm SFX.
  void playStarDartAlarm({double volume = 1.0}) {
    _dispatchCue(
      cue: 'star_dart_alarm',
      assetPath: starDartAlarmAsset,
      volume: volume.clamp(0.0, 1.0),
      pitch: 1.0,
    );
  }

  void _dispatchCue({
    required String cue,
    required String assetPath,
    required double volume,
    required double pitch,
  }) {
    if (_disposed || _isMuted) return;

    _playedCues.add(
      DartUpAudioCueEvent(
        cue: cue,
        assetPath: assetPath,
        volume: volume,
        pitch: pitch,
        timestamp: DateTime.now().toUtc(),
      ),
    );
    if (_playedCues.length > 200) {
      _playedCues.removeAt(0);
    }

    final handler = onPlayCue;
    if (handler == null) return;

    try {
      final result = handler(cue, volume: volume, pitch: pitch);
      if (result is Future<void>) {
        unawaited(result.catchError((Object _) {}));
      }
    } catch (_) {
      // Never crash headless tests or browsers enforcing autoplay policies.
    }
  }

  void dispose() {
    _disposed = true;
    _playedCues.clear();
  }
}

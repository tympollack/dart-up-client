// =============================================================================
// cockpit_hud_overlay.dart
//
// Sleek SunShade dark/cyan tactical cockpit HUD overlay for Dart Up!.
// Displays Hull/Shield integrity, Subwarp vs. FTL Blind Jump selector with
// nav-computer accuracy readout, Deploy ECM Decoy action, optional trace
// scanner pulse indicator, active DartUpChaseAlert banner, spectator cheers,
// and an accessible >= 44x44px audio mute button.
// =============================================================================

import 'package:flutter/material.dart';
import 'package:sd_client/services/dartup_audio_controller.dart';
import 'package:sd_client/services/hub_api_service.dart';
import 'package:sd_client/simulation/boss/star_dart_state_machine.dart';
import 'package:sd_client/simulation/warp/tracking_spectrum.dart';

/// Tactical cockpit HUD overlay rendered above the Flame [GameWidget].
class CockpitHudOverlay extends StatefulWidget {
  const CockpitHudOverlay({
    super.key,
    required this.hullFraction,
    required this.shieldFraction,
    required this.selectedDriveType,
    required this.navAccuracy,
    required this.ecmChargeFraction,
    required this.audioController,
    this.onDriveTypeChanged,
    this.onDeployEcmDecoy,
    this.activeTraceResult,
    this.chaseAlert,
    this.spectatorCheers = const [],
  });

  static const Color surfaceColor = Color(0xFF0C0A09);
  static const Color cyanAccent = Color(0xFF00E5FF);
  static const Color alertAccent = Color(0xFFF97316);

  final double hullFraction;
  final double shieldFraction;
  final WarpDriveType selectedDriveType;
  final double navAccuracy;
  final double ecmChargeFraction;
  final DartUpAudioController audioController;
  final ValueChanged<WarpDriveType>? onDriveTypeChanged;
  final VoidCallback? onDeployEcmDecoy;
  final TrackingResult? activeTraceResult;
  final DartUpChaseAlert? chaseAlert;
  final List<SpectatorCheerEvent> spectatorCheers;

  @override
  State<CockpitHudOverlay> createState() => _CockpitHudOverlayState();
}

class _CockpitHudOverlayState extends State<CockpitHudOverlay> {
  void _handleToggleMute() {
    setState(() {
      widget.audioController.toggleMute();
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool disableAnimations = MediaQuery.disableAnimationsOf(context);
    final double hull = widget.hullFraction.clamp(0.0, 1.0);
    final double shield = widget.shieldFraction.clamp(0.0, 1.0);
    final double ecm = widget.ecmChargeFraction.clamp(0.0, 1.0);
    final int accuracyPct = (widget.navAccuracy.clamp(0.0, 1.0) * 100).round();
    final bool isMuted = widget.audioController.isMuted;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top bar: Chase alert banner, trace scanner indicator & mute button
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.chaseAlert != null)
                        _buildChaseAlertBanner(
                          widget.chaseAlert!,
                          disableAnimations: disableAnimations,
                        ),
                      if (widget.activeTraceResult != null)
                        Padding(
                          padding: EdgeInsets.only(
                            top: widget.chaseAlert != null ? 8.0 : 0.0,
                          ),
                          child: _buildTraceScannerBadge(
                            widget.activeTraceResult!,
                            disableAnimations: disableAnimations,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8.0),
                _buildMuteButton(isMuted),
              ],
            ),

            // Bottom tactical panel
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.spectatorCheers.isNotEmpty)
                  _buildSpectatorCheersTicker(widget.spectatorCheers),
                Container(
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: CockpitHudOverlay.surfaceColor.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(10.0),
                    border: Border.all(
                      color: CockpitHudOverlay.cyanAccent.withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16.0,
                    runSpacing: 12.0,
                    children: [
                      // Hull & Shield Gauges
                      SizedBox(
                        width: 210.0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildIntegrityBar(
                              label: 'HULL',
                              fraction: hull,
                              color: hull < 0.25
                                  ? CockpitHudOverlay.alertAccent
                                  : const Color(0xFF4FFFB0),
                              disableAnimations: disableAnimations,
                            ),
                            const SizedBox(height: 6.0),
                            _buildIntegrityBar(
                              label: 'SHIELD',
                              fraction: shield,
                              color: CockpitHudOverlay.cyanAccent,
                              disableAnimations: disableAnimations,
                            ),
                          ],
                        ),
                      ),

                      // Dual-Drive Selector + Nav-Computer Accuracy
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8.0,
                            children: [
                              _buildDriveButton(
                                key: const Key('hud_drive_subwarp'),
                                label: 'Subwarp',
                                selected:
                                    widget.selectedDriveType == WarpDriveType.subwarp,
                                onTap: () => widget.onDriveTypeChanged
                                    ?.call(WarpDriveType.subwarp),
                              ),
                              _buildDriveButton(
                                key: const Key('hud_drive_ftl'),
                                label: 'FTL Blind Jump',
                                selected:
                                    widget.selectedDriveType == WarpDriveType.ftl,
                                onTap: () => widget.onDriveTypeChanged
                                    ?.call(WarpDriveType.ftl),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4.0),
                          Text(
                            'NAV ACCURACY: $accuracyPct%',
                            key: const Key('hud_nav_accuracy'),
                            style: const TextStyle(
                              color: CockpitHudOverlay.cyanAccent,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),

                      // Deploy ECM Decoy Button
                      ElevatedButton.icon(
                        key: const Key('hud_deploy_ecm_button'),
                        onPressed: ecm > 0.0 ? widget.onDeployEcmDecoy : null,
                        icon: const Icon(Icons.radar, size: 18.0),
                        label: Text(
                          'Deploy ECM Decoy (${(ecm * 100).round()}%)',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CockpitHudOverlay.cyanAccent
                              .withValues(alpha: 0.18),
                          foregroundColor: CockpitHudOverlay.cyanAccent,
                          side: const BorderSide(
                            color: CockpitHudOverlay.cyanAccent,
                          ),
                          minimumSize: const Size(44.0, 44.0),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMuteButton(bool isMuted) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 44.0, minHeight: 44.0),
      child: Material(
        color: CockpitHudOverlay.surfaceColor.withValues(alpha: 0.88),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.0),
          side: BorderSide(
            color: isMuted
                ? CockpitHudOverlay.alertAccent
                : CockpitHudOverlay.cyanAccent.withValues(alpha: 0.6),
          ),
        ),
        child: IconButton(
          key: const Key('hud_audio_mute_button'),
          tooltip: isMuted ? 'Unmute audio' : 'Mute audio',
          onPressed: _handleToggleMute,
          icon: Icon(
            isMuted ? Icons.volume_off : Icons.volume_up,
            color: isMuted
                ? CockpitHudOverlay.alertAccent
                : CockpitHudOverlay.cyanAccent,
          ),
        ),
      ),
    );
  }

  Widget _buildIntegrityBar({
    required String label,
    required double fraction,
    required Color color,
    required bool disableAnimations,
  }) {
    final int pct = (fraction * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11.0,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              '$pct%',
              style: TextStyle(
                color: color,
                fontSize: 11.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3.0),
        ClipRRect(
          borderRadius: BorderRadius.circular(3.0),
          child: disableAnimations
              ? LinearProgressIndicator(
                  value: fraction,
                  minHeight: 7.0,
                  backgroundColor: Colors.white12,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: fraction, end: fraction),
                  duration: const Duration(milliseconds: 180),
                  builder: (_, val, _) => LinearProgressIndicator(
                    value: val,
                    minHeight: 7.0,
                    backgroundColor: Colors.white12,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDriveButton({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      key: key,
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: selected
            ? CockpitHudOverlay.cyanAccent.withValues(alpha: 0.22)
            : Colors.transparent,
        foregroundColor: selected ? Colors.white : Colors.white70,
        side: BorderSide(
          color: selected ? CockpitHudOverlay.cyanAccent : Colors.white24,
          width: selected ? 1.5 : 1.0,
        ),
        minimumSize: const Size(44.0, 40.0),
      ),
      child: Text(label),
    );
  }

  Widget _buildChaseAlertBanner(
    DartUpChaseAlert alert, {
    required bool disableAnimations,
  }) {
    final Widget banner = Container(
      key: const Key('hud_chase_alert_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: CockpitHudOverlay.alertAccent.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: CockpitHudOverlay.alertAccent,
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: CockpitHudOverlay.alertAccent,
            size: 18.0,
          ),
          const SizedBox(width: 8.0),
          Flexible(
            child: Text(
              'DART UP! ${alert.message}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return disableAnimations ? banner : AnimatedOpacity(opacity: 1.0, duration: const Duration(milliseconds: 150), child: banner);
  }

  Widget _buildTraceScannerBadge(
    TrackingResult result, {
    required bool disableAnimations,
  }) {
    final String label = switch (result.outcome) {
      TrackingOutcome.pinpoint =>
        'TRACE LOCK (${(result.signalStrength * 100).round()}%)',
      TrackingOutcome.zone =>
        'TRACE ZONE (${(result.signalStrength * 100).round()}%)',
      TrackingOutcome.blind => 'TRACE LOST',
    };
    return Container(
      key: const Key('hud_trace_scanner_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: CockpitHudOverlay.surfaceColor.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(
          color: CockpitHudOverlay.cyanAccent.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: result.outcome == TrackingOutcome.blind
              ? Colors.white54
              : CockpitHudOverlay.cyanAccent,
          fontSize: 11.0,
          fontWeight: FontWeight.w600,
          letterSpacing: disableAnimations ? 0.5 : 0.7,
        ),
      ),
    );
  }

  Widget _buildSpectatorCheersTicker(List<SpectatorCheerEvent> cheers) {
    final recent = cheers.length > 3 ? cheers.sublist(cheers.length - 3) : cheers;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Wrap(
        key: const Key('hud_spectator_cheers'),
        spacing: 8.0,
        runSpacing: 4.0,
        children: [
          for (final cheer in recent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
              decoration: BoxDecoration(
                color: CockpitHudOverlay.surfaceColor.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(12.0),
                border: Border.all(
                  color: CockpitHudOverlay.cyanAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                '${cheer.spectatorHandle}: ${cheer.message}',
                style: const TextStyle(color: Colors.white70, fontSize: 11.0),
              ),
            ),
        ],
      ),
    );
  }
}

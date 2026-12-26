import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;

import '../../../focus/card_focus_scope.dart';
import '../../../focus/focusable_wrapper.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/media_source_info.dart';
import '../../../theme/media_colors.dart';
import '../../app_icon.dart';

class SkipMarkerButton extends StatelessWidget {
  final MediaMarker marker;
  final Duration playerDuration;
  final bool hasNextEpisode;
  final bool isAutoSkipActive;
  final bool shouldShowAutoSkip;
  final int autoSkipDelay;
  final double autoSkipProgress;
  final FocusNode focusNode;
  final VoidCallback onActivate;
  final VoidCallback onFocusDown;

  const SkipMarkerButton({
    super.key,
    required this.marker,
    required this.playerDuration,
    required this.hasNextEpisode,
    required this.isAutoSkipActive,
    required this.shouldShowAutoSkip,
    required this.autoSkipDelay,
    required this.autoSkipProgress,
    required this.focusNode,
    required this.onActivate,
    required this.onFocusDown,
  });

  @override
  Widget build(BuildContext context) {
    final isCredits = marker.isCredits;
    final creditsAtEnd =
        isCredits && playerDuration > Duration.zero && (playerDuration - marker.endTime).inMilliseconds <= 1000;
    final showNextEpisode = creditsAtEnd && hasNextEpisode;
    String baseButtonText;
    if (showNextEpisode) {
      baseButtonText = t.videoControls.nextEpisode;
    } else if (isCredits) {
      baseButtonText = t.videoControls.skipCredits;
    } else {
      baseButtonText = t.videoControls.skipIntro;
    }

    final remainingSeconds = isAutoSkipActive && shouldShowAutoSkip
        ? (autoSkipDelay - (autoSkipProgress * autoSkipDelay)).ceil().clamp(0, autoSkipDelay)
        : 0;

    final showAutoSkipCountdown = isAutoSkipActive && shouldShowAutoSkip;
    final buttonText = showAutoSkipCountdown && remainingSeconds > 0
        ? '$baseButtonText ($remainingSeconds)'
        : baseButtonText;
    final buttonIcon = showNextEpisode ? Icons.skip_next : Icons.fast_forward;

    const radius = BorderRadius.all(Radius.circular(12));
    return FocusableWrapper(
      focusNode: focusNode,
      onSelect: _activate,
      borderRadius: 12,
      delegateFocusBorder: true,
      autoScroll: false,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowDown) {
          onFocusDown();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Builder(
        builder: (context) {
          final focused = CardFocusScope.maybeOf(context) ?? false;
          final ink = focused ? Colors.black : Colors.white;
          return Material(
            color: focused ? MediaColors.gold : MediaColors.red,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            elevation: 4,
            child: InkWell(
              onTap: _activate,
              borderRadius: radius,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                    child: Row(
                      mainAxisSize: .min,
                      children: [
                        Flexible(
                          child: Text(
                            buttonText,
                            style: TextStyle(
                              color: ink,
                              fontSize: 16,
                              fontWeight: .w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppIcon(buttonIcon, fill: 1, color: ink, size: 20),
                      ],
                    ),
                  ),
                  if (showAutoSkipCountdown)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: autoSkipProgress.clamp(0, 1),
                          color: focused ? Colors.black : MediaColors.gold,
                          backgroundColor: Colors.black26,
                          minHeight: 3,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _activate() => onActivate();
}

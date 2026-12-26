import 'package:material_ui/material_ui.dart';

import '../../../focus/card_focus_scope.dart';
import '../../../focus/focus_theme.dart';
import '../../../theme/media_colors.dart';

/// Focus chrome for a round player control sitting on video.
///
/// Over video, the focused icon inverts onto an opaque gold disc, so the
/// selection remains visible against bright frames. Engaged toggles retain
/// their own accent, and unavailable icons retain their reduced opacity.
///
/// Reads the [CardFocusScope] installed by
/// `FocusableWrapper(delegateFocusBorder: true)`: a decoration-only wrapper
/// cannot recolour the icon, so the control builds its icon through [builder]
/// with the colour to use. Pointer and touch show only the idle fill.
class PlayerFocusDisc extends StatelessWidget {
  const PlayerFocusDisc({
    super.key,
    required this.iconColor,
    this.isActive = false,
    this.idleFill = Colors.transparent,
    this.borderRadius,
    required this.builder,
  });

  /// Idle icon colour. Its alpha is preserved when focused so a dimmed
  /// (unavailable) control stays visibly dimmed on the disc.
  final Color iconColor;

  /// Background of the primary transport action before focus reaches it.
  final Color idleFill;

  /// Whether the control represents an engaged state (accent-colored icon when idle).
  final bool isActive;

  /// Rounds a rectangular fill instead of the default disc, for a labelled
  /// control that is wider than it is tall.
  final BorderRadius? borderRadius;

  final Widget Function(BuildContext context, Color iconColor) builder;

  static const Color _fill = MediaColors.gold;

  @override
  Widget build(BuildContext context) {
    final showFocus = CardFocusScope.maybeOf(context) ?? false;
    return AnimatedContainer(
      duration: FocusTheme.getAnimationDuration(context),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        shape: borderRadius == null ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: borderRadius,
        color: showFocus ? (isActive ? Theme.of(context).colorScheme.primary : _fill) : idleFill,
        boxShadow: showFocus ? const [playerFocusShadow] : const [],
      ),
      child: builder(context, showFocus ? Colors.black.withValues(alpha: iconColor.a) : iconColor),
    );
  }
}

/// Drop shadow that separates focused player chrome from a bright frame.
const BoxShadow playerFocusShadow = BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 4));

/// Radius of the knob a focused timeline shows in place of its handle.
const double playerFocusKnobRadius = 9;

/// Paints the focused-timeline knob: a gold disc with the same shadow as
/// [PlayerFocusDisc], shared by the VOD slider thumb and the live-TV painter.
void paintPlayerFocusKnob(Canvas canvas, Offset center) {
  canvas.drawCircle(
    center + playerFocusShadow.offset / 2,
    playerFocusKnobRadius,
    Paint()
      ..color = playerFocusShadow.color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, playerFocusShadow.blurSigma),
  );
  canvas.drawCircle(center, playerFocusKnobRadius, Paint()..color = MediaColors.gold);
  canvas.drawCircle(center, 3.5, Paint()..color = MediaColors.track);
}

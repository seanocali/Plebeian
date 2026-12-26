import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/app_icon.dart';

import '../focus/focusable_chip_mixin.dart';
import '../focus/input_mode_tracker.dart';
import '../theme/media_colors.dart';

/// A standard Material chip that a remote or keyboard can focus and drive:
/// an [ActionChip], or a [ChoiceChip] when [selected] is set.
///
/// Selection is a subtle tint. Remote focus uses a solid, high-contrast fill.
class FocusableFilterChip extends StatefulWidget {
  /// Leading icon. Unused by a choice chip, which shows a checkmark there.
  final IconData? icon;
  final String label;

  /// An optional numeric value next to the label. Kept separate so the
  /// label can ellipsize without hiding the number.
  final int? count;

  /// Highlights a configured action (e.g. a filter) without making it a toggle.
  final bool active;
  final VoidCallback onPressed;

  /// Non-null for one of a set of choices, saying whether it is the current one.
  final bool? selected;

  /// Optional external focus node for programmatic focus control.
  final FocusNode? focusNode;

  /// Called when the user presses DOWN from this chip.
  final VoidCallback? onNavigateDown;

  /// Called when the user presses UP from this chip.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses LEFT from this chip.
  final VoidCallback? onNavigateLeft;

  /// Called when the user presses RIGHT from this chip.
  final VoidCallback? onNavigateRight;

  /// Called when the user presses BACK from this chip.
  final VoidCallback? onBack;

  const FocusableFilterChip({
    super.key,
    this.icon,
    this.count,
    this.active = false,
    required this.label,
    required this.onPressed,
    this.selected,
    this.focusNode,
    this.onNavigateDown,
    this.onNavigateUp,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onBack,
  });

  @override
  State<FocusableFilterChip> createState() => _FocusableFilterChipState();
}

class _FocusableFilterChipState extends State<FocusableFilterChip> with FocusableChipStateMixin<FocusableFilterChip> {
  @override
  FocusNode? get widgetFocusNode => widget.focusNode;

  @override
  String get debugLabel => 'filter_chip_${widget.label}';

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    return handleChipKeyEvent(
      node,
      event,
      ChipKeyCallbacks(
        onSelect: widget.onPressed,
        onNavigateDown: widget.onNavigateDown,
        onNavigateUp: widget.onNavigateUp,
        onNavigateLeft: widget.onNavigateLeft,
        onNavigateRight: widget.onNavigateRight,
        onBack: widget.onBack,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Only show focus effects during keyboard/d-pad navigation
    final showFocus = isFocused && InputModeTracker.isKeyboardMode(context);

    final accent = MediaColors.focus(context);
    final selected = widget.selected;
    final active = widget.active || selected == true;
    final onAccent = theme.brightness == Brightness.dark ? Colors.black : Colors.white;
    final resting = active ? accent : theme.colorScheme.onSurface;
    final foreground = showFocus ? onAccent : resting;
    final tint = active ? accent.withValues(alpha: 0.12) : null;
    final fill = showFocus ? accent : tint;
    final background = fill == null ? null : WidgetStatePropertyAll<Color?>(fill);
    final outline = showFocus || active ? BorderSide(color: accent) : null;
    final iconColor = active || showFocus ? foreground : null;
    final label = Row(
      mainAxisSize: .min,
      children: [
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: .ellipsis,
            style: TextStyle(color: foreground, fontWeight: active ? .w700 : .w500),
          ),
        ),
        if (widget.count case final count?) ...[
          const SizedBox(width: 7),
          Text(
            '$count',
            style: TextStyle(
              color: foreground.withValues(alpha: active || showFocus ? 1 : 0.72),
              fontSize: 12,
              fontWeight: .w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    final icon = widget.icon;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKeyEvent,
      child: selected != null
          ? ChoiceChip(
              focusNode: focusNode,
              label: label,
              selected: selected,
              onSelected: (_) => widget.onPressed(),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              color: background,
              side: outline,
              checkmarkColor: iconColor,
            )
          : ActionChip(
              focusNode: focusNode,
              avatar: icon == null ? null : AppIcon(icon, fill: 1, color: iconColor),
              label: label,
              onPressed: widget.onPressed,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              color: background,
              side: outline,
            ),
    );
  }
}

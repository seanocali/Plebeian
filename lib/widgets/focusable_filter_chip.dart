import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/app_icon.dart';

import '../focus/focusable_chip_mixin.dart';
import '../focus/input_mode_tracker.dart';

/// A standard Material chip that a remote or keyboard can focus and drive:
/// an [ActionChip], or a [ChoiceChip] when [selected] is set.
///
/// While focused by a remote or keyboard it fills with the primary color.
class FocusableFilterChip extends StatefulWidget {
  /// Leading icon. Unused by a choice chip, which shows a checkmark there.
  final IconData? icon;
  final String label;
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
    final colorScheme = Theme.of(context).colorScheme;
    // Only show focus effects during keyboard/d-pad navigation
    final showFocus = isFocused && InputModeTracker.isKeyboardMode(context);

    // Null leaves the chip's own default in place.
    final focusFill = showFocus ? WidgetStatePropertyAll<Color?>(colorScheme.primary) : null;
    final focusSide = showFocus ? BorderSide(color: colorScheme.primary) : null;
    final focusForeground = showFocus ? colorScheme.onPrimary : null;
    final label = Text(widget.label, style: TextStyle(color: focusForeground));
    final selected = widget.selected;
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
              color: focusFill,
              side: focusSide,
              checkmarkColor: focusForeground,
            )
          : ActionChip(
              focusNode: focusNode,
              avatar: icon == null ? null : AppIcon(icon, fill: 1, color: focusForeground),
              label: label,
              onPressed: widget.onPressed,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              color: focusFill,
              side: focusSide,
            ),
    );
  }
}

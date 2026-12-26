import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/app_icon.dart';
import '../../../theme/media_colors.dart';

/// A circular semi-transparent button used in the mobile video controls.
///
class CircularControlButton extends StatelessWidget {
  final bool primary;
  final String semanticLabel;
  final IconData icon;
  final double iconSize;
  final VoidCallback? onPressed;

  const CircularControlButton({
    super.key,
    required this.semanticLabel,
    this.primary = false,
    required this.icon,
    required this.iconSize,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    return Container(
      decoration: BoxDecoration(
        color: primary ? MediaColors.red : MediaColors.track,
        shape: BoxShape.circle,
        border: Border.all(color: isEnabled ? Colors.white24 : Colors.transparent),
      ),
      child: Semantics(
        label: semanticLabel,
        button: true,
        enabled: isEnabled,
        onTap: onPressed,
        excludeSemantics: true,
        child: IconButton(
          icon: AppIcon(
            icon,
            fill: 1,
            color: isEnabled ? Colors.white : Colors.white.withValues(alpha: 0.3),
            size: iconSize,
          ),
          iconSize: iconSize,
          onPressed: onPressed,
        ),
      ),
    );
  }
}

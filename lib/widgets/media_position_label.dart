import 'package:material_ui/material_ui.dart';

import '../theme/media_colors.dart';

/// A one-based position in the current row or playback queue.
class MediaPositionLabel extends StatelessWidget {
  const MediaPositionLabel({super.key, required this.index, required this.count, this.scale = 1});

  final int index;
  final int count;
  final double scale;

  /// The same value is exposed on the TV rail’s accessible selection node.
  static String format(int index, int count) => '${index + 1} / $count';

  @override
  Widget build(BuildContext context) {
    if (count < 2 || index < 0 || index >= count) return const SizedBox.shrink();
    final accent = MediaColors.focus(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7 * scale)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 9 * scale, vertical: 4 * scale),
        child: Text(
          format(index, count),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          style: TextStyle(
            color: accent,
            fontWeight: .w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.1,
            fontSize: 14 * scale,
          ),
        ),
      ),
    );
  }
}

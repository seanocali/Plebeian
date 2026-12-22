import 'package:flutter/widgets.dart';

import 'media_card.dart';
import '../theme/mono_tokens.dart';

/// Placeholder that mirrors the poster + title + subtitle layout of a real
/// media card. Rendered in a sparse grid while items for that slot are in
/// flight. Not focusable — dpad navigation skips over these.
class SkeletonMediaCard extends StatelessWidget {
  const SkeletonMediaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final posterRadius = BorderRadius.circular(trendyRadius(context, 8));
    return Padding(
      padding: const .all(8),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: posterRadius,
              child: SkeletonLoader(borderRadius: posterRadius, child: const SizedBox.expand()),
            ),
          ),
          const SizedBox(height: 4),
          const SkeletonLoader(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            child: SizedBox(height: 13, width: double.infinity),
          ),
          const SizedBox(height: 3),
          const FractionallySizedBox(
            alignment: .centerLeft,
            widthFactor: 0.6,
            child: SkeletonLoader(borderRadius: BorderRadius.all(Radius.circular(4)), child: SizedBox(height: 11)),
          ),
        ],
      ),
    );
  }
}

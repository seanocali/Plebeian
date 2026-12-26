import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../../media/media_source_info.dart';
import '../../../mpv/models.dart';
import '../../../theme/media_colors.dart';

/// Paint all three layers together so played and buffered ranges respect
/// the same chapter gaps, including while dragging over an earlier chapter.
class BufferRangePainter extends CustomPainter {
  final List<BufferRange> ranges;
  final Duration duration;
  final List<MediaChapter> chapters;

  final double playedFraction;
  final double trackHeight;

  BufferRangePainter({
    required this.ranges,
    required this.duration,
    this.chapters = const [],
    this.playedFraction = 0,
    this.trackHeight = 5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ms = duration.inMilliseconds;
    final top = (size.height - trackHeight) / 2;
    final radius = Radius.circular(trackHeight / 2);
    final paint = Paint();

    void bar(double left, double right, Color color) {
      if (right <= left) return;
      final rect = Rect.fromLTRB(left, top, right, top + trackHeight);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), paint..color = color);
    }

    final boundaries = <int>[0];
    for (final chapter in chapters) {
      final start = chapter.startTimeOffset ?? 0;
      if (start > boundaries.last && start < ms) boundaries.add(start);
    }
    boundaries.add(ms);
    final playhead = playedFraction.clamp(0.0, 1.0) * size.width;
    for (var i = 1; i < boundaries.length; i++) {
      // Cap each inset to retain a visible sliver for very short chapters.
      final start = ms > 0 ? boundaries[i - 1] / ms * size.width : 0.0;
      final end = ms > 0 ? boundaries[i] / ms * size.width : size.width;
      final inset = ((end - start) / 4).clamp(0.0, 2.5);
      final left = i == 1 ? start : start + inset;
      final right = i == boundaries.length - 1 ? end : end - inset;
      bar(left, right, Colors.white24);
      if (ms <= 0) continue;
      for (final range in ranges) {
        final from = (range.start.inMilliseconds / ms * size.width).clamp(left, right);
        final to = (range.end.inMilliseconds / ms * size.width).clamp(left, right);
        bar(from, to, Colors.white38);
      }
      bar(left, playhead.clamp(left, right), MediaColors.gold);
    }
  }

  @override
  bool shouldRepaint(BufferRangePainter oldDelegate) {
    return oldDelegate.playedFraction != playedFraction ||
        oldDelegate.trackHeight != trackHeight ||
        oldDelegate.duration != duration ||
        !listEquals(oldDelegate.ranges, ranges) ||
        !_chapterSplitsEqual(oldDelegate.chapters, chapters);
  }

  static bool _chapterSplitsEqual(List<MediaChapter> previous, List<MediaChapter> current) {
    if (identical(previous, current)) return true;
    if (previous.length != current.length) return false;
    for (var i = 0; i < previous.length; i++) {
      if (previous[i].startTimeOffset != current[i].startTimeOffset) return false;
    }
    return true;
  }
}

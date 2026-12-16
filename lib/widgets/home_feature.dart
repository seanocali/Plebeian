import 'package:material_ui/material_ui.dart';

import '../media/media_item.dart';
import '../media/media_item_types.dart';
import '../media/media_server_client.dart';
import '../utils/formatters.dart';
import '../utils/content_utils.dart';
import 'cycling_media_backdrop.dart';
import 'fitting_title_text.dart';
import 'optimized_media_image.dart' show ClearLogoImage;

/// Artwork and information for the focused desktop Home card.
class HomeFeature extends StatelessWidget {
  const HomeFeature({
    super.key,
    required this.item,
    required this.client,
    required this.hideSpoilers,
    double? leadingInset,
  }) : _leadingInset = leadingInset;

  final MediaItem? item;
  final MediaServerClient? client;
  final bool hideSpoilers;
  final double? _leadingInset;
  double get leadingInset => _leadingInset ?? 0.0;

  @override
  Widget build(BuildContext context) {
    final media = item;
    if (media == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, constraints) => _buildBanner(context, media, constraints.maxWidth));
  }

  Widget _buildBanner(BuildContext context, MediaItem media, double width) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final safeTop = MediaQuery.paddingOf(context).top;
    final height = (size.height * 0.54).clamp(250.0, 670.0).toDouble() + safeTop;
    final contentTop = (size.height * 0.15).clamp(68.0, 156.0).toDouble() + safeTop;
    final background = theme.scaffoldBackgroundColor;
    final textScrim = theme.brightness == Brightness.dark ? background : const Color(0xFF13151B);
    final aspect = width / height;
    final hideSummary = hideSpoilers && media.shouldHideSpoiler;
    final subtitle = media.displaySubtitle;
    final contentWidth = ((width - leadingInset) * 0.52).clamp(220.0, 760.0).toDouble();
    final titleStyle = theme.textTheme.displaySmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold);
    final logoPath = media.clearLogoPath;
    final episodeLabel = media.isEpisode ? formatSeasonEpisodeLabel(media.parentIndex, media.index) : null;
    final releaseDate = media.originallyAvailableAt;
    final metadata = [
      ?episodeLabel,
      if (media.isEpisode && releaseDate != null)
        formatAbbreviatedDate(releaseDate)
      else if (media.year != null)
        media.year.toString(),
      if (media.durationMs != null) formatDurationTextual(media.durationMs!),
      if (media.contentRating != null) formatContentRating(media.contentRating!),
    ].join('  ·  ');
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          CyclingMediaBackdrop(
            mediaKey: media.globalKey,
            imagePaths: media.heroRotationPaths(containerAspectRatio: aspect),
            fallbackImagePaths: [
              ...media.heroArtCandidates(containerAspectRatio: aspect),
              ?media.thumbPath,
            ],
            client: client,
            width: width,
            height: height,
            alignment: const Alignment(1, -0.25),
            fallbackColor: background,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  textScrim.withValues(alpha: 0.96),
                  textScrim.withValues(alpha: 0.73),
                  textScrim.withValues(alpha: 0),
                ],
                stops: const [0, 0.43, 0.83],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [background.withValues(alpha: 0), background],
                stops: const [0.70, 1],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20 + leadingInset, contentTop, 20, 16),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentWidth),
                child: DefaultTextStyle(
                  style: theme.textTheme.bodyLarge!.copyWith(color: Colors.white),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (logoPath != null && logoPath.isNotEmpty)
                        Semantics(
                          label: media.displayTitle,
                          excludeSemantics: true,
                          child: ClearLogoImage(
                            client: client,
                            logoPath: logoPath,
                            width: contentWidth,
                            height: (height * 0.32).clamp(60.0, 150.0).toDouble(),
                            fallbackWidth: contentWidth,
                            fallbackBuilder: (_) => FittingTitleText(media.displayTitle, style: titleStyle),
                          ),
                        )
                      else
                        Text(media.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: titleStyle),
                      if (subtitle != null && subtitle.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                        ),
                      ],
                      if (metadata.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          metadata,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
                        ),
                      ],
                      if (!hideSummary && media.summary != null && media.summary!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Flexible(
                          child: Text(media.summary!, maxLines: width < 600 ? 2 : 3, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

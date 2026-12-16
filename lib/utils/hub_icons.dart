import 'package:material_ui/material_ui.dart' as mui;
import 'package:flutter/widgets.dart';

import '../media/media_hub.dart';

/// Leading icon for a hub row, shared by every surface that renders hubs from
/// the same backend rows (Discover and a library's Recommended tab).
///
/// Continue Watching is matched on the hub key first so synthesized rows and
/// section-specific `*.inprogress.*` hubs are covered, then on title for
/// backends whose resume row is only recognizable by name (Plex "On Deck").
/// Everything else is keyword-matched on the title; the first match wins, so
/// the more specific keywords are checked before the broader ones.
IconData hubIconFor(MediaHub hub) {
  final title = hub.title.toLowerCase();

  if (hub.isContinueWatchingHub || title.contains('continue watching') || title.contains('on deck')) {
    return mui.Icons.play_circle;
  }
  for (final (keywords, icon) in _titleKeywordIcons) {
    if (keywords.any(title.contains)) return icon;
  }
  return _defaultHubIcon;
}

const _defaultHubIcon = mui.Icons.auto_awesome;

/// Title keywords in match order — see [hubIconFor].
const _titleKeywordIcons = <(List<String>, IconData)>[
  // Trending/Popular
  (['trending'], mui.Icons.trending_up),
  (['popular', 'imdb'], mui.Icons.whatshot),
  // Seasonal/Time-based
  (['seasonal'], mui.Icons.calendar_month),
  (['newly', 'new release'], mui.Icons.new_releases),
  (['recently released', 'recent'], mui.Icons.schedule),
  // Top/Rated
  (['top rated', 'highest rated'], mui.Icons.star),
  (['top '], mui.Icons.military_tech),
  // Genre-specific
  (['thriller'], mui.Icons.warning_amber),
  (['comedy', 'comedier'], mui.Icons.mood),
  (['action'], mui.Icons.flash_on),
  (['drama'], mui.Icons.theater_comedy),
  (['fantasy'], mui.Icons.auto_fix_high),
  (['science', 'sci-fi'], mui.Icons.rocket_launch),
  (['horror', 'skräck'], mui.Icons.nights_stay),
  (['romance', 'romantic'], mui.Icons.favorite_border),
  (['adventure', 'äventyr'], mui.Icons.explore),
  // Watchlist/Playlists
  (['playlist', 'watchlist'], mui.Icons.playlist_play),
  (['unwatched', 'unplayed'], mui.Icons.visibility_off),
  (['watched', 'played'], mui.Icons.visibility),
  // Network/Studio
  (['network', 'more from'], mui.Icons.tv),
  // Actor/Director
  (['actor', 'director'], mui.Icons.person),
  // Decades (80s, 90s, etc.)
  (['80', '90', '00'], mui.Icons.history),
  // Rediscover/Start Watching
  (['rediscover', 'start watching'], mui.Icons.play_arrow),
  // Broad library-hub keywords, last so the specific rows above keep their icons.
  (['rated'], mui.Icons.star),
  (['recommended'], mui.Icons.thumb_up),
  (['genre'], mui.Icons.category),
];

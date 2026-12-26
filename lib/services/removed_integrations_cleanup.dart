import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'base_shared_preferences_service.dart';

/// Removes what the dropped Trakt, MyAnimeList, AniList, Simkl, MDBList and
/// Seerr integrations left behind on existing installs: their sessions (OAuth
/// tokens and Seerr cookies in plaintext preferences), queued tracker writes,
/// per-tracker settings, and the anime-id mapping download.
///
/// Idempotent and cheap once the keys are gone, so it runs on every launch.
Future<void> cleanUpRemovedIntegrations() async {
  final prefs = await BaseSharedPreferencesService.sharedCache();
  for (final key in prefs.keys.where(isRemovedIntegrationPrefKey).toList()) {
    await prefs.remove(key);
  }

  final dir = await getApplicationSupportDirectory();
  for (final name in const ['anime-mappings.bin.gz', 'anime-list-mini.json', 'anime-list.xml']) {
    final file = File(p.join(dir.path, name));
    if (await file.exists()) await file.delete();
  }
}

const _trackers = 'mal|anilist|simkl|trakt|mdblist';

/// Unscoped keys, optionally behind the `user_{scope}_` profile prefix.
final RegExp _removedKey = RegExp(
  '^(?:user_.+_)?(?:'
  '(?:$_trackers|seerr)_session'
  '|tracker_write_queue'
  '|trakt_sync_queue'
  ')\$',
);

/// Global keys: per-tracker settings and the anime mapping cache stamps.
final RegExp _removedGlobalKey = RegExp(
  '^(?:'
  'enable_(?:$_trackers)_scrobble'
  '|enable_trakt_watched_sync'
  '|tracker_library_filter_(?:mode|ids)_(?:$_trackers)'
  '|anime_mappings_(?:etag|last_check)'
  '|fribb_anime_list_(?:etag|last_check)'
  '|anime_lists_(?:etag|last_check)'
  ')\$',
);

bool isRemovedIntegrationPrefKey(String key) => _removedKey.hasMatch(key) || _removedGlobalKey.hasMatch(key);

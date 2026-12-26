import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/services/removed_integrations_cleanup.dart';

void main() {
  test('matches the removed integrations\' keys, scoped and global', () {
    for (final key in [
      'trakt_session',
      'user_alice_mal_session',
      'user_a_b_seerr_session',
      'user_alice_tracker_write_queue',
      'trakt_sync_queue',
      'enable_simkl_scrobble',
      'enable_trakt_watched_sync',
      'tracker_library_filter_mode_anilist',
      'tracker_library_filter_ids_mdblist',
      'anime_mappings_etag',
      'fribb_anime_list_last_check',
    ]) {
      expect(isRemovedIntegrationPrefKey(key), isTrue, reason: key);
    }
  });

  test('leaves unrelated keys alone', () {
    for (final key in [
      'credential_vault_key_v1',
      'plex_token',
      'enable_discord_rpc',
      'enable_hdr',
      'catalog_active_source',
      'user_alice_catalog_active_source',
      'normal_session',
      'user_alice_library_order',
    ]) {
      expect(isRemovedIntegrationPrefKey(key), isFalse, reason: key);
    }
  });
}

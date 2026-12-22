import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/media/media_hub.dart';
import 'package:plebeian/services/settings_service.dart';

MediaHub _hub({required String id, String? identifier}) {
  return MediaHub(id: id, identifier: identifier, title: 'Hub', type: 'mixed', items: const []);
}

void main() {
  group('MediaHub continue watching semantics', () {
    test('recognizes Plex in-progress hubs as continue watching rows', () {
      final hub = _hub(id: '/hubs/sections/1', identifier: 'movie.inprogress.1');

      expect(hub.isContinueWatchingHub, isTrue);
      expect(hub.usesContinueWatchingAction, isTrue);
    });

    test('recognizes Jellyfin continue hubs as continue watching rows', () {
      final hub = _hub(id: 'library.lib-99.continue');
      final homeHub = _hub(id: 'home.continue');

      expect(hub.isContinueWatchingHub, isTrue);
      expect(hub.usesContinueWatchingAction, isTrue);
      expect(homeHub.isContinueWatchingHub, isTrue);
      expect(homeHub.usesContinueWatchingAction, isTrue);
    });

    test('recognizes synthetic home continue watching hub', () {
      final hub = _hub(id: 'continue_watching', identifier: '_continue_watching_');

      expect(hub.isContinueWatchingHub, isTrue);
      expect(hub.usesContinueWatchingAction, isTrue);
    });

    test('uses continue watching action for next up without removal semantics', () {
      final hub = _hub(id: 'library.lib-99.nextup');
      final homeHub = _hub(id: 'home.nextup');

      expect(hub.isContinueWatchingHub, isFalse);
      expect(hub.usesContinueWatchingAction, isTrue);
      expect(homeHub.isContinueWatchingHub, isFalse);
      expect(homeHub.usesContinueWatchingAction, isTrue);
    });

    test('uses continue watching action for Plex on deck without removal semantics', () {
      final hub = _hub(id: '/hubs/sections/1', identifier: 'tv.ondeck.1');

      expect(hub.isContinueWatchingHub, isFalse);
      expect(hub.usesContinueWatchingAction, isTrue);
    });

    test('does not match unrelated hubs or library ids containing semantic words', () {
      final recent = _hub(id: 'library.lib-99.recent');
      final libraryNamedNextUp = _hub(id: 'library.nextup.recent');

      expect(recent.isContinueWatchingHub, isFalse);
      expect(recent.usesContinueWatchingAction, isFalse);
      expect(libraryNamedNextUp.isContinueWatchingHub, isFalse);
      expect(libraryNamedNextUp.usesContinueWatchingAction, isFalse);
    });

    test('Continue Watching rows always use series posters', () {
      for (final id in ['continue_watching', 'home.continue', 'tv.inprogress.2']) {
        for (final setting in EpisodePosterMode.values) {
          expect(_hub(id: id).episodePosterMode(setting), EpisodePosterMode.seriesPoster, reason: '$id $setting');
        }
      }
    });

    test('Recently Added rows use posters in place of episode thumbnails', () {
      final recent = _hub(id: 'home.television.recent');
      expect(recent.episodePosterMode(EpisodePosterMode.episodeThumbnail), EpisodePosterMode.seriesPoster);
      expect(recent.episodePosterMode(EpisodePosterMode.seasonPoster), EpisodePosterMode.seasonPoster);
      expect(
        _hub(id: 'tv.ondeck.1').episodePosterMode(EpisodePosterMode.episodeThumbnail),
        EpisodePosterMode.episodeThumbnail,
      );
    });

    test('recognizes Recently Added rows from every backend', () {
      for (final key in [
        'home.television.recent',
        'home.movies.recent',
        'tv.recentlyadded.2',
        '/hubs/home/recentlyAdded?type=2&sectionID=2',
        'music.recent',
        'library.lib-1.recent',
        'library.lib-1.latestalbums',
      ]) {
        expect(_hub(id: key).isRecentlyAddedHub, isTrue, reason: key);
      }
      for (final key in [
        'custom.collection.1.500',
        '/library/collections/500/children',
        'movie.recentlyreleased.1',
        'tv.recentlyviewed.2',
        'library.lib-1.recentlyplayed',
        'home.continue',
      ]) {
        expect(_hub(id: key).isRecentlyAddedHub, isFalse, reason: key);
      }
    });
  });
}

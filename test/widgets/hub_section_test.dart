import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/focus/input_mode_tracker.dart';
import 'package:plebeian/focus/locked_hub_controller.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/media/media_backend.dart';
import 'package:plebeian/media/media_hub.dart';
import 'package:plebeian/media/media_item.dart';
import 'package:plebeian/media/media_kind.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/utils/platform_detector.dart';
import 'package:plebeian/widgets/media_card.dart';
import 'package:plebeian/widgets/optimized_media_image.dart';
import 'package:plebeian/widgets/hub_section.dart';
import 'package:plebeian/utils/layout_constants.dart';
import 'package:plebeian/widgets/media_grid_delegate.dart';
import 'package:plebeian/widgets/tv_browse_rail.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
  });

  testWidgets('custom item callbacks own pointer actions', (tester) async {
    final item = testMediaItem(
      id: 'pointer_item',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Pointer Movie',
    );
    MediaItem? tappedItem;
    MediaItem? longPressedItem;

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(
          hub: _hubWith(item),
          focusMemory: HubFocusMemory(),
          icon: Icons.live_tv,
          onItemTap: (value) => tappedItem = value,
          onItemLongPress: (value) => longPressedItem = value,
        ),
      ),
    );

    await tester.tap(find.text('Pointer Movie'));
    expect(tappedItem, same(item));

    await tester.longPress(find.text('Pointer Movie'));
    expect(longPressedItem, same(item));
  });

  testWidgets('custom item callbacks own D-pad actions', (tester) async {
    final item = testMediaItem(
      id: 'dpad_item',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'D-pad Movie',
    );
    final hubKey = GlobalKey<HubSectionState>();
    MediaItem? tappedItem;
    MediaItem? longPressedItem;

    await tester.pumpWidget(
      InputModeTracker(
        child: _TestApp(
          child: HubSection(
            key: hubKey,
            hub: _hubWith(item),
            focusMemory: HubFocusMemory(),
            icon: Icons.live_tv,
            onItemTap: (value) => tappedItem = value,
            onItemLongPress: (value) => longPressedItem = value,
          ),
        ),
      ),
    );

    hubKey.currentState!.requestFocusAt(0);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(tappedItem, same(item));

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(longPressedItem, same(item));
  });

  testWidgets('programmatic hub focus scrolls the page only in keyboard mode', (tester) async {
    // Regression: switching to the Explore tab hands focus to the first hub;
    // in touch mode that must not scroll the page (it hid the app bar and
    // search field). Keyboard/D-pad focus keeps scrolling the hub into view.
    final item = testMediaItem(
      id: 'scroll_item',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Scroll Movie',
    );
    final hubKey = GlobalKey<HubSectionState>();
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: designTheme(Brightness.dark),
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scrollController,
              child: Column(
                children: [
                  const SizedBox(height: 900),
                  HubSection(key: hubKey, hub: _hubWith(item), focusMemory: HubFocusMemory(), icon: Icons.live_tv),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    hubKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(scrollController.offset, 0, reason: 'touch-mode programmatic focus must not scroll the page');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(InputModeTracker.currentMode, InputMode.keyboard, reason: 'arrow key must enter keyboard mode');
    hubKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(scrollController.offset, greaterThan(0), reason: 'keyboard-mode focus scrolls the hub into view');
  });

  testWidgets('grid poster override uses dense 2:3 TV geometry', (tester) async {
    TvDetectionService.debugSetAppleTVOverride(true);
    final item = testMediaItem(
      id: 'poster_episode',
      backend: MediaBackend.plex,
      kind: MediaKind.episode,
      title: 'Poster Episode',
      parentIndex: 1,
      index: 2,
      thumbPath: '/episode-thumb.jpg',
      grandparentThumbPath: '/series-poster.jpg',
    );

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(
          hub: _hubWith(item),
          focusMemory: HubFocusMemory(),
          icon: Icons.live_tv,
          cardSizing: HubCardSizing.grid,
          episodePosterModeOverride: EpisodePosterMode.seriesPoster,
        ),
      ),
    );

    final mediaCard = tester.widget<MediaCard>(find.byType(MediaCard));
    expect(mediaCard.episodePosterModeOverride, EpisodePosterMode.seriesPoster);

    final poster = find.descendant(of: find.byType(MediaCard), matching: find.byType(ClipRRect)).first;
    final posterSize = tester.getSize(poster);
    expect(posterSize.height / posterSize.width, closeTo(1.5, 0.001));

    final outerPadding = tester.widget<Padding>(
      find.descendant(of: find.byType(HubSection), matching: find.byType(Padding)).first,
    );
    expect(outerPadding.padding.resolve(TextDirection.ltr).bottom, 0);
  });

  testWidgets('clip-only hub keeps 16:9 cards in a poster episode mode', (tester) async {
    // Clips (home videos) are wide in every mode; only episode/mixed hubs
    // should fold the poster preference back to 2:3 (#2036).
    final item = testMediaItem(
      id: 'home_video',
      backend: MediaBackend.plex,
      kind: MediaKind.clip,
      title: 'Home Video',
      thumbPath: '/video-frame.jpg',
    );

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(
          hub: _hubWith(item),
          focusMemory: HubFocusMemory(),
          icon: Icons.movie,
          episodePosterModeOverride: EpisodePosterMode.seriesPoster,
        ),
      ),
    );

    final poster = find.descendant(of: find.byType(MediaCard), matching: find.byType(ClipRRect)).first;
    final posterSize = tester.getSize(poster);
    expect(posterSize.width / posterSize.height, closeTo(16 / 9, 0.001));
  });

  testWidgets('wide hub row cards match the episode grid cell at equal width', (tester) async {
    // One widening scheme (#2039 plan item 3): the row adopts the grid's
    // packed wide cell (1.8x extent before the ceil), never poster cell x 1.5.
    // At 480dp / density 3 the schemes diverge: 240dp vs the old 180dp.
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final item = testMediaItem(
      id: 'clip_wide',
      backend: MediaBackend.plex,
      kind: MediaKind.clip,
      title: 'Home Video',
      thumbPath: '/video-frame.jpg',
    );

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: _hubWith(item), focusMemory: HubFocusMemory(), icon: Icons.movie),
      ),
    );

    final geometry = MediaGridGeometry.resolve(
      context: tester.element(find.byType(HubSection)),
      crossAxisExtent: 480,
      density: LibraryDensity.defaultValue,
      useWideAspectRatio: true,
    );
    final mediaCard = tester.widget<MediaCard>(find.byType(MediaCard));
    expect(mediaCard.width, geometry.itemWidth);
    expect(mediaCard.width, 240);
  });

  test('wide rows fall back to series art when an episode still is missing', () {
    final episode = testMediaItem(
      kind: MediaKind.episode,
      grandparentArtPath: '/series-wide.jpg',
      grandparentThumbPath: '/series.jpg',
    );
    expect(episode.posterThumb(mode: EpisodePosterMode.episodeThumbnail, mixedHubContext: true), '/series-wide.jpg');
    expect(episode.posterThumb(mode: EpisodePosterMode.seriesPoster), '/series.jpg');
  });

  testWidgets('movie rows switch artwork and dimensions independently of episode style', (tester) async {
    await SettingsService.instance.write(SettingsService.episodePosterMode, EpisodePosterMode.episodeThumbnail);
    final movie = testMediaItem(title: 'Film', thumbPath: '/poster.jpg', artPath: '/backdrop.jpg');
    final hub = MediaHub(id: 'continue_watching', title: 'Continue Watching', type: 'movie', items: [movie], size: 1);
    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: hub, focusMemory: HubFocusMemory()),
      ),
    );

    String? imagePath() => tester
        .widget<OptimizedMediaImage>(
          find.descendant(of: find.byType(MediaCard), matching: find.byType(OptimizedMediaImage)).first,
        )
        .imagePath;
    final artwork = find.descendant(of: find.byType(MediaCard), matching: find.byType(ClipRRect)).first;
    expect(tester.getSize(artwork).aspectRatio, closeTo(2 / 3, 0.001));
    expect(imagePath(), '/poster.jpg');

    await SettingsService.instance.write(SettingsService.episodePosterMode, EpisodePosterMode.seriesPoster);
    await SettingsService.instance.write(SettingsService.movieThumbnails, true);
    await tester.pumpAndSettle();
    expect(tester.getSize(artwork).aspectRatio, closeTo(16 / 9, 0.001));
    expect(imagePath(), '/backdrop.jpg');
    expect(movie.posterThumbFallback(movieThumbnails: true), '/poster.jpg');
    await SettingsService.instance.write(SettingsService.movieThumbnails, false);
    await tester.pumpAndSettle();
    expect(tester.getSize(artwork).aspectRatio, closeTo(2 / 3, 0.001));
    expect(imagePath(), '/poster.jpg');
  });

  testWidgets('Continue Watching and On Deck follow the episode style live', (tester) async {
    final episode = testMediaItem(
      id: 'episode',
      backend: MediaBackend.plex,
      kind: MediaKind.episode,
      title: 'Episode',
      thumbPath: '/still.jpg',
      parentThumbPath: '/season.jpg',
      grandparentThumbPath: '/poster.jpg',
    );
    Future<MediaCard> cardIn(String hubId) async {
      await tester.pumpWidget(
        _TestApp(
          child: HubSection(
            key: ValueKey(hubId),
            hub: MediaHub(id: hubId, title: 'Row', type: 'episode', items: [episode], size: 1),
            focusMemory: HubFocusMemory(),
          ),
        ),
      );
      return tester.widget<MediaCard>(find.byType(MediaCard));
    }

    final resume = await cardIn('continue_watching');
    expect(resume.episodePosterModeOverride, EpisodePosterMode.seriesPoster);
    expect(resume.mixedHubContext, isFalse);
    await SettingsService.instance.write(SettingsService.episodePosterMode, EpisodePosterMode.seasonPoster);
    await tester.pumpAndSettle();
    final seasonCard = tester.widget<MediaCard>(find.byType(MediaCard));
    expect(episode.posterThumb(mode: seasonCard.episodePosterModeOverride!), '/season.jpg');
    await SettingsService.instance.write(SettingsService.episodePosterMode, EpisodePosterMode.episodeThumbnail);
    await tester.pumpAndSettle();
    final wideCard = tester.widget<MediaCard>(find.byType(MediaCard));
    expect(wideCard.episodePosterModeOverride, EpisodePosterMode.episodeThumbnail);
    expect(wideCard.width, greaterThan(resume.width!));
    expect(episode.posterThumb(mode: wideCard.episodePosterModeOverride!), '/still.jpg');
    final recent = await cardIn('home.television.recent');
    expect(recent.episodePosterModeOverride, EpisodePosterMode.seriesPoster);
    final other = await cardIn('tv.ondeck.1');
    expect(other.episodePosterModeOverride, EpisodePosterMode.episodeThumbnail);
    expect(recent.width, lessThan(other.width!));
  });

  testWidgets('hub row cards follow the grid-spacing setting and re-lay out live', (tester) async {
    // #2226: the home rows honour the same setting as the library grid. A
    // row is one row of the grid: its card is the grid's packed cell, and
    // neighbours sit the grid gutter apart — except Tight, where the row
    // keeps its historical 4px (2px per side) so nothing moves on update.
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final items = [
      for (var i = 0; i < 3; i++)
        testMediaItem(id: 'movie_$i', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Movie $i'),
    ];
    final hub = MediaHub(id: 'movies', title: 'Movies', type: 'movie', items: items, size: items.length);

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: hub, focusMemory: HubFocusMemory(), icon: Icons.movie),
      ),
    );

    double cardPitch() {
      final cards = find.byType(MediaCard);
      return tester.getTopLeft(cards.at(1)).dx - tester.getTopLeft(cards.at(0)).dx;
    }

    for (final spacing in GridSpacing.values) {
      await SettingsService.instance.write(SettingsService.gridSpacing, spacing);
      await tester.pump();

      final geometry = MediaGridGeometry.resolve(
        context: tester.element(find.byType(HubSection)),
        crossAxisExtent: 480,
        density: LibraryDensity.defaultValue,
      );
      final card = tester.widget<MediaCard>(find.byType(MediaCard).first);
      expect(card.width, geometry.itemWidth, reason: '$spacing: row card must be the grid cell');

      final expectedGap = spacing == GridSpacing.tight ? 4.0 : spacing.gridGap;
      expect(cardPitch(), closeTo(card.width! + expectedGap, 0.01), reason: '$spacing: card pitch');
    }
  });

  testWidgets('TV shelf wide cards use the rail wide formula, not a tall-card multiplier', (tester) async {
    TvDetectionService.debugSetAppleTVOverride(true);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final item = testMediaItem(
      id: 'clip_wide_tv',
      backend: MediaBackend.plex,
      kind: MediaKind.clip,
      title: 'Home Video',
      thumbPath: '/video-frame.jpg',
    );

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: _hubWith(item), focusMemory: HubFocusMemory(), icon: Icons.movie),
      ),
    );

    double expectedFor(GridSpacing spacing) => TvBrowseRailLayout.cardWidthFor(
      availableWidth: 960,
      density: LibraryDensity.defaultValue,
      useWideLayout: true,
      scale: TvLayoutConstants.scaleForSize(const Size(960, 540)),
      horizontalPadding: TvLayoutConstants.shelfHorizontalInset * 2,
      itemGap: spacing.gridGap,
    );
    // TV defaults to normal spacing, so the gutter is there from first launch.
    expect(tester.widget<MediaCard>(find.byType(MediaCard)).width, expectedFor(GridSpacing.normal));

    // The shelf fits its cards around the grid-spacing gutter too (#2226).
    await SettingsService.instance.write(SettingsService.gridSpacing, GridSpacing.spacious);
    await tester.pump();
    expect(expectedFor(GridSpacing.spacious), lessThan(expectedFor(GridSpacing.normal)));
    expect(tester.widget<MediaCard>(find.byType(MediaCard)).width, expectedFor(GridSpacing.spacious));
  });

  testWidgets('shows a provider result count in the existing hub header only when supplied', (tester) async {
    final item = testMediaItem(
      id: 'counted_item',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Counted Movie',
    );
    final hub = MediaHub(id: 'counted_hub', title: 'Popular', type: 'mixed', items: [item], size: 237, more: true);

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: hub, focusMemory: HubFocusMemory(), icon: Icons.movie),
      ),
    );
    expect(find.text(t.explore.totalResults(n: 237)), findsNothing);

    await tester.pumpWidget(
      _TestApp(
        child: HubSection(hub: hub, focusMemory: HubFocusMemory(), icon: Icons.movie, totalResults: 237),
      ),
    );
    expect(find.text(t.explore.totalResults(n: 237)), findsOneWidget);
  });

  testWidgets('restores within one owner but resets for a fresh owner', (tester) async {
    final items = [
      for (var index = 0; index < 3; index++)
        testMediaItem(id: 'item_$index', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Item $index'),
    ];
    MediaHub hub(String id) => MediaHub(id: id, title: id, type: 'movie', items: items, size: items.length);

    final ownerA = HubFocusMemory();
    final ownerB = HubFocusMemory();
    String? focusedItemId;

    Future<void> mount({
      required HubFocusMemory owner,
      required String hubId,
      required GlobalKey<HubSectionState> key,
    }) async {
      await tester.pumpWidget(
        _TestApp(
          child: HubSection(
            key: key,
            hub: hub(hubId),
            focusMemory: owner,
            icon: Icons.movie,
            onFocusedItemChanged: (item) => focusedItemId = item.id,
          ),
        ),
      );
    }

    final firstMountKey = GlobalKey<HubSectionState>();
    await mount(owner: ownerA, hubId: 'detail_episodes', key: firstMountKey);
    firstMountKey.currentState!.requestFocusAt(2);
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_2');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final remountKey = GlobalKey<HubSectionState>();
    await mount(owner: ownerA, hubId: 'detail_episodes', key: remountKey);
    remountKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_2');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final secondHubKey = GlobalKey<HubSectionState>();
    await mount(owner: ownerA, hubId: 'detail_extras', key: secondHubKey);
    secondHubKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_2');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final freshOwnerKey = GlobalKey<HubSectionState>();
    await mount(owner: ownerB, hubId: 'detail_episodes', key: freshOwnerKey);
    freshOwnerKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_0');
  });

  testWidgets('visual focus follows the played item when the hub reorders', (tester) async {
    final items = [
      for (var index = 0; index < 3; index++)
        testMediaItem(id: 'item_$index', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Item $index'),
    ];
    MediaHub hub(List<MediaItem> hubItems) => MediaHub(
      id: 'continue_watching',
      title: 'Continue Watching',
      type: 'mixed',
      items: hubItems,
      size: hubItems.length,
    );

    final memory = HubFocusMemory();
    final hubKey = GlobalKey<HubSectionState>();
    String? focusedItemId;

    Future<void> mount(List<MediaItem> hubItems) async {
      await tester.pumpWidget(
        InputModeTracker(
          child: _TestApp(
            child: HubSection(
              key: hubKey,
              hub: hub(hubItems),
              focusMemory: memory,
              icon: Icons.play_circle,
              isInContinueWatching: true,
              onFocusedItemChanged: (item) => focusedItemId = item.id,
            ),
          ),
        ),
      );
    }

    await mount(items);
    hubKey.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_1');

    // Playback progress moved the played item to the front (#1987).
    await mount([items[1], items[0], items[2]]);
    await tester.pumpAndSettle();

    // Live focus followed to index 0: moving right lands on the neighbor in
    // the new order, not two past the stale position.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_0');

    // The remembered position follows a reorder too: memory now points at
    // item_0 (index 1), which the next reorder moves back to index 0.
    await mount([items[0], items[1], items[2]]);
    await tester.pumpAndSettle();
    hubKey.currentState!.requestFocusFromMemory();
    await tester.pumpAndSettle();
    expect(focusedItemId, 'item_0');
  });

  testWidgets('visual focus reaches the next episode when it lands a refresh after the finished one left', (
    tester,
  ) async {
    final movieA = testMediaItem(id: 'movie_a', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Movie A');
    final movieC = testMediaItem(id: 'movie_c', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Movie C');
    final episode1 = testMediaItem(
      id: 'episode_1',
      backend: MediaBackend.plex,
      kind: MediaKind.episode,
      grandparentId: 'show_1',
      title: 'S01E01',
    );
    final episode2 = testMediaItem(
      id: 'episode_2',
      backend: MediaBackend.plex,
      kind: MediaKind.episode,
      grandparentId: 'show_1',
      title: 'S01E02',
    );
    final memory = HubFocusMemory();
    final hubKey = GlobalKey<HubSectionState>();
    String? focusedItemId;

    Future<void> mount(List<MediaItem> hubItems) async {
      await tester.pumpWidget(
        InputModeTracker(
          child: _TestApp(
            child: HubSection(
              key: hubKey,
              hub: MediaHub(
                id: 'continue_watching',
                title: 'Continue Watching',
                type: 'mixed',
                items: hubItems,
                size: hubItems.length,
              ),
              focusMemory: memory,
              icon: Icons.play_circle,
              isInContinueWatching: true,
              onFocusedItemChanged: (item) => focusedItemId = item.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await mount([movieA, episode1, movieC]);
    hubKey.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();
    expect(focusedItemId, episode1.id);

    // Continue Watching evicts the finished episode at once; only the later
    // refetch brings the next one in at the front (#2814).
    await mount([movieA, movieC]);
    await mount([episode2, movieA, movieC]);

    expect(focusedItemId, episode2.id);
  });
}

MediaHub _hubWith(MediaItem item) {
  return MediaHub(id: 'live_tv_hub', title: 'Live TV', type: 'mixed', items: [item], size: 1, serverId: item.serverId);
}

class _TestApp extends StatelessWidget {
  final Widget child;

  const _TestApp({required this.child});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: designTheme(Brightness.dark),
      home: Scaffold(body: ListView(children: [child])),
    );
  }
}

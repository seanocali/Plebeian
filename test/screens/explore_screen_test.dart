import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/media/media_kind.dart';
import 'package:plebeian/models/catalog/catalog_item.dart';
import 'package:plebeian/models/catalog/catalog_metadata.dart';
import 'package:plebeian/providers/catalog_sources_provider.dart';
import 'package:plebeian/providers/explore_provider.dart';
import 'package:plebeian/screens/explore_screen.dart';
import 'package:plebeian/services/catalog/catalog_source.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/utils/platform_detector.dart';
import 'package:plebeian/widgets/search_input_field.dart';
import 'package:plebeian/widgets/fitting_title_text.dart';
import 'package:plebeian/widgets/optimized_media_image.dart' show ClearLogoImage;
import 'package:plebeian/widgets/tv_spotlight_background.dart';
import 'package:provider/provider.dart';

import '../test_helpers/prefs.dart';

class _FakeCatalogSource implements CatalogSource, CatalogHubSource {
  _FakeCatalogSource(
    this.id,
    this.displayName,
    this.itemId, {
    this.providerHubTitle,
    this.providerHubStyle,
    this.rowItem,
    this.rowTotalResults,
  });

  @override
  final CatalogSourceId id;

  @override
  final String displayName;

  final int? itemId;
  final String? providerHubTitle;
  final CatalogHubStyle? providerHubStyle;
  final CatalogItem? rowItem;
  final int? rowTotalResults;
  final WatchlistChangeNotifier _watchlistChanges = WatchlistChangeNotifier();

  /// Search bookkeeping: [searchTitles] overrides the single default hit so a
  /// suite can assert the empty-result state.
  final searchQueries = <String>[];
  List<String>? searchTitles;
  bool searchFails = false;

  @override
  List<CatalogRowId> get supportedRows => const [CatalogRowId.popularMovies];

  @override
  bool get supportsWatchlist => false;

  @override
  Listenable get watchlistChanges => _watchlistChanges;

  @override
  Future<CatalogPage> fetchRow(CatalogRowId row, {int page = 1, int limit = 25}) async {
    final item =
        rowItem ??
        (itemId == null
            ? null
            : CatalogItem(
                source: id,
                kind: MediaKind.movie,
                title: '$displayName Movie',
                ids: CatalogItemIds(tmdb: itemId),
              ));
    return CatalogPage(
      items: [?item],
      hasMore: rowTotalResults != null && rowTotalResults! > 1,
      totalResults: rowTotalResults,
    );
  }

  @override
  Future<List<CatalogItem>> search(String query, {int limit = 30}) async {
    searchQueries.add(query);
    if (searchFails) throw Exception('search boom');
    return [
      for (final title in searchTitles ?? ['$displayName search: $query'])
        CatalogItem(
          source: id,
          kind: MediaKind.movie,
          title: title,
          ids: CatalogItemIds(slug: title),
        ),
    ];
  }

  @override
  Future<List<CatalogHub>> fetchHubs({int limit = 25}) async {
    final title = providerHubTitle;
    if (title == null) return const [];
    return [
      CatalogHub(
        id: 'plex-recommendation',
        title: title,
        style: providerHubStyle,
        page: CatalogPage(
          items: [
            CatalogItem(
              source: id,
              kind: MediaKind.show,
              title: 'Plex Recommendation',
              ids: const CatalogItemIds(plex: 'plex-recommendation'),
            ),
          ],
        ),
      ),
    ];
  }

  @override
  Future<CatalogPage> fetchHub(String id, {int page = 1, int limit = 25}) async => const CatalogPage(items: []);

  @override
  void dispose() => _watchlistChanges.dispose();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCatalogSourcesProvider extends CatalogSourcesProvider {
  _FakeCatalogSourcesProvider(this.sources);

  final List<CatalogSource> sources;
  CatalogSourceId? _activeId;

  @override
  List<CatalogSource> get connectedSources => sources;

  @override
  CatalogSource? get activeSource {
    for (final source in sources) {
      if (source.id == _activeId) return source;
    }
    return sources.isEmpty ? null : sources.first;
  }

  @override
  Future<void> setActiveSource(CatalogSourceId? id, {void Function()? checkCurrent}) async {
    checkCurrent?.call();
    if (_activeId == id) return;
    _activeId = id;
    notifyListeners();
  }
}

Future<_FakeCatalogSourcesProvider> _pumpExplore(
  WidgetTester tester, {
  int? traktItemId = 1,
  int? malItemId = 2,
  bool? tv,
  CatalogItem? traktItem,
  int? traktTotalResults,
  CatalogHubStyle? plexHubStyle,
  bool plexOnly = false,
}) async {
  if (tv != null) TvDetectionService.debugSetAppleTVOverride(tv);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final trakt = _FakeCatalogSource(
    CatalogSourceId.plex,
    'Trakt',
    traktItemId,
    rowItem: traktItem,
    rowTotalResults: traktTotalResults,
  );
  final mal = _FakeCatalogSource(CatalogSourceId.plex, 'MyAnimeList', malItemId);
  final anilist = _FakeCatalogSource(CatalogSourceId.plex, 'AniList', 3);
  final simkl = _FakeCatalogSource(CatalogSourceId.plex, 'Simkl', 4);
  final mdblist = _FakeCatalogSource(CatalogSourceId.plex, 'MDBList', 5);
  final plex = _FakeCatalogSource(
    CatalogSourceId.plex,
    'Plex',
    6,
    providerHubTitle: 'Trending on Plex',
    providerHubStyle: plexHubStyle,
  );
  final seerr = _FakeCatalogSource(CatalogSourceId.plex, 'Seerr', 7);
  final sources = _FakeCatalogSourcesProvider(plexOnly ? [plex] : [trakt, mal, anilist, simkl, mdblist, plex, seerr]);
  final explore = ExploreProvider(sources);
  addTearDown(explore.dispose);
  addTearDown(sources.dispose);
  addTearDown(trakt.dispose);
  addTearDown(mal.dispose);
  addTearDown(anilist.dispose);
  addTearDown(simkl.dispose);
  addTearDown(mdblist.dispose);
  addTearDown(plex.dispose);
  addTearDown(seerr.dispose);

  await tester.pumpWidget(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<CatalogSourcesProvider>.value(value: sources),
          ChangeNotifierProvider<ExploreProvider>.value(value: explore),
        ],
        child: MaterialApp(theme: designTheme(Brightness.dark), home: const ExploreScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sources;
}

_FakeCatalogSource _fakeSource(_FakeCatalogSourcesProvider sources, CatalogSourceId id) =>
    sources.sources.firstWhere((source) => source.id == id) as _FakeCatalogSource;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    // The spotlight countdown formats dates; `main.dart` does this at startup.
    await initializeDateFormatting('en');
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TvDetectionService.debugSetAppleTVOverride(true);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
  });

  testWidgets('a null-style Plex provider hub keeps the existing Explore shelf', (tester) async {
    final sources = await _pumpExplore(tester, plexOnly: true);

    await sources.setActiveSource(CatalogSourceId.plex);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Trending on Plex'), findsOneWidget);
    expect(find.text('Plex Recommendation'), findsAtLeast(1));
  });

  testWidgets('an explicit shelf-style Plex hub keeps the existing Explore shelf', (tester) async {
    final sources = await _pumpExplore(tester, plexHubStyle: CatalogHubStyle.shelf, plexOnly: true);

    await sources.setActiveSource(CatalogSourceId.plex);
    await tester.pumpAndSettle();

    expect(find.text('Trending on Plex'), findsOneWidget);
    expect(find.text('Plex Recommendation'), findsAtLeast(1));
  });

  testWidgets('an availability-platforms hub is not rendered as a title shelf', (tester) async {
    final sources = await _pumpExplore(
      tester,
      tv: false,
      plexHubStyle: CatalogHubStyle.availabilityPlatforms,
      plexOnly: true,
    );

    await sources.setActiveSource(CatalogSourceId.plex);
    await tester.pumpAndSettle();

    expect(find.text('Plex Movie'), findsAtLeast(1));
    expect(find.text('Trending on Plex'), findsNothing);
    expect(find.text('Plex Recommendation'), findsNothing);
  });

  testWidgets('a provider total result count reaches the existing shelf header', (tester) async {
    await _pumpExplore(tester, tv: false, traktTotalResults: 87);

    expect(find.text(t.explore.totalResults(n: 87)), findsOneWidget);
  });

  group('TV catalog spotlight', () {
    testWidgets('prefers logo and banner art, applies the accent tint, and shows the next episode', (tester) async {
      final item = CatalogItem(
        source: CatalogSourceId.plex,
        kind: MediaKind.show,
        title: 'Logo Series',
        ids: const CatalogItemIds(tmdb: 101),
        logoUrl: 'https://images.example/logo.png',
        bannerUrl: 'https://images.example/banner.jpg',
        backdropUrl: 'https://images.example/default.jpg',
        backdropVariants: const {1920: 'https://images.example/backdrop-1920.jpg'},
        accentColor: '#336699',
        nextEpisode: CatalogNextEpisode(episode: 8, airsAt: DateTime.now().add(const Duration(days: 2))),
      );

      await _pumpExplore(tester, traktItem: item);

      final spotlightFinder = find.byType(TvSpotlightBackground);
      final spotlight = tester.widget<TvSpotlightBackground>(spotlightFinder);
      expect(spotlight.item?.clearLogoPath, 'https://images.example/logo.png');
      expect(spotlight.item?.artPath, 'https://images.example/banner.jpg');
      expect(find.descendant(of: spotlightFinder, matching: find.byType(ClearLogoImage)), findsOneWidget);
      // Scoped to the spotlight: the shelf card underneath renders its own
      // countdown badge from the same item, so an unscoped finder matches two.
      expect(
        find.descendant(
          of: spotlightFinder,
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && (widget.data?.startsWith('Ep 8 in ') ?? false),
          ),
        ),
        findsOneWidget,
      );

      final baseColor = designTheme(Brightness.dark).scaffoldBackgroundColor;
      final expectedTint = Color.alphaBlend(const Color(0xff336699).withValues(alpha: 0.18), baseColor);
      expect(Theme.of(tester.element(spotlightFinder)).scaffoldBackgroundColor, expectedTint);
    });

    testWidgets('falls back to the plain text title when a catalog logo is absent', (tester) async {
      final item = CatalogItem(
        source: CatalogSourceId.plex,
        kind: MediaKind.movie,
        title: 'Plain Title',
        ids: const CatalogItemIds(tmdb: 102),
        backdropUrl: 'https://images.example/backdrop.jpg',
      );

      await _pumpExplore(tester, traktItem: item);

      final spotlightFinder = find.byType(TvSpotlightBackground);
      final spotlight = tester.widget<TvSpotlightBackground>(spotlightFinder);
      expect(spotlight.item?.clearLogoPath, isNull);
      expect(find.descendant(of: spotlightFinder, matching: find.byType(FittingTitleText)), findsOneWidget);
      expect(find.descendant(of: spotlightFinder, matching: find.text('Plain Title')), findsOneWidget);
    });

    testWidgets('selects backdrop variants from logical width and device pixel ratio', (tester) async {
      final item = CatalogItem(
        source: CatalogSourceId.plex,
        kind: MediaKind.movie,
        title: 'Variant Movie',
        ids: const CatalogItemIds(tmdb: 103),
        backdropUrl: 'https://images.example/default.jpg',
        backdropVariants: const {
          900: 'https://images.example/backdrop-900.jpg',
          1500: 'https://images.example/backdrop-1500.jpg',
          2500: 'https://images.example/backdrop-2500.jpg',
        },
      );

      await _pumpExplore(tester, traktItem: item);
      String? selectedBackdrop() =>
          tester.widget<TvSpotlightBackground>(find.byType(TvSpotlightBackground)).item?.artPath;

      tester.view.physicalSize = const Size(800, 720);
      await tester.pump();
      expect(selectedBackdrop(), 'https://images.example/backdrop-900.jpg');

      tester.view.physicalSize = const Size(1200, 720);
      await tester.pump();
      expect(selectedBackdrop(), 'https://images.example/backdrop-1500.jpg');

      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(2400, 1440);
      await tester.pump();
      expect(selectedBackdrop(), 'https://images.example/backdrop-2500.jpg');
    });
  });

  group('inline search', () {
    testWidgets('results replace the shelves while the query is live and the shelves return on clear', (tester) async {
      final sources = await _pumpExplore(tester, tv: false);
      final trakt = _fakeSource(sources, CatalogSourceId.plex);

      expect(find.text(t.explore.searchHint(source: 'Trakt')), findsOneWidget);
      // The pushed search route is TV-only now; the inline field replaces it.
      expect(find.byTooltip(t.common.search), findsNothing);
      expect(find.text(t.explore.rows.popularMovies), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'incep');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(trakt.searchQueries, ['incep']);
      expect(find.text(t.explore.rows.popularMovies), findsNothing);
      expect(find.text('Trakt search: incep'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      expect(find.text('Trakt search: incep'), findsNothing);
      expect(find.text(t.explore.rows.popularMovies), findsOneWidget);
    });

    testWidgets('a query with no hits keeps the shelves hidden behind the empty state', (tester) async {
      final sources = await _pumpExplore(tester, tv: false);
      _fakeSource(sources, CatalogSourceId.plex).searchTitles = const [];

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.text(t.explore.searchEmpty(query: 'zzz')), findsOneWidget);
      expect(find.text(t.explore.rows.popularMovies), findsNothing);
    });

    testWidgets('a failed search shows the failure state and recovers on the next query', (tester) async {
      final sources = await _pumpExplore(tester, tv: false);
      final trakt = _fakeSource(sources, CatalogSourceId.plex)..searchFails = true;

      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text(t.explore.searchFailed), findsOneWidget);

      trakt.searchFails = false;
      await tester.enterText(find.byType(TextField), 'abcd');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.text(t.explore.searchFailed), findsNothing);
      expect(find.text('Trakt search: abcd'), findsOneWidget);
    });

    testWidgets('the field sits between the app bar and the first shelf at phone width', (tester) async {
      await _pumpExplore(tester, tv: false);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      final title = tester.getRect(find.text('Trakt'));
      final field = tester.getRect(find.byType(SearchInputField));
      final shelf = tester.getRect(find.text(t.explore.rows.popularMovies));

      expect(field.top, greaterThan(title.bottom));
      expect(field.bottom, lessThan(shelf.top));
      expect(field.width, lessThanOrEqualTo(390));
    });
  });
}

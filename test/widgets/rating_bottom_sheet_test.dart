import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/media/ids.dart';
import 'package:plebeian/media/media_backend.dart';
import 'package:plebeian/media/media_item.dart';
import 'package:plebeian/media/media_kind.dart';
import 'package:plebeian/media/media_server_client.dart';
import 'package:plebeian/media/server_capabilities.dart';
import 'package:plebeian/utils/platform_detector.dart';
import 'package:plebeian/widgets/overlay_sheet.dart';
import 'package:plebeian/widgets/rating_bottom_sheet.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';
import '../test_helpers/theme.dart';

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('a server with numeric ratings shows its star row', (tester) async {
    await _pumpRatingSheet(tester, serverClient: _StubServerClient(ServerCapabilities.plex));

    expect(find.text(t.rateSheet.server), findsOneWidget);
    expect(find.text(t.rateSheet.favorite), findsNothing);
    expect(find.text('Plex - Living Room'), findsOneWidget);
  });

  testWidgets('a favorites-only server shows the favorite toggle', (tester) async {
    await _pumpRatingSheet(tester, serverClient: _StubServerClient(ServerCapabilities.jellyfin));

    expect(find.text(t.rateSheet.server), findsOneWidget);
    expect(find.text(t.rateSheet.favorite), findsOneWidget);
  });
}

Future<void> _pumpRatingSheet(WidgetTester tester, {required MediaServerClient serverClient}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  PlatformDetector.debugSetIsDesktopOSOverride(true);
  addTearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));
  TvDetectionService.debugSetAppleTVOverride(false);
  addTearDown(() => TvDetectionService.debugSetAppleTVOverride(null));

  final MediaItem item = testMediaItem(
    id: 'movie-1',
    kind: MediaKind.movie,
    serverId: 'server-1',
    serverName: 'Living Room',
  );

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.macOS, extensions: const [testMonoTokens]),
      home: OverlaySheetHost(
        child: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => OverlaySheetController.of(context).show<void>(
                  builder: (_) => RatingBottomSheet(item: item, serverClient: serverClient),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// Narrow stand-in for the media server: while laying out, the sheet reads only
/// [capabilities], [backend], [serverName], and [serverId].
class _StubServerClient implements MediaServerClient {
  _StubServerClient(this.capabilities);

  @override
  final ServerCapabilities capabilities;

  @override
  ServerId get serverId => ServerId('server-1');

  @override
  String? get serverName => 'Living Room';

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

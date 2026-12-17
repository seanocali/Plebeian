import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plebeian/database/app_database.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/media/ids.dart';
import 'package:plebeian/media/media_backend.dart';
import 'package:plebeian/media/media_server_client.dart';
import 'package:plebeian/media/play_queue.dart';
import 'package:plebeian/media/server_capabilities.dart';
import 'package:plebeian/models/transcode_quality_preset.dart';
import 'package:plebeian/mpv/mpv.dart';
import 'package:plebeian/providers/account_preferences_controller.dart';
import 'package:plebeian/providers/multi_server_provider.dart';
import 'package:plebeian/providers/companion_remote_provider.dart';
import 'package:plebeian/providers/playback_state_provider.dart';
import 'package:plebeian/screens/video_player_screen.dart';
import 'package:plebeian/services/download_storage_service.dart';
import 'package:plebeian/services/episode_navigation_service.dart';
import 'package:plebeian/services/offline_watch_sync_service.dart';
import 'package:plebeian/services/pip_service.dart';
import 'package:plebeian/services/playback_initialization_types.dart';
import 'package:plebeian/services/playback_coordinator.dart';
import 'package:plebeian/services/plex_client.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:plebeian/services/sleep_timer_service.dart';
import 'package:plebeian/utils/platform_detector.dart';
import 'package:plebeian/utils/active_client_scope.dart';
import 'package:plebeian/utils/external_ids.dart';
import 'package:plebeian/utils/video_player_navigation.dart';
import 'package:plebeian/widgets/video_controls/video_controls.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/io_fakes.dart';
import '../../test_helpers/media_items.dart';
import '../../test_helpers/mock_player_channels.dart';
import '../../test_helpers/multi_server_fixtures.dart';
import '../../test_helpers/prefs.dart';
import '../../test_helpers/playback_report_fakes.dart';
import '../../test_helpers/pump.dart';
import '../../test_helpers/watch_together_fakes.dart';

/// Exercises source reloads through the screen while the room remains live.
/// Music-session arbitration holds native creation so a deterministic player
/// can own subsequent opens, failures, and EOF seeks without a platform decoder.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpRoot;
  late PathProviderPlatform previousPathProvider;
  late AppDatabase db;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    DownloadStorageService.resetForTesting();
    await SettingsService.getInstance();
    tmpRoot = await Directory.systemTemp.createTemp('playback_reload_failure_test_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(tmpRoot);
    await DownloadStorageService.instance.initialize(SettingsService.instance);
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    DownloadStorageService.resetForTesting();
    SettingsService.resetForTesting();
    PathProviderPlatform.instance = previousPathProvider;
    if (await tmpRoot.exists()) {
      await tmpRoot.delete(recursive: true);
    }
  });

  for (final blocked in ['pause', 'visibility', 'started', 'stopped', 'system UI', 'orientation']) {
    testWidgets('accepted Back leaves a committed reload while $blocked remains pending', (tester) async {
      final pending = Completer<void>();
      final disposal = Completer<void>();
      final client = _ReloadClient();
      if (blocked == 'started') client.startGate = pending;
      final fakePlayer = _ExitPlayer()..disposalGate = disposal;
      final platformCalls = <MethodCall>[];
      var blockPlatform = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await TvDetectionService.getInstance(forceTv: blocked == 'visibility');
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TvDetectionService.debugReset();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call);
          if (blockPlatform &&
              ((blocked == 'system UI' && call.method == 'SystemChrome.setEnabledSystemUIMode') ||
                  (blocked == 'orientation' && call.method == 'SystemChrome.setPreferredOrientations'))) {
            await pending.future;
          }
          return null;
        },
      );
      try {
        await withMockPlayerChannels(
          methodChannelName: 'com.plebeian/mpv_player',
          eventChannelName: 'com.plebeian/mpv_player/events',
          testBody: () async {
            final screen = await _pushExitScreen(tester, db: db, client: client, fakePlayer: fakePlayer);
            if (blocked == 'started') {
              await tester.pump(const Duration(seconds: 10));
              await pumpUntil(tester, () => client.reports.any((call) => call.kind == PlaybackReportKind.started));
            }
            if (blocked == 'pause') fakePlayer.pauseGate = pending;
            if (blocked == 'visibility') fakePlayer.visibilityGate = pending;
            if (blocked == 'stopped') client.stopGate = pending;
            fakePlayer.setPosition(const Duration(seconds: 137));
            final pauseCount = fakePlayer.pauseCalls;
            final openCount = fakePlayer.openCalls;
            blockPlatform = true;

            // Exercise both physical down/repeat/up and the system PopScope
            // path. Repeated Back must not start another accepted exit.
            if (blocked == 'pause' || blocked == 'visibility') {
              await tester.sendKeyDownEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
              await tester.sendKeyRepeatEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
              await tester.sendKeyUpEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
            } else {
              await tester.binding.handlePopRoute();
            }
            await tester.pump();
            await tester.binding.handlePopRoute();
            await tester.pump(const Duration(milliseconds: 999));
            expect(screen.key.currentState, isNotNull, reason: 'the pending cleanup still owns the grace period');
            await tester.pump(const Duration(milliseconds: 1));
            await tester.pump();
            expect(screen.key.currentState, isNull);
            expect(find.text('Browse'), findsOneWidget);
            expect(pending.isCompleted, isFalse);
            expect(fakePlayer.pauseCalls, pauseCount + 1);
            expect(fakePlayer.stopCalls, 0, reason: 'ordinary Back requests pause, not application shutdown stop');
            expect(fakePlayer.disposalStarted, isTrue);
            expect(fakePlayer.disposalFinished, isFalse, reason: 'navigation is not a native release acknowledgement');

            await tester.tap(find.text('Browse'));
            expect(screen.browseTaps(), 1);
            final successorKey = GlobalKey<VideoPlayerScreenState>();
            final successorPlayer = _ExitPlayer();
            unawaited(
              VideoPlayerRoute(
                builder: (_) => VideoPlayerScreen(
                  key: successorKey,
                  metadata: testMediaItem(id: 'successor'),
                  isOffline: true,
                ),
              ).push(screen.navigator.currentState!),
            );
            await tester.pump();
            successorKey.currentState!.player = successorPlayer;
            final platformCount = platformCalls.length;
            pending.complete();
            disposal.complete();
            await pumpUntil(
              tester,
              () =>
                  fakePlayer.disposalFinished && client.reports.any((call) => call.kind == PlaybackReportKind.stopped),
            );
            await tester.pump(const Duration(seconds: 20));
            final stopped = client.reports.where((call) => call.kind == PlaybackReportKind.stopped).toList();
            expect(stopped, hasLength(1));
            expect(stopped.single.itemId, 'exit-committed');
            expect(stopped.single.position, const Duration(seconds: 137));
            expect(stopped.single.duration, const Duration(minutes: 40));
            expect(successorKey.currentState, isNotNull, reason: 'late cleanup cannot pop the new player');
            expect(successorPlayer.pauseCalls, 0);
            expect(successorPlayer.stopCalls, 0);
            expect(fakePlayer.openCalls, openCount);
            expect(
              platformCalls.length,
              platformCount,
              reason: 'late restoration must not issue successor UI requests',
            );
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          },
        );
      } finally {
        if (!pending.isCompleted) pending.complete();
        if (!disposal.isCompleted) disposal.complete();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('end-of-video sleep pauses the successor after real screen replacement', (tester) async {
    final timer = SleepTimerService();
    timer.cancelTimer();
    addTearDown(timer.cancelTimer);
    final oldPlayer = _ExitPlayer();
    await withMockPlayerChannels(
      methodChannelName: 'com.plebeian/mpv_player',
      eventChannelName: 'com.plebeian/mpv_player/events',
      testBody: () async {
        final screen = await _pushExitScreen(tester, db: db, client: _ReloadClient(), fakePlayer: oldPlayer);
        timer.armEndOfVideo();
        final successorKey = GlobalKey<VideoPlayerScreenState>();
        final successorPlayer = _ExitPlayer();
        unawaited(
          VideoPlayerRoute(
            builder: (_) => VideoPlayerScreen(
              key: successorKey,
              metadata: testMediaItem(id: 'sleep-successor'),
              isOffline: true,
            ),
          ).push(screen.navigator.currentState!),
        );
        await tester.pump();
        successorKey.currentState!.player = successorPlayer;
        await pumpUntil(tester, () => screen.key.currentState == null && oldPlayer.disposed);
        final oldPauses = oldPlayer.pauseCalls;
        expect(timer.isEndOfVideoMode, isTrue);
        timer.notifyVideoCompleted();
        await tester.pump();
        expect(successorPlayer.state.playing, isFalse);
        expect(oldPlayer.pauseCalls, oldPauses, reason: 'completion cannot command the retired player');
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(successorKey.currentState, isNull);
        expect(find.text('Browse'), findsOneWidget);
      },
    );
  });

  Future<({GlobalKey<VideoPlayerScreenState> key, _ReloadPlayer player})> pumpReloadScreen(
    WidgetTester tester, {
    _ReloadClient? client,
    bool isOffline = false,
    bool serverOnline = true,
  }) async {
    client ??= _ReloadClient();
    final multi = testMultiServer(clients: [client], offline: [if (!serverOnline) client]);
    final offlineWatch = OfflineWatchSyncService(database: db, serverManager: multi.manager);
    final accountPreferences = AccountPreferencesController();
    final initializationHold = Completer<void>();
    Future<void> holdInitialization() => initializationHold.future;
    PlaybackCoordinator.instance.registerMusicSession(stopAndDispose: holdInitialization);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      PlaybackCoordinator.instance.unregisterMusicSession(holdInitialization);
      if (!initializationHold.isCompleted) initializationHold.complete();
      await tester.pump();
      offlineWatch.dispose();
      accountPreferences.dispose();
    });
    final key = GlobalKey<VideoPlayerScreenState>();
    final item = testMediaItem(id: 'movie-prior', serverId: 'srv-1', backend: MediaBackend.jellyfin);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
          ChangeNotifierProvider<MultiServerProvider>.value(value: multi.provider),
          ChangeNotifierProvider<OfflineWatchSyncService>.value(value: offlineWatch),
          ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider(create: (_) => CompanionRemoteProvider()),
        ],
        child: MaterialApp(
          home: VideoPlayerScreen(
            key: key,
            metadata: item,
            selectedQualityPreset: TranscodeQualityPreset.original,
            isOffline: isOffline,
          ),
        ),
      ),
    );
    final fakePlayer = _ReloadPlayer(opens: true);
    addTearDown(fakePlayer.dispose);
    key.currentState!.player = fakePlayer;
    return (key: key, player: fakePlayer);
  }

  group('TV background suspend', () {
    testWidgets('a suspend under the Play Next prompt restores the prompt and its countdown', (tester) async {
      TvDetectionService.debugSetAppleTVOverride(true);
      addTearDown(() {
        TvDetectionService.debugSetAppleTVOverride(null);
      });

      await withMockPlayerChannels(
        methodChannelName: 'com.plebeian/mpv_player',
        eventChannelName: 'com.plebeian/mpv_player/events',
        testBody: () async {
          final screen = await pumpReloadScreen(tester);
          final state = screen.key.currentState!;
          final fakePlayer = screen.player;
          await state.debugWirePlayerStreamsForTesting();
          fakePlayer.emitPlaybackRestart();
          await state.debugMarkPlaybackStartedForTesting();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          // The restore's reload drops the adjacent episodes and resolves them
          // again, here from the queue the episode was launched in.
          final next = testMediaItem(
            id: 'next',
            title: 'Next episode',
            serverId: 'srv-1',
            backend: MediaBackend.jellyfin,
          );
          Provider.of<PlaybackStateProvider>(
            screen.key.currentContext!,
            listen: false,
          ).setPlaybackFromLocalQueue(LocalPlayQueue(items: [state.widget.metadata, next], currentIndex: 0));
          state.debugCommitAdjacentEpisodesForTesting(
            AdjacentEpisodes(
              next: next,
              nextStatus: QueueNavigationStatus.found,
              previousStatus: QueueNavigationStatus.boundary,
            ),
          );

          fakePlayer.setPosition(fakePlayer.state.duration - const Duration(seconds: 2));
          fakePlayer.emitPlaying(false);
          fakePlayer.setCompleted(true);
          state.debugCompleteVideoForTesting();
          await pumpUntil(tester, () => state.debugPlayNextPromptVisibleForTesting);
          final countdownAtBackground = state.debugAutoPlayCountdownForTesting;
          expect(countdownAtBackground, greaterThan(0));

          // Backgrounded, the countdown holds; the TV grace timer then
          // releases the pipeline.
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          await tester.pump(const Duration(seconds: 3));
          expect(state.debugAutoPlayCountdownForTesting, countdownAtBackground);
          await state.debugSuspendForTvBackgroundForTesting();
          expect(fakePlayer.stopCalls, 1);

          // Returning restores the finished episode in place, which clears the
          // prompt; it has to come back with the countdown where it held.
          final opensBefore = fakePlayer.openCalls;
          // On the way back the app is no longer backgrounded before the
          // restore runs (a slow stop report can hold it there); the released
          // player must not be advanced from under the restore meanwhile.
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          await tester.pump(Duration(seconds: countdownAtBackground + 2));
          expect(state.debugAutoPlayCountdownForTesting, countdownAtBackground);
          expect(fakePlayer.openCalls, opensBefore, reason: 'the countdown must not start the next episode');
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          for (var i = 0; i < 400 && fakePlayer.openCalls == opensBefore; i++) {
            await tester.pump(const Duration(milliseconds: 50));
            if (fakePlayer.openCalls == opensBefore) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
            }
          }
          expect(fakePlayer.openCalls, opensBefore + 1, reason: 'the restore reopens the suspended item');
          await pumpUntil(tester, () => state.debugPlayNextPromptVisibleForTesting);
          expect(state.debugAutoPlayCountdownForTesting, countdownAtBackground);

          await tester.pump(const Duration(seconds: 1));
          expect(state.debugAutoPlayCountdownForTesting, countdownAtBackground - 1, reason: 'the countdown resumes');
        },
      );
    });
  });

  testWidgets('the Play Next countdown holds while the resume profile picker covers the player (#2195)', (
    tester,
  ) async {
    // The TV controls, as in the suspend test above: the TV is where a show is
    // most often left at its Play Next prompt overnight.
    TvDetectionService.debugSetAppleTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetAppleTVOverride(null));

    await withMockPlayerChannels(
      methodChannelName: 'com.plebeian/mpv_player',
      eventChannelName: 'com.plebeian/mpv_player/events',
      testBody: () async {
        final screen = await pumpReloadScreen(tester);
        final state = screen.key.currentState!;
        final fakePlayer = screen.player;
        await state.debugWirePlayerStreamsForTesting();
        fakePlayer.emitPlaybackRestart();
        await state.debugMarkPlaybackStartedForTesting();
        await tester.pump();
        final next = testMediaItem(
          id: 'next',
          title: 'Next episode',
          serverId: 'srv-1',
          backend: MediaBackend.jellyfin,
        );
        Provider.of<PlaybackStateProvider>(
          screen.key.currentContext!,
          listen: false,
        ).setPlaybackFromLocalQueue(LocalPlayQueue(items: [state.widget.metadata, next], currentIndex: 0));
        state.debugCommitAdjacentEpisodesForTesting(
          AdjacentEpisodes(
            next: next,
            nextStatus: QueueNavigationStatus.found,
            previousStatus: QueueNavigationStatus.boundary,
          ),
        );

        fakePlayer.setPosition(fakePlayer.state.duration - const Duration(seconds: 2));
        fakePlayer.emitPlaying(false);
        fakePlayer.setCompleted(true);
        state.debugCompleteVideoForTesting();
        await pumpUntil(tester, () => state.debugPlayNextPromptVisibleForTesting);
        final countdown = state.debugAutoPlayCountdownForTesting;
        expect(countdown, greaterThan(0));

        final selection = Completer<void>();
        VideoPlayerScreenState.holdActivePlaybackUntil(selection.future);
        final opensBefore = fakePlayer.openCalls;
        await tester.pump(Duration(seconds: countdown + 2));
        expect(state.debugAutoPlayCountdownForTesting, countdown);
        expect(fakePlayer.openCalls, opensBefore, reason: 'the next episode must not start behind the picker');

        selection.complete();
        await tester.pump(const Duration(seconds: 1));
        expect(state.debugAutoPlayCountdownForTesting, countdown - 1, reason: 'the countdown resumes');
      },
    );
  });

  for (final autoPlay in [false, true]) {
    testWidgets('Back on the end-of-episode Play Next prompt leaves the player in one press '
        '(auto-play ${autoPlay ? 'on' : 'off'}, #2686)', (tester) async {
      final client = _ReloadClient();
      final fakePlayer = _ExitPlayer();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await TvDetectionService.getInstance(forceTv: true);
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TvDetectionService.debugReset();
      });
      await SettingsService.instance.write(SettingsService.autoPlayNextEpisode, autoPlay);

      try {
        await withMockPlayerChannels(
          methodChannelName: 'com.plebeian/mpv_player',
          eventChannelName: 'com.plebeian/mpv_player/events',
          testBody: () async {
            final screen = await _pushExitScreen(tester, db: db, client: client, fakePlayer: fakePlayer);
            final state = screen.key.currentState!;
            state.debugCommitAdjacentEpisodesForTesting(
              AdjacentEpisodes(
                next: testMediaItem(id: 'exit-next', serverId: 'srv-1', backend: MediaBackend.jellyfin),
                nextStatus: QueueNavigationStatus.found,
                previousStatus: QueueNavigationStatus.boundary,
              ),
            );
            fakePlayer.setPosition(fakePlayer.state.duration - const Duration(seconds: 2));
            fakePlayer.emitPlaying(false);
            fakePlayer.setCompleted(true);
            state.debugCompleteVideoForTesting();
            await pumpUntil(tester, () => state.debugPlayNextPromptVisibleForTesting);
            final opens = fakePlayer.openCalls;

            await tester.binding.handlePopRoute();
            await tester.pump(const Duration(seconds: 1));
            await tester.pump();

            expect(screen.key.currentState, isNull, reason: 'the finished item has nothing left behind the prompt');
            expect(find.text('Browse'), findsOneWidget);
            await tester.pump(const Duration(seconds: 20));
            expect(fakePlayer.openCalls, opens, reason: 'leaving must not start the next episode');
          },
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final autoPlay in [false, true]) {
    testWidgets('an EOF in PiP ${autoPlay ? 'starts the next episode at once' : 'waits at the Play Next prompt'} '
        '(auto-play ${autoPlay ? 'on' : 'off'}, #3150)', (tester) async {
      final client = _ReloadClient();
      final fakePlayer = _ExitPlayer();
      await SettingsService.instance.write(SettingsService.autoPlayNextEpisode, autoPlay);
      PipService().isPipActive.value = true;
      addTearDown(() => PipService().isPipActive.value = false);

      await withMockPlayerChannels(
        methodChannelName: 'com.plebeian/mpv_player',
        eventChannelName: 'com.plebeian/mpv_player/events',
        testBody: () async {
          final screen = await _pushExitScreen(tester, db: db, client: client, fakePlayer: fakePlayer);
          final state = screen.key.currentState!;
          state.debugCommitAdjacentEpisodesForTesting(
            AdjacentEpisodes(
              next: testMediaItem(id: 'pip-next', serverId: 'srv-1', backend: MediaBackend.jellyfin),
              nextStatus: QueueNavigationStatus.found,
              previousStatus: QueueNavigationStatus.boundary,
            ),
          );
          fakePlayer.setPosition(fakePlayer.state.duration - const Duration(seconds: 2));
          fakePlayer.emitPlaying(false);
          fakePlayer.setCompleted(true);
          final opens = fakePlayer.openCalls;
          state.debugCompleteVideoForTesting();

          if (autoPlay) {
            // Nobody can answer a countdown in PiP, so it is skipped.
            await pumpUntil(tester, () => fakePlayer.openCalls > opens);
            expect(state.debugPlayNextPromptVisibleForTesting, isFalse);
          } else {
            // The prompt is hidden in PiP and waits for the viewer to return.
            await pumpUntil(tester, () => state.debugPlayNextPromptVisibleForTesting);
            expect(state.debugAutoPlayCountdownForTesting, -1);
            await tester.pump(const Duration(seconds: 20));
            expect(fakePlayer.openCalls, opens, reason: 'auto-play off must not start the next episode');
          }
        },
      );
    });
  }

  // The Plex part's stream selection is a persistence write, not how a source
  // switch is delivered: the reload carries the audio id itself. With
  // "Remember track selections" off there is nothing to write, so a source
  // whose metadata carries no part id must still switch instead of failing on
  // a precondition for a write nobody asked for.
  for (final remember in [true, false]) {
    testWidgets('a Plex audio switch on a part-less source ${remember ? 'fails' : 'proceeds'} '
        'when remembering track selections is ${remember ? 'on' : 'off'}', (tester) async {
      resetSharedPreferencesForTest(initialAsync: {'remember_track_selections': remember});
      SettingsService.resetForTesting();
      await SettingsService.getInstance();

      final client = _PlexStreamSelectClient();
      final multi = testMultiServer(clients: [client]);
      final offlineWatch = OfflineWatchSyncService(database: db, serverManager: multi.manager);
      final accountPreferences = AccountPreferencesController();
      addTearDown(() {
        offlineWatch.dispose();
        accountPreferences.dispose();
      });

      final initializationHold = Completer<void>();
      Future<void> holdInitialization() => initializationHold.future;
      PlaybackCoordinator.instance.registerMusicSession(stopAndDispose: holdInitialization);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        PlaybackCoordinator.instance.unregisterMusicSession(holdInitialization);
        if (!initializationHold.isCompleted) initializationHold.complete();
        await tester.pump();
      });

      await withMockPlayerChannels(
        methodChannelName: 'com.plebeian/mpv_player',
        eventChannelName: 'com.plebeian/mpv_player/events',
        testBody: () async {
          final key = GlobalKey<VideoPlayerScreenState>();
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
                ChangeNotifierProvider<MultiServerProvider>.value(value: multi.provider),
                ChangeNotifierProvider<OfflineWatchSyncService>.value(value: offlineWatch),
                ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
                Provider<AppDatabase>.value(value: db),
                ChangeNotifierProvider(create: (_) => CompanionRemoteProvider()),
              ],
              child: MaterialApp(
                home: VideoPlayerScreen(
                  key: key,
                  metadata: testMediaItem(id: 'plex-movie', serverId: 'srv-1', backend: MediaBackend.plex),
                  selectedQualityPreset: TranscodeQualityPreset.original,
                  selectedAudioStreamId: 1,
                ),
              ),
            ),
          );
          expect(key.currentState, isNotNull);

          final fakePlayer = _ReloadPlayer(opens: true);
          addTearDown(fakePlayer.dispose);
          key.currentState!.player = fakePlayer;
          fakePlayer.emitPlaybackRestart();
          await tester.pump();

          PlaybackSourceChangeOutcome? outcome;
          final switching = key.currentState!
              .debugSwitchPlaybackSourceForTesting(newAudioStreamId: 2)
              .then((value) => outcome = value);
          for (var i = 0; i < 400 && outcome == null; i++) {
            await tester.pump(const Duration(milliseconds: 50));
            if (outcome == null) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
            }
          }
          await switching;

          // No part id either way, so the write itself is never reachable —
          // what the setting decides is whether the switch is held hostage to
          // it.
          expect(client.selectStreamsCalls, isEmpty);
          if (remember) {
            expect(outcome, PlaybackSourceChangeOutcome.failed);
            expect(find.textContaining(t.messages.streamSelectionUnavailable), findsOneWidget);
          } else {
            expect(outcome, isNot(PlaybackSourceChangeOutcome.failed));
            expect(find.textContaining(t.messages.streamSelectionUnavailable), findsNothing);
          }
        },
      );
    });
  }
}

class _ReloadPlayer extends FakeSyncPlayer {
  _ReloadPlayer({required this.opens})
    : super(playing: true, position: const Duration(seconds: 121), duration: const Duration(minutes: 40), rate: 1.25);
  bool opens;
  int openCalls = 0;

  /// When set, open() waits for it before loading.
  Completer<void>? openGate;
  int stopCalls = 0;

  @override
  Future<void> stop() async {
    stopCalls++;
    setPosition(Duration.zero);
    emitPlaying(false);
  }

  @override
  String get playerType => 'mpv';

  @override
  bool get needsDecoderRefreshAfterDisplaySwitch => false;

  @override
  Future<void> setProperty(String name, String value) async {}

  @override
  Future<String?> getProperty(String name) async => null;

  @override
  Future<void> updateFrame() async {}

  @override
  Future<void> awaitDisplayModeSwitch({int extraDelayMs = 0}) async {}

  @override
  Future<bool> requestAudioFocus() async => true;

  @override
  Future<void> open(
    Media media, {
    bool play = true,
    bool isLive = false,
    List<SubtitleTrack>? externalSubtitles,
    Duration? timelineDuration,
    Duration timelineOffset = Duration.zero,
  }) async {
    openCalls++;
    final gate = openGate;
    if (gate != null) await gate.future;
    if (!opens) throw StateError('open failed before the open boundary');
    setPosition(media.start ?? Duration.zero);
    setCompleted(false);
    emitPlaying(play);
    emitFileStarted();
    emitPlaybackRestart();
  }

  @override
  Future<void> selectSubtitleTrack(SubtitleTrack track) async {}
}

class _ReloadClient with PlaybackReportRecorder implements MediaServerClient {
  final reports = <PlaybackReportCall>[];
  Completer<void>? stopGate;
  Completer<void>? startGate;
  @override
  ServerId get serverId => ServerId('srv-1');
  @override
  String get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;
  @override
  double get watchedThreshold => 0.9;
  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async => const ExternalIds();
  @override
  bool get marksWatchedOnPlaybackStopped => true;
  @override
  Map<String, String> get streamHeaders => const {};

  @override
  Future<PlaybackInitializationResult> getPlaybackInitialization(PlaybackInitializationOptions options) async =>
      PlaybackInitializationResult(
        availableVersions: const [],
        videoUrl: 'https://example.invalid/${options.metadata.id}',
      );

  @override
  Future<void> onPlaybackReport(PlaybackReportCall call) async {
    reports.add(call);
    if (call.kind == PlaybackReportKind.started) await startGate?.future;
    if (call.kind == PlaybackReportKind.stopped) await stopGate?.future;
  }

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Plex-typed double so `context.getPlexClientForServer` resolves it and the
/// part-level stream selection write becomes observable.
class _PlexStreamSelectClient with PlaybackReportRecorder implements PlexClient {
  final reports = <PlaybackReportCall>[];
  final selectStreamsCalls = <({int partId, int? audioStreamID, int? subtitleStreamID})>[];

  @override
  ServerId get serverId => ServerId('srv-1');
  @override
  String get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.plex;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;
  @override
  PlexProfileScopeId profileScopeId = buildPlexProfileScopeId(serverId: ServerId('srv-1'), profileId: 'profile-a');
  @override
  String get scopedServerId => profileScopeId;
  @override
  double get watchedThreshold => 0.9;
  @override
  bool get marksWatchedOnPlaybackStopped => false;
  @override
  Map<String, String> get streamHeaders => const {};

  @override
  Future<bool> selectStreams(int partId, {int? audioStreamID, int? subtitleStreamID}) async {
    selectStreamsCalls.add((partId: partId, audioStreamID: audioStreamID, subtitleStreamID: subtitleStreamID));
    return true;
  }

  // A source with no part id: the shape that makes the persistence
  // precondition, and therefore the gate, observable.
  @override
  Future<PlaybackInitializationResult> getPlaybackInitialization(PlaybackInitializationOptions options) async =>
      PlaybackInitializationResult(
        availableVersions: const [],
        videoUrl: 'https://example.invalid/${options.metadata.id}',
      );

  @override
  Future<void> onPlaybackReport(PlaybackReportCall call) async => reports.add(call);

  @override
  Future<void> closeGracefully({Duration drainTimeout = const Duration(seconds: 5)}) async {}

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<({GlobalKey<VideoPlayerScreenState> key, GlobalKey<NavigatorState> navigator, int Function() browseTaps})>
_pushExitScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required _ReloadClient client,
  required _ExitPlayer fakePlayer,
}) async {
  final multi = testMultiServer(clients: [client]);
  final offlineWatch = OfflineWatchSyncService(database: db, serverManager: multi.manager);
  final accountPreferences = AccountPreferencesController();
  final initializationHold = Completer<void>();
  Future<void> holdInitialization() => initializationHold.future;
  PlaybackCoordinator.instance.registerMusicSession(stopAndDispose: holdInitialization);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    PlaybackCoordinator.instance.unregisterMusicSession(holdInitialization);
    initializationHold.complete();
    await tester.pump();
    offlineWatch.dispose();
    accountPreferences.dispose();
  });
  final navigator = GlobalKey<NavigatorState>();
  final key = GlobalKey<VideoPlayerScreenState>();
  var browseTaps = 0;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
        ChangeNotifierProvider<MultiServerProvider>.value(value: multi.provider),
        ChangeNotifierProvider<OfflineWatchSyncService>.value(value: offlineWatch),
        ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
        Provider<AppDatabase>.value(value: db),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: TextButton(onPressed: () => browseTaps++, child: const Text('Browse')),
        ),
      ),
    ),
  );
  unawaited(
    VideoPlayerRoute(
      builder: (_) => VideoPlayerScreen(
        key: key,
        metadata: testMediaItem(id: 'exit-original', serverId: 'srv-1', backend: MediaBackend.jellyfin),
        selectedQualityPreset: TranscodeQualityPreset.original,
      ),
    ).push(navigator.currentState!),
  );
  await tester.pump();
  key.currentState!.player = fakePlayer;
  var committed = false;
  final reload = key.currentState!
      .navigateToQueueItem(testMediaItem(id: 'exit-committed', serverId: 'srv-1', backend: MediaBackend.jellyfin))
      .whenComplete(() => committed = true);
  await pumpUntil(tester, () => committed);
  await reload;
  expect(fakePlayer.openCalls, 1);
  await key.currentState!.debugWirePlayerStreamsForTesting();
  fakePlayer.emitPlaying(true);
  fakePlayer.emitPlaybackRestart();
  await tester.pump();
  return (key: key, navigator: navigator, browseTaps: () => browseTaps);
}

class _ExitPlayer extends _ReloadPlayer {
  _ExitPlayer() : super(opens: true);

  Completer<void>? pauseGate;
  Completer<void>? visibilityGate;
  Completer<void>? disposalGate;
  int pauseCalls = 0;
  bool disposalStarted = false;
  bool disposalFinished = false;

  @override
  Future<void> pause() async {
    pauseCalls++;
    setPosition(Duration.zero);
    await pauseGate?.future;
    if (!disposed) await super.pause();
  }

  @override
  Future<bool> setVisible(bool visible, {bool restoreOnWindowVisible = false}) async {
    if (!visible) await visibilityGate?.future;
    return true;
  }

  @override
  Future<void> dispose({bool preserveDisplayMode = false}) async {
    disposalStarted = true;
    await disposalGate?.future;
    await super.dispose(preserveDisplayMode: preserveDisplayMode);
    disposalFinished = true;
  }
}

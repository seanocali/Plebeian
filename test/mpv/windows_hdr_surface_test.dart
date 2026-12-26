import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/mpv/player/platform/player_windows.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const native = MethodChannel('com.plebeian/mpv_player');
  const events = MethodChannel('com.plebeian/mpv_player/events');
  const hdr = MethodChannel('media_kit_hdr/surface');
  final calls = <String>[];
  var refuseAttach = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    calls.clear();
    refuseAttach = false;
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add('native.${call.method}');
      if (call.method == 'getMpvHandle') return 123;
      return null;
    });
    messenger.setMockMethodCallHandler(hdr, (call) async {
      calls.add('hdr.${call.method}');
      if (call.method == 'attach' && refuseAttach) {
        throw PlatformException(code: 'attach-failed');
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(events, null);
    messenger.setMockMethodCallHandler(hdr, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('detaches the HDR surface before releasing the native player', () async {
    final player = PlayerWindows();
    await player.setVisible(true);
    await player.setVisible(false);
    await player.setVisible(true);
    await player.dispose();
    expect(calls.where((call) => call == 'hdr.attach').length, 2);
    expect(calls.where((call) => call == 'hdr.detach').length, 2);
    expect(calls.lastIndexOf('hdr.detach'), lessThan(calls.indexOf('native.dispose')));
    expect(calls.where((call) => call == 'native.observeProperty').length, 1);
  });

  test('reports a refused surface and cleans it up', () async {
    refuseAttach = true;
    final player = PlayerWindows();
    await expectLater(player.setVisible(true), throwsStateError);
    await player.dispose();
    expect(calls, contains('hdr.detach'));
    expect(calls, contains('native.dispose'));
  });
}

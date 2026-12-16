import 'dart:async';

import 'package:media_kit/media_kit.dart' as kit;
import 'package:media_kit_hdr/media_kit_hdr.dart';

import '../../models.dart';
import '../player_native.dart';

/// Exposes the existing Windows libmpv session to the HDR surface plugin.
/// Playback commands and events remain owned by [PlayerNative].
class _WindowsSurfacePlayer extends kit.PlatformPlayer {
  _WindowsSurfacePlayer(this._handle) : super(configuration: const kit.PlayerConfiguration());

  final int _handle;

  @override
  Future<int> get handle async => _handle;

  void updateVideoParams(dynamic value) {
    final gamma = value is Map ? value['gamma'] as String? : null;
    final params = kit.VideoParams(gamma: gamma);
    state = kit.PlayerState(videoParams: params);
    videoParamsController.add(params);
  }

  void close() {
    unawaited(videoParamsController.close());
  }
}

/// Uses stock Flutter with the unmodified media_kit_hdr Windows surface.
class PlayerWindows extends PlayerNative {
  _WindowsSurfacePlayer? _surfacePlayer;
  HdrVideoController? _surface;
  Future<void> _surfaceOperations = Future<void>.value();
  Future<void>? _surfaceDisposal;
  bool _observingVideoParams = false;

  Future<void> _queueSurface(Future<void> Function() operation) {
    final next = _surfaceOperations.then((_) => operation());
    _surfaceOperations = next.catchError((Object _) {});
    return next;
  }

  Future<void> _setSurfaceVisible(bool visible) async {
    if (!visible) {
      final surface = _surface;
      _surface = null;
      if (surface != null) await surface.detach();
      return;
    }
    if (_surface != null) return;
    final handle = await super.invoke<int>('getMpvHandle');
    if (handle == null || handle == 0) throw StateError('Windows mpv handle unavailable');
    final bridge = _surfacePlayer ??= _WindowsSurfacePlayer(handle);
    if (!_observingVideoParams) {
      await observeProperty('video-params', 'node');
      _observingVideoParams = true;
    }
    final controller = HdrVideoController(
      kit.Player(platformPlayer: bridge),
      // Playback preferences set hwdec on the existing core.
      attachOptions: defaultHdrAttachOptions().where((option) => option.$1 != 'hwdec').toList(),
    );
    final result = await controller.attach();
    if (result != HdrAttachResult.attached) {
      await controller.detach();
      throw StateError('Windows HDR surface attach failed: $result');
    }
    _surface = controller;
  }

  Future<void> _checkVideoOutput(HdrVideoController controller) async {
    final result = await controller.awaitVideoOutput();
    if (identical(_surface, controller) && result == HdrOutputStart.failed && !errorController.isClosed) {
      errorController.add(const PlayerError('Windows HDR video output failed to start'));
    }
  }

  @override
  void handlePlayerEvent(String name, Map? data) {
    super.handlePlayerEvent(name, data);
    final controller = _surface;
    if (name == 'file-loaded' && controller != null) {
      unawaited(_checkVideoOutput(controller));
    }
  }

  @override
  Future<T?> invoke<T>(String method, [dynamic args]) async {
    if (method == 'initialize') {
      return super.invoke<T>(method, {...?args as Map?, 'externalSurface': true});
    }
    if (method == 'setVisible') {
      if (_surfaceDisposal != null) return null;
      await _queueSurface(() => _setSurfaceVisible(args['visible'] == true));
      return null;
    }
    return super.invoke<T>(method, args);
  }

  @override
  Future<bool> setVisible(bool visible, {bool restoreOnWindowVisible = false}) async {
    if (disposed || _surfaceDisposal != null) return false;
    // Opening media must fail if the surface cannot attach.
    await _queueSurface(() => _setSurfaceVisible(visible));
    return true;
  }

  @override
  void handlePropertyChange(String name, dynamic value, {int? sourceId}) {
    if (name == 'video-params') {
      _surfacePlayer?.updateVideoParams(value);
      return;
    }
    super.handlePropertyChange(name, value, sourceId: sourceId);
  }

  @override
  Future<void> dispose({bool preserveDisplayMode = false}) {
    return _surfaceDisposal ??= _disposeSurface(preserveDisplayMode);
  }

  Future<void> _disposeSurface(bool preserveDisplayMode) async {
    await _queueSurface(() => _setSurfaceVisible(false));
    _surfacePlayer?.close();
    _surfacePlayer = null;
    await super.dispose(preserveDisplayMode: preserveDisplayMode);
  }
}

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show Size;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:fvp/mdk.dart' as mdk;
import 'package:path/path.dart' as path;

import '../../../models/audio_channel_limit.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/track_label_builder.dart';
import '../../font_loader.dart';
import '../../models.dart';
import '../audio_rendering_mode.dart';
import '../player.dart';
import '../player_state.dart';
import '../player_stream_controllers.dart';
import '../player_streams.dart';

/// Video player backed by fvp's libmdk engine.
///
/// libmdk decodes, renders (subtitles included, through its own libass) and
/// outputs audio by itself; Flutter only composites the texture it renders
/// into. The `Video` widget draws that texture through [textureId] and
/// applies [boxFitMode] and [videoZoom] around it.
///
/// The [Player] contract is mpv-shaped, so this backend translates the mpv
/// properties and events the app relies on and ignores the mpv-only rest
/// (shaders, deinterlacing, demuxer tuning, passthrough).
class PlayerFvp with PlayerStreamControllersMixin implements Player {
  PlayerFvp({bool hardwareDecoding = true}) {
    _streams = createStreams();
    _active = this;
    _installLogHandler();
    _configureCore(hardwareDecoding: hardwareDecoding);
    _mdkSubscriptions
      ..add(_mdk.onStateChanged.listen(_onStateChanged))
      ..add(_mdk.onMediaStatus.listen(_onMediaStatus))
      ..add(_mdk.onEvent.listen(_onMediaEvent));
    _logSubscription = logController.stream.listen(_forwardToAppLogger);
  }

  final mdk.Player _mdk = mdk.Player();
  late final PlayerStreams _streams;
  final List<StreamSubscription<Object?>> _mdkSubscriptions = [];
  StreamSubscription<PlayerLog>? _logSubscription;
  Timer? _ticker;

  /// The Flutter texture libmdk renders into; null until a file with video
  /// has loaded.
  final ValueNotifier<int?> textureId = ValueNotifier<int?>(null);

  /// The rendered frame size (display aspect applied), null before load.
  final ValueNotifier<Size?> videoSize = ValueNotifier<Size?>(null);

  /// 0=contain, 1=cover, 2=fill — applied by the `Video` widget.
  final ValueNotifier<int> boxFitMode = ValueNotifier<int>(0);

  /// Custom zoom layered on top of [boxFitMode], 1.0 = none.
  final ValueNotifier<double> videoZoom = ValueNotifier<double>(1.0);

  PlayerState _state = const PlayerState();
  bool _disposed = false;
  bool _hardwareDecoding = true;

  /// Bumped by every [open], so a superseded load's late callbacks drop out.
  int _generation = 0;
  int _positionMs = 0;
  int _timelineOffsetMs = 0;
  Duration? _timelineDuration;
  bool _loaded = false;
  bool _isLive = false;
  bool _subtitlesVisible = true;
  PlayerLogLevel _logThreshold = PlayerLogLevel.warn;

  /// Sidecar subtitles passed to [open], appended after the embedded tracks.
  List<SubtitleTrack> _externalSubtitles = const [];
  int _embeddedSubtitleCount = 0;
  String? _activeExternalSubtitleUri;

  /// mpv-named properties this backend does not translate. Kept so a caller
  /// reading back what it wrote gets its own value instead of null.
  final Map<String, String> _passiveProperties = {};

  static PlayerFvp? _active;

  // ---------------------------------------------------------------------------
  // Setup

  void _configureCore({required bool hardwareDecoding}) {
    _hardwareDecoding = hardwareDecoding;
    _mdk.videoDecoders = _videoDecoders(hardwareDecoding);
    // Same network defaults fvp's own video_player implementation uses.
    _mdk.setProperty('video.decoder', 'shader_resource=0');
    _mdk.setProperty('avformat.strict', 'experimental');
    _mdk.setProperty('avformat.safe', '0');
    _mdk.setProperty('avio.reconnect', '1');
    _mdk.setProperty('avio.reconnect_delay_max', '7');
    _mdk.setProperty('avformat.extension_picky', '0');
    _mdk.setProperty('avformat.allowed_segment_extensions', 'ALL');
    // Stay on the last frame at end of stream rather than stopping, so a
    // seek back after the end (or an EOF recovery) needs no reload.
    _mdk.setProperty('continue_at_end', '1');
    // libmdk buffers 4 s by default; a remote server needs more headroom.
    _mdk.setBufferRange(min: 1000, max: 30000);
  }

  /// Decoder priority: libmdk tries each in order and falls back to the next
  /// when one cannot handle the stream (e.g. 10-bit H.264 on a hardware
  /// decoder falls through to FFmpeg).
  static List<String> _videoDecoders(bool hardware) {
    if (!hardware) return const ['FFmpeg', 'dav1d'];
    if (Platform.isWindows) return const ['MFT:d3d=11', 'D3D11', 'DXVA', 'CUDA', 'FFmpeg', 'dav1d'];
    if (Platform.isMacOS || Platform.isIOS) return const ['VT', 'FFmpeg', 'dav1d'];
    if (Platform.isAndroid) return const ['AMediaCodec', 'FFmpeg', 'dav1d'];
    if (Platform.isLinux) return const ['VAAPI', 'CUDA', 'VDPAU', 'FFmpeg', 'dav1d'];
    return const ['FFmpeg', 'dav1d'];
  }

  static void _installLogHandler() {
    mdk.setLogHandler((level, message) {
      final target = _active;
      if (target == null || target._disposed) return;
      target._onMdkLog(level, message);
    });
  }

  void _onMdkLog(mdk.LogLevel level, String message) {
    final text = message.endsWith('\n') ? message.substring(0, message.length - 1) : message;
    final mapped = switch (level) {
      mdk.LogLevel.error => PlayerLogLevel.error,
      mdk.LogLevel.warning => PlayerLogLevel.warn,
      mdk.LogLevel.info => PlayerLogLevel.info,
      mdk.LogLevel.debug => PlayerLogLevel.debug,
      _ => PlayerLogLevel.trace,
    };
    if (mapped.index > _logThreshold.index) return;
    if (!logController.isClosed) logController.add(PlayerLog(level: mapped, prefix: 'mdk', text: text));
  }

  void _forwardToAppLogger(PlayerLog log) {
    final message = '[FVP:${log.prefix}] ${log.text}'.trimRight();
    switch (log.level) {
      case PlayerLogLevel.fatal:
      case PlayerLogLevel.error:
        appLogger.e(message);
      case PlayerLogLevel.warn:
        appLogger.w(message);
      case PlayerLogLevel.info:
      case PlayerLogLevel.verbose:
        appLogger.i(message);
      case PlayerLogLevel.debug:
      case PlayerLogLevel.trace:
        appLogger.d(message);
    }
  }

  // ---------------------------------------------------------------------------
  // State

  @override
  PlayerState get state => _state;

  @override
  PlayerStreams get streams => _streams;

  @override
  Duration get currentPosition => Duration(milliseconds: _positionMs);

  @override
  Duration? get outgoingSourcePosition => null;

  @override
  Duration get timelineOffset => Duration(milliseconds: _timelineOffsetMs);

  @override
  bool get audioPassthroughActive => false;

  @override
  String get playerType => 'fvp';

  @override
  bool get disposed => _disposed;

  @override
  bool get supportsSecondarySubtitles => false;

  @override
  bool get detectsFpsAfterRender => false;

  @override
  bool get needsDecoderRefreshAfterDisplaySwitch => false;

  @override
  bool get providesNativeStats => false;

  void _update(PlayerState next) => _state = next;

  void _emit<T>(StreamController<T> controller, T value) {
    if (!controller.isClosed) controller.add(value);
  }

  int get _sourcePositionMs {
    final pos = _mdk.position;
    return pos < 0 ? 0 : pos;
  }

  void _setPosition(int timelineMs) {
    _positionMs = timelineMs;
    final position = Duration(milliseconds: timelineMs);
    if (_state.position == position) return;
    _update(_state.copyWith(position: position));
    _emit(positionController, position);
  }

  void _setPlaying(bool playing) {
    if (_state.playing == playing) return;
    _update(_state.copyWith(playing: playing));
    _emit(playingController, playing);
  }

  void _setCompleted(bool completed) {
    if (_state.completed == completed) return;
    _update(_state.copyWith(completed: completed));
    _emit(completedController, completed);
  }

  void _setBuffering(bool buffering) {
    if (_state.buffering == buffering) return;
    _update(_state.copyWith(buffering: buffering));
    _emit(bufferingController, buffering);
  }

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  void _tick() {
    if (_disposed || !_loaded) return;
    _setPosition(_sourcePositionMs + _timelineOffsetMs);

    final bufferedMs = _mdk.buffered();
    final buffer = Duration(milliseconds: _positionMs + (bufferedMs < 0 ? 0 : bufferedMs));
    if (_state.buffer != buffer) {
      _update(_state.copyWith(buffer: buffer));
      _emit(bufferController, buffer);
    }

    final ranges = _mdk
        .bufferedTimeRanges()
        .map(
          (r) => BufferRange(
            start: r.start + Duration(milliseconds: _timelineOffsetMs),
            end: r.end + Duration(milliseconds: _timelineOffsetMs),
          ),
        )
        .toList();
    if (!listEquals(ranges, _state.bufferRanges)) {
      _update(_state.copyWith(bufferRanges: ranges));
      _emit(bufferRangesController, ranges);
    }
  }

  // ---------------------------------------------------------------------------
  // libmdk callbacks

  void _onStateChanged(({mdk.PlaybackState oldValue, mdk.PlaybackState newValue}) event) {
    if (_disposed) return;
    _setPlaying(event.newValue == mdk.PlaybackState.playing);
  }

  void _onMediaStatus(({mdk.MediaStatus oldValue, mdk.MediaStatus newValue}) event) {
    if (_disposed) return;
    final oldValue = event.oldValue;
    final newValue = event.newValue;
    if (!oldValue.test(mdk.MediaStatus.buffering) && newValue.test(mdk.MediaStatus.buffering)) {
      _setBuffering(true);
    } else if (!oldValue.test(mdk.MediaStatus.buffered) && newValue.test(mdk.MediaStatus.buffered)) {
      _setBuffering(false);
    }
    if (!oldValue.test(mdk.MediaStatus.end) && newValue.test(mdk.MediaStatus.end) && _loaded) {
      _tick();
      _setCompleted(true);
    }
  }

  void _onMediaEvent(mdk.MediaEvent event) {
    if (_disposed) return;
    if (event.error < 0) {
      _emit(
        logController,
        PlayerLog(level: PlayerLogLevel.error, prefix: event.category, text: '${event.detail} (${event.error})'),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Loading

  @override
  Future<void> open(
    Media media, {
    bool play = true,
    bool isLive = false,
    List<SubtitleTrack>? externalSubtitles,
    Duration? timelineDuration,
    Duration timelineOffset = Duration.zero,
  }) async {
    if (_disposed) return;
    final generation = ++_generation;
    _loaded = false;
    _isLive = isLive;
    _timelineOffsetMs = timelineOffset.inMilliseconds;
    _timelineDuration = timelineDuration;
    _externalSubtitles = List.unmodifiable(externalSubtitles ?? const <SubtitleTrack>[]);
    _embeddedSubtitleCount = 0;
    _activeExternalSubtitleUri = null;

    final startTimeline = media.start ?? Duration.zero;
    final startSourceMs = (startTimeline - timelineOffset).inMilliseconds.clamp(0, 1 << 62);

    _update(
      _state.copyWith(
        completed: false,
        buffering: true,
        position: startTimeline,
        duration: timelineDuration ?? Duration.zero,
        seekable: false,
        buffer: startTimeline,
        tracks: const Tracks(),
        track: const TrackSelection(),
        bufferRanges: const [],
        hasRenderedFrame: false,
      ),
    );
    _positionMs = startTimeline.inMilliseconds;
    _emit(completedController, false);
    _emit(bufferingController, true);
    _emit(positionController, startTimeline);
    _emit(tracksController, _state.tracks);
    _emit(trackController, _state.track);
    _emit(playheadJumpController, startTimeline);

    // Stop whatever was playing; a new media URL makes libmdk unload it and
    // release its texture, so stop drawing that one now.
    _mdk.state = mdk.PlaybackState.stopped;
    textureId.value = null;
    final headers = media.headers;
    _mdk.setProperty(
      'avio.headers',
      headers == null || headers.isEmpty ? '' : headers.entries.map((e) => '${e.key}: ${e.value}\r\n').join(),
    );
    // The track manager picks the subtitle once the server's choice is known.
    _mdk.setMedia('', mdk.MediaType.subtitle);
    _mdk.activeSubtitleTracks = const [];
    _mdk.activeAudioTracks = const [0];
    _mdk.media = media.uri;

    _emit(fileStartedController, null);
    _emit(sourceStartedController, PlayerSourceStarted(generation));
    _startTicker();
    unawaited(_prepare(generation, startSourceMs, play));
  }

  Future<void> _prepare(int generation, int startSourceMs, bool play) async {
    final int result;
    try {
      result = await _mdk.prepare(position: startSourceMs, flags: const mdk.SeekFlag(mdk.SeekFlag.fromStart));
    } catch (e) {
      if (generation == _generation && !_disposed) _failLoad(generation, 'fvp prepare failed: $e');
      return;
    }
    if (generation != _generation || _disposed) return;
    if (result < 0) {
      _failLoad(generation, 'fvp could not open the media ($result)');
      return;
    }

    final info = _mdk.mediaInfo;
    _isLive = _isLive || _mdk.isLive;
    final duration = _timelineDuration ?? Duration(milliseconds: info.duration + _timelineOffsetMs);
    final seekable = !_isLive && info.duration > 0;
    _update(_state.copyWith(duration: duration, seekable: seekable));
    _emit(durationController, duration);
    _emit(seekableController, seekable);
    _publishTracks(info);
    _loaded = true;

    if ((info.audio?.isNotEmpty ?? false) || (info.video?.isNotEmpty ?? false)) {
      _emit(primaryMediaReadyController, null);
    }
    _emit(fileLoadedController, null);

    if (info.video?.isNotEmpty ?? false) {
      try {
        final size = await _mdk.textureSize;
        if (generation != _generation || _disposed) return;
        final id = await _mdk.updateTexture();
        if (generation != _generation || _disposed) return;
        videoSize.value = size;
        textureId.value = id >= 0 ? id : null;
      } catch (e, st) {
        appLogger.w('fvp: texture creation failed', error: e, stackTrace: st);
      }
    }
    if (generation != _generation || _disposed) return;

    if (play) _mdk.state = mdk.PlaybackState.playing;
    _setBuffering(false);
    _tick();
    _markFrameRendered(generation);
  }

  void _markFrameRendered(int generation) {
    if (!_state.hasRenderedFrame) _update(_state.copyWith(hasRenderedFrame: true));
    _emit(playbackRestartController, null);
    _emit(sourceReadyController, PlayerSourceReady(sourceId: generation, position: currentPosition));
  }

  void _failLoad(int generation, String message) {
    _setBuffering(false);
    _emit(errorController, PlayerError(message));
    _emit(logController, PlayerLog(level: PlayerLogLevel.error, prefix: 'fvp', text: message));
    _emit(fileLoadFailedController, null);
    _emit(sourceFailedController, PlayerSourceFailed(generation));
  }

  void _publishTracks(mdk.MediaInfo info) {
    final audio = <AudioTrack>[];
    for (final (i, stream) in (info.audio ?? const <mdk.AudioStreamInfo>[]).indexed) {
      audio.add(
        AudioTrack(
          id: '${i + 1}',
          title: cleanTrackMetadataValue(stream.metadata['title']),
          language: cleanTrackMetadataValue(stream.metadata['language']),
          codec: stream.codec.codec,
          channels: stream.codec.channels > 0 ? stream.codec.channels : null,
          sampleRate: stream.codec.sampleRate > 0 ? stream.codec.sampleRate : null,
          bitrate: stream.codec.bitRate > 0 ? stream.codec.bitRate : null,
        ),
      );
    }

    final subtitles = <SubtitleTrack>[];
    final embedded = info.subtitle ?? const <mdk.SubtitleStreamInfo>[];
    _embeddedSubtitleCount = embedded.length;
    for (final (i, stream) in embedded.indexed) {
      final codec = stream.codec.codec;
      subtitles.add(
        SubtitleTrack(
          id: '${i + 1}',
          title: cleanSubtitleTitle(stream.metadata['title'], codec: codec),
          language: cleanTrackMetadataValue(stream.metadata['language']),
          codec: codec,
        ),
      );
    }
    for (final (j, external) in _externalSubtitles.indexed) {
      subtitles.add(external.copyWith(id: '${embedded.length + j + 1}', isExternal: true));
    }

    final tracks = Tracks(audio: audio, subtitle: subtitles);
    final selection = TrackSelection(audio: audio.firstOrNull, subtitle: SubtitleTrack.off);
    _update(_state.copyWith(tracks: tracks, track: selection));
    _emit(tracksController, tracks);
    _emit(trackController, selection);
  }

  // ---------------------------------------------------------------------------
  // Transport

  @override
  Future<void> play() async {
    if (_disposed) return;
    if (_state.completed) _setCompleted(false);
    _mdk.state = mdk.PlaybackState.playing;
  }

  @override
  Future<void> pause() async {
    if (_disposed) return;
    _mdk.state = mdk.PlaybackState.paused;
  }

  @override
  Future<void> playOrPause() => _state.playing ? pause() : play();

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _generation++;
    _loaded = false;
    _mdk.state = mdk.PlaybackState.stopped;
    _setPlaying(false);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed || !_loaded) return;
    final generation = _generation;
    final sourceMs = (position.inMilliseconds - _timelineOffsetMs).clamp(0, 1 << 62);
    _emit(playheadJumpController, position);
    _setPosition(position.inMilliseconds);
    _setCompleted(false);
    final result = await _mdk.seek(position: sourceMs, flags: const mdk.SeekFlag(mdk.SeekFlag.fromStart));
    if (_disposed || generation != _generation) return;
    if (result < 0) {
      _tick();
      _emit(playheadJumpController, currentPosition);
      return;
    }
    _setPosition(result + _timelineOffsetMs);
    _markFrameRendered(generation);
  }

  @override
  Future<void> setNext(Media? media) async {}

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    _mdk.volume = volume / 100.0;
    _update(_state.copyWith(volume: volume));
    _emit(volumeController, volume);
  }

  @override
  Future<void> setRate(double rate) async {
    if (_disposed) return;
    _mdk.playbackRate = rate;
    _update(_state.copyWith(rate: rate));
    _emit(rateController, rate);
  }

  @override
  Future<void> setAudioDevice(AudioDevice device) async {}

  // ---------------------------------------------------------------------------
  // Tracks

  @override
  Future<void> selectAudioTrack(AudioTrack track) async {
    if (_disposed) return;
    if (track.id == AudioTrack.off.id) {
      _mdk.activeAudioTracks = const [];
      _setTrackSelection(_state.track.copyWith(audio: null));
      return;
    }
    final index = track.id == AudioTrack.auto.id ? 0 : (int.tryParse(track.id) ?? 1) - 1;
    if (index < 0) return;
    _mdk.activeAudioTracks = [index];
    _setTrackSelection(_state.track.copyWith(audio: _state.tracks.audio.elementAtOrNull(index)));
  }

  @override
  Future<void> selectSubtitleTrack(SubtitleTrack track) async {
    if (_disposed) return;
    if (track.id == SubtitleTrack.off.id || track.id == SubtitleTrack.auto.id) {
      _mdk.activeSubtitleTracks = const [];
      _setTrackSelection(_state.track.copyWith(subtitle: SubtitleTrack.off));
      return;
    }

    final listed =
        _state.tracks.subtitle.firstWhereOrNull((t) => t.id == track.id) ??
        _state.tracks.subtitle.firstWhereOrNull((t) => t.uri != null && t.uri == track.uri);
    final number = int.tryParse(listed?.id ?? track.id);

    if (number != null && number >= 1 && number <= _embeddedSubtitleCount) {
      if (_activeExternalSubtitleUri != null) {
        _mdk.setMedia('', mdk.MediaType.subtitle);
        _activeExternalSubtitleUri = null;
      }
      _mdk.activeSubtitleTracks = _subtitlesVisible ? [number - 1] : const [];
    } else {
      final uri = listed?.uri ?? track.uri;
      if (uri == null || uri.isEmpty) return;
      if (_activeExternalSubtitleUri != uri) {
        _mdk.setMedia(uri, mdk.MediaType.subtitle);
        _activeExternalSubtitleUri = uri;
      }
      // A container sidecar carries several tracks: its entries are listed in
      // file order, so this entry's position among them is its track index.
      final siblings = _state.tracks.subtitle.where((t) => t.isExternal && t.uri == uri).toList();
      final index = listed == null ? 0 : siblings.indexWhere((t) => t.id == listed.id);
      _mdk.activeSubtitleTracks = _subtitlesVisible ? [index < 0 ? 0 : index] : const [];
    }
    _setTrackSelection(_state.track.copyWith(subtitle: listed ?? track));
  }

  @override
  Future<void> selectSecondarySubtitleTrack(SubtitleTrack track) async {}

  void _setTrackSelection(TrackSelection selection) {
    _update(_state.copyWith(track: selection));
    _emit(trackController, selection);
  }

  Future<void> _applySubtitleVisibility(bool visible) async {
    _subtitlesVisible = visible;
    final current = _state.track.subtitle;
    if (!visible) {
      _mdk.activeSubtitleTracks = const [];
    } else if (current != null && current.id != SubtitleTrack.off.id) {
      await selectSubtitleTrack(current);
    }
  }

  // ---------------------------------------------------------------------------
  // mpv property translation

  static bool _truthy(String value) => const {'yes', 'true', '1', 'on'}.contains(value.toLowerCase());

  @override
  Future<void> setProperty(String name, String value) async {
    if (_disposed) return;
    switch (name) {
      case 'pause':
        return _truthy(value) ? pause() : play();
      case 'volume':
        final volume = double.tryParse(value);
        if (volume != null) await setVolume(volume);
      case 'speed':
        final rate = double.tryParse(value);
        if (rate != null) await setRate(rate);
      case 'mute':
        _mdk.mute = _truthy(value);
      case 'hwdec':
        final hardware = value != 'no';
        if (hardware != _hardwareDecoding) {
          _hardwareDecoding = hardware;
          _mdk.videoDecoders = _videoDecoders(hardware);
        }
      case 'aid':
        final track = value == 'no'
            ? AudioTrack.off
            : _state.tracks.audio.firstWhereOrNull((t) => t.id == value) ?? AudioTrack.auto;
        await selectAudioTrack(track);
      case 'sid':
        final track = value == 'no' || value == 'auto'
            ? SubtitleTrack.off
            : _state.tracks.subtitle.firstWhereOrNull((t) => t.id == value);
        if (track != null) await selectSubtitleTrack(track);
      case 'sub-visibility':
        await _applySubtitleVisibility(_truthy(value));
      default:
        _passiveProperties[name] = value;
    }
  }

  @override
  Future<String?> getProperty(String name) async {
    if (_disposed) return null;
    final info = _loaded ? _mdk.mediaInfo : null;
    final video = info?.video?.firstOrNull;
    final audioIndex = _mdk.activeAudioTracks.firstOrNull ?? 0;
    final audio = info?.audio?.elementAtOrNull(audioIndex);
    final hdr = switch (video?.codec.colorSpace) {
      mdk.ColorSpace.bt2100PQ => 'pq',
      mdk.ColorSpace.bt2100hlg => 'hlg',
      _ => null,
    };
    String? positive(num? v) => v == null || v <= 0 ? null : v.toString();
    return switch (name) {
      'time-pos' => (_sourcePositionMs / 1000.0).toString(),
      'duration' => info == null ? null : (info.duration / 1000.0).toString(),
      'pause' => _state.playing ? 'no' : 'yes',
      'mute' => _mdk.mute ? 'yes' : 'no',
      'volume' => _state.volume.toString(),
      'speed' => _state.rate.toString(),
      'playlist-pos' => _loaded ? '0' : '-1',
      'container-fps' || 'estimated-vf-fps' => positive(video?.codec.frameRate),
      'width' || 'dwidth' || 'video-params/w' || 'video-dec-params/w' => positive(video?.codec.width),
      'height' || 'dheight' || 'video-params/h' => positive(video?.codec.height),
      'video-codec' => video?.codec.codec,
      'video-bitrate' => positive(video?.codec.bitRate),
      'video-params/pixelformat' => video?.codec.formatName,
      'video-params/gamma' => hdr ?? (video == null ? null : 'bt.1886'),
      'video-params/primaries' => hdr == null ? (video == null ? null : 'bt.709') : 'bt.2020',
      'video-params/rotate' => video?.rotation.toString(),
      'audio-codec-name' => audio?.codec.codec,
      'audio-bitrate' => positive(audio?.codec.bitRate),
      'audio-params/samplerate' || 'current-tracks/audio/demux-samplerate' => positive(audio?.codec.sampleRate),
      'audio-params/hr-channels' || 'current-tracks/audio/demux-channel-count' => positive(audio?.codec.channels),
      'hwdec-current' => _hardwareDecoding ? 'auto' : 'no',
      _ => _passiveProperties[name],
    };
  }

  @override
  Future<void> setLogLevel(String level) async {
    _logThreshold = switch (level) {
      'no' || 'fatal' => PlayerLogLevel.fatal,
      'error' => PlayerLogLevel.error,
      'warn' => PlayerLogLevel.warn,
      'info' => PlayerLogLevel.info,
      'v' => PlayerLogLevel.verbose,
      'debug' => PlayerLogLevel.debug,
      _ => PlayerLogLevel.trace,
    };
    mdk.setGlobalOption('log', switch (_logThreshold) {
      PlayerLogLevel.fatal || PlayerLogLevel.error => mdk.LogLevel.error,
      PlayerLogLevel.warn => mdk.LogLevel.warning,
      PlayerLogLevel.info || PlayerLogLevel.verbose => mdk.LogLevel.info,
      PlayerLogLevel.debug => mdk.LogLevel.debug,
      PlayerLogLevel.trace => mdk.LogLevel.all,
    });
  }

  /// mpv commands (shaders, frame stepping, sub-seek, screenshots) have no
  /// libmdk counterpart here.
  @override
  Future<void> command(List<String> args) async {}

  @override
  Future<void> configureSubtitleFonts() async {
    final dir = await SubtitleFontLoader.loadSubtitleFont();
    if (dir == null || _disposed) return;
    mdk.setGlobalOption('subtitle.fonts.dir', dir);
    mdk.setGlobalOption('subtitle.fonts.file', path.join(dir, SubtitleFontLoader.fonts.first.fileName));
  }

  // ---------------------------------------------------------------------------
  // Platform features libmdk handles itself or this backend does not offer

  @override
  Future<void> awaitDisplayModeSwitch({int extraDelayMs = 0}) async {}

  @override
  VideoDecoderHold? holdVideoDecoderAtPreload() => null;

  @override
  Future<void> setAudioPassthrough(bool enabled) async {}

  @override
  Future<AudioRenderingMode?> getAudioRenderingMode() async => null;

  @override
  Future<void> setAudioNormalization(bool enabled) async {}

  @override
  Future<void> setAudioChannelLimit(
    AudioChannelLimit limit, {
    required int centerBoostDb,
    required bool normalize,
  }) async {}

  @override
  Future<bool> setVisible(bool visible, {bool restoreOnWindowVisible = false}) async => !_disposed;

  @override
  Future<void> updateFrame() async {}

  @override
  Future<bool> isHdrOutputSupported() async => false;

  @override
  Future<bool> setVideoFrameRate(
    double fps,
    int durationMs, {
    int extraDelayMs = 0,
    int videoWidth = 0,
    int videoHeight = 0,
    bool matchResolution = false,
  }) async => false;

  @override
  Future<void> clearVideoFrameRate() async {}

  @override
  Future<void> setSubtitleStyle({
    required double fontSize,
    required String textColor,
    required double borderSize,
    required String borderColor,
    required String bgColor,
    required int bgOpacity,
    int subtitlePosition = 100,
    bool bold = false,
    bool italic = false,
    bool anchorToScreen = false,
  }) async {}

  @override
  Future<void> setBoxFitMode(int mode) async => boxFitMode.value = mode;

  @override
  Future<void> setVideoZoom(double scale) async => videoZoom.value = scale;

  @override
  Future<Map<String, dynamic>> getStats() async => const {};

  @override
  Future<String> runtimePlayerType() async => playerType;

  @override
  Future<bool> requestAudioFocus() async => true;

  @override
  Future<void> abandonAudioFocus() async {}

  // ---------------------------------------------------------------------------
  // Teardown

  @override
  Future<void> dispose({bool preserveDisplayMode = false}) async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _ticker?.cancel();
    _ticker = null;
    if (identical(_active, this)) _active = null;
    for (final subscription in _mdkSubscriptions) {
      await subscription.cancel();
    }
    _mdkSubscriptions.clear();
    textureId.value = null;
    try {
      await _mdk.disposeAsync();
    } catch (e, st) {
      appLogger.w('fvp: dispose failed', error: e, stackTrace: st);
    }
    await _logSubscription?.cancel();
    await closeStreamControllers();
    textureId.dispose();
    videoSize.dispose();
    boxFitMode.dispose();
    videoZoom.dispose();
  }
}

part of '../../video_player_screen.dart';

/// The user's play, pause and rate presses, routed to the player.
extension _VideoPlayerTransportMethods on VideoPlayerScreenState {
  /// Presses do nothing once the player is shutting down.
  bool _canControlPlayback() => !_shuttingDown;

  /// Moving to another item does nothing once the player is shutting down.
  bool _canNavigateMediaItems() => !_shuttingDown;

  /// A user's play, pause or toggle.
  Future<void> _transportIntent(Player currentPlayer, TransportCommand command) => switch (command) {
    TransportCommand.play => _playWithPlaybackIntent(currentPlayer),
    TransportCommand.pause => _pauseWithPlaybackIntent(currentPlayer),
    TransportCommand.toggle => _playOrPauseWithPlaybackIntent(currentPlayer),
  };

  /// Applies a user-chosen rate. Every deliberate rate change (speed sheet,
  /// keyboard, long-press 2x, media controls) goes through here, serialized so
  /// a stale change never lands after a newer one.
  Future<void> _setPlaybackRate(double rate) {
    final currentPlayer = player;
    if (!mounted || currentPlayer == null) return Future<void>.value();
    final generation = _transitionGate.generation;
    final operation = ++_userRateOperation;
    final previous = _userRateMutation;
    final mutation = () async {
      await previous.catchError((Object error) {
        appLogger.w('Previous playback rate change failed', error: error);
      });
      if (!_isCurrentPlaybackGeneration(generation, currentPlayer) || operation != _userRateOperation) return;
      await currentPlayer.setRate(rate);
    }();
    _userRateMutation = mutation;
    return mutation;
  }
}

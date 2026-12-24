/// The playback engine behind the built-in video player.
///
/// [fvp] is the default on every platform, [mpv] is libmpv, and [exoPlayer]
/// exists on Android only.
enum PlayerEngine { fvp, mpv, exoPlayer }

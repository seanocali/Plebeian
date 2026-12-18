/// The playback engine behind the built-in video player.
///
/// [fvp] is the default on every platform. [mpv] keeps the original backends:
/// libmpv everywhere, with ExoPlayer still selectable on Android through
/// `SettingsService.useExoPlayer`.
enum PlayerEngine { fvp, mpv }

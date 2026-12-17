/// Base URL of the Plebeian server: the tracker OAuth proxy (`/auth`), log
/// uploads (`/logs`) and Discord posters (`/posters`). Watch Together rooms
/// run on Open Watch Party relays, not here.
///
/// Plebeian runs no server of its own yet: the placeholder host never
/// resolves, so these features fail cleanly. Build with
/// `--dart-define=PLEBEIAN_SERVER_URL=https://your.host` (see `server/`).
const String plebeianServerBaseUrl = String.fromEnvironment(
  'PLEBEIAN_SERVER_URL',
  defaultValue: 'https://ice.example.com',
);

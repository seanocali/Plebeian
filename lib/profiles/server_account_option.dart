import '../connection/connection.dart';
import 'active_profile_provider.dart';
import 'profile.dart';

typedef ServerAccountOption = ({Profile account, String subtitle});

List<ServerAccountOption> serverAccountOptions(ActiveProfileProvider accounts) => [
  for (final account in accounts.profiles)
    if (accounts.connectionForAccount(account) case final connection?)
      (
        account: account,
        subtitle: switch (connection) {
          JellyfinConnection(:final serverName, :final dialect) => '$serverName · ${dialect.productName}',
          PlexAccountConnection(:final servers) when servers.length == 1 => '${servers.single.name} · Plex',
          PlexAccountConnection(:final accountLabel) =>
            accountLabel == account.displayName ? 'Plex' : '$accountLabel · Plex',
        },
      ),
];

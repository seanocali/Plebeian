import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../../connection/connection_registry.dart';
import '../../connection/plex_account_setup.dart';
import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_binder.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/plex_home_service.dart';
import '../../profiles/profile_connection_registry.dart';
import '../../services/storage_service.dart';
import '../../utils/app_logger.dart';
import '../../media/media_backend.dart';
import '../../widgets/backend_badge.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../auth/plex_pin_auth_flow.dart';
import 'async_form_state_mixin.dart';

/// Add a Plex account to the [ConnectionRegistry].
///
/// [PlexPinAuthFlow] handles sign-in. The registered account's Plex Home
/// users are made available directly in the account switcher.
class AddPlexAccountScreen extends StatefulWidget {
  const AddPlexAccountScreen({super.key});

  @override
  State<AddPlexAccountScreen> createState() => _AddPlexAccountScreenState();
}

class _AddPlexAccountScreenState extends State<AddPlexAccountScreen> with AsyncFormStateMixin {
  Future<void> _onTokenReceived(String token) async {
    // On failure runAsync stores the mapped error in [errorText]; returning
    // normally lets PlexPinAuthFlow drop back to its initial buttons so this
    // screen's inline error is the single surface for the failure.
    await runAsync<bool>(
      () async {
        final connRegistry = context.read<ConnectionRegistry>();
        final pcRegistry = context.read<ProfileConnectionRegistry>();
        final plexHome = context.read<PlexHomeService>();
        final storage = context.read<StorageService>();
        final registration = await registerPlexAccountFromToken(
          token: token,
          connections: connRegistry,
          profileConnections: pcRegistry,
          storage: storage,
          plexHome: plexHome,
        );
        if (!mounted) return false;
        await _rebindActiveIfUses(registration.connection.id);
        if (!mounted) return false;
        Navigator.of(context).pop(true);
        return true;
      },
      errorMapper: (e) {
        appLogger.e('Failed to register Plex account', error: e);
        return t.addServer.failedToRegisterAccount(error: e.toString());
      },
    );
  }

  Future<void> _rebindActiveIfUses(String connectionId) async {
    final activeProvider = context.read<ActiveProfileProvider>();
    await activeProvider.initialize();
    if (!mounted) return;

    final active = activeProvider.active;
    if (active == null || active.parentConnectionId != connectionId) return;
    // The user just signed in, so a protected Plex Home profile may ask for
    // its PIN: minting a token from the new account token needs `/switch`,
    // which a passive rebind suppresses once the session has bound (#2904).
    final binder = context.read<ActiveProfileBinder>()..markUserInitiatedActivation(active.id);
    await binder.rebindActive();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FocusedScrollScaffold(
      title: Text(t.addServer.addPlexTitle),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: .fromLTRB(24, 24, 24, 24 + MediaQuery.paddingOf(context).bottom),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    PlexPinAuthFlow(
                      onTokenReceived: _onTokenReceived,
                      initialButtonsBuilder: (context, browser, qr, busy) => Column(
                        mainAxisSize: .min,
                        crossAxisAlignment: .stretch,
                        children: [
                          FocusableButton(
                            useBackgroundFocus: true,
                            onPressed: busy || this.busy ? null : browser,
                            child: FilledButton.icon(
                              onPressed: busy || this.busy ? null : browser,
                              icon: const BackendBadge(backend: MediaBackend.plex, size: 18),
                              label: Text(t.auth.signInWithPlex),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FocusableButton(
                            useBackgroundFocus: true,
                            onPressed: busy || this.busy ? null : qr,
                            child: OutlinedButton.icon(
                              onPressed: busy || this.busy ? null : qr,
                              icon: const AppIcon(Icons.qr_code, fill: 1),
                              label: Text(t.auth.showQRCode),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...buildInlineError(theme, gap: 16, center: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_activation.dart';
import '../../profiles/profile_avatar.dart';
import '../../profiles/server_account_option.dart';
import '../../services/app_exit_service.dart';
import '../../utils/dialogs.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/profile_switching_overlay.dart';
import '../settings/add_connection_screen.dart';
import 'profile_teardown.dart';

class AccountSwitchScreen extends StatefulWidget {
  const AccountSwitchScreen({super.key, this.requireSelection = false});

  final bool requireSelection;

  @override
  State<AccountSwitchScreen> createState() => _AccountSwitchScreenState();
}

class _AccountSwitchScreenState extends State<AccountSwitchScreen> {
  bool _switching = false;

  Future<void> _select(Profile account) async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      final switched = await switchProfileFromUi(context, account);
      if (mounted && switched) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _addAccount() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const AddConnectionScreen()));
    if (mounted && widget.requireSelection) {
      final accounts = context.read<ActiveProfileProvider>();
      if (accounts.active != null && await accounts.awaitBindingSettle() && mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.common.logout,
      message: t.messages.logoutConfirm,
      confirmText: t.common.logout,
      isDestructive: true,
    );
    if (confirmed && mounted) await logoutAllProfiles(context);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<ActiveProfileProvider>();
    return PopScope(
      canPop: !widget.requireSelection && !_switching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.requireSelection && !_switching) unawaited(AppExitService.requestExit());
      },
      child: Stack(
        children: [
          FocusedScrollScaffold(
            title: Text(t.connections.switchAccount),
            automaticallyImplyLeading: !widget.requireSelection,
            onBackPressed: widget.requireSelection
                ? () {
                    if (!_switching) unawaited(AppExitService.requestExit());
                  }
                : null,
            slivers: [
              SliverList.list(
                children: [
                  for (final option in serverAccountOptions(accounts))
                    FocusableListTile(
                      key: ValueKey(option.account.id),
                      title: Text(option.account.displayName),
                      subtitle: Text(option.subtitle),
                      leading: ProfileAvatar(profile: option.account, size: 32),
                      selected: option.account.id == accounts.activeId,
                      enabled: !_switching,
                      onTap: () => unawaited(_select(option.account)),
                    ),
                  FocusableListTile(
                    title: Text(t.connections.addConnection),
                    leading: const AppIcon(Icons.add),
                    enabled: !_switching,
                    onTap: () => unawaited(_addAccount()),
                  ),
                  if (!widget.requireSelection && accounts.profiles.isNotEmpty)
                    FocusableListTile(
                      title: Text(t.common.logout),
                      leading: const AppIcon(Icons.logout),
                      enabled: !_switching,
                      onTap: () => unawaited(_signOut()),
                    ),
                ],
              ),
            ],
          ),
          if (_switching) const ProfileSwitchingOverlay(),
        ],
      ),
    );
  }
}

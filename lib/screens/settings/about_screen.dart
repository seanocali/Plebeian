import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/app_icon.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/settings_section.dart';
import '../../i18n/strings.g.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/stock_material_theme.dart';
import '../../utils/app_licenses.dart';
import '../../utils/app_version.dart';
import 'licenses_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static final Future<AppVersion> _appVersionFuture = AppVersion.current();

  @override
  Widget build(BuildContext context) {
    final appName = t.app.title;

    return FutureBuilder<AppVersion>(
      future: _appVersionFuture,
      builder: (context, snapshot) {
        final appVersion = snapshot.data?.displayVersion;
        return StockMaterialTheme(
          child: FocusedScrollScaffold(
            title: Text(t.about.title),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Center(
                      child: Column(
                        children: [
                          const SizedBox(height: 24),
                          SvgPicture.asset(
                            Theme.of(context).brightness == Brightness.dark
                                ? 'assets/brand/plebeian-logo.svg'
                                : 'assets/brand/plebeian-logo-dark.svg',
                            semanticsLabel: appName,
                            width: 260,
                            height: 78,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            // Blank while loading or when the platform can't report it; the line keeps its height.
                            appVersion == null ? '' : t.about.versionLabel(version: appVersion),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tokens(context).textMuted),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                    Text(plebeianCredit, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 32),

                    SettingsGroup(
                      margin: EdgeInsets.zero,
                      children: [
                        FocusableListTile(
                          leading: const AppIcon(Icons.description, fill: 1),
                          title: Text(t.about.openSourceLicenses),
                          subtitle: Text(t.about.viewLicensesDescription),
                          trailing: const AppIcon(Icons.chevron_right, fill: 1),
                          onTap: () {
                            Navigator.push(context, MaterialPageRoute(builder: (context) => const LicensesScreen()));
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

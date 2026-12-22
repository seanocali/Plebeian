import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';

import '../mixins/disposable_change_notifier_mixin.dart';
import '../services/settings_binding_owner.dart';
import '../services/settings_service.dart';
import '../theme/design_theme.dart';

/// Supplies the app's theme for the selected design language and artwork corners.
/// The app is dark whatever the device's light/dark setting.
class ThemeProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  late final SettingsBindingOwner _settingsBinding;
  DesignLanguage _designLanguage = DesignLanguage.auto;
  bool _roundCorners = true;

  ThemeProvider() {
    final loaded = SettingsService.instanceOrNull;
    if (loaded != null) {
      _designLanguage = loaded.read(SettingsService.designLanguage);
      _roundCorners = loaded.read(SettingsService.trendyRoundCorners);
    }
    _settingsBinding = SettingsBindingOwner(
      prefs: [SettingsService.designLanguage, SettingsService.trendyRoundCorners],
      onRefresh: (service) {
        final language = service.read(SettingsService.designLanguage);
        final roundCorners = service.read(SettingsService.trendyRoundCorners);
        if (_designLanguage == language && _roundCorners == roundCorners) return;
        _designLanguage = language;
        _roundCorners = roundCorners;
        safeNotifyListeners();
      },
    );
    unawaited(_settingsBinding.bind());
  }

  DesignLanguage get designLanguage => _designLanguage;

  ThemeData get theme => designTheme(Brightness.dark, designLanguage: _designLanguage, roundCorners: _roundCorners);

  @override
  void dispose() {
    _settingsBinding.dispose();
    super.dispose();
  }
}

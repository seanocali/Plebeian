import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show windowManager;

import '../mixins/disposable_change_notifier_mixin.dart';
import '../services/native_window_service.dart';
import '../services/settings_binding_owner.dart';
import '../services/settings_service.dart';
import '../theme/design_theme.dart';
import '../utils/app_logger.dart';

/// Supplies the selected design language and tracks the platform's brightness
/// so the native window frame follows the app's rendering.
class ThemeProvider extends ChangeNotifier with DisposableChangeNotifierMixin, WidgetsBindingObserver {
  late final SettingsBindingOwner _settingsBinding;
  DesignLanguage _designLanguage = DesignLanguage.auto;
  bool? _windowChromeDark;

  ThemeProvider() {
    final loaded = SettingsService.instanceOrNull;
    if (loaded != null) _designLanguage = loaded.read(SettingsService.designLanguage);
    _settingsBinding = SettingsBindingOwner(
      prefs: [SettingsService.designLanguage],
      onRefresh: (service) {
        final next = service.read(SettingsService.designLanguage);
        if (_designLanguage == next) return;
        _designLanguage = next;
        safeNotifyListeners();
      },
    );
    unawaited(_settingsBinding.bind());
    WidgetsBinding.instance.addObserver(this);
    _syncWindowChrome();
  }

  DesignLanguage get designLanguage => _designLanguage;

  ThemeData get lightTheme => designTheme(Brightness.light, designLanguage: designLanguage);
  ThemeData get darkTheme => designTheme(Brightness.dark, designLanguage: designLanguage);

  @override
  void didChangePlatformBrightness() {
    _syncWindowChrome();
    safeNotifyListeners();
  }

  @override
  void dispose() {
    _settingsBinding.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Match the native Windows/Linux title bar to the platform brightness.
  static void applyWindowChromeBrightness(bool dark) {
    final Future<void> applied;
    if (Platform.isLinux) {
      applied = windowManager.setBrightness(dark ? Brightness.dark : Brightness.light);
    } else if (Platform.isWindows) {
      applied = NativeWindowService.setDarkMode(dark);
    } else {
      return;
    }
    unawaited(
      applied.catchError((Object error, StackTrace stackTrace) {
        appLogger.d('Window frame theme not applied', error: error, stackTrace: stackTrace);
      }),
    );
  }

  void _syncWindowChrome() {
    if (isDisposed) return;
    final dark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    if (_windowChromeDark == dark) return;
    _windowChromeDark = dark;
    applyWindowChromeBrightness(dark);
  }
}

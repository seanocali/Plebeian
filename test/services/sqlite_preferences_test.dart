import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:plebeian/database/sqlite_preferences.dart';
import 'package:plebeian/services/base_shared_preferences_service.dart';
import 'package:plebeian/services/credential_vault.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late File file;
  late SqlitePreferences backend;

  setUp(() async {
    resetSharedPreferencesForTest();
    final directory = await Directory.systemTemp.createTemp('plebeian_preferences_');
    file = File(p.join(directory.path, 'preferences.sqlite'));
    backend = SqlitePreferences(file);
    SharedPreferencesAsyncPlatform.instance = backend;
    addTearDown(() async {
      CredentialVault.resetKeyForTesting();
      await backend.close();
      await directory.delete(recursive: true);
    });
  });

  test('settings, sessions and the server credential key survive reopening the database', () async {
    final settings = await SettingsService.getInstance();
    await settings.prefs.setString('theme', 'dark');
    await settings.prefs.setBool('download_on_wifi_only', true);
    await settings.prefs.setStringList('test_list', ['one', 'two']);
    await settings.prefs.setString('user_profile_trakt_session', 'test-session');
    final encrypted = await CredentialVault.protect('test-server-token');

    await backend.close();
    backend = SqlitePreferences(file);
    SharedPreferencesAsyncPlatform.instance = backend;
    BaseSharedPreferencesService.resetForTesting();
    SettingsService.resetForTesting();
    CredentialVault.resetKeyForTesting();

    final reopened = await SettingsService.getInstance();
    expect(reopened.prefs.getString('theme'), 'dark');
    expect(reopened.prefs.getBool('download_on_wifi_only'), isTrue);
    expect(reopened.prefs.getStringList('test_list'), ['one', 'two']);
    expect(reopened.prefs.getString('user_profile_trakt_session'), 'test-session');
    expect(await CredentialVault.reveal(encrypted), 'test-server-token');
  });

  test('two store instances preserve unrelated writes and settle on one key', () async {
    const options = SharedPreferencesOptions();
    await backend.setInt('old_setting', 1, options);
    final other = SqlitePreferences(file);
    addTearDown(other.close);

    final keys = await Future.wait([
      backend.getOrCreateString('test_vault_key', () => 'first'),
      other.getOrCreateString('test_vault_key', () => 'second'),
    ]);
    expect(keys.first, keys.last);

    await Future.wait([
      backend.setDouble('first_setting', 1.5, options),
      other.setDouble('second_setting', 2.5, options),
    ]);
    final preferences = SharedPreferencesAsync();
    await preferences.clear(allowList: {'old_setting', 'missing'});
    expect(await preferences.getAll(), {'test_vault_key': keys.first, 'first_setting': 1.5, 'second_setting': 2.5});
  });
}

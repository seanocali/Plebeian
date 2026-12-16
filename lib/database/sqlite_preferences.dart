import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Keeps the app's existing typed preference API over a SQLite store. The
/// file is separate from the main database, which holds encrypted server and
/// profile tokens, so an export of that database still excludes the vault key.
final class SqlitePreferences extends SharedPreferencesAsyncPlatform {
  SqlitePreferences(File file)
    : _database = _PreferencesDatabase(
        NativeDatabase.createInBackground(
          file,
          setup: (db) {
            db.execute('PRAGMA busy_timeout = 5000');
            db.execute('PRAGMA synchronous = FULL');
          },
        ),
      );

  final _PreferencesDatabase _database;

  static Future<SqlitePreferences> openDefault() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return SqlitePreferences(File(p.join(directory.path, 'preferences.sqlite')));
  }

  Future<void> close() => _database.close();

  Future<Object?> _get(String key) async {
    final row = await _database
        .customSelect('SELECT value FROM preferences WHERE key = ?', variables: [Variable<String>(key)])
        .getSingleOrNull();
    return row == null ? null : _decode(row.read<String>('value'));
  }

  Future<void> _set(String key, Object value) => _database.customStatement(
    'INSERT INTO preferences (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
    [key, _encode(value)],
  );

  /// If two instances start with no vault key, both must use the same
  /// committed key before either encrypts any credentials.
  Future<String> getOrCreateString(String key, String Function() create) async {
    final existing = await _get(key) as String?;
    if (existing != null && existing.isNotEmpty) return existing;

    final candidate = create();
    return _database.transaction(() async {
      await _database.customStatement(
        'INSERT INTO preferences (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value WHERE preferences.value = ?',
        [key, _encode(candidate), _encode('')],
      );
      return (await _get(key)) as String;
    });
  }

  static String _encode(Object value) =>
      jsonEncode(value is double && !value.isFinite ? {'double': value.toString()} : value);

  static Object _decode(String encoded) => switch (jsonDecode(encoded)) {
    final List<Object?> values => values.cast<String>(),
    {'double': final String value} => double.parse(value),
    final Object value => value,
    null => throw const FormatException('Missing SQLite preference value'),
  };

  @override
  Future<void> setString(String key, String value, SharedPreferencesOptions options) => _set(key, value);

  @override
  Future<void> setBool(String key, bool value, SharedPreferencesOptions options) => _set(key, value);

  @override
  Future<void> setDouble(String key, double value, SharedPreferencesOptions options) => _set(key, value);

  @override
  Future<void> setInt(String key, int value, SharedPreferencesOptions options) => _set(key, value);

  @override
  Future<void> setStringList(String key, List<String> value, SharedPreferencesOptions options) => _set(key, value);

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) async => await _get(key) as String?;

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async => await _get(key) as bool?;

  @override
  Future<double?> getDouble(String key, SharedPreferencesOptions options) async => await _get(key) as double?;

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) async => await _get(key) as int?;

  @override
  Future<List<String>?> getStringList(String key, SharedPreferencesOptions options) async =>
      await _get(key) as List<String>?;

  @override
  Future<void> clear(ClearPreferencesParameters parameters, SharedPreferencesOptions options) async {
    final keys = parameters.filter.allowList;
    if (keys == null) {
      await _database.customStatement('DELETE FROM preferences');
      return;
    }
    await _database.batch((batch) {
      for (final key in keys) {
        batch.customStatement('DELETE FROM preferences WHERE key = ?', [key]);
      }
    });
  }

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    final keys = parameters.filter.allowList;
    final rows = await _database.customSelect('SELECT key, value FROM preferences').get();
    return {
      for (final row in rows)
        if (keys == null || keys.contains(row.read<String>('key')))
          row.read<String>('key'): _decode(row.read<String>('value')),
    };
  }

  @override
  Future<Set<String>> getKeys(GetPreferencesParameters parameters, SharedPreferencesOptions options) async {
    final keys = parameters.filter.allowList;
    final rows = await _database.customSelect('SELECT key FROM preferences').get();
    final storedKeys = rows.map((row) => row.read<String>('key'));
    return storedKeys.where((key) => keys == null || keys.contains(key)).toSet();
  }
}

final class _PreferencesDatabase extends GeneratedDatabase {
  _PreferencesDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) =>
        customStatement('CREATE TABLE IF NOT EXISTS preferences (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)'),
  );
}

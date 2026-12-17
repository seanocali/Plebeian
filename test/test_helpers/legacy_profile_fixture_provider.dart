import 'package:plebeian/profiles/active_profile_provider.dart';
import 'package:plebeian/profiles/profile.dart';
import 'package:plebeian/profiles/profile_registry.dart';
import 'package:plebeian/services/storage_service.dart';

/// Supplies old identity fixtures to tests of the shared binding and switch
/// machinery. Production selection uses authenticated server accounts.
class LegacyProfileFixtureProvider extends ActiveProfileProvider {
  LegacyProfileFixtureProvider({
    required super.registry,
    required super.plexHome,
    required super.connections,
    required super.profileConnections,
    required StorageService storage,
    super.activeProfileIdWriter,
  }) : _fixtureRegistry = registry,
       _fixtureStorage = storage,
       super(storage: storage);

  final ProfileRegistry _fixtureRegistry;
  final StorageService _fixtureStorage;
  final _fixtures = <String, Profile>{};

  @override
  Future<void> initialize() async {
    _fixtures.addEntries((await _fixtureRegistry.list()).map((profile) => MapEntry(profile.id, profile)));
    await super.initialize();
  }

  @override
  Future<bool> activate(Profile profile, {String? pin}) {
    if (profile.isLocal) _fixtures[profile.id] = profile;
    return super.activate(profile, pin: pin);
  }

  @override
  Profile? get active => super.active ?? _fixtures[_fixtureStorage.getActiveProfileId()];

  @override
  String? get activeId => active?.id;

  @override
  List<Profile> get profiles {
    final live = super.profiles;
    final ids = {for (final profile in live) profile.id};
    return [...live, ..._fixtures.values.where((profile) => !ids.contains(profile.id))];
  }

  @override
  bool get hasMultipleProfiles => profiles.length > 1;
}

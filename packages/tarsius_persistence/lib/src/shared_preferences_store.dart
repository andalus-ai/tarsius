import 'package:tarsius_core/tarsius_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-secret data store backed by `shared_preferences` (all platforms incl. web).
class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore(this._prefs);
  final SharedPreferences _prefs;

  static Future<SharedPreferencesStore> create() async =>
      SharedPreferencesStore(await SharedPreferences.getInstance());

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> delete(String key) => _prefs.remove(key);
}

import 'package:shared_preferences/shared_preferences.dart';

/// Persists auth tokens and small UI preferences.
/// (shared_preferences works on Android, iOS and Web – fine for a local project.)
class TokenStorage {
  TokenStorage(this._prefs);

  final SharedPreferences _prefs;

  static const _access = 'auth.accessToken';
  static const _refresh = 'auth.refreshToken';

  String? get accessToken => _prefs.getString(_access);
  String? get refreshToken => _prefs.getString(_refresh);
  bool get hasSession => refreshToken != null;

  Future<void> save({required String accessToken, required String refreshToken}) async {
    await _prefs.setString(_access, accessToken);
    await _prefs.setString(_refresh, refreshToken);
  }

  Future<void> clear() async {
    await _prefs.remove(_access);
    await _prefs.remove(_refresh);
  }
}

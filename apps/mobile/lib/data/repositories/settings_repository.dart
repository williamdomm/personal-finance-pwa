import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `auto` = dark from 18:00 to 06:00 (FR-091).
enum ThemePref { auto, light, dark }

/// User preferences (shared_preferences).
class SettingsRepository extends ChangeNotifier {
  SettingsRepository(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  /// Removes the Apps Script URL and key that earlier versions kept in secure storage.
  Future<void> load() async {
    // The floating bubble was removed (hold the bar's "+" for voice); drop its old prefs.
    await _prefs.remove('bubble');
    await _prefs.remove('bubblePos');
    await _secure.delete(key: 'sync_url');
    await _secure.delete(key: 'sync_key');
  }

  /// `vi` | `en` | empty = follow the phone.
  String get language => _prefs.getString('lang') ?? '';
  Future<void> setLanguage(String v) => _set('lang', v);

  ThemePref get theme => ThemePref.values.asNameMap()[_prefs.getString('theme')] ?? ThemePref.auto;
  Future<void> setTheme(ThemePref v) => _set('theme', v.name);

  String? get defaultWallet => _prefs.getString('defaultWallet');
  Future<void> setDefaultWallet(String id) => _set('defaultWallet', id);

  /// Ask for fingerprint / face (or the phone's PIN) when the app opens (FR-098).
  bool get appLock => _prefs.getBool('appLock') ?? false;
  Future<void> setAppLock(bool v) => _setBool('appLock', v);

  bool get aiEnabled => _prefs.getBool('ai') ?? true;
  Future<void> setAiEnabled(bool v) => _setBool('ai', v);

  /// `quick` | `manual` – last used mode of the add sheet (FR-010).
  String get addMode => _prefs.getString('quickMode') ?? 'quick';
  Future<void> setAddMode(String v) => _set('quickMode', v);

  Future<void> _set(String k, String v) async {
    await _prefs.setString(k, v);
    notifyListeners();
  }

  Future<void> _setBool(String k, bool v) async {
    await _prefs.setBool(k, v);
    notifyListeners();
  }
}

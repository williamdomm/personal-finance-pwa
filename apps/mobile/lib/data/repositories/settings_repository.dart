import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the ledger syncs: the user's Google account (Firestore) or their own Apps Script + Sheet.
enum SyncProvider { firebase, sheets }

/// `auto` = dark from 18:00 to 06:00 (FR-091).
enum ThemePref { auto, light, dark }

/// Where the floating "+" bubble sits: side + vertical position as a fraction of the screen.
class BubblePos {
  const BubblePos(this.right, this.y);
  final bool right;
  final double y;
  static const initial = BubblePos(true, 0.62);
}

/// User preferences (shared_preferences) and sync credentials (secure storage, NFR-014).
class SettingsRepository extends ChangeNotifier {
  SettingsRepository(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  String _syncUrl = '';
  String _syncKey = '';

  Future<void> load() async {
    _syncUrl = await _secure.read(key: 'sync_url') ?? '';
    _syncKey = await _secure.read(key: 'sync_key') ?? '';
  }

  /// `vi` | `en` | empty = follow the phone.
  String get language => _prefs.getString('lang') ?? '';
  Future<void> setLanguage(String v) => _set('lang', v);

  ThemePref get theme => ThemePref.values.asNameMap()[_prefs.getString('theme')] ?? ThemePref.auto;
  Future<void> setTheme(ThemePref v) => _set('theme', v.name);

  String? get defaultWallet => _prefs.getString('defaultWallet');
  Future<void> setDefaultWallet(String id) => _set('defaultWallet', id);

  bool get aiEnabled => _prefs.getBool('ai') ?? true;
  Future<void> setAiEnabled(bool v) => _setBool('ai', v);

  bool get bubbleEnabled => _prefs.getBool('bubble') ?? true;
  Future<void> setBubbleEnabled(bool v) => _setBool('bubble', v);

  BubblePos get bubblePos {
    final raw = _prefs.getString('bubblePos');
    if (raw == null) return BubblePos.initial;
    try {
      final j = jsonDecode(raw) as Map<String, Object?>;
      return BubblePos(j['right'] == true, (j['y'] as num).toDouble().clamp(0.0, 1.0));
    } catch (_) {
      return BubblePos.initial;
    }
  }

  Future<void> setBubblePos(BubblePos? p) async {
    if (p == null) {
      await _prefs.remove('bubblePos');
    } else {
      await _prefs.setString('bubblePos', jsonEncode({'right': p.right, 'y': p.y}));
    }
    notifyListeners();
  }

  /// `quick` | `manual` – last used mode of the add sheet (FR-010).
  String get addMode => _prefs.getString('quickMode') ?? 'quick';
  Future<void> setAddMode(String v) => _set('quickMode', v);

  /// Defaults to the Sheet when one is already connected (v1 users), else the Google account.
  SyncProvider get syncProvider =>
      SyncProvider.values.asNameMap()[_prefs.getString('syncProvider')] ?? (syncReady ? SyncProvider.sheets : SyncProvider.firebase);
  Future<void> setSyncProvider(SyncProvider p) => _set('syncProvider', p.name);

  String get syncUrl => _syncUrl;
  String get syncKey => _syncKey;
  bool get syncReady => _syncUrl.isNotEmpty && _syncKey.isNotEmpty;

  Future<void> setSync(String url, String key) async {
    _syncUrl = url;
    _syncKey = key;
    await _secure.write(key: 'sync_url', value: url);
    await _secure.write(key: 'sync_key', value: key);
    notifyListeners();
  }

  Future<void> _set(String k, String v) async {
    await _prefs.setString(k, v);
    notifyListeners();
  }

  Future<void> _setBool(String k, bool v) async {
    await _prefs.setBool(k, v);
    notifyListeners();
  }
}

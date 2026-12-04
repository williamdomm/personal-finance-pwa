import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:on_device_ai/on_device_ai.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/ledger_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/sync_repository.dart';
import '../../../data/services/ai/cloud_ai_service.dart';
import '../../../data/services/ai/on_device_ai_service.dart';
import '../../../data/services/notifications/bank_notification_service.dart';
import '../../../domain/models/ledger.dart';
import '../../../domain/models/records.dart';
import '../../../utils/dates.dart';
import '../../core/view_model.dart';

/// Status of online AI (Gemini through Firebase AI Logic).
enum CloudAiStatus { needSignIn, offline, ready, notConfigured, unavailable }

enum WalletError { name, duplicate, inUse }

enum CategoryError { name, duplicate, inUse }

/// Settings screen: appearance, preferences, sync, AI, bank notifications, wallets,
/// categories, budgets and backup (FR-030–FR-033, FR-061, FR-080–FR-084, FR-090–FR-092).
class SettingsViewModel extends DerivedViewModel {
  SettingsViewModel(this._ledger, this._settings, this._sync, this._auth, this._ai, this._cloudAi, this._notifications)
      : super([_ledger, _settings, _sync, _auth]);

  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final SyncRepository _sync;
  final AuthRepository _auth;
  final OnDeviceAiService _ai;
  final CloudAiService _cloudAi;
  final BankNotificationService _notifications;

  Ledger get ledger => _ledger.ledger;

  /* ---------- Appearance & preferences ---------- */
  String get language => _settings.language;
  Future<void> setLanguage(String v) => _settings.setLanguage(v);
  ThemePref get theme => _settings.theme;
  Future<void> setTheme(ThemePref v) => _settings.setTheme(v);
  String get defaultWallet => ledger.defaultWallet(_settings.defaultWallet);
  Future<void> setDefaultWallet(String id) => _settings.setDefaultWallet(id);
  bool get bubbleEnabled => _settings.bubbleEnabled;
  Future<void> setBubbleEnabled(bool v) => _settings.setBubbleEnabled(v);
  Future<void> resetBubble() async {
    await _settings.setBubblePos(null);
    await _settings.setBubbleEnabled(true);
  }

  /* ---------- Account & sync ---------- */
  bool get signedIn => _auth.signedIn;
  String get accountEmail => _auth.email;
  String get accountName => _auth.name;
  int get lastSync => _sync.lastSync;
  int get pending => _sync.pending;
  String get syncError => _sync.lastError;
  bool get online => _sync.online;

  /// False when the user cancelled the account picker.
  Future<bool> signIn() => _sync.signIn();
  Future<void> signOut({required bool keepData}) => _sync.signOut(keepData: keepData);
  Future<int> syncNow() => _sync.sync(manual: true);

  /// Last Apps Script URL / key used (v1), to pre-fill the one-time Sheet import.
  String get sheetUrl => _settings.syncUrl;
  String get sheetKey => _settings.syncKey;
  Future<int> importFromSheet(String url, String key) => _sync.importFromSheet(url, key);

  /* ---------- AI ---------- */
  bool get aiEnabled => _settings.aiEnabled;
  Future<void> setAiEnabled(bool v) => _settings.setAiEnabled(v);
  Future<AiModelStatus> onDeviceStatus() => _ai.status();
  Future<void> downloadModel() => _ai.download();
  String get cloudModel => CloudAiService.defaultModel;

  Future<CloudAiStatus> cloudStatus() async {
    if (!signedIn) return CloudAiStatus.needSignIn;
    if (!online) return CloudAiStatus.offline;
    try {
      await _cloudAi.check();
      return CloudAiStatus.ready;
    } on CloudAiException catch (e) {
      return e.kind == CloudAiError.notConfigured ? CloudAiStatus.notConfigured : CloudAiStatus.unavailable;
    } catch (_) {
      return CloudAiStatus.unavailable;
    }
  }

  /* ---------- Bank notifications ---------- */
  bool get notificationsSupported => _notifications.supported;
  Future<bool?> notificationsEnabled() => _notifications.isEnabled();
  Future<void> openNotificationSettings() => _notifications.openSettings();

  /* ---------- Wallets ---------- */
  int walletBalance(String id) => ledger.walletBalance(id);

  /// [displayName] resolves localised seed names, so an unchanged seed name keeps following the language.
  Future<WalletError?> saveWallet(Wallet? old, String name, int initial, String icon, String Function(String id) displayName) async {
    var n = name.trim();
    if (n.isEmpty) return WalletError.name;
    if (old != null && n == displayName(old.id)) n = old.name;
    final dup = ledger.wallets.any((x) => (x.name == n || displayName(x.id) == n) && x.id != old?.id);
    if (dup) return WalletError.duplicate;
    await _ledger.saveWallet((old ?? Wallet(id: '', name: n, updatedAt: 0))
        .copyWith(name: n, initial: initial, icon: icon.trim().isEmpty ? '💳' : icon.trim()));
    return null;
  }

  Future<WalletError?> deleteWallet(String id) async {
    if (ledger.transactions.any((t) => t.walletId == id || t.toWalletId == id)) return WalletError.inUse;
    await _ledger.deleteWallet(id);
    return null;
  }

  /* ---------- Categories ---------- */
  bool categoryUsed(String id) => ledger.transactions.any((t) => t.categoryId == id);

  Future<CategoryError?> saveCategory(Category? old, String name, EntryType type, String icon, String color,
      String Function(String id) displayName) async {
    var n = name.trim();
    if (n.isEmpty) return CategoryError.name;
    if (old != null && n == displayName(old.id)) n = old.name;
    final dup = ledger.categories.any((x) => (x.name == n || displayName(x.id) == n) && x.id != old?.id);
    if (dup) return CategoryError.duplicate;
    await _ledger.saveCategory((old ?? Category(id: '', name: n, type: type, updatedAt: 0)).copyWith(
      name: n,
      type: old != null && categoryUsed(old.id) ? old.type : type,
      icon: icon.trim().isEmpty ? '📦' : icon.trim(),
      color: color,
    ));
    return null;
  }

  Future<CategoryError?> deleteCategory(String id) async {
    if (categoryUsed(id)) return CategoryError.inUse;
    await _ledger.deleteCategory(id);
    return null;
  }

  /* ---------- Budgets ---------- */
  /// Expense categories without a budget (plus the one being edited).
  List<Category> budgetCategories(Budget? editing) {
    final used = ledger.budgets.where((b) => b.id != editing?.id).map((b) => b.categoryId).toSet();
    return ledger.categoriesOf(EntryType.expense).where((c) => !used.contains(c.id)).toList();
  }

  Future<void> saveBudget(Budget? old, String categoryId, int limit) => _ledger.saveBudget(
      (old ?? Budget(id: '', categoryId: categoryId, limit: limit, updatedAt: 0)).copyWith(categoryId: categoryId, limit: limit));

  Future<void> deleteBudget(String id) => _ledger.deleteBudget(id);

  /* ---------- Backup ---------- */
  /// Writes the backup JSON to a temporary file and opens the share sheet (save to Drive, Files…).
  Future<void> exportBackup() async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/personal-finance-backup-${todayIso()}.json');
    await file.writeAsString(jsonEncode(_ledger.exportBackup()));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/json')]));
  }

  /// Returns the number of imported rows, or null when the user cancelled.
  Future<int?> importBackup() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final file = picked.singleOrNull;
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map) throw const FormatException();
    return _ledger.importBackup(data.cast<String, Object?>());
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../services/database/app_database.dart';
import '../services/firestore/firestore_backend.dart';
import '../services/sync_api/sync_api_client.dart';
import '../services/sync_api/sync_backend.dart';
import 'auth_repository.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

enum SyncState { localOnly, syncing, offline, error, pending, synced }

/// Signals that a sync was asked for while the device is offline.
class SyncOfflineException implements Exception {
  const SyncOfflineException();
}

/// Cloud sync with the signed-in Google account (Firestore, FR-080–FR-083).
///
/// Guest mode: without an account the app is fully usable and data stays on this device.
/// Signing in uploads the device's data to the account and merges it with what the account
/// already holds (last write wins). Sync runs at launch, 3 s after a change, on resume, when
/// the network comes back, and on demand; one at a time.
class SyncRepository extends ChangeNotifier with WidgetsBindingObserver {
  SyncRepository(this._db, this._api, this._ledger, this._settings, this._auth, this._firestore, [Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  final AppDatabase _db;
  final SyncApiClient _api;
  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final AuthRepository _auth;
  final FirebaseFirestore _firestore;
  final Connectivity _connectivity;

  bool _busy = false;
  bool _online = true;
  String _lastError = '';
  int _lastSync = 0;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  int _lastPending = 0;
  String? _lastUid;

  bool get busy => _busy;
  bool get online => _online;
  String get lastError => _lastError;
  int get lastSync => _lastSync;
  int get pending => _ledger.ledger.pendingCount;

  /// The cloud backend of the signed-in user, or null in guest mode.
  SyncBackend? get backend => _auth.signedIn ? FirestoreBackend(_firestore, _auth.user!.uid) : null;

  bool get ready => _auth.signedIn;

  SyncState get state {
    if (!ready) return SyncState.localOnly;
    if (_busy) return SyncState.syncing;
    if (!_online) return SyncState.offline;
    if (_lastError.isNotEmpty) return SyncState.error;
    if (pending > 0) return SyncState.pending;
    return SyncState.synced;
  }

  Future<void> start() async {
    _lastSync = int.tryParse(await _db.getMeta('lastSync') ?? '') ?? 0;
    _lastError = await _db.getMeta('lastError') ?? '';
    _online = !(await _connectivity.checkConnectivity()).contains(ConnectivityResult.none);
    _connSub = _connectivity.onConnectivityChanged.listen((r) {
      final was = _online;
      _online = !r.contains(ConnectivityResult.none);
      notifyListeners();
      if (_online && !was) sync();
    });
    WidgetsBinding.instance.addObserver(this);
    _lastPending = pending;
    _lastUid = _auth.user?.uid;
    _ledger.addListener(_onLedgerChanged);
    _auth.addListener(_onAuthChanged);
    unawaited(sync());
  }

  void _onLedgerChanged() {
    final n = pending;
    if (n > _lastPending && !_busy) schedule();
    _lastPending = n;
    notifyListeners();
  }

  void _onAuthChanged() {
    final uid = _auth.user?.uid;
    if (uid != _lastUid) {
      _lastUid = uid;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sync();
  }

  void schedule([Duration delay = const Duration(seconds: 3)]) {
    _timer?.cancel();
    if (ready && _online) _timer = Timer(delay, sync);
  }

  static String _cursorKey(String uid) => 'cursor:firebase:$uid';

  /// Runs one sync. Returns how many rows changed locally; throws only when [manual].
  Future<int> sync({bool manual = false}) async {
    final b = backend;
    if (b == null || _busy) return 0;
    if (!_online) {
      if (manual) throw const SyncOfflineException();
      return 0;
    }
    _busy = true;
    notifyListeners();
    try {
      final key = _cursorKey(_auth.user!.uid);
      final since = int.tryParse(await _db.getMeta(key) ?? '') ?? 0;
      final sent = _ledger.dirtyChanges();
      final res = await b.sync(since, sent);
      final changed = await _ledger.applySyncResult(sent, res.changes);
      await _db.setMeta(key, '${res.cursor}');
      _lastSync = DateTime.now().millisecondsSinceEpoch;
      _lastError = '';
      await _db.setMeta('lastSync', '$_lastSync');
      await _db.setMeta('lastError', '');
      return changed;
    } catch (e) {
      _lastError = e.toString();
      await _db.setMeta('lastError', _lastError);
      if (manual) rethrow;
      return 0;
    } finally {
      _busy = false;
      _lastPending = pending;
      notifyListeners();
      if (pending > 0 && _lastError.isEmpty) schedule(const Duration(milliseconds: 1500));
    }
  }

  /// Signs in with Google. The first time an account is used on this device, everything on the
  /// device is uploaded to it (guest data joins the account) and merged with what it already
  /// holds. Returns false if the user cancelled. A failed first sync is retried later.
  Future<bool> signIn() async {
    if (!await _auth.signIn()) return false;
    final key = _cursorKey(_auth.user!.uid);
    if (await _db.getMeta(key) == null) await _ledger.markAllDirty();
    _lastError = '';
    notifyListeners();
    unawaited(sync());
    return true;
  }

  /// Signs out. With [keepData] the device keeps its data and continues in guest mode;
  /// otherwise the data is removed from this device only (it stays in the account) and the
  /// defaults are restored.
  Future<void> signOut({required bool keepData}) async {
    final uid = _auth.user?.uid;
    _timer?.cancel();
    await _auth.signOut();
    if (!keepData) {
      await _ledger.wipe();
      if (uid != null) await _db.deleteMeta(_cursorKey(uid));
    }
    _lastError = '';
    _lastSync = 0;
    await _db.setMeta('lastSync', '0');
    await _db.setMeta('lastError', '');
    notifyListeners();
  }

  /// One-time import from a v1 Google Sheet (Apps Script): reads every row and merges it into
  /// the device (newer wins); when signed in the imported rows are then synced to the account.
  /// Returns how many rows were imported.
  Future<int> importFromSheet(String url, String key) async {
    final res = await _api.sync(url, key, 0, const {});
    final changes = (res['changes'] as Map?)?.cast<String, Object?>() ?? const {};
    final n = await _ledger.importBackup({'app': 'personal-finance', ...changes});
    await _settings.setSync(url, key);
    schedule(const Duration(milliseconds: 500));
    return n;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _connSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ledger.removeListener(_onLedgerChanged);
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}

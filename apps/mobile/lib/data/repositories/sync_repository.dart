import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../services/database/app_database.dart';
import '../services/firestore/firestore_backend.dart';
import '../services/sync_api/apps_script_backend.dart';
import '../services/sync_api/sync_api_client.dart';
import '../services/sync_api/sync_backend.dart';
import 'auth_repository.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

enum SyncState { localOnly, syncing, offline, error, pending, synced }

/// Pushes dirty rows and pulls changes from other devices (FR-080–FR-083), through the backend
/// chosen in Settings: the user's Google account (Firestore) or their Apps Script + Google Sheet.
/// Runs at launch, 3 s after a change, on resume, when the network comes back, and on demand.
/// One sync at a time; each backend keeps its own cursor.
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

  /// The active backend, or null when sync is not set up (local only).
  SyncBackend? get backend => switch (_settings.syncProvider) {
        SyncProvider.firebase => _auth.signedIn ? FirestoreBackend(_firestore, _auth.user!.uid) : null,
        SyncProvider.sheets => _settings.syncReady ? AppsScriptBackend(_api, _settings.syncUrl, _settings.syncKey) : null,
      };

  bool get ready => backend != null;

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
    _settings.addListener(notifyListeners);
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

  String _cursorKey(SyncBackend b) => b is FirestoreBackend ? 'cursor:firebase:${b.uid}' : 'serverTs';

  /// Runs one sync. Returns how many rows changed locally; throws only when [manual].
  Future<int> sync({bool manual = false}) async {
    final b = backend;
    if (b == null || _busy) return 0;
    if (!_online) {
      if (manual) throw const SyncApiException(SyncErrorKind.unreachable);
      return 0;
    }
    _busy = true;
    notifyListeners();
    try {
      final key = _cursorKey(b);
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

  /// Apps Script: tests the connection, stores the credentials and syncs (FR-080). A different
  /// Sheet starts from scratch: cursor reset and every row pushed.
  Future<void> connect(String url, String key) async {
    await _api.ping(url, key);
    if (url != _settings.syncUrl) {
      await _db.setMeta('serverTs', '0');
      await _ledger.markAllDirty();
    }
    await _settings.setSync(url, key);
    await _settings.setSyncProvider(SyncProvider.sheets);
    _lastError = '';
    await sync(manual: true);
  }

  /// Google account: signs in, pushes everything on the first sync of this account, then syncs.
  /// Returns false if the user cancelled.
  Future<bool> connectGoogle() async {
    if (!await _auth.signIn()) return false;
    await _settings.setSyncProvider(SyncProvider.firebase);
    final key = 'cursor:firebase:${_auth.user!.uid}';
    if (await _db.getMeta(key) == null) await _ledger.markAllDirty();
    _lastError = '';
    await sync(manual: true);
    return true;
  }

  /// Stops syncing; local data stays (FR-083).
  Future<void> disconnect() async {
    if (_settings.syncProvider == SyncProvider.firebase) {
      await _auth.signOut();
    } else {
      await _settings.setSync('', '');
      await _db.setMeta('serverTs', '0');
    }
    _lastError = '';
    _lastSync = 0;
    notifyListeners();
  }

  /// Online AI (Gemini) currently runs through the Apps Script.
  bool get aiAvailable => _settings.syncProvider == SyncProvider.sheets && _settings.syncReady;
  Future<Map<String, Object?>> aiStatus() => _api.aiStatus(_settings.syncUrl, _settings.syncKey);

  @override
  void dispose() {
    _timer?.cancel();
    _connSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ledger.removeListener(_onLedgerChanged);
    _auth.removeListener(_onAuthChanged);
    _settings.removeListener(notifyListeners);
    super.dispose();
  }
}

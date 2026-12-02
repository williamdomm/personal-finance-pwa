import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../services/database/app_database.dart';
import '../services/sync_api/sync_api_client.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

enum SyncState { localOnly, syncing, offline, error, pending, synced }

/// Pushes dirty rows to the user's Google Sheet and pulls changes from other devices
/// (FR-080–FR-083). Runs at launch, 3 s after a change, on resume, when the network
/// comes back, and on demand. One sync at a time.
class SyncRepository extends ChangeNotifier with WidgetsBindingObserver {
  SyncRepository(this._db, this._api, this._ledger, this._settings, [Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  final AppDatabase _db;
  final SyncApiClient _api;
  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final Connectivity _connectivity;

  bool _busy = false;
  bool _online = true;
  String _lastError = '';
  int _lastSync = 0;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  int _lastPending = 0;

  bool get busy => _busy;
  bool get online => _online;
  String get lastError => _lastError;
  int get lastSync => _lastSync;
  int get pending => _ledger.ledger.pendingCount;

  SyncState get state {
    if (!_settings.syncReady) return SyncState.localOnly;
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
    _ledger.addListener(_onLedgerChanged);
    unawaited(sync());
  }

  void _onLedgerChanged() {
    final n = pending;
    if (n > _lastPending && !_busy) schedule();
    _lastPending = n;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sync();
  }

  void schedule([Duration delay = const Duration(seconds: 3)]) {
    _timer?.cancel();
    if (_settings.syncReady && _online) _timer = Timer(delay, sync);
  }

  /// Runs one sync. Returns how many rows changed locally; throws only when [manual].
  Future<int> sync({bool manual = false}) async {
    if (!_settings.syncReady || _busy) return 0;
    if (!_online) {
      if (manual) throw const SyncApiException(SyncErrorKind.unreachable);
      return 0;
    }
    _busy = true;
    notifyListeners();
    try {
      final since = int.tryParse(await _db.getMeta('serverTs') ?? '') ?? 0;
      final sent = _ledger.dirtyChanges();
      final res = await _api.sync(_settings.syncUrl, _settings.syncKey, since, sent);
      final received = (res['changes'] as Map?)?.cast<String, Object?>() ?? const {};
      final changed = await _ledger.applySyncResult(sent, received);
      await _db.setMeta('serverTs', '${res['serverTs'] ?? since}');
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

  /// Tests the connection, stores the credentials and syncs (FR-080). A different Sheet
  /// starts from scratch: cursor reset and every row pushed.
  Future<void> connect(String url, String key) async {
    await _api.ping(url, key);
    if (url != _settings.syncUrl) {
      await _db.setMeta('serverTs', '0');
      await _ledger.markAllDirty();
    }
    await _settings.setSync(url, key);
    _lastError = '';
    await sync(manual: true);
  }

  /// Stops syncing; local data stays (FR-083).
  Future<void> disconnect() async {
    await _settings.setSync('', '');
    await _db.setMeta('serverTs', '0');
    _lastError = '';
    _lastSync = 0;
    notifyListeners();
  }

  Future<Map<String, Object?>> aiStatus() => _api.aiStatus(_settings.syncUrl, _settings.syncKey);

  @override
  void dispose() {
    _timer?.cancel();
    _connSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ledger.removeListener(_onLedgerChanged);
    super.dispose();
  }
}

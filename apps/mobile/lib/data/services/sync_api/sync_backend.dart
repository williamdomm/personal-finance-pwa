/// Result of one sync round with a backend.
class SyncResponse {
  const SyncResponse({required this.cursor, required this.changes});

  /// Opaque position to pass as `since` next time (server time in ms).
  final int cursor;

  /// Rows changed on the server since the previous cursor, per table, in the sync format
  /// (`Transaction.toSyncJson()` etc.).
  final Map<String, Object?> changes;
}

/// A place the ledger syncs to. Push dirty rows, pull rows changed since [since].
/// Implementations: the user's Apps Script + Google Sheet, or Firestore under the user's account.
abstract interface class SyncBackend {
  /// Short id used to keep a separate cursor per backend.
  String get id;

  Future<SyncResponse> sync(int since, Map<String, List<Map<String, Object?>>> changes);
}

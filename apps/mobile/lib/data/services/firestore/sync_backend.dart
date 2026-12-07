/// Result of one sync round with a backend.
class SyncResponse {
  const SyncResponse({required this.cursor, required this.changes, this.errors = const {}});

  /// Tables that failed (e.g. rules not deployed yet for a new table); the others synced.
  final Map<String, Object> errors;

  /// Opaque position to pass as `since` next time (server time in ms).
  final int cursor;

  /// Rows changed on the server since the previous cursor, per table, in the sync format
  /// (`Transaction.toSyncJson()` etc.).
  final Map<String, Object?> changes;
}

/// A place the ledger syncs to. Push dirty rows, pull rows changed since [since].
/// Implemented by [FirestoreBackend] (the signed-in user's data in Firestore).
abstract interface class SyncBackend {
  /// Short id used to keep a separate cursor per backend.
  String get id;

  Future<SyncResponse> sync(int since, Map<String, List<Map<String, Object?>>> changes);
}

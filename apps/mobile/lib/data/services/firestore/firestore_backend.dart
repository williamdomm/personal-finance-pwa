import 'package:cloud_firestore/cloud_firestore.dart';

import 'sync_backend.dart';

/// Firestore under the signed-in user: `users/{uid}/{table}/{id}`, one document per record in
/// the same sync format as the Sheet, plus a server-assigned `syncedAt` used as the pull cursor.
/// Access is limited to the owner by `backend/firebase/firestore.rules`.
///
/// The app keeps its own SQLite copy (offline-first), so Firestore's local cache is disabled.
class FirestoreBackend implements SyncBackend {
  FirestoreBackend(this._db, this.uid);

  final FirebaseFirestore _db;
  final String uid;

  static const tables = ['transactions', 'wallets', 'categories', 'budgets', 'recurring', 'debts', 'goals'];

  /// Firestore allows 500 writes per transaction; stay well below.
  static const _chunk = 200;

  @override
  String get id => 'firebase';

  CollectionReference<Map<String, Object?>> _col(String table) => _db.collection('users').doc(uid).collection(table);

  @override
  Future<SyncResponse> sync(int since, Map<String, List<Map<String, Object?>>> changes) async {
    // Each table on its own: a failing table (e.g. a new one whose rules are not deployed yet)
    // must not stop the others from syncing.
    final errors = <String, Object>{};

    // 1) Push: last write wins by updatedAt – a newer copy already on the server is kept.
    for (final table in tables) {
      final rows = changes[table] ?? const [];
      try {
        for (var i = 0; i < rows.length; i += _chunk) {
          final part = rows.sublist(i, i + _chunk > rows.length ? rows.length : i + _chunk);
          await _db.runTransaction((tx) async {
            final refs = [for (final r in part) _col(table).doc('${r['id']}')];
            final existing = [for (final ref in refs) await tx.get(ref)];
            for (var j = 0; j < part.length; j++) {
              final remote = existing[j].data();
              final remoteAt = (remote?['updatedAt'] as num?)?.toInt() ?? -1;
              final localAt = (part[j]['updatedAt'] as num?)?.toInt() ?? 0;
              if (remoteAt >= localAt) continue;
              tx.set(refs[j], {...part[j], 'syncedAt': FieldValue.serverTimestamp()});
            }
          });
        }
      } catch (e) {
        errors[table] = e;
      }
    }

    // 2) Pull everything written since the cursor (including what we just pushed, which the
    //    ledger recognises as unchanged).
    final out = <String, Object?>{};
    var cursor = since;
    var pullFailed = false;
    for (final table in tables) {
      try {
        Query<Map<String, Object?>> q = _col(table).orderBy('syncedAt');
        if (since > 0) q = q.where('syncedAt', isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(since));
        // Always from the server, never from a Firestore cache.
        final snap = await q.get(const GetOptions(source: Source.server));
        out[table] = [
          for (final d in snap.docs)
            {
              for (final e in d.data().entries)
                if (e.key != 'syncedAt') e.key: e.value,
            },
        ];
        for (final d in snap.docs) {
          final at = (d.data()['syncedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
          if (at > cursor) cursor = at;
        }
      } catch (e) {
        errors[table] = e;
        pullFailed = true;
      }
    }
    // One cursor for all tables: if a pull failed, keep the old one so nothing is skipped
    // (re-reading the others is harmless – the merge is idempotent).
    return SyncResponse(cursor: pullFailed ? since : cursor, changes: out, errors: errors);
  }
}

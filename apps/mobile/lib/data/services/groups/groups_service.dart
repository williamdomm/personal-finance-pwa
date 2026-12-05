import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../domain/models/group.dart';
import '../ai/cloud_ai_service.dart';

/// A rule of the group backend was broken (message from the server, safe to show), or the
/// call could not be made.
class GroupException implements Exception {
  const GroupException(this.code, this.message);
  final String code;
  final String message;

  bool get offline => code == 'unavailable' || code == 'deadline-exceeded' || code == 'internal';

  @override
  String toString() => message;
}

/// Reads groups from Firestore (members only, enforced by the rules) and writes through the
/// Python callables in backend/firebase/functions.
class GroupsService {
  GroupsService(this._db, [FirebaseFunctions? functions])
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: CloudAiService.region);

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  Stream<List<Group>> watchMyGroups(String uid) => _db
      .collection('groups')
      .where('memberUids', arrayContains: uid)
      .snapshots()
      .map((s) => s.docs.map(_group).toList()..sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0))));

  Stream<Group?> watchGroup(String gid) =>
      _db.collection('groups').doc(gid).snapshots().map((d) => d.exists ? _group(d) : null);

  Stream<List<GroupExpense>> watchExpenses(String gid) => _db
      .collection('groups/$gid/expenses')
      .snapshots()
      .map((s) => s.docs.map(_expense).where((e) => !e.deleted).toList()
        ..sort((a, b) {
          final c = b.date.compareTo(a.date);
          return c != 0 ? c : b.id.compareTo(a.id);
        }));

  Stream<List<Settlement>> watchSettlements(String gid) => _db
      .collection('groups/$gid/settlements')
      .snapshots()
      .map((s) => s.docs.map(_settlement).where((x) => !x.deleted).toList()..sort((a, b) => b.date.compareTo(a.date)));

  /// Every write goes to the single `groups` callable; [action] picks the operation.
  Future<Map<String, Object?>> _call(String action, Map<String, Object?> data) async {
    try {
      final res = await _functions.httpsCallable('groups').call<Object?>({'action': action, ...data});
      final out = res.data;
      return out is Map ? out.cast<String, Object?>() : const {};
    } on FirebaseFunctionsException catch (e) {
      throw GroupException(e.code, e.message ?? e.code);
    }
  }

  Future<String> createGroup(String name) async => '${(await _call('create', {'name': name}))['groupId']}';

  Future<String> joinGroup(String code) async => '${(await _call('join', {'code': code}))['groupId']}';

  Future<void> addExpense({
    required String groupId,
    required String title,
    required int amount,
    required String paidBy,
    required SplitMode mode,
    required List<String> participants,
    Map<String, int> weights = const {},
    required String date,
  }) =>
      _call('addExpense', {
        'groupId': groupId,
        'title': title,
        'amount': amount,
        'paidBy': paidBy,
        'mode': mode.name,
        'participants': participants,
        if (mode != SplitMode.equal) 'weights': weights,
        'date': date,
      });

  Future<void> deleteExpense(String groupId, String expenseId) =>
      _call('deleteExpense', {'groupId': groupId, 'expenseId': expenseId});

  Future<void> settleUp(String groupId, {required String from, required String to, required int amount, required String date}) =>
      _call('settleUp', {'groupId': groupId, 'from': from, 'to': to, 'amount': amount, 'date': date});

  Future<void> leaveGroup(String groupId) => _call('leave', {'groupId': groupId});

  static int _int(Object? v) => v is num ? v.round() : 0;

  static Group _group(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    final info = (j['members'] as Map?)?.cast<String, Object?>() ?? const {};
    return Group(
      id: d.id,
      name: '${j['name'] ?? ''}',
      ownerUid: '${j['ownerUid'] ?? ''}',
      inviteCode: '${j['inviteCode'] ?? ''}',
      updatedAt: (j['updatedAt'] as Timestamp?)?.toDate(),
      members: [
        for (final uid in (j['memberUids'] as List? ?? const []).whereType<String>())
          GroupMember(
            uid: uid,
            name: '${(info[uid] as Map?)?['name'] ?? '?'}',
            photoUrl: '${(info[uid] as Map?)?['photoUrl'] ?? ''}',
          ),
      ],
    );
  }

  static GroupExpense _expense(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data();
    return GroupExpense(
      id: d.id,
      title: '${j['title'] ?? ''}',
      amount: _int(j['amount']),
      paidBy: '${j['paidBy'] ?? ''}',
      split: {for (final e in ((j['split'] as Map?) ?? const {}).entries) '${e.key}': _int(e.value)},
      date: '${j['date'] ?? ''}',
      createdBy: '${j['createdBy'] ?? ''}',
      mode: SplitMode.values.asNameMap()[j['mode']] ?? SplitMode.equal,
      deleted: _int(j['deleted']) == 1,
    );
  }

  static Settlement _settlement(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data();
    return Settlement(
      id: d.id,
      from: '${j['from'] ?? ''}',
      to: '${j['to'] ?? ''}',
      amount: _int(j['amount']),
      date: '${j['date'] ?? ''}',
      deleted: _int(j['deleted']) == 1,
    );
  }
}
